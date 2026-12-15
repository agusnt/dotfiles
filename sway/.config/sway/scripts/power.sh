#!/usr/bin/env bash
# Power menu (wofi): lock, suspend, log out, reboot or power off.
# Large rows: each entry is Pango markup with a Material Design icon (written
# as \U escapes, so no editor can lose the glyphs) and bigger text, in this
# order (no sorting, no usage cache).
dir=$(dirname "$(readlink -f "$0")")

# entry ICON LABEL: one row of the menu
entry() {
  printf "<span font='Lilex Nerd Font Propo 20'>%s</span>   <span size='x-large'>%s</span>\n" "$1" "$2"
}

choice=$({
  entry $'\U000f033e' "Lock"      # md-lock
  entry $'\U000f0904' "Suspend"   # md-power-sleep
  entry $'\U000f0343' "Log out"   # md-logout
  entry $'\U000f0709' "Reboot"    # md-restart
  entry $'\U000f0425' "Power off" # md-power
} | wofi --dmenu --allow-markup --insensitive --prompt "Power" --lines 6 --width 420 \
    --sort-order default --cache-file /dev/null) || exit 0

case $choice in
  *Lock*) "$dir/lock.sh" ;;
  *Suspend*) systemctl suspend ;;
  *"Log out"*) swaymsg exit ;;
  *Reboot*) systemctl reboot ;;
  *"Power off"*) systemctl poweroff ;;
esac
