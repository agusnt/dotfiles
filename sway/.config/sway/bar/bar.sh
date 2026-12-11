#!/usr/bin/env bash
# Status bar for swaybar (Debian). i3bar JSON protocol.
# Single process: /proc and /sys reads with builtins, slow modules with
# their own interval, and events (sway) read without blocking.
# Modules live in modules/*.sh. Errors are appended to $XDG_RUNTIME_DIR/bar.log
# (rotated to bar.log.1 above 256 KiB).
# Optional packages: libnotify-bin (notify-send), pavucontrol.
# `bar.sh --once` prints a single frame (for debugging) and exits.
# `bar.sh --log` also writes a full trace (set -x with timestamps, file:line) to
# $XDG_RUNTIME_DIR/bar-debug.log, truncated on every start. Combine it with
# --once for a short trace: `bar.sh --once --log`.

unset LC_ALL            # it would override the settings below
export LC_NUMERIC=C     # '.' as decimal separator (EPOCHREALTIME, read -t)
export LC_MESSAGES=C    # the output of pactl and nmcli is parsed: never translated
export LC_TIME=C        # dates always in English
export LC_CTYPE=C.UTF-8 # ${var:0:n} must cut characters, not bytes
once=0 debug=0
for _a in "$@"; do
  case $_a in
  --once) once=1 ;;
  --log) debug=1 ;;
  *) echo "usage: bar.sh [--once] [--log]" >&2; exit 2 ;;
  esac
done
unset _a
log=${XDG_RUNTIME_DIR:-/tmp}/bar.log
[[ -f $log && $(stat -c %s "$log") -gt 262144 ]] && mv -f "$log" "$log.1"
exec 2>>"$log"

if ((debug)); then
  debug_log=${XDG_RUNTIME_DIR:-/tmp}/bar-debug.log
  exec {BASH_XTRACEFD}>"$debug_log"
  PS4='+ ${EPOCHREALTIME} ${BASH_SOURCE##*/}:${LINENO}: '
  trap 'echo "bar: exit status $? (line $LINENO)" >&$BASH_XTRACEFD' EXIT
  set -x
  echo "bar: trace in $debug_log" >&2
fi

dir=$(dirname "$(readlink -f "$0")")

# swaybar sends click events on stdin. Keep them on a private descriptor and give
# every command run from here /dev/null as stdin, so none can swallow a click.
if ((! once)); then
  exec {click_fd}<&0 </dev/null
else
  click_fd=0
fi

# Shared colour palette, from the generated colors.conf ("set $c_NAME #hex" ->
# C_NAME=hex; see ~/.config/colors/apply.sh)
while read -r _s _n _v; do
  [[ $_s == set && $_n == '$c_'* ]] && printf -v "C_${_n#\$c_}" '%s' "${_v#\#}"
done <"$dir/../colors.conf"
unset _s _n _v
RED="#$C_error"
GRN="#$C_green_b"
YEL="#$C_yellow_b"
DIM="#$C_outline"
ICON_FG="#$C_on_surface_variant" # icons of the blocks (core.sh: add)
# Groups without a background (no chips): text in the bar's statusline colour,
# and colour only for what needs attention (RED, YEL, GRN, DIM above). Give a
# group "BACKGROUND FOREGROUND" here to turn it back into a chip (see core.sh).
CHIP_ALERTS=()
CHIP_AUDIO=()
CHIP_SYSTEM=()
CHIP_NETWORK=()
CHIP_POWER=()
CHIP_SESSION=()
CHIP_CLOCK=()

. "$dir/../lib/settings.sh" # thresholds, BACKUP_STAMP, BACKUP_WARN_H (CITY is only used by dashboard.sh)
. "$dir/icons.sh"

