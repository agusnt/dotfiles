# Secrets live in ~/.zshrc.local, outside git
[ -f ~/.zshrc.local ] && source ~/.zshrc.local

###############################################################################
# tmux: every interactive terminal lands in the "Default" session (created if missing)
###############################################################################
# Skipped inside tmux, over ssh, without a terminal (scp, ssh host cmd), in editors'
# built-in terminals (nvim, VS Code) or with NOTMUX=1
if [[ -o interactive && -t 0 && -t 1 && -z "$TMUX" && -z "$NOTMUX" && -z "$SSH_CONNECTION" && -z "$SSH_TTY" \
      && -z "$NVIM" && "$TERM_PROGRAM" != vscode ]] && command -v tmux >/dev/null; then
  # Not exec: if tmux fails (e.g. an error in .tmux.conf) a plain shell is left
  # instead of a terminal that closes at once
  tmux new-session -A -s Default && exit
fi

###############################################################################
# tmux tips on every interactive shell (full cheat sheet: prefix+/ in tmux)
###############################################################################
# Print a prompt-formatted line centered in the terminal
_center_print() {
  setopt localoptions extendedglob
  local line=${(%)1}
  local plain=${line//$'\e'\[[0-9;]#m/}
  local pad=$(( (COLUMNS - ${#plain}) / 2 ))
  (( pad < 0 )) && pad=0
  printf '%*s%s\n' $pad '' "$line"
}
# Key names in the primary colour, the rest dimmed (palette: 05-colors.zsh)
if [[ -o interactive && -t 1 && -z "$NOTIPS" ]]; then
  if [[ -n "$TMUX" ]]; then
    _center_print "%F{${C[t_outline]:-8}}tmux (prefix=C-Space)%f  %F{${C[t_primary]:-3}}d%f detach  %F{${C[t_primary]:-3}}c%f new window  %F{${C[t_primary]:-3}}%%%f/%F{${C[t_primary]:-3}}\"%f split  %F{${C[t_primary]:-3}}h j k l%f move  %F{${C[t_primary]:-3}}z%f zen  %F{${C[t_primary]:-3}}Z%f zoom  %F{${C[t_primary]:-3}}x%f close  %F{${C[t_primary]:-3}}o%f sessions  %F{${C[t_primary]:-3}}/%f help"
    _center_print "%F{${C[t_outline]:-8}}new session:%f %F{${C[t_primary]:-3}}prefix :%f then %F{${C[t_primary]:-3}}new -s name%f   %F{${C[t_outline]:-8}}(from a shell: %F{${C[t_primary]:-3}}tmux new -s name%F{${C[t_outline]:-8}})%f"
  elif command -v tmux >/dev/null; then
    _center_print "%F{${C[t_outline]:-8}}tmux:%f %F{${C[t_primary]:-3}}tmux new -A -s Default%f attach/create   %F{${C[t_primary]:-3}}tmux new -s name%f new session   %F{${C[t_primary]:-3}}tmux ls%f list"
  fi
fi
