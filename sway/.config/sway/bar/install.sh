#!/usr/bin/env bash
# Install the Debian 13 packages the sway status bar and the dashboard need.
# Usage: ./install.sh [--required]   (--required: skip the optional packages)
set -euo pipefail

# pulseaudio-utils: pactl (audio events, microphone in use)
required=(sway jq network-manager pipewire pipewire-pulse wireplumber pulseaudio-utils psmisc procps coreutils brightnessctl)
# curl, upower, foot and chafa are for the dashboard
optional=(chafa libnotify-bin pavucontrol network-manager-gnome mako-notifier bluez curl upower foot)

pkgs=("${required[@]}")
[[ ${1:-} == --required ]] || pkgs+=("${optional[@]}")

sudo=""
((EUID == 0)) || sudo=sudo
$sudo apt-get update
$sudo apt-get install -y "${pkgs[@]}"

echo "Lilex Nerd Font, Mono and Propo variants (not packaged in Debian): install it manually from https://www.nerdfonts.com/font-downloads" >&2