for f in "$dir"/modules/*.sh; do . "$f"; done

# --- Events / background tasks (read without blocking) ----------------------

# Keyboard layout: initial value + sway events
IFS='|' read -r kbd_n kbd_name < <(swaymsg -t get_inputs 2>/dev/null |
  jq -r '[.[] | select(.type == "keyboard")][0] // empty | "\(.xkb_layout_names | length)|\(.xkb_active_layout_name)"' 2>/dev/null)
: "${kbd_n:=1}"
caps=(/sys/class/leds/*::capslock/brightness)
exec {kbd_fd}< <(swaymsg -t subscribe -m '["input"]' 2>/dev/null |
  jq --unbuffered -r 'select(.change == "xkb_layout") | .input.xkb_active_layout_name' 2>/dev/null)

# Network state: a background process prints one line per change (see network.sh)
exec {net_fd}< <(net_loop)
read -r -t 2 -u "$net_fd" net_raw # first state, so the first frame is complete
net_prev=

# Layout of the focused container (see desktop.sh)
exec {lay_fd}< <(layout_loop)
read -r -t 2 -u "$lay_fd" layout_raw

# Audio events (volume, mute, default device): vol/mic/bt are only refreshed
# when PulseAudio/PipeWire reports a change, or every 30 s as a safety net.
# Without pactl they fall back to polling every 2 s.
if [[ -v have[pactl] ]]; then
  # pactl exits when pipewire-pulse restarts: subscribe again, and print a line
  # so the state is read once more
  exec {aud_fd}< <(while :; do
    pactl subscribe 2>/dev/null | grep --line-buffered -E "sink|source|server"
    echo resync
    sleep 5
  done)
else
  aud_fd=""
fi

# Descriptor that never receives data: `read -t 1` works as sleep without spawning a process
exec {sleep_fd}<> <(:)

# Run a detached command if installed: run CMD [ARGS...]
run() {
  [[ -v have[$1] ]] && setsid -f "$@" >/dev/null 2>&1
}

# Dispatch a click on a block (click_events) to the module that owns it
handle_click() {
  local name button=1
  [[ $click == '[' ]] && return # opening line of the event stream
  # swaybar writes JSON with spaces after the colons: { "name": "vol", ... }
  [[ $click =~ \"name\"[[:space:]]*:[[:space:]]*\"([a-z_]+)\" ]] || {
    echo "bar: click without a known block: $click" >&2
    return
  }
  name=${BASH_REMATCH[1]}
  [[ $click =~ \"button\"[[:space:]]*:[[:space:]]*([0-9]+) ]] && button=${BASH_REMATCH[1]}
  # Each module defines its own click_<block> (buttons: 1 left, 3 right, 4 wheel up, 5 wheel down)
  declare -F "click_$name" >/dev/null && "click_$name"
}

# --- Main loop --------------------------------------------------------------

((once)) || printf '{"version":1,"click_events":true}\n[\n'

prev_blocks=
fast=0      # 1: this pass was triggered by a click, within the same second
click_eof=0 # 1: swaybar closed the click stream

for ((t = 0; ; t++)); do
  # Every second (all builtins, no processes)
  if ((!fast)); then
    mod_cpu
    mod_ram
    mod_temp
  fi
  printf -v date '%(%a %d/%m)T' -1
  printf -v clock '%(%H:%M)T' -1
  wg=""
  [[ -n $WG_IFACE ]] && { [[ -e /sys/class/net/$WG_IFACE ]] && wg=$ICON_VPN_UP || wg=$ICON_VPN_DOWN; }

  # Events
  drain "$kbd_fd" kbd_name
  drain "$lay_fd" layout_raw
  mod_layout
  mod_bright
  drain "$net_fd" net_raw
  [[ $net_raw != "$net_prev" ]] && {
    net_prev=$net_raw
    mod_net
  }
  # Handle every pending click, not just the last one (fast wheel scrolling)
  ((once)) || while read -t 0 -u "$click_fd" && read -r -u "$click_fd" click; do handle_click; done

  # Own intervals (BAR_SCHEDULE in lib/settings.sh)
  ((fast)) || for _e in "${BAR_SCHEDULE[@]}"; do
    ((t % ${_e%% *} == 0)) && declare -F "${_e#* }" >/dev/null && "${_e#* }"
  done
  audio_dirty=0
  if [[ -n $aud_fd ]]; then
    while read -t 0 -u "$aud_fd"; do
      read -r -u "$aud_fd" _ || break
      audio_dirty=1
    done
    ((!fast && t % 30 == 0)) && audio_dirty=1
  else
    ((!fast && t % 2 == 0)) && audio_dirty=1
  fi
  ((audio_dirty)) && {
    mod_vol
    declare -F mod_bt >/dev/null && mod_bt
  }

  case $kbd_name in
  *US*) kbd="us" ;;
  *Spanish*) kbd="es" ;;
  *) kbd="" ;;
  esac
  ((kbd_n > 1)) || kbd=""
  if [[ -r ${caps[0]} ]]; then
    read -r c <"${caps[0]}"
    ((c)) && kbd+="${kbd:+ }CAPS"
  fi

  blocks=""
  # Groups by function, set apart by a separator (GROUP_GAP). Alerts come first: they are empty while
  # all is well and would otherwise shift the other blocks when they appear.
  group "${CHIP_ALERTS[@]}" # alerts
  add log "$log_s" "$RED"
  add failed "$failed" "$RED"
  add reboot "$reboot" "$YEL"
  add backup "$borg$backup" "$backup_c"
  group "${CHIP_AUDIO[@]}" # audio and brightness
  add vol "$vol" "$vol_c"
  add mic "$mic" "$mic_c"
  add cam "$cam" "$cam_c"
  add bright "$bright"
  group "${CHIP_SYSTEM[@]}" # system load
  add cpu "$cpu" "$cpu_c" "$cpu_ic"
  add ram "$ram" "$ram_c" "$ram_ic"
  add temp "$temp" "$temp_c" "$temp_ic"
  add disk "$disk" "$disk_c" "$disk_ic"
  group "${CHIP_NETWORK[@]}" # connections: network and Bluetooth
  add wifi "$wifi_s" "$wifi_c" "$wifi_ic"
  add eth "$eth_s" "$eth_c" "$eth_ic"
  add phone "$phone_s" "$phone_c" "$phone_ic"
  [[ -n $wg ]] && add data "$wg"
  add bt "$bt"
  group "${CHIP_POWER[@]}" # power
  add gov "$gov"
  TIGHT=4 add battery "$battery" "" "$battery_ic" # next to the power profile leaf
  group "${CHIP_SESSION[@]}" # session
  add others "$others"
  add layout "$layout"
  add kbd "$kbd"
  add dnd "$dnd"
  group "${CHIP_CLOCK[@]}" # clock
  add date "$date"
  WEIGHT=bold add time "$clock" # the time stands out from the date
  chip_end

  # Only redraw swaybar when something changed
  if [[ $blocks != "$prev_blocks" ]]; then
    printf '[%s],\n' "$blocks"
    prev_blocks=$blocks
  fi
  if ((once)); then
    pkill -P $$ # background readers
    break
  fi

  # Sleep until the start of the next second. The wait is a read on the click
  # stream, so a click is handled and drawn at once: that extra pass repeats the
  # same second (t is not advanced) and skips everything tied to the clock.
  us=$((1000000 - 10#${EPOCHREALTIME#*.}))
  printf -v wait '0.%06d' $((us % 1000000))
  ((us == 1000000)) && wait=1
  fast=0
  if ((click_eof)); then
    read -rt "$wait" -u "$sleep_fd"
  else
    read -r -t "$wait" -u "$click_fd" click
    rc=$?
    if ((rc == 0)); then
      handle_click
      fast=1
      t=$((t - 1))
    elif ((rc <= 128)); then
      click_eof=1 # end of file, not a timeout: do not spin on it
    fi
  fi
done
