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
./install.sh -s         # system files in .etc/ -> /etc (sudo): udev rules, e.g. USB keyboards never autosuspend
```

Each package is stowed on its own (`stow -R -t ~ <package>`), so a conflict in one does not block the others; the script ends with the list of packages that failed. systemd user units that a package ships for the sway session (`WantedBy=sway-session.target` or `sockets.target`: swayidle, gammastep, the wallpaper, the layout border, dim, wob, kanshi, mako, the conky panels) are enabled by the script, and started if the session is up; `-D` disables them. Other units, such as timers, are enabled by hand. Where `~/.config/systemd/user` already holds a real file of the same name, stow stops: `-f` backs it up and links the repo's. Settings for one machine go in a drop-in, outside the repo: e.g. a desktop that never suspends, `systemctl --user edit swayidle` with `[Service]` `Environment=IDLE_SUSPEND=0` (`IDLE_LOCK`, `IDLE_SCREEN` likewise; seconds, 0: never). Without `-f`, a package fails if a real file already exists at the target. Edits to existing files apply immediately (they are symlinks); `-u` is for new or deleted files.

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
| `sway`                                               | sway, bar, dashboard, cheatsheet, scripts, the session's systemd units (`sway-session.target`, swayidle, gammastep, wallpaper, layout-border, dim, wob) |
| `foot` `mako` `wofi` `swaylock` `kanshi`             | terminal, notifications, launcher, lock screen, display profiles        |
| `nvim`                                               | Neovim 0.12 (`vim.pack`), see `nvim/.config/nvim/NOTES.md`              |
| `zsh`                                                | `.zshrc`, `.config/zsh/*.zsh` and `.aliases`. Secrets go in `~/.zshrc.local`, not versioned |
| `tmux`                                               | `.tmux.conf`, helper scripts in `.tmux/`; plugins are installed by TPM (`prefix + I`) |
| `taskwarrior`                                        | Taskwarrior and the Timewarrior config its hook drives                  |
| `zathura`                                            | PDF viewer                                                              |
| `thunar` `gtk`                                       | file manager, GTK theme settings                                        |
| `xdg-desktop-portal` `wireplumber` `wiremix`         | portals and audio                                                       |
| `colors`                                             | palette (gruvbox-material, or the wallpaper's), templates and `apply.sh`, see below |
| `conky`                                              | desktop panels (system, key bindings), coloured from the wallpaper, see below |
| `usb`                                                | `usb-allow`: USB device tree, allow blocked devices once or always (`usbcore.authorized_default=2`); `usb-allow -h` |

## Colours

One palette for everything, in `colors/.config/colors/palette.sh`, whose roles every program takes from the wallpaper instead (below): [gruvbox-material](https://github.com/sainnhe/gruvbox-material) (dark, medium background, "material" foreground) under the names of the Material Design 3 colour roles (`surface*`, `on_surface`, `outline*`, `primary` = yellow, `secondary` = blue, `tertiary` = purple, `error` = red, each with its `on_` and `_container` variants, plus `inverse_surface`) and the ANSI colours of the terminal. nvim uses the gruvbox-material plugin itself (and its lualine theme).

The roles are used as Material does: one strong accent (`primary`: focused window, tmux prefix), selections and active items in containers (`secondary_container`: active tab, menus), elevation by surface tone, with a thin `primary` border on the floating sheets (mako, wofi), `inverse_surface` for transient messages. zsh uses it too (`zsh/.config/zsh/05-colors.zsh`, generated): the prompt as chips, syntax highlighting, autosuggestions, eza and fzf; an open shell picks up a new palette at its next prompt. Text colours in zsh are checked against their background and adjusted to at least 4.5:1 (WCAG AA).

```sh
~/.config/colors/apply.sh                     # regenerate the files
~/.config/colors/apply.sh apply               # regenerate and reload sway, the bar, mako, tmux and conky
~/.config/colors/apply.sh wallpaper [PIC] -f  # take the roles from a picture again
```

The generated files are not in git (`install.sh` writes them): `sway/colors.conf`, `foot/colors.ini`, `tmux/colors.conf`, `task/colors.theme`, `gtk-*/colors.css`, `zsh/05-colors.zsh`, `conky/colors.lua` and the whole mako, wofi and swaylock configs, which cannot include another file: edit their templates in `colors/.config/colors/templates/` (`{{role}}` is the hex value without `#`).

