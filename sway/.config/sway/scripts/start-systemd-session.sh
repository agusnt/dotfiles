#!/usr/bin/env bash
# Export the sway environment to systemd --user and D-Bus, and start sway-session.target.

export XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-sway}

systemctl --user import-environment WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP

# Wait (max. 10 s) for the Wayland socket to exist
for _ in $(seq 100); do
  [ -e "${XDG_RUNTIME_DIR}/${WAYLAND_DISPLAY}" ] && break
  sleep 0.1
done

dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP
systemctl --user start sway-session.target

# Stay until sway exits, then stop the session target and forget its
# environment. Otherwise, when the user manager outlives the session (a tmux
# server is enough), the target stays active and the next login starts no daemon.
swaymsg -t subscribe '["shutdown"]' >/dev/null 2>&1
swaymsg -t get_version >/dev/null 2>&1 && exit 0   # sway is still there: not an exit
systemctl --user stop sway-session.target
systemctl --user unset-environment WAYLAND_DISPLAY SWAYSOCK XDG_CURRENT_DESKTOP
