#!/usr/bin/env bash
# Single source of truth for the colour palette: Material Design 3 colour roles
# plus the ANSI colours of the terminal. Hex values WITHOUT the leading '#'.
#
# The values below are the fallback: the M3 baseline dark scheme. The roles are
# replaced by the ones matugen derives from the wallpaper (`apply.sh image FILE`,
# run by sway/scripts/wallpaper.sh), stored in ~/.local/state/colors/palette.sh
# and loaded at the end of this file. `apply.sh reset` goes back to these.
#
# Everything else is generated from here by apply.sh: sway/colors.conf,
# foot/colors.ini, tmux/colors.conf, the Taskwarrior theme and, from
# templates/, the mako, wofi and swaylock configs. Do not edit those.

# --- M3 roles (dynamic) ------------------------------------------------------
# Surfaces, darkest first
C_surface_container_lowest=0f0d13
C_surface=141218
C_surface_container_low=1d1b20
C_surface_container=211f26
C_surface_container_high=2b2930
C_surface_container_highest=36343b
# Text and lines on surfaces
C_on_surface=e6e0e9
C_on_surface_variant=cac4d0
C_outline=938f99
C_outline_variant=49454f
# Accents: each with the colour for text on it and a quieter container variant
C_primary=d0bcff
C_on_primary=381e72
C_primary_container=4f378b
C_on_primary_container=eaddff
C_secondary=ccc2dc
C_on_secondary=332d41
C_secondary_container=4a4458
C_on_secondary_container=e8def8
C_tertiary=efb8c8
C_on_tertiary=492532
C_tertiary_container=633b48
C_on_tertiary_container=ffd8e4
C_error=f2b8b5
C_on_error=601410
C_error_container=8c1d18
C_on_error_container=f9dedc

# --- Terminal ANSI colours (static: M3 has no such roles) -------------------
# Normal and bright variants (gruvbox hues, readable on any dark surface)
C_red=cc241d
C_red_b=fb4934
C_green=98971a
C_green_b=b8bb26
C_yellow=d79921
C_yellow_b=fabd2f
C_blue=458588
C_blue_b=83a598
C_purple=b16286
C_purple_b=d3869b
C_aqua=689d6a
C_aqua_b=8ec07c
C_orange=d65d0e
C_orange_b=fe8019

# --- Roles from the wallpaper, when there are any ----------------------------
# Written by apply.sh, which checks that every line is a plain NAME=hex
_dyn=${XDG_STATE_HOME:-$HOME/.local/state}/colors/palette.sh
[[ -r $_dyn ]] && . "$_dyn"
unset _dyn