The roles follow the wallpaper: every time `wallpaper.sh` shows a picture it runs `apply.sh wallpaper`, which gets the Material 3 roles (dark, tonal spot) from it with [matugen](https://github.com/InioX/matugen) (>= 4), keeps them in `~/.local/state/colors/wallpaper.sh` and writes every file again with them over the palette's (sway with the bar, the dashboard and the layout borders, foot, tmux, zsh, Taskwarrior, GTK, mako, wofi, swaylock and conky), then reloads what can be reloaded (Thunar's daemon is quit while it has no window, GTK apps, wofi, swaylock and Taskwarrior read theirs when they start). foot cannot reload its config and its server keeps the one it started with, so open windows get the new colours as escape sequences and `term.sh` gives new `footclient` windows the current ones as overrides. Firefox and Thunderbird follow it too, while they run, through a small theme extension in `colors/.config/colors/mozilla` (loaded unpacked from there, not signed) and a native messaging host that sends it `theme.json` whenever `apply.sh` writes it: run `colors/.config/colors/mozilla/install.sh` once (`-u` undoes it) and restart them twice (the first start only registers the extension). It sets `xpinstall.signatures.required=false` and `extensions.autoDisableScopes=14` in the profiles' `user.js`, so unsigned extensions can be installed and one put in the profile is enabled without asking. The ANSI colours (red, green...) stay gruvbox-material, since matugen gives none; without matugen everything does.

What the panel shows depends on the machine, checked when conky starts, in sections divided by thin rules: the clock with the machine, its uptime and a status only when something needs doing beside it (apt updates, failed systemd units, a reboot pending), CPU (load average, temperature, the load of every thread grouped by core, in rows by kind of core (Intel P and E) or by L3 cache (AMD CCD or CCX), and the fans' speed where there are any), memory (with the memory pressure and the OOM kills since boot only while there are any), battery (with the power profile beside it, as in the bar, and the charge of the mouse, keyboard or headphones (upower), warning under 20 %) and Wi-Fi only where there are any, every mounted disk, the backups where there is a `backup.timer` (how long ago the last one succeeded, the same stamp as the bar's, in warning colours past `BACKUP_WARN_H`; one running or a run that failed; the last `backup-verify` check; and when the next one starts; from systemd only, the borg repository is never opened), the network, libvirt VMs, the user's podman containers, what is playing (any MPRIS player through playerctl, YouTube Music in Firefox included) only while it plays, the coming events of Thunderbird's calendars (`conky/calendar.py`, from Thunderbird's offline copies; needs python3-dateutil), the most urgent Taskwarrior tasks with their projects and the caption of the picture of the day. The panels are systemd user units: `conky-panels.service` (enabled by `install.sh`, started with the sway session) runs `panels.sh watch`, and each panel is `conky@system` or `conky@keys`, which systemd starts again if conky dies (a crash, the OOM killer), on the same output; after 5 failures in 2 minutes it gives up (`systemctl --user status conky@system`; `panels.sh` starts it again). Where the panels go is up to `conky/panels.sh`: conky on Wayland cannot choose an output (its surface lands on the one with the focus, also on every reload), so the script moves the focus to each panel's output while it starts it and puts it back, and conky never reloads by itself. The system panel goes to the biggest output and the key bindings to the next one (the same one when there is only one; `CONKY_SYSTEM_OUTPUT` and `CONKY_KEYS_OUTPUT` pick others); a panel taller than its output is started again with less in it, step by step (the levels are listed at the top of `conky.conf` and `keys.conf`); and both are placed again whenever an output is plugged in or out or changes mode. After editing the panels run `panels.sh` (`panels.sh stop` stops them). A second panel at the top left (`keys.conf`) lists the everyday sway and tmux bindings, grouped and in short (the cheat sheet, `Super+w`, has them all); edit its lists when a binding changes. `Super+Shift+i` hides every window while it is held, so only the desktop and the panels are seen (`sway/scripts/conky-peek.py`). Both panels sit on a Material card (`panel.lua`): the `surface` role at 70 %, 16 px rounded corners and a 1 px `outline_variant` outline. On Wayland conky clears its window to transparent whatever its settings say and gives Lua no Cairo surface, so `conky/card.lua` builds the card out of bars, row by row at the corners (smoothed), sized to the text on each update.

## After cloning

- Create `~/.zshrc.local` with the secrets.
- The wallpaper (and lock screen) is Bing's picture of the day, fetched by `sway/scripts/wallpaper.sh` into `~/.cache/wallpaper` (needs `curl` and `jq`; `current.txt` there says what it shows). Until the first download the background is a plain colour.
- From Debian: `fonts-roboto` (interface font).
- The adw-gtk3 GTK theme (GTK apps follow the palette with it): `install.sh` downloads it into `~/.local/share/themes` when it installs `gtk` and the theme is not there. A Flatpak copy only reaches Flatpak apps.
- Not packaged in Debian, install by hand: the Lilex Nerd Font (its Mono and Propo variants: text and bar icons), the Colloid-Dark icon theme, `wofi-pass` (password menu, `$mod+p`) and `matugen` >= 4 (`cargo install matugen`: conky's colours; without it they stay at the defaults in `conky/palette.lua`). From Debian, `conky-all` (with Wayland support).
- `sway/.config/sway/bar/install.sh` installs the packages the bar and the dashboard need.
