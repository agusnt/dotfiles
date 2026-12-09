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
# A single agent for the whole session: gcr-ssh-agent (systemd user socket,
# unlocked with the login keyring). ssh-agent.socket and gpg-agent-ssh.socket
# are disabled. Set unconditionally so tmux panes with an old environment and
# shells started outside sway use the same agent (see environment.d too).
if [[ -S ${XDG_RUNTIME_DIR}/gcr/ssh ]]; then
  export SSH_AUTH_SOCK=${XDG_RUNTIME_DIR}/gcr/ssh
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

