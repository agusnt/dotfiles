#!/usr/bin/env bash
# Take a screenshot, keep it in ~/Pictures/Screenshots and copy it to the clipboard.
# No arguments: the focused output. Any argument: a region (slurp).

dir=$(xdg-user-dir PICTURES 2>/dev/null)
dir=${dir:-$HOME/Pictures}/Screenshots
mkdir -p "$dir" || exit 1
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png" # no ":" in the name: scp, rsync and FAT dislike it

if [ "$#" -ge 1 ]; then
  region=$(slurp) || exit 0 # selection cancelled
  grim -g "$region" "$file"
else
  output=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .name')
  grim ${output:+-o "$output"} "$file"
fi || {
  notify-send -u critical "Screenshot failed"
  exit 1
}

command -v wl-copy >/dev/null && wl-copy -t image/png <"$file"
notify-send -u low -e "Screenshot saved at: $file"
