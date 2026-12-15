#!/usr/bin/env bash
# Install the wallpaper-colors extension (this directory) in Firefox and
# Thunderbird: their theme then follows the desktop's colours while they run
# (theme.json, written by colors/apply.sh; host.py sends it).
# Usage: install.sh [-u]   (-u: uninstall)
#
# For every profile in use (the Default of each [Install...] in profiles.ini,
# else the one marked Default=1) it writes:
#   - extensions/wallpaper-colors@dotfiles, a proxy file holding the path of
#     this directory (the extension is loaded from here, not packed);
#   - in user.js, between marker lines: xpinstall.signatures.required=false
#     (the extension is not signed; Firefox ESR and Thunderbird honour it) and
#     extensions.autoDisableScopes=14 (an extension put in the profile is
#     enabled without asking: without it this one would start disabled).
# And the native host manifest (dotfiles_colors.json) in
# ~/.mozilla/native-messaging-hosts and ~/.thunderbird/native-messaging-hosts.
# Restart Firefox and Thunderbird twice afterwards: on the first start they
# only register an extension found in the profile, it runs from the second.

set -eu
ext=$(dirname "$(readlink -f "$0")")
ID=wallpaper-colors@dotfiles
HOST=dotfiles_colors
BEGIN='// >>> dotfiles: wallpaper-colors (colors/.config/colors/mozilla/install.sh)'
END='// <<< dotfiles: wallpaper-colors'
uninstall=0
[[ ${1:-} == -u ]] && uninstall=1

# profiles ROOT: the profiles in use under ROOT, one path a line
profiles() {
  local ini=$1/profiles.ini
  [[ -r $ini ]] || return 0
  {
    sed -n 's/^Default=\(.*\)$/\1/p' <(awk '/^\[Install/{f=1;next} /^\[/{f=0} f' "$ini")
    awk -F= '/^\[Profile/{p="";d=0} /^Path=/{p=$2} /^Default=1/{d=1} p!="" && d{print p; p=""}' "$ini"
  } | sort -u | while IFS= read -r p; do
    [[ $p == /* ]] || p=$1/$p
    [[ -d $p ]] && printf '%s\n' "$p"
  done
}

# prefs FILE: replace the marked block of user.js FILE (or drop it with -u)
prefs() {
  local f=$1 tmp
  tmp=$(mktemp "$f.XXXXXX")
  if [[ -e $f ]]; then
    awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1} !skip{print} $0==e{skip=0}' "$f" >"$tmp"
    chmod --reference="$f" "$tmp"
  fi
  if ((!uninstall)); then
    printf '%s\n' "$BEGIN" \
      'user_pref("xpinstall.signatures.required", false);' \
      'user_pref("extensions.autoDisableScopes", 14);' \
      "$END" >>"$tmp"
  fi
  if [[ -s $tmp ]]; then mv -f "$tmp" "$f"; else rm -f "$tmp" "$f"; fi
}

for root in "$HOME/.mozilla/firefox" "$HOME/.thunderbird"; do
  while IFS= read -r p; do
    if ((uninstall)); then
      rm -f "$p/extensions/$ID"
    else
      mkdir -p "$p/extensions"
      printf '%s\n' "$ext" >"$p/extensions/$ID"
    fi
    prefs "$p/user.js"
    echo "${p/#$HOME/\~}: $( ((uninstall)) && echo removed || echo installed)"
  done < <(profiles "$root")
done

for d in "$HOME/.mozilla/native-messaging-hosts" "$HOME/.thunderbird/native-messaging-hosts"; do
  if ((uninstall)); then
    rm -f "$d/$HOST.json"
    continue
  fi
  mkdir -p "$d"
  cat >"$d/$HOST.json" <<JSON
{
  "name": "$HOST",
  "description": "Desktop colours for the wallpaper-colors extension",
  "path": "$ext/host.py",
  "type": "stdio",
  "allowed_extensions": ["$ID"]
}
JSON
done
echo "Restart Firefox and Thunderbird twice: the first start registers the extension, the second runs it."
