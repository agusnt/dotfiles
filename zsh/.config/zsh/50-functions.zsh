###############################################################################
# Yazi stuff
###############################################################################
function y() {
    local tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    yazi "$@" --cwd-file="$tmp"
    if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
        builtin cd -- "$cwd"
    fi
    rm -f -- "$tmp"
}


###############################################################################
# SSH stuff
###############################################################################
# One agent per login session on a fixed socket, shared by every terminal and
# tmux pane (a new agent per shell is never killed and forgets the loaded keys).
# To cache a key passphrase for a while: "AddKeysToAgent 30m" in ~/.ssh/config.
if [[ -z $SSH_AUTH_SOCK ]]; then
  export SSH_AUTH_SOCK=${XDG_RUNTIME_DIR:-$HOME/.ssh}/ssh-agent.sock
  ssh-add -l &>/dev/null
  if (( $? == 2 )); then   # 2: no agent answers on that socket
    rm -f $SSH_AUTH_SOCK
    eval "$(ssh-agent -s -a $SSH_AUTH_SOCK)" >/dev/null
  fi
fi

# pack / unpack / unpack --listed live in ~/.zsh_archive
[ -f ~/.zsh_archive ] && source ~/.zsh_archive

###############################################################################
# Convert files
###############################################################################
fileConvert () {
  case $1 in
    *.heic)
      case $2 in
        *.jpg) heif-convert -q 100 $1 $2 ;;
        *)   echo "don't know how to convert to $2..." ;;
      esac
      ;;
    *)       echo "don't know how to convert from $1..." ;;
  esac
}

