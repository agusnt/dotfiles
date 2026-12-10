#!/usr/bin/env bash
# Lock the screen: the single entry point (key binding, swayidle, lid.sh and the
# power menu). Only the background is chosen here; every other swaylock option
# lives in ~/.config/swaylock/config. Does nothing if already locked.

pgrep -x swaylock >/dev/null && exit 0

# Picture of the day (see wallpaper.sh) or, without one, the default background
bg=${LOCK_BG:-${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper/current}
[ -r "$bg" ] || bg=/usr/share/images/desktop-base/desktop-background
if [ -r "$bg" ]; then
  img=(-i "$bg")
else
  img=() # plain colour from ~/.config/swaylock/config
fi

swaylock -f "${img[@]}"
