#!/usr/bin/env bash
# Open a terminal: footclient if a foot server is running, else foot, else the system default.
#
# The foot server keeps the colours it started with, and they follow the
# wallpaper (colors/apply.sh): footclient gets the current ones from
# foot/colors.ini as overrides.

if pgrep -f 'foot (-s|--server)' >/dev/null && command -v footclient >/dev/null; then
  colors=()
  ini=${XDG_CONFIG_HOME:-$HOME/.config}/foot/colors.ini
  if [[ -r $ini ]]; then
    while IFS='=' read -r k v; do
      [[ $k =~ ^[a-z0-9-]+$ && $v =~ ^[0-9a-f]{6}$ ]] && colors+=(-o "colors.$k=$v")
    done <"$ini"
  fi
  exec footclient -E "${colors[@]}" "$@"
elif command -v foot >/dev/null; then
  exec foot "$@"
else
  exec x-terminal-emulator "$@"
fi
