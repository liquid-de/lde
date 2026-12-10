# LDE - Liquid Glass, without the ass

Customized Liquid Glass shell, dock, and apps for KDE Plasma based Linux desktops.

<li><a href="https://github.com/liquid-de/liquid-glass-theme">Liquid Glass (Plasma Theme)</a></li>
<li><a href="https://github.com/liquid-de/liquid-dock">Liquid Dock</a></li>
<li><a href="https://github.com/liquid-de/liquid-rounded-corners">Liquid Rounded Corners (Window Corners, Shadows)</a></li>
<li><a href="https://github.com/liquid-de/scouter">Scouter (File Manager)</a></li>
<li><a href="https://github.com/liquid-de/tidedrop">TideDrop (Shared Clipboard)</a></li>
<li><a href="https://github.com/liquid-de/beacon">Beacon (Search, Meta+Space)</a></li>
<li><a href="https://github.com/liquid-de/liquid-settings">Liquid Settings (Settings Manager)</a></li>
<li><a href="https://github.com/liquid-de/liquid-widgets">Liquid Widgets (Calendar Widget, Google Calendar)</a></li>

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
5. builds and installs **Liquid Rounded Corners** (macOS-style squircle window corners, edge and
   shadows, replacing KWin's window shadows) and turns it on in the running KWin. Its settings
   are in System Settings → Window Management → Desktop Effects → Liquid Rounded Corners. If an
   earlier run installed KDE Rounded Corners, it's turned off and removed;
6. sets up **automatic rebuilds** after KWin, Qt and Plasma updates (see below), after asking;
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
   above a `user@host dir % ` prompt; your old one is kept as `config.fish.liquidde-bak-*`), gives
   Konsole macOS Terminal's look (the "MacOS" profile, `#1E1E1E` background, in dark mode and
   "MacOS Light", white, in light mode, following Plasma) and hides its toolbars ("New Tab",
   "Split View", …);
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
| `-y`, `--yes` | No questions: install dependencies, start the dock at login, apply the theme with its KWin tweaks, make Scouter the default file manager and pin it in the dock instead of Dolphin; keeps your other dock pins and never reboots |
| `--no-deps` | Don't install build dependencies with the package manager |
| `--no-auto-rebuild` | Don't set up automatic rebuilds after KWin, Qt and Plasma updates |
| `--only dock,theme` | Only these parts (`dock`, `corners`, `scouter`, `tidedrop`, `settings`, `widgets`, `theme`, `terminal`) |
| `--skip theme` | Everything except these parts |
| `--src DIR` | Keep the sources somewhere else |
| `--uninstall` | Remove the selected parts again |
| `-- …` | Pass the rest to the theme installer, e.g. `bash install.sh -- --layout --tweaks` |

Your desktop widgets and wallpaper are kept: the installer replaces your panels with the Liquid
Shell top bar itself (when it installs the dock) and runs the theme installer with `--no-layout`.
The theme installer's own options are `--layout` / `--no-layout` (replace / keep your panels and
desktop widgets; `--layout` also removes every desktop widget), `--wallpaper` (also set the
Liquid Glass wallpaper on the desktop and lock screen; off by default), `--tweaks` / `--no-tweaks` (blur, Magic Lamp, Rounded
Corners settings that match the theme, faster animations; it asks, default yes),
`--login-screen` / `--no-login-screen` (the macOS-style Liquid Glass login screen; switches the
login manager to SDDM and needs `sudo`; it asks, default yes, and `-y` skips it) and `--no-apply`
(copy the files only). The theme always brings the matching lock screen (Meta+L). See the [theme's README](https://github.com/liquid-de/liquid-glass-theme#install).

### After installing

- **Top bar:** if the script couldn't set up your panels (for example when Plasma wasn't
  running), restart Plasma with `systemctl --user restart plasma-plasmashell`, then right-click
  the desktop → **Add Panel → Liquid Shell Top Bar**, and remove the other panels.
- Reboot (the script offers to), or at least log out and back in, so the new shell and the
  Kvantum and GTK styles are picked up everywhere.
- To update everything, run `bash install.sh` again.

### KWin, Qt and Plasma updates

The compiled parts are tied to the exact versions they were built against. KWin only loads
effects built for its own version, so after a KWin update the dock loses its glass and windows
their rounded corners (the journal says the effect "was built for a different version of KWin").
Scouter, Beacon and Liquid Settings use Qt's private API, and the top bar and the widgets use
Plasma libraries that change between versions. So the script sets up `liquidde-rebuild`, which
rebuilds whatever an update made stale or broke:

- A **pacman hook** runs it right after pacman (or yay) updates `kwin`, `qt6-base`,
  `qt6-declarative`, `libplasma` or `plasma-workspace`. It only rebuilds the parts that depend
  on what changed (a Plasma update: the dock and the widgets; a Qt update: all
  of them but TideDrop), and loads the rebuilt effects if KWin is already the new version.
- **At boot**, `liquidde-rebuild.service` checks again before the login screen, for updates
  from Discover and for a rebuild that failed. When nothing needs it, it's done at once.
- **At login** you get a notification if something still needs rebuilding.

Besides the versions it built for, it checks the installed files themselves: a KWin effect built
for another KWin version (also one you rebuilt by hand from another clone) or a program whose
library is gone gets rebuilt too. Running `install.sh` again does the same check for every
installed part, also the ones you didn't pick this time.

Rebuilds use the sources in `~/.local/share/liquidde/src/`, built as you and installed as root.
If a build fails, it pulls the latest source and tries once more.

**To check or rebuild by hand**, for example right after a KWin update:

```sh
liquidde-rebuild --status            # what's up to date, stale or broken
sudo liquidde-rebuild                # rebuild what's stale or broken
sudo liquidde-rebuild --force dock   # rebuild the dock and its effect anyway (or: corners, scouter, ...)
journalctl -t liquidde-rebuild       # what the hook and the service did
```

Without the automatic rebuilds (installed with `--no-auto-rebuild`, or before they existed),
run the installer for the parts instead:

```sh
curl -fsSL https://liquid-de.github.io/lde/install.sh | bash -s -- --only dock,corners
```

The files are `/usr/local/bin/liquidde-rebuild`, `/etc/liquidde/rebuild.conf`,
`/etc/pacman.d/hooks/90-liquidde-rebuild.hook`, `/etc/systemd/system/liquidde-rebuild.service`,
`/etc/xdg/autostart/liquidde-rebuild-check.desktop` and `/var/lib/liquidde/`. They replace the
earlier `liquidde-rebuild-effects` setup, which only covered the two effects, and uninstalling
the last compiled part removes them.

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

# Liquid Rounded Corners (window corners and shadows)
git clone https://github.com/liquid-de/liquid-rounded-corners.git
cmake -S liquid-rounded-corners -B liquid-rounded-corners/build -DCMAKE_INSTALL_PREFIX=/usr
cmake --build liquid-rounded-corners/build
sudo cmake --install liquid-rounded-corners/build
kwriteconfig6 --file kwinrc --group Plugins --key liquidroundedcornersEnabled true
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect liquidroundedcorners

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
the automatic rebuilds, the dock's autostart entry and the theme files. Scouter hands
folders back to your previous file manager, your earlier `config.fish` is restored and Konsole's
toolbars come back; your login shell stays fish (`chsh -s /bin/bash` to change it). Your settings from before the theme are in
`~/.config/liquid-glass-backup/`, and the sources stay in `~/.local/share/liquidde/src/`. If
you added the Liquid Shell Top Bar, remove that panel yourself (right-click it → Remove Panel).
