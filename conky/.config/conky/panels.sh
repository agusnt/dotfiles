#!/usr/bin/env bash
# Start the conky panels (system: conky.conf, key bindings: keys.conf) on the
# right outputs, each sized to fit its output.
#
# Usage:
#   panels.sh         (re)start both panels
#   panels.sh watch   start them, then again whenever the outputs change (one
#                     plugged in or out, another mode or scale); one instance
#                     per sway session: conky-panels.service
#   panels.sh stop    stop them
#   panels.sh run NAME   what conky@NAME.service runs: one panel on its output
#
# Services (~/.config/systemd/user, enabled by install.sh). Each panel is a
# unit, conky@system and conky@keys: if conky dies systemd starts it again,
# on the same output (the unit runs `run`, which does the placement below).
# This script writes the output and size to $XDG_RUNTIME_DIR/conky-panel-
# NAME.env and restarts the unit; conky-panels.service runs `watch` while the
# sway session is up.
#
# Placement. conky on Wayland cannot pick an output: its layer surface goes
# to the output whose workspace has the focus when conky starts, and again on
# every reload. So each panel is started with the focus moved to its output
# for a moment (the pointer stays where it is), and conky never reloads by
# itself: panel.lua sets disable_auto_reload, and colors/apply.sh runs this
# script instead of sending SIGUSR1. After editing the panels, run panels.sh.
#
# Outputs: the system panel goes to the built-in screen (eDP, LVDS, DSI)
# while it is active, else to the biggest output (lid closed, screen turned
# off: then to the one on HDMI, USB-C, DisplayPort...); the key bindings go
# to the biggest of the other outputs, or to the same one when there is only
# one.
# CONKY_SYSTEM_OUTPUT and CONKY_KEYS_OUTPUT (sway output names) choose other
# ones while those are connected.
#
# Fit: conky gets CONKY_OUTPUT, CONKY_OUTPUT_WIDTH, CONKY_OUTPUT_HEIGHT (the
# output, in logical pixels) and CONKY_TRIM, a level of detail (0: all of
# it). Once a panel is drawn its height is known (the geometry file that
# conky.lua writes); when it does not fit the output it is started again one
# level shorter, up to MAX_TRIM. What each level leaves out is in conky.conf
# and keys.conf.

set -u
here=$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")
run=${XDG_RUNTIME_DIR:-/tmp}
MAX_TRIM=4

command -v conky >/dev/null || exit 0
command -v jq >/dev/null || { echo "panels.sh: jq not found" >&2; exit 1; }
swaymsg -t get_version >/dev/null 2>&1 || { echo "panels.sh: sway is not running" >&2; exit 1; }

# conf NAME: the config of panel NAME
conf() { case $1 in system) echo "$here/conky.conf" ;; keys) echo "$here/keys.conf" ;; esac; }

# stray NAME: conky processes of panel NAME (system, keys, or all) that no
# unit owns (started by hand, or as sway started them before the units), by
# the path of their config, whatever way it was written; bare `conky` is the
# system panel too
stray() {
  local pid args
  while read -r pid args; do
    grep -q 'conky@' "/proc/$pid/cgroup" 2>/dev/null && continue
    case $args in
    "conky -c "*/conky/conky.conf | conky) [[ $1 == system || $1 == all ]] && echo "$pid" ;;
    "conky -c "*/conky/keys.conf) [[ $1 == keys || $1 == all ]] && echo "$pid" ;;
    esac
  done < <(pgrep -a -x conky)
}

stop() {
  local p n
  for n in system keys; do
    [[ $1 == "$n" || $1 == all ]] && systemctl --user stop "conky@$n.service" 2>/dev/null
  done
  p=$(stray "$1")
  [[ -n $p ]] || return 0
  kill $p 2>/dev/null
  for _ in {1..20}; do kill -0 $p 2>/dev/null || return 0; sleep 0.1; done
  kill -9 $p 2>/dev/null
}

# geometry NAME: "ANCHOR GAP_X GAP_Y WIDTH HEIGHT [OUTPUT]" from conky.lua
geometry() { cat "$run/conky-panel-$1" 2>/dev/null; }

# outputs: "NAME WIDTH HEIGHT" of every active output, biggest first
outputs() {
  swaymsg -t get_outputs -r |
    jq -r '[.[] | select(.active)] | sort_by(-(.rect.width * .rect.height), .rect.x)[]
           | "\(.name) \(.rect.width) \(.rect.height)"'
}

focused_output() { swaymsg -t get_workspaces -r | jq -r '.[] | select(.focused).output'; }

