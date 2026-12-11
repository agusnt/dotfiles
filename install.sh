#!/usr/bin/env bash
# Install the dotfiles with GNU Stow.
# Usage: ./install.sh [-f] [-u] [-D] [package...]   (no packages: all)
#        ./install.sh -s
#   -f, --force      overwrite existing files at the target (backed up first)
#   -u, --update     pull the repo (if it is a git checkout) and re-stow, so new
#                    or removed files in the local config are reflected in $HOME
#   -D, --delete     uninstall (do this before deleting a package from the repo)
#   -s, --system     only install the system files of .etc/ into /etc (with sudo;
#                    stow cannot: it links into $HOME), e.g. udev rules
# Each package is stowed on its own: a conflict in one does not block the rest.
set -euo pipefail
self=$(readlink -f "$0")
cd "$(dirname "$self")"

force=0 update=0 delete=0 system=0 pkgs=()
while (($#)); do
  case $1 in
    -f|--force) force=1 ;;
    -u|--update) update=1 ;;
    -D|--delete) delete=1 ;;
    -s|--system) system=1 ;;
    -h|--help) sed -n '2,11p' "$self" | sed 's/^# \?//'; exit 0 ;;
    --) shift; pkgs+=("$@"); break ;;
    -*) echo "Unknown option: $1" >&2; exit 1 ;;
    *) pkgs+=("${1%/}") ;;   # shell completion adds a trailing slash
  esac
  shift
done

# -s: copy what differs from .etc/ into /etc, then let udev re-read its rules
# and apply them to the devices already plugged in
if ((system)); then
  sudo=sudo; ((EUID == 0)) && sudo=
  changed=0
  while IFS= read -r -d '' rel; do
    cmp -s ".etc/$rel" "/etc/$rel" && continue
    $sudo install -D -m 0644 ".etc/$rel" "/etc/$rel"
    echo "Installed /etc/$rel"
    changed=1
  done < <(cd .etc && find . -type f -printf '%P\0')
  if ((changed)) && command -v udevadm >/dev/null; then
    $sudo udevadm control --reload
    $sudo udevadm trigger --subsystem-match=usb --action=add
  fi
  ((changed)) || echo "/etc is up to date"
  exit 0
fi

command -v stow >/dev/null || { echo "Install GNU stow first" >&2; exit 1; }
[[ -f .stowrc ]] || { echo ".stowrc missing in $PWD" >&2; exit 1; }

# pkg_files PKG: the files of a package, relative to it, NUL-separated
# (what .stowrc tells stow to ignore is skipped here too)
pkg_files() {
  (cd "$1" && find . \( -type f -o -type l \) -not -path './.config/nvim/lua/git/*' -printf '%P\0')
}

# Pull first, then write the colour files (sway, foot, tmux, mako, wofi, swaylock,
# Taskwarrior): they are generated from colors/palette.sh and not in git, and
# mako and swaylock hold nothing else, so they must exist before the packages
# are listed and stowed
if ((!delete)); then
  if ((update)) && [[ -d .git ]]; then
    git pull --ff-only
  fi
  colors/.config/colors/apply.sh generate || { echo "could not generate the colour files" >&2; exit 1; }
fi

# Every package of the repo: the top-level directories that hold something
all_pkgs=()
while IFS= read -r p; do
  [[ -n $(find "$p" \( -type f -o -type l \) -print -quit) ]] && all_pkgs+=("$p")
done < <(find . -mindepth 1 -maxdepth 1 -type d -not -name '.*' -printf '%f\n' | sort)

