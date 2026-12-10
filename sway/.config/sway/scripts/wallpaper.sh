#!/usr/bin/env bash
# Daily wallpaper: Bing's picture of the day (nature, wildlife and landscape
# photography), kept in ~/.cache/wallpaper and shown on every output.
#
# Started by sway with exec_always: the first instance of the session stays in
# the background and looks for a new picture every hour; later ones (a config
# reload puts the default background back) only show the current picture again.
# lock.sh uses the same picture ("current") for the lock screen, and the colour
# scheme (Material, with matugen) is taken from it.
#
# Offline or without curl/jq nothing changes: the last picture stays, or the
# plain colour from 10-looks.conf if there was never one.

MKT=${WALLPAPER_MKT:-en-US} # Bing market: picks the caption language and local specials
KEEP=7                      # pictures kept in the cache
dir=${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper
mkdir -p "$dir" || exit 1

# show: put the current picture on every output. The dated file is passed
# rather than the "current" link, so sway sees a new path every day.
show() {
  local img
  img=$(readlink -f "$dir/current") && [ -r "$img" ] || return 1
  swaymsg "output * bg \"$img\" fill" >/dev/null
}

# colorize: Material colours from the current picture (matugen, through
# ~/.config/colors/apply.sh, which also reloads sway, the bar, mako and tmux).
# A no-op when they already come from this picture, or without matugen.
colorize() {
  local apply=$HOME/.config/colors/apply.sh img
  [[ -x $apply ]] && command -v matugen >/dev/null || return 0
  img=$(readlink -f "$dir/current") && [ -r "$img" ] || return 0
  "$apply" image "$img" >/dev/null 9>&- || echo "wallpaper: no colours from $img" >&2
}

# fetch: download today's picture unless it is already there and point
# "current" at it. Fails when Bing cannot be reached or answers nonsense.
fetch() {
  local json day base caption file tmp
  json=$(curl -fsS --max-time 15 \
    "https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=1&mkt=$MKT") || return 1
  day=$(jq -r '.images[0].startdate' <<<"$json")
  base=$(jq -r '.images[0].urlbase' <<<"$json")
  caption=$(jq -r '.images[0] | "\(.title)\n\(.copyright)"' <<<"$json")
  [[ $day == +([0-9]) && $base == /th\?id=* ]] || return 1

  file=$dir/$day.jpg
  if [ ! -s "$file" ]; then
    tmp=$(mktemp "$dir/tmp.XXXXXX") || return 1
    # 4K when available, else Full HD; only a real JPEG is accepted
    if { curl -fsS --max-time 60 -o "$tmp" "https://www.bing.com${base}_UHD.jpg" ||
      curl -fsS --max-time 60 -o "$tmp" "https://www.bing.com${base}_1920x1080.jpg"; } &&
      [[ $(head -c 2 "$tmp" | od -An -tx1 | tr -d ' \n') == ffd8 ]]; then
      mv -f "$tmp" "$file"
    else
      rm -f "$tmp"
      return 1
    fi
  fi
  ln -sfn "$file" "$dir/current"
  printf '%s\n' "$caption" >"$dir/current.txt" # what the picture shows and its author
  # Names sort by date: drop all but the newest $KEEP
  find "$dir" -maxdepth 1 -name '[0-9]*.jpg' | sort | head -n -"$KEEP" | xargs -r rm -f
  # Downloads cut short (killed, power loss) leave their temporary file behind
  find "$dir" -maxdepth 1 -name 'tmp.*' -mmin +10 -delete
}

# wallpaper.sh fetch: one attempt in the foreground, errors visible (to find
# out why the picture does not change)
if [[ ${1:-} == fetch ]]; then
  command -v curl >/dev/null && command -v jq >/dev/null || { echo "curl and jq are needed" >&2; exit 1; }
  fetch || { echo "could not get the picture from Bing" >&2; exit 1; }
  cat "$dir/current.txt"
  show || { echo "sway did not accept $(readlink -f "$dir/current")" >&2; exit 1; }
  colorize
  exit 0
fi

show

# One background instance per sway session
sock=${SWAYSOCK:-sway}
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/wallpaper-${sock##*/}.lock"
flock -n 9 || exit 0
# Colours for the picture shown at login (only this instance: the sway reload
# that applying them does runs this script again, which must not loop)
colorize
command -v curl >/dev/null && command -v jq >/dev/null || exit 0

# Ask Bing once an hour (wall clock, so a picture that changed during a
# suspend shows up soon after resuming). A failed attempt is retried after
# 15 s at first (at login the network is usually not up yet), then every
# 5 minutes. Ends with the sway session.
next=0 fails=0 shown=$(readlink -f "$dir/current" 2>/dev/null)
while swaymsg -t get_version >/dev/null 2>&1; do
  wait=300
  if ((EPOCHSECONDS >= next)); then
    if fetch 2>/dev/null; then
      next=$((EPOCHSECONDS + 3600)) fails=0
      now=$(readlink -f "$dir/current")
      [[ $now != "$shown" ]] && show && shown=$now && colorize
    elif ((++fails <= 8)); then
      wait=15
    fi
  fi
  sleep "$wait" 9>&-
done
