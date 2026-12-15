#!/usr/bin/env bash
# Start the conky panels (system: conky.conf, key bindings: keys.conf) on the
# right outputs, each sized to fit its output.
#
# Usage:
#   panels.sh         (re)start both panels
#   panels.sh watch   start them, then again whenever the outputs change (one
#                     plugged in or out, another mode or scale); one instance
#                     per sway session, started by sway (60-autostart.conf)
#   panels.sh stop    stop them
#
# Placement. conky on Wayland cannot pick an output: its layer surface goes
# to the output whose workspace has the focus when conky starts, and again on
# every reload. So each panel is started with the focus moved to its output
# for a moment (the pointer stays where it is), and conky never reloads by
# itself: panel.lua sets disable_auto_reload, and colors/apply.sh runs this
# script instead of sending SIGUSR1. After editing the panels, run panels.sh.
#
# Outputs: the system panel goes to the biggest output, the key bindings to
# the second biggest, or to the same one when there is only one.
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

# pids NAME: the running conky processes of panel NAME (system, keys, or
# all), by the path of their config, whatever way it was written; bare
# `conky` is the system panel too (as sway started it before)
pids() {
  local pid args
  while read -r pid args; do
    case $args in
    "conky -c "*/conky/conky.conf | conky) [[ $1 == system || $1 == all ]] && echo "$pid" ;;
    "conky -c "*/conky/keys.conf) [[ $1 == keys || $1 == all ]] && echo "$pid" ;;
    esac
  done < <(pgrep -a -x conky)
}

stop() {
  local p
  p=$(pids "$1")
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

# start NAME CONF OUTPUT WIDTH HEIGHT TRIM: start a panel on OUTPUT and wait
# for its first draw (the geometry file appears: the surface is there). The
# panels are fitted side by side, so the focus is moved by one at a time.
start() {
  local name=$1 conf=$2 out=$3 w=$4 h=$5 trim=$6 back i
  stop "$name"
  rm -f "$run/conky-panel-$name"
  exec 7>"$run/conky-panels-focus.lock"
  flock 7
  back=$(focused_output)
  if [[ $back != "$out" ]]; then
    # mouse_warping is not set in the sway config: "output" is its default
    swaymsg -q 'mouse_warping none'
    swaymsg -q "focus output $out"
  fi
  CONKY_OUTPUT=$out CONKY_OUTPUT_WIDTH=$w CONKY_OUTPUT_HEIGHT=$h CONKY_TRIM=$trim \
    setsid -f conky -c "$conf" >/dev/null 2>&1 7>&- 8>&- 9>&-
  for ((i = 0; i < 50; i++)); do
    [[ -s $run/conky-panel-$name ]] && break
    sleep 0.1
  done
  if [[ $back != "$out" ]]; then
    swaymsg -q "focus output $back"
    swaymsg -q 'mouse_warping output'
  fi
  exec 7>&-
}

# fit NAME CONF OUTPUT WIDTH HEIGHT: start the panel and make it shorter
# until it fits the output (the gap above it is left below it too)
fit() {
  local name=$1 conf=$2 out=$3 w=$4 h=$5 trim=0 g i
  while :; do
    start "$name" "$conf" "$out" "$w" "$h" "$trim"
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
  local all sys keys n
  all=$(outputs)
  [[ -n $all ]] || { stop all; return 0; }
  n=$(wc -l <<<"$all")
  sys=$(pick "${CONKY_SYSTEM_OUTPUT:-}" "$(sed -n 1p <<<"$all" | cut -d' ' -f1)")
  keys=$(pick "${CONKY_KEYS_OUTPUT:-}" "$(sed -n "$((n > 1 ? 2 : 1))p" <<<"$all" | cut -d' ' -f1)")
  # side by side: most of the time goes in waiting for the height
  fit system "$here/conky.conf" $(grep "^$sys " <<<"$all") &
  fit keys "$here/keys.conf" $(grep "^$keys " <<<"$all") &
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
