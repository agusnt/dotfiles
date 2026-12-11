#!/usr/bin/env bash
# Nerd Font icons used by the bar (sourced by ../bar.sh before the modules): all
# from Material Design Icons (the nf-md-* range, U+F0001-U+F1AFF)

# Every icon is drawn in this font and size, whatever font the text uses
# (core.sh: icons). Propo, not Mono: the Mono variant scales every icon on its
# own until it fills one narrow cell, so tall icons (battery, speaker) came out
# big and wide ones (wifi, tabs) small. Propo keeps the Material Design grid,
# so they all share one scale. A point below the text (14, 50-bar.conf) brings
# them to about the height of the text; rise (in 1/1024 pt, 512 per point of
# difference from the text size) keeps them centred on it.
ICON_FONT="Lilex Nerd Font Propo 13"
ICON_RISE=512
# The same, for an icon that is drawn larger than the rest of the grid (listed
# in ICON_SMALL, after the definitions below)
ICON_FONT_SMALL="Lilex Nerd Font Propo 12"
ICON_RISE_SMALL=1024

# Incremental icons: pie slices for usage, thermometer for temperature
ICON_SLICE=(󰪞 󰪟 󰪠 󰪡 󰪢 󰪣 󰪤 󰪥)
ICON_THERM=(󱃃 󰔏 󱃂)

# Network
ICON_WIFI=(󰤯 󰤟 󰤢 󰤥 󰤨)
ICON_WIFI_OFF="󰖪" # adapter present, not connected
ICON_ETH="󰈀"
ICON_PHONE="󰄜" # metered wired link = tethering
ICON_VPN_UP="󰦝"
ICON_VPN_DOWN="󰦜"
ICON_BORG="󰸧"

# Audio
# Output device: headphones or speakers, each with a muted variant (the
# percentage beside it gives the level). Bluetooth output is shown by the
# Bluetooth block (ICON_BT_AUDIO): the nf-md-*_bluetooth glyphs draw the device
# too small.
ICON_VOL_SPEAKER="󰓃"
ICON_VOL_SPEAKER_MUTE="󰓄"
ICON_VOL_HEADPHONES="󰋋"
ICON_VOL_HEADPHONES_MUTE="󰟎"
ICON_MIC="󰍬"
ICON_MIC_MUTE="󰍭"
ICON_BT="󰂯"
ICON_BT_CONN="󰂱"
ICON_BT_AUDIO="󰂰" # the default output is a Bluetooth device

# Power
ICON_BAT=(󰁺 󰁺 󰁻 󰁼 󰁽 󰁾 󰁿 󰂀 󰂁 󰂂 󰁹)
# Plugged in (charging, full or at the charge limit): the level with a bolt
ICON_BAT_CHARGING=(󰢜 󰢜 󰂆 󰂇 󰂈 󰢝 󰂉 󰢞 󰂊 󰂋 󰂅)
ICON_GOV_SAVER="󰌪"    # leaf
ICON_GOV_BALANCED="󰗑" # scale
ICON_GOV_PERF="󱓞"     # rocket
ICON_GOV_UNKNOWN="󰋗"

# Desktop
ICON_BRIGHT=(󰃞 󰃟 󰃠)
ICON_DND="󰂛" # notifications silenced
ICON_CAM="󰄀" # camera in use

ICON_FULLSCREEN="󱀅" # focused window is fullscreen (overscan; md-fullscreen is drawn small)
ICON_LAYOUT_TABS="󰓩"
ICON_LAYOUT_STACK="󰌨"
ICON_LAYOUT_SPLITH="󱂫" # next window goes to the right (dock_right)
ICON_LAYOUT_SPLITV="󱂩" # next window goes below (dock_bottom)

# Misc
ICON_LOG="󰃤" # new errors in bar.log
ICON_FAILED="󰀦"
ICON_BACKUP="󰁯"
ICON_REBOOT="󰜉" # an update needs a reboot
ICON_OTHERS="󰈈"

# Drawn with ICON_FONT_SMALL (see above); none at the moment
ICON_SMALL=""