((${#pkgs[@]})) || pkgs=("${all_pkgs[@]}")
for p in "${pkgs[@]}"; do
  [[ -d $p && $p != */* && $p != .* ]] || { echo "No such package: $p" >&2; exit 1; }
done

# A file owned by two packages makes stow abort, whichever of them is asked for
dups=$(for p in "${all_pkgs[@]}"; do pkg_files "$p" | tr '\0' '\n'; done | sort | uniq -d)
if [[ -n $dups ]]; then
  echo "These files are in more than one package; keep each in a single one:" >&2
  while IFS= read -r rel; do
    owners=()
    for p in "${all_pkgs[@]}"; do [[ -e $p/$rel || -L $p/$rel ]] && owners+=("$p"); done
    echo "  $rel  (${owners[*]})" >&2
  done <<<"$dups"
  exit 1
fi

mkdir -p "$HOME/.config"
stow_args=(--verbose=1)   # target and ignore list come from .stowrc (read from this directory)

if ((delete)); then
  stow -D "${stow_args[@]}" "${pkgs[@]}"
  exit 0
fi

# Stow package by package. With -f, whatever is in the way (the target exists
# and is not the repo's own file) is moved to a backup first, so the repo
# version wins; it is put back if stow still fails.
backup="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
failed=()
for p in "${pkgs[@]}"; do
  moved=()
  if ((force)); then
    while IFS= read -r -d '' rel; do
      t=$HOME/$rel
      [[ -e $t || -L $t ]] || continue
      [[ $t -ef $p/$rel ]] && continue
      mkdir -p "$backup/$(dirname "$rel")"
      mv "$t" "$backup/$rel"
      moved+=("$rel")
      echo "Backed up ~/$rel -> $backup/$rel"
    done < <(pkg_files "$p")
  fi
  # -R re-stows: it also links files added to the package since the last run
  # and removes links to files that no longer exist. It is a plain install too.
  if ! stow -R "${stow_args[@]}" "$p"; then
    failed+=("$p")
    for rel in "${moved[@]}"; do
      [[ -e $HOME/$rel || -L $HOME/$rel ]] || mv "$backup/$rel" "$HOME/$rel"
    done
  fi
done

# ---- Things you still have to fill in by hand -------------------------------
notices=()
has_pkg() { local p; for p in "${pkgs[@]}"; do [[ $p == "$1" ]] && return 0; done; return 1; }

# task refuses to start when an included file is missing: the sync settings are
# private (not in git), so start with an empty file
if has_pkg taskwarrior && [[ -d $HOME/.config/task && ! -e $HOME/.config/task/sync.local ]]; then
  (umask 077 && : >"$HOME/.config/task/sync.local")
  notices+=("~/.config/task/sync.local was created empty: add the sync server settings there if you use one")
fi

# Links into this repo whose file is gone (a package or file deleted without
# running -D first): report them, never delete
while IFS= read -r -d '' l; do
  dest=$(readlink "$l")
  [[ $dest == /* ]] || dest=$(dirname "$l")/$dest
  dest=$(realpath -m -s "$dest")
  [[ $dest == "$PWD"/* ]] && notices+=("dangling link ${l/#$HOME/\~} -> ${dest#"$PWD"/} (remove it: rm ${l/#$HOME/\~})")
done < <(find "$HOME" -maxdepth 1 -xtype l -print0 2>/dev/null
  find "$HOME/.config" -maxdepth 4 -xtype l -print0 2>/dev/null)

# Absolute /home/<someone-else>/ paths in tracked files only work for that user
if [[ -d .git ]]; then
  others=$(git grep -nIE '/home/[^/ "]+/' -- "${pkgs[@]}" 2>/dev/null | grep -vF "$HOME/" || true)
  [[ -n $others ]] && notices+=("paths under another user's home:"$'\n'"$others")
fi

if ((${#notices[@]})); then
  [[ -t 2 ]] && { b=$'\e[1;33m' r=$'\e[0m'; } || b='' r=''
  {
    echo
    echo "${b}== To fill in / review ==${r}"
    for n in "${notices[@]}"; do echo "  ! $n"; done
  } >&2
fi

if ((${#failed[@]})); then
  echo "stow failed for: ${failed[*]} (see the messages above; -f backs up what is in the way)" >&2
  exit 1
fi
