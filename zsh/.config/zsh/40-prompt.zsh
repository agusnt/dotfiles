###############################################################################
# Prompt
###############################################################################

autoload -Uz vcs_info add-zsh-hook
zstyle ':vcs_info:*' enable git   # do not probe every VCS backend on each prompt
add-zsh-hook precmd vcs_info

setopt PROMPT_SUBST

# Is this session an ssh?
function prompt_ssh_indicator() {
  if [ -n "$SSH_CLIENT" ] || [ -n "$SSH_TTY" ]; then
    echo "%F{green}[󰌘 SSH]%F{red}[]%F{blue}[]%f[@%m]"
  else
    echo "%F{red}[]%f"
  fi
}

_prompt_ssh=$(prompt_ssh_indicator)   # constant for the session: computed once
NEWLINE=$'\n'
PROMPT='%B${_prompt_ssh}%b[%2d]%b${vcs_info_msg_0_}${NEWLINE}%F{green}%b%f '

zstyle ':vcs_info:git:*' formats '%F{yellow}[ %b]'

