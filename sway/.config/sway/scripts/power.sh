#!/usr/bin/env bash
# Power menu (wofi): lock, suspend, log out, reboot or power off.
dir=$(dirname "$(readlink -f "$0")")

choice=$(printf '%s\n' \
  " Lock" \
  "󰤄 Suspend" \
  "󰍃 Log out" \
  " Reboot" \
  " Power off" |
  wofi --dmenu --insensitive --prompt "Power" --lines 6 --width 250) || exit 0

case $choice in
  *Lock) "$dir/lock.sh" ;;
  *Suspend) systemctl suspend ;;
  *"Log out") swaymsg exit ;;
  *Reboot) systemctl reboot ;;
  *"Power off") systemctl poweroff ;;
esac
