#!/usr/bin/env bash
# swayidle for the session (swayidle.service): lock after IDLE_LOCK seconds,
# screens off at IDLE_SCREEN (back on at the first input or after a resume),
# suspend at IDLE_SUSPEND (on battery or plugged in). 0 turns any of them off.
# Locking before a suspend and on `loginctl lock-session` is always on.
s=$(dirname "$(readlink -f "$0")")
lock=$s/lock.sh
: "${IDLE_LOCK:=300}" "${IDLE_SCREEN:=330}" "${IDLE_SUSPEND:=1200}"
args=(-w)
((IDLE_LOCK > 0)) && args+=(timeout "$IDLE_LOCK" "$lock")
((IDLE_SCREEN > 0)) && args+=(timeout "$IDLE_SCREEN" "$s/display.sh off" resume "$s/display.sh on")
((IDLE_SUSPEND > 0)) && args+=(timeout "$IDLE_SUSPEND" 'systemctl suspend')
args+=(before-sleep "$lock" after-resume "$s/display.sh on" lock "$lock")
exec swayidle "${args[@]}"
