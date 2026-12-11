###############################################################################
# Colours: the shared gruvbox-material palette ($C, 05-colors.zsh, generated
# by ~/.config/colors/apply.sh) for syntax highlighting, autosuggestions, eza
# and fzf. Only the t_* entries are used for text: those are contrast-checked
# against the terminal background (>= 4.5:1).
# Without the palette nothing here changes the defaults.
###############################################################################

# _rgb '#rrggbb': "r;g;b", for the 24-bit colour codes of eza
_rgb() { print -rn -- $(( 16#${1:1:2} ))\;$(( 16#${1:3:2} ))\;$(( 16#${1:5:2} )); }

_theme_apply() {
  (( ${+C[t_primary]} )) || return 0

  # zsh-syntax-highlighting (loaded later by zsh-defer: it keeps what is set here)
  typeset -gA ZSH_HIGHLIGHT_STYLES
  ZSH_HIGHLIGHT_STYLES+=(
    command "fg=$C[t_primary]"
    alias "fg=$C[t_primary]"
    function "fg=$C[t_primary]"
    builtin "fg=$C[t_primary]"
    precommand "fg=$C[t_primary],italic"
    reserved-word "fg=$C[t_secondary]"
    commandseparator "fg=$C[t_secondary]"
    redirection "fg=$C[t_secondary]"
    globbing "fg=$C[t_secondary]"
    single-quoted-argument "fg=$C[t_tertiary]"
    double-quoted-argument "fg=$C[t_tertiary]"
    dollar-quoted-argument "fg=$C[t_tertiary]"
    single-hyphen-option "fg=$C[t_on_surface_variant]"
    double-hyphen-option "fg=$C[t_on_surface_variant]"
    path "fg=$C[t_on_surface],underline"
    comment "fg=$C[t_outline],italic"
    unknown-token "fg=$C[t_error],bold"
  )

  # zsh-autosuggestions: the suggestion dimmed, still readable
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=$C[t_outline]"

  # eza: directories, executables and links in the accent roles
  local di=$(_rgb $C[t_primary]) ex=$(_rgb $C[t_tertiary]) ln=$(_rgb $C[t_secondary])
  # Added after the base from 00-env.zsh (eza takes the last value of a key);
  # the base is kept so that a new palette replaces these instead of piling up
  typeset -g _eza_base=${_eza_base-$EZA_COLORS}
  export EZA_COLORS="${_eza_base}:di=38;2;${di}:ex=38;2;${ex}:ln=38;2;${ln}:da=38;2;$(_rgb $C[t_outline])"

  # fzf (fzf-tab, Ctrl-T, tmux-fzf): the current line in a container, matches in primary
  local fzf="--color=fg:$C[t_on_surface],hl:$C[t_primary],fg+:$C[on_secondary_container],bg+:$C[secondary_container]"
  fzf+=",hl+:$C[on_secondary_container],info:$C[t_outline],prompt:$C[t_primary],pointer:$C[t_primary]"
  fzf+=",marker:$C[t_tertiary],spinner:$C[t_tertiary],header:$C[t_secondary],border:$C[outline_variant],gutter:-1"
  typeset -g _fzf_base=${_fzf_base-$FZF_DEFAULT_OPTS}
  export FZF_DEFAULT_OPTS="${_fzf_base:+$_fzf_base }$fzf"
}
_theme_apply

# A shell that is already open follows a new palette (after `apply.sh apply`):
# before each prompt, reload 05-colors.zsh if it changed.
zmodload -F zsh/stat b:zstat 2>/dev/null
typeset -g _theme_file=${${(%):-%x}:A:h}/05-colors.zsh _theme_mtime=0
[[ -r $_theme_file ]] && _theme_mtime=$(zstat +mtime -- $_theme_file 2>/dev/null)
_theme_refresh() {
  local m
  [[ -r $_theme_file ]] || return 0
  m=$(zstat +mtime -- $_theme_file 2>/dev/null) || return 0
  (( m == _theme_mtime )) && return 0
  _theme_mtime=$m
  source $_theme_file
  _theme_apply
  (( $+functions[_prompt_build] )) && _prompt_build
  # Styles already compiled by zsh-syntax-highlighting take the new values on the next redraw
}
add-zsh-hook precmd _theme_refresh
