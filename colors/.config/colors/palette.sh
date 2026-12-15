#!/usr/bin/env bash
# Single source of truth for the colour palette: gruvbox-material (dark, medium
# background, "material" foreground: https://github.com/sainnhe/gruvbox-material)
# under the names of the Material Design 3 colour roles that the rest of the
# config uses, plus the ANSI colours of the terminal. Hex values WITHOUT the
# leading '#'.
#
# Everything else is generated from here by apply.sh: sway/colors.conf,
# foot/colors.ini, tmux/colors.conf, the Taskwarrior theme, the zsh palette,
# conky's colours, the GTK colours and, from templates/, the mako, wofi and
# swaylock configs. Do not edit those. nvim uses the gruvbox-material plugin itself.
#
# sway (with its bar), foot, tmux, zsh, mako, wofi and conky take the roles below
# from the wallpaper instead when matugen has given them (apply.sh wallpaper):
# there these are the defaults until then.

# --- gruvbox-material, dark medium --------------------------------------------
#   bg_dim 1b1b1b  bg0 282828  bg1 32302f  bg_current_word 3c3836  bg3 45403d
#   bg5 5a524c  grey1 928374  grey2 a89984  fg0 d4be98  fg1 ddc7a1
#   red ea6962  orange e78a4e  yellow d8a657  green a9b665  aqua 89b482
#   blue 7daea3  purple d3869b
#   bg_visual_red 4c3432  bg_visual_yellow 4f422e  bg_visual_blue 374141
#   bg_visual_purple 443840

# --- Roles --------------------------------------------------------------------
# Surfaces, darkest first
C_surface_container_lowest=1b1b1b
C_surface=282828
C_surface_container_low=32302f
C_surface_container=32302f
C_surface_container_high=3c3836
C_surface_container_highest=45403d
# Text and lines on surfaces
C_on_surface=d4be98
C_on_surface_variant=a89984
C_outline=928374
C_outline_variant=5a524c
# Transient messages that stand out on the dark surface
C_inverse_surface=d4be98
C_inverse_on_surface=32302f
# Solid accents with dark text on them (the "fixed" roles: active workspace,
# prompt chips)
C_primary_fixed=d8a657
C_primary_fixed_dim=d8a657
C_on_primary_fixed=282828
C_secondary_fixed=7daea3
C_secondary_fixed_dim=7daea3
C_on_secondary_fixed=282828
C_tertiary_fixed=d3869b
C_tertiary_fixed_dim=d3869b
C_on_tertiary_fixed=282828
# Accents: yellow, blue and purple, each with the colour for text on it and a
# quieter container (the gruvbox-material visual backgrounds)
C_primary=d8a657
C_on_primary=282828
C_primary_container=4f422e
C_on_primary_container=ddc7a1
C_secondary=7daea3
C_on_secondary=282828
C_secondary_container=374141
C_on_secondary_container=ddc7a1
C_tertiary=d3869b
C_on_tertiary=282828
C_tertiary_container=443840
C_on_tertiary_container=ddc7a1
C_error=ea6962
C_on_error=282828
C_error_container=4c3432
C_on_error_container=ddc7a1

# --- Terminal ANSI colours ----------------------------------------------------
# gruvbox-material uses the same value for the normal and bright variants
C_red=ea6962
C_red_b=ea6962
C_green=a9b665
C_green_b=a9b665
C_yellow=d8a657
C_yellow_b=d8a657
C_blue=7daea3
C_blue_b=7daea3
C_purple=d3869b
C_purple_b=d3869b
C_aqua=89b482
C_aqua_b=89b482
C_orange=e78a4e
C_orange_b=e78a4e
