#!/usr/bin/env bash
# Mirror the internal display on the other outputs (if already mirroring, turn it off).
. "$(dirname "$(readlink -f "$0")")/../lib/lib.sh"

pkill -x wl-mirror && exit 0

internal=$(internal_output) || exit 0

while read -r o; do
  [ "$o" != "$internal" ] && setsid -f wl-mirror --fullscreen-output "$o" "$internal" >/dev/null 2>&1
done < <(swaymsg -t get_outputs | jq -r '.[] | select(.active) | .name')
