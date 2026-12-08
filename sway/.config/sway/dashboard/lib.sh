#!/usr/bin/env bash
# Dashboard helpers: colors, caching, formatting and layout (sourced by dashboard.sh).

B=$'\e[1m'
R=$'\e[0m'
DIMC=$'\e[2m'
RED=$'\e[31m'
GRN=$'\e[32m'
YEL=$'\e[33m'
CYN=$'\e[1;36m'

# cached KEY TTL FUNC: print the last output of FUNC. When it is older than TTL
# seconds, FUNC is re-run in the background, so drawing never waits for it.
# A failed FUNC is retried after 30 s. With status 75 its output is a message
# to show; with any other failure the previous output is kept (a network
# hiccup does not blank the section).
cached() {
  local f=$cache/$1 age
  if [[ -e $f ]]; then age=$((EPOCHSECONDS - $(stat -c %Y "$f"))); else age=$(($2 + 1)); fi
  if ((age >= $2)) && [[ ! -e $f.run ]]; then
    touch "$f.run"
    (tmp=$f.tmp.$BASHPID # one per job: two runs of the same key never share it
      "$3" >"$tmp" 2>/dev/null; rc=$?
      if ((rc == 0 || rc == 75)) || [[ ! -e $f ]]; then mv -f "$tmp" "$f"; else rm -f "$tmp"; fi
      ((rc != 0)) && touch -d "@$((EPOCHSECONDS - $2 + 30))" "$f"
      rm -f "$f.run") >/dev/null 2>&1 &
  fi
  if [[ ! -e $f ]]; then
    printf '%sloading…%s\n' "$DIMC" "$R"
  elif [[ -s $f ]]; then
    printf '%s\n' "$(<"$f")"
  fi
}

# drop_cache PREFIX: forget the cached data whose key starts with PREFIX, so it
# is fetched again. The marks and temporary files of running jobs stay: removing
# them would start the same job twice.
drop_cache() {
  local f
  for f in "$cache"/"$1"*; do
    [[ $f == *.run || $f == *.tmp.* ]] || rm -f "$f"
  done
}

# title TEXT: section heading
title() { printf '%s%s%s\n' "$CYN" "$1" "$R"; }

# pct_color VALUE: percentage coloured by level (LOAD_* in lib/settings.sh, as in the bar)
pct_color() {
  local c=$GRN
  if (($1 >= LOAD_CRIT)); then c=$RED; elif (($1 >= LOAD_WARN)); then c=$YEL; fi
  printf '%s%s%%%s' "$c" "$1" "$R"
}

# bat_gauge PCT: percentage plus a 10-cell gauge, coloured by the bar's battery
# thresholds (low is bad)
bat_gauge() {
  local c=$GRN gauge rest
  if (($1 <= BAT_CRIT)); then c=$RED; elif (($1 <= BAT_WARN)); then c=$YEL; fi
  printf -v gauge '%*s' $(($1 / 10)) ''
  printf -v rest '%*s' $((10 - $1 / 10)) ''
  printf '%s%3d%%%s %s%s%s%s%s' "$c" "$1" "$R" "$c" "${gauge// /█}" "$DIMC" "${rest// /░}" "$R"
}

# kib_gib KIB: "1.5G"
kib_gib() {
  local g=$(($1 * 10 / 1048576))
  printf '%d.%dG' $((g / 10)) $((g % 10))
}

# bytes_h BYTES: sets REPLY to a short human size (K, M, G)
bytes_h() {
  local b=$1 t
  if ((b >= 1073741824)); then
    t=$((b * 10 / 1073741824))
    REPLY="$((t / 10)).$((t % 10))G"
  elif ((b >= 1048576)); then
    t=$((b * 10 / 1048576))
    REPLY="$((t / 10)).$((t % 10))M"
  else
    REPLY="$((b / 1024))K"
  fi
}

# sbs LEFT RIGHT WIDTH: print two multi-line blocks side by side
sbs() {
  local -a l r
  local i n plain pad
  mapfile -t l <<<"$1"
  mapfile -t r <<<"$2"
  n=${#l[@]}
  ((${#r[@]} > n)) && n=${#r[@]}
  for ((i = 0; i < n; i++)); do
    plain=${l[i]//$'\e'\[*([0-9;])m/}
    pad=""
    ((${#plain} < $3)) && printf -v pad '%*s' $(($3 - ${#plain})) ''
    printf '%s%s%s\n' "${l[i]}" "$pad" "${r[i]}"
  done
}

# center_lines WIDTH TEXT: centre every line on its own in WIDTH columns
center_lines() {
  local line plain pad
  while IFS= read -r line; do
    plain=${line//$'\e'\[*([0-9;])m/}
    pad=""
    ((${#plain} < $1)) && printf -v pad '%*s' $((($1 - ${#plain}) / 2)) ''
    printf '%s%s\n' "$pad" "$line"
  done <<<"$2"
}

# center_block WIDTH TEXT: centre the text as a whole (all lines shift the same
# amount, so columns and tables keep their alignment)
center_block() {
  local -a l
  local line plain max=0 pad=""
  mapfile -t l <<<"$2"
  for line in "${l[@]}"; do
    plain=${line//$'\e'\[*([0-9;])m/}
    ((${#plain} > max)) && max=${#plain}
  done
  ((max < $1)) && printf -v pad '%*s' $((($1 - max) / 2)) ''
  for line in "${l[@]}"; do printf '%s%s\n' "$pad" "$line"; done
}

# clock HH:MM:SS: big 3x5 block digits
declare -A GLYPH=(
  [0]='███|█ █|█ █|█ █|███' [1]=' █ |██ | █ | █ |███' [2]='███|  █|███|█  |███'
  [3]='███|  █|███|  █|███' [4]='█ █|█ █|███|  █|  █' [5]='███|█  |███|  █|███'
  [6]='███|█  |███|█ █|███' [7]='███|  █|  █|  █|  █' [8]='███|█ █|███|█ █|███'
  [9]='███|█ █|███|  █|███' [:]='   | █ |   | █ |   '
)
clock() {
  local -a rows line=()
  local c i r
  for ((i = 0; i < ${#1}; i++)); do
    c=${1:i:1}
    IFS='|' read -ra rows <<<"${GLYPH[$c]}"
    for r in 0 1 2 3 4; do line[r]+="${rows[r]} "; done
  done
  for r in 0 1 2 3 4; do printf '%s%s%s\n' "$CYN" "${line[r]}" "$R"; done
}
