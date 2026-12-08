# Dotfiles

Personal configuration managed with [GNU Stow](https://www.gnu.org/software/stow/).
Each top-level folder is a _package_ that mirrors the structure of `$HOME`.

```
sway/.config/sway/...   →   ~/.config/sway/...
```

## Usage

```sh
git clone <repo> ~/dotfiles && cd ~/dotfiles
./install.sh            # all packages
./install.sh sway nvim  # only some
./install.sh -D foot    # uninstall
./install.sh -f         # overwrite existing files (backed up to ~/.dotfiles-backup/<date>)
./install.sh -u         # git pull + re-stow (picks up added/removed files)
```

Each package is stowed on its own (`stow -R -t ~ <package>`), so a conflict in one does not block the others; the script ends with the list of packages that failed. Without `-f`, a package fails if a real file already exists at the target. Edits to existing files apply immediately (they are symlinks); `-u` is for new or deleted files.

Before deleting a package from the repo, uninstall it (`./install.sh -D <package>`): otherwise its links stay behind in `$HOME`, dangling. The script reports dangling links into the repo at the end of every run. A file may belong to one package only; the script refuses to run otherwise.

## Migrating the system (packages, repos, flatpak)

`migrate.sh` saves the system state to `.migration/` so it can be restored on another Debian install.

```sh
./migrate.sh export      # old system: manual apt packages, holds, /etc/apt repos+keys+pinning, flatpak remotes+apps
# .migration/ is not in git (see .gitignore): copy it to the new system, e.g. rsync -a .migration/ new:dotfiles/.migration/

./migrate.sh import -n   # new system: dry run, shows what would happen
./migrate.sh import      # restores repos/keys, apt update, installs packages, adds flatpak remotes and apps
```

- Only manually installed packages are saved (`apt-mark showmanual`); dependencies are resolved by apt.
- Packages missing on the new system are skipped and listed in `.migration/apt/missing.txt`.
- If the Debian release differs, the official Debian sources are not copied; only third-party repos and keys are.
- Flatpak is handled per scope (system and user). Existing files in `/etc/apt` are never overwritten.
- `.migration/` holds repository keys and the package list of one machine, so it stays out of git.

## Packages

| Package                                              | Contents                                                                |
| ---------------------------------------------------- | ----------------------------------------------------------------------- |
| `sway`                                               | sway, bar, dashboard, cheatsheet, scripts                               |
| `foot` `mako` `wofi` `swaylock` `kanshi`             | terminal, notifications, launcher, lock screen, display profiles        |
| `nvim`                                               | Neovim 0.12 (`vim.pack`), see `nvim/.config/nvim/NOTES.md`              |
| `zsh`                                                | `.zshrc`, `.config/zsh/*.zsh` and `.aliases`. Secrets go in `~/.zshrc.local`, not versioned |
| `tmux`                                               | `.tmux.conf`, helper scripts in `.tmux/`; plugins are installed by TPM (`prefix + I`) |
| `taskwarrior`                                        | Taskwarrior, taskwarrior-tui and the Timewarrior config its hook drives |
| `zathura`                                            | PDF viewer                                                              |
| `thunar` `gtk`                                       | file manager, GTK theme settings                                        |
| `xdg-desktop-portal` `wireplumber` `wiremix`         | portals and audio                                                       |
| `colors`                                             | shared palette and the script that applies it                           |

## After cloning

- Create `~/.zshrc.local` with the secrets.
- The wallpaper (and lock screen) is Bing's picture of the day, fetched by `sway/scripts/wallpaper.sh` into `~/.cache/wallpaper` (needs `curl` and `jq`; `current.txt` there says what it shows). Until the first download the background is a plain colour.
- Not packaged in Debian, install by hand: the Lilex Nerd Font Mono font, the Colloid-Dark icon theme and `wofi-pass` (password menu, `$mod+p`).
- `sway/.config/sway/bar/install.sh` installs the packages the bar and the dashboard need.
