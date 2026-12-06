# LDE - Liquid Glass, without the ass

Customized Liquid Glass shell, dock, and apps for KDE Plasma based Linux desktops.

<li><a href="https://github.com/liquid-de/liquid-glass-theme">Liquid Glass (Plasma Theme)</a></li>
<li><a href="https://github.com/liquid-de/liquid-dock">Liquid Dock</a></li>
<li><a href="https://github.com/liquid-de/scouter">Scouter (File Manager)</a></li>
<li><a href="https://github.com/liquid-de/tidedrop">TideDrop (Shared Clipboard)</a></li>
<li><a href="https://github.com/liquid-de/beacon">Beacon (Search, Meta+Space)</a></li>
<li><a href="https://github.com/liquid-de/liquid-settings">Liquid Settings (Settings Manager)</a></li>
<li><a href="https://github.com/liquid-de/liquid-widgets">Liquid Widgets (Calendar Widget, Google Calendar)</a></li>

Also installs [KDE Rounded Corners](https://github.com/matinlotfali/KDE-Rounded-Corners) by Matin Lotfaliei, a KWin effect that rounds the corners of your windows.

## Install

### What you need

- **KDE Plasma 6 on Wayland.** The dock, its glass effect and the rounded corners live in KWin,
  and the script builds them for Wayland, so they don't work on X11. Pick "Plasma (Wayland)" at the login screen. Liquid Shell is built and tested against
  KWin 6.8 and Qt 6.12; older versions may not build.
- **An Arch-based distribution** (Arch, CachyOS, EndeavourOS, Manjaro). For now the script
  only supports these; it installs everything with `pacman`, and the theme's AUR packages with
  `yay`, which it installs if it's missing. On other distributions, install the parts
  [by hand](#by-hand).
- **sudo**, to install packages and the apps into `/usr`. Don't run the script as root.

### With the script

```sh
curl -fsSL https://liquid-de.github.io/lde/install.sh | bash
```

To pass options when piping, put them after `bash -s --`:

```sh
curl -fsSL https://liquid-de.github.io/lde/install.sh | bash -s -- --skip theme
```

If you'd rather read the script before running it, download it first, or clone this repo:

```sh
curl -fsSL https://liquid-de.github.io/lde/install.sh -o install.sh
less install.sh
bash install.sh
```

```sh
git clone https://github.com/liquid-de/lde.git
cd lde
bash install.sh
```

The commands below use `bash install.sh`; with the one-liner, use
`curl -fsSL https://liquid-de.github.io/lde/install.sh | bash -s -- <options>` instead.

The script:

1. checks that this is Plasma 6 (and warns if the session isn't Wayland);
2. installs the build dependencies with `pacman`, and `yay` (for the theme's AUR packages) if
   it's missing: from your repositories where it's there (CachyOS, EndeavourOS, Manjaro),
   otherwise built from the AUR (`yay-bin`). It asks first;
3. clones each repo into `~/.local/share/liquidde/src/` (or pulls the latest changes if it's
   already there);
4. builds and installs **Liquid Shell** (dock, top bar and the `liquidglass` KWin effect), loads
   the effect into the running KWin, starts the dock and offers to start it at login;
5. builds and installs **KDE Rounded Corners** and turns it on in the running KWin (its settings
   are in System Settings → Window Management → Desktop Effects → Rounded Corners);
6. sets up **automatic effect rebuilds** (see below), after asking;
7. builds and installs **Scouter**, **TideDrop** (an end-to-end encrypted shared clipboard and
   "Send to TideDrop" for files, between your PCs and phone through your own server; it starts
   at login and is set up in Liquid Settings → TideDrop), **Beacon** (a Spotlight-style search
   that opens with Meta+Space; it starts at login), **Liquid Settings** and **Liquid
   Widgets** (a macOS-style calendar widget for the desktop with your Google Calendar events,
   which also show in the top bar's clock menu; add your own Google sign-in client and link
   Google in Liquid Settings → Internet Accounts, see the
   [liquid-widgets README](https://github.com/liquid-de/liquid-widgets#google-sign-in), and add
   the widget in Liquid Settings → Widgets → Calendar);
8. runs the **Liquid Glass** theme's own installer, which installs what's missing of Kvantum
   (pacman), the WhiteSur GTK theme, icons and cursors and Apple's SF Pro and SF Mono fonts
   (AUR [`apple-sf-fonts`](https://aur.archlinux.org/packages/apple-sf-fonts), which downloads
   them from Apple; Apple's font licence applies), backs up your current settings to
   `~/.config/liquid-glass-backup/`, and applies the theme, with SF Pro Display 10 as the UI
   font and SF Mono 10 as the fixed-width font. It asks before replacing your panels;
9. sets up the **terminal**: installs `fish` and makes it your shell, writes
   `~/.config/fish/config.fish` (a macOS-style `Last login: … on pts/N` greeting, the git branch
   above a `user@host dir % ` prompt; your old one is kept as `config.fish.liquidde-bak-*`), and
   hides Konsole's toolbars ("New Tab", "Split View", …);
10. asks whether **Scouter** should be your default file manager instead of Dolphin (folders and
    "Show in folder" in other apps open in Scouter);
11. sets up the **dock**: asks whether to pin Scouter instead of Dolphin, and whether to replace
    the pinned apps with Scouter, Liquid Settings, your default terminal and your default browser
    (Downloads and Trash stay after the divider). The default answer is no, which keeps your pins;
12. makes the **Liquid Shell top bar** your only panel: other panels are removed, desktop widgets
    and the wallpaper stay. The old setup is backed up to `~/.config/liquidde-backup/`;
13. asks whether to **reboot**.

Build output goes to `build.log` in each repo's folder; if a build fails, the script shows the
end of it.

| Option | |
|---|---|
| `-y`, `--yes` | No questions: install dependencies, start the dock at login, apply the theme with its panel layout and KWin tweaks, make Scouter the default file manager and pin it in the dock instead of Dolphin; keeps your other dock pins and never reboots |
| `--no-deps` | Don't install build dependencies with the package manager |
| `--no-auto-rebuild` | Don't set up automatic rebuilds of the KWin effects |
| `--only dock,theme` | Only these parts (`dock`, `corners`, `scouter`, `tidedrop`, `settings`, `widgets`, `theme`, `terminal`) |
| `--skip theme` | Everything except these parts |
| `--src DIR` | Keep the sources somewhere else |
| `--uninstall` | Remove the selected parts again |
| `-- …` | Pass the rest to the theme installer, e.g. `bash install.sh -- --layout --tweaks` |

The theme installer's own options are `--layout` / `--no-layout` (replace / keep your panels and
desktop widgets; it asks, default yes), `--tweaks` / `--no-tweaks` (blur, Magic Lamp, Rounded
Corners settings that match the theme, faster animations; it asks, default yes) and `--no-apply`
(copy the files only). See the [theme's README](https://github.com/liquid-de/liquid-glass-theme#install).

### After installing

- **Top bar:** if the script couldn't set up your panels (for example when Plasma wasn't
  running), restart Plasma with `systemctl --user restart plasma-plasmashell`, then right-click
  the desktop → **Add Panel → Liquid Shell Top Bar**, and remove the other panels.
- Reboot (the script offers to), or at least log out and back in, so the new shell and the
  Kvantum and GTK styles are picked up everywhere.
- To update everything, run `bash install.sh` again.

### KWin and Qt updates

KWin only loads effects built for its exact version, and the effects use Qt's private API, so
after a KWin or Qt update the dock would lose its glass and windows their rounded corners until
the effects are rebuilt. The script sets that up to happen on its own:

- A **pacman hook** rebuilds the effects right after pacman (or yay) updates `kwin` or
  `qt6-base`. You see the build in pacman's output.
- As a fallback, `liquidde-effects.service` checks at boot, before the login screen, whether
  KWin or Qt changed since the last build, and rebuilds the effects if so. That covers updates
  from Discover and a rebuild that failed. When nothing changed it finishes at once; otherwise
  the login screen waits for the build (a few minutes).

The rebuild uses the sources in `~/.local/share/liquidde/src/`, built as you and installed as
root. If a build fails, it pulls the latest source and tries once more; the effects are then
checked again at the next boot. To see what happened, or to rebuild by hand:

```sh
journalctl -b -u liquidde-effects
sudo liquidde-rebuild-effects --force
```

The parts installed are `/usr/local/bin/liquidde-rebuild-effects`,
`/etc/liquidde/effects.conf`, `/etc/systemd/system/liquidde-effects.service` and
`/etc/pacman.d/hooks/90-liquidde-effects.hook`. Uninstalling the dock and Rounded Corners
removes them.

### By hand

Each repo can be installed on its own. The build dependencies are listed in each README.

```sh
# Liquid Shell: dock, top bar and glass effect
git clone https://github.com/liquid-de/liquid-dock.git && cd liquid-dock
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build
sudo cmake --install build
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect liquidglass
liquid-dock &
cp /usr/share/applications/org.kde.liquiddock.desktop ~/.config/autostart/   # start at login
cd ..

# KDE Rounded Corners (build dependencies: see its README)
git clone https://github.com/matinlotfali/KDE-Rounded-Corners.git
cmake -S KDE-Rounded-Corners -B KDE-Rounded-Corners/build -DCMAKE_INSTALL_PREFIX=/usr
cmake --build KDE-Rounded-Corners/build
sudo cmake --install KDE-Rounded-Corners/build
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect kwin4_effect_shapecorners

# Scouter (file manager), TideDrop (shared clipboard; needs libsodium and qtkeychain-qt6), Liquid
# Settings and Liquid Widgets (calendar widget; needs qt6-networkauth and qtkeychain-qt6)
for repo in scouter tidedrop liquid-settings liquid-widgets; do
    git clone "https://github.com/liquid-de/$repo.git"
    cmake -S "$repo" -B "$repo/build" -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
    cmake --build "$repo/build"
    sudo cmake --install "$repo/build"
done

# Liquid Glass theme
git clone https://github.com/liquid-de/liquid-glass-theme.git
cd liquid-glass-theme && ./install.sh
```

### Uninstall

```sh
bash install.sh --uninstall
```

This removes the files the apps and effects installed (from each build's `install_manifest.txt`),
the automatic effect rebuilds, the dock's autostart entry and the theme files. Scouter hands
folders back to your previous file manager, your earlier `config.fish` is restored and Konsole's
toolbars come back; your login shell stays fish (`chsh -s /bin/bash` to change it). Your settings from before the theme are in
`~/.config/liquid-glass-backup/`, and the sources stay in `~/.local/share/liquidde/src/`. If
you added the Liquid Shell Top Bar, remove that panel yourself (right-click it → Remove Panel).
