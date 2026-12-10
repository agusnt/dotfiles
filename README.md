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
| `colors`                                             | Material 3 palette (from the wallpaper), templates and `apply.sh`, see below |

## Colours

One palette for everything, in `colors/.config/colors/palette.sh`: the Material Design 3 colour roles (`surface*`, `on_surface`, `outline*`, `primary`, `secondary`, `tertiary`, `error`, each with its `on_` and `_container` variants) plus static ANSI colours for the terminal. `wallpaper.sh` passes every new picture of the day to `apply.sh image`, which takes the roles from it with matugen (stored in `~/.local/state/colors/`), regenerates the files and reloads sway, the bar, mako and tmux. Terminals opened before keep their colours.

```sh
~/.config/colors/apply.sh                  # regenerate the files from the current palette
~/.config/colors/apply.sh image PIC [-f]   # roles from a picture (-f: even if it is the current one)
~/.config/colors/apply.sh reset            # back to the default roles (M3 baseline)
```

The generated files are not in git (`install.sh` writes them): `sway/colors.conf`, `foot/colors.ini`, `tmux/colors.conf`, `task/colors.theme` and the whole mako, wofi and swaylock configs, which cannot include another file: edit their templates in `colors/.config/colors/templates/` (`{{role}}` is the hex value without `#`).

## After cloning

- Create `~/.zshrc.local` with the secrets.
- The wallpaper (and lock screen) is Bing's picture of the day, fetched by `sway/scripts/wallpaper.sh` into `~/.cache/wallpaper` (needs `curl` and `jq`; `current.txt` there says what it shows). Until the first download the background is a plain colour.
- Not packaged in Debian, install by hand: the Lilex Nerd Font Mono font, the Colloid-Dark icon theme, `wofi-pass` (password menu, `$mod+p`) and `matugen` >= 4 (`cargo install matugen`; without it the colours stay at the defaults).
- `sway/.config/sway/bar/install.sh` installs the packages the bar and the dashboard need.
