#!/usr/bin/env bash
# Lid switch handler. Usage: lid.sh close|open|sync
# close: lock the screen and, if another output is active (docked), disable the
#        internal one. Without an external display logind suspends as usual.
# open:  re-enable the internal display.
# sync:  run at sway startup and on every config reload, when no lid event is
#        sent: disable the internal display if the lid is closed and the laptop
#        is docked. It never locks, so reloading the config with the lid closed
#        does not lock the screen.
dir=$(dirname "$(readlink -f "$0")")
. "$dir/../lib/lib.sh"

internal=$(internal_output) || exit 0

# disable_if_docked: turn the internal display off when another output is active
disable_if_docked() {
  local others
  others=$(swaymsg -t get_outputs | jq --arg i "$internal" '[.[] | select(.active and .name != $i)] | length')
  [ "${others:-0}" -gt 0 ] && swaymsg output "$internal" disable
}

case $1 in
close)
  "$dir/lock.sh"
  disable_if_docked
  ;;
open)
  swaymsg output "$internal" enable
  ;;
sync)
  grep -qs closed /proc/acpi/button/lid/*/state && disable_if_docked
  ;;
esac