# start NAME OUTPUT WIDTH HEIGHT TRIM: (re)start the unit of a panel with
# these settings; its geometry file is written again on the first draw
start() {
  local name=$1
  stray "$name" | xargs -r kill 2>/dev/null
  printf 'CONKY_OUTPUT=%s\nCONKY_OUTPUT_WIDTH=%s\nCONKY_OUTPUT_HEIGHT=%s\nCONKY_TRIM=%s\n' \
    "$2" "$3" "$4" "$5" >"$run/conky-panel-$name.env"
  rm -f "$run/conky-panel-$name"
  # a unit that gave up after too many failures can be started by hand again
  systemctl --user reset-failed "conky@$name.service" 2>/dev/null
  systemctl --user restart "conky@$name.service"
}

# panel NAME: run conky for panel NAME on $CONKY_OUTPUT (from the unit's env
# file) and wait for it, so that systemd sees it die. Until its first draw
# (the geometry file appears: the surface is there) the focus is on that
# output; the panels start side by side, so it is moved by one at a time.
panel() {
  local name=$1 cf out=${CONKY_OUTPUT:-} back pid i
  cf=$(conf "$name")
  [[ -n $cf ]] || { echo "panels.sh: no panel $name" >&2; exit 2; }
  rm -f "$run/conky-panel-$name"
  exec 7>"$run/conky-panels-focus.lock"
  flock 7
  back=$(focused_output)
  if [[ -n $out && $back != "$out" ]]; then
    # mouse_warping is not set in the sway config: "output" is its default
    swaymsg -q 'mouse_warping none'
    swaymsg -q "focus output $out"
  fi
  conky -c "$cf" 7>&- &
  pid=$!
  # stopped (systemctl stop): conky goes too, and that is no failure
  trap 'kill $pid 2>/dev/null; wait $pid; exit 0' TERM INT
  for ((i = 0; i < 50; i++)); do
    [[ -s $run/conky-panel-$name ]] && break
    kill -0 $pid 2>/dev/null || break
    sleep 0.1
  done
  if [[ -n $out && $back != "$out" ]]; then
    swaymsg -q "focus output $back"
    swaymsg -q 'mouse_warping output'
  fi
  exec 7>&-
  wait $pid
}

# fit NAME OUTPUT WIDTH HEIGHT: start the panel and make it shorter until it
# fits the output (the gap above it is left below it too)
fit() {
  local name=$1 out=$2 w=$3 h=$4 trim=0 i
  while :; do
    start "$name" "$out" "$w" "$h" "$trim"
    # the height is known from the second update on (keys.conf: 5 s apart)
    for ((i = 0; i < 150; i++)); do
      read -r _ _ gy _ ph _ <<<"$(geometry "$name")"
      ((${ph:-0} > 0)) && break
      sleep 0.1
    done
    ((${ph:-0} > 0 && ph + 2 * gy > h && trim < MAX_TRIM)) || return 0
    ((trim++))
  done
}

# pick NAME DEFAULT: the output for a panel, its override when connected
pick() {
  local want=$1 o
  [[ -n $want ]] && while read -r o _; do [[ $o == "$want" ]] && { echo "$want"; return; }; done <<<"$all"
  echo "$2"
}

restart() {
  local all sys keys
  all=$(outputs)
  [[ -n $all ]] || { stop all; return 0; }
  # built-in screen if active (the first one, if several), else the biggest
  sys=$(cut -d' ' -f1 <<<"$all" | grep -m1 -E '^(eDP|LVDS|DSI)-')
  sys=$(pick "${CONKY_SYSTEM_OUTPUT:-}" "${sys:-$(sed -n 1p <<<"$all" | cut -d' ' -f1)}")
  # the biggest output other than the system panel's, or that one when alone
  keys=$(cut -d' ' -f1 <<<"$all" | grep -m1 -vxF "$sys")
  keys=$(pick "${CONKY_KEYS_OUTPUT:-}" "${keys:-$sys}")
  # side by side: most of the time goes in waiting for the height
  fit system $(grep "^$sys " <<<"$all") &
  fit keys $(grep "^$keys " <<<"$all") &
  wait
}

# One at a time: the watcher, colors/apply.sh and a manual run may overlap
locked() {
  exec 8>"$run/conky-panels.lock"
  flock 8
  "$@"
  exec 8>&-
}

case ${1:-} in
"") locked restart ;;
stop) locked stop all ;;
run) panel "${2:-}" ;;
watch)
  sock=${SWAYSOCK:-sway}
  exec 9>"$run/conky-panels-watch-${sock##*/}.lock"
  flock -n 9 || exit 0
  # what matters of the outputs: their names and sizes (a screen going to
  # sleep sends an event too, and changes neither)
  layout() { outputs | tr '\n' ' '; }
  seen=$(layout)
  locked restart
  # Ends with the sway session. Events come in bursts: wait for 2 s of quiet.
  swaymsg -t subscribe -m '["output"]' 2>/dev/null | while read -r _; do
    while read -r -t 2 _; do :; done
    now=$(layout)
    [[ $now == "$seen" ]] && continue
    seen=$now
    locked restart
  done
  ;;
*) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
