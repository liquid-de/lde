#!/usr/bin/env bash
# LiquidDE installer: downloads, builds and installs the LiquidDE parts on a KDE Plasma 6 desktop.
#
#   Liquid Shell     dock, top bar and the liquidglass KWin effect   (github.com/liquid-de/liquid-dock)
#   Rounded Corners  macOS-style squircle window corners, edge and shadows (KWin effect)
#                                                    (github.com/liquid-de/liquid-rounded-corners)
#   Scouter          file manager                                     (github.com/liquid-de/scouter)
#   TideDrop         end-to-end encrypted shared clipboard and file sending between your
#                    devices, through your own server               (github.com/liquid-de/tidedrop)
#   Beacon           Spotlight-style search, opens with Meta+Space     (github.com/liquid-de/beacon)
#   Liquid Settings  settings app                                     (github.com/liquid-de/liquid-settings)
#   Liquid Widgets   desktop calendar widget with Google Calendar, and the events in the top
#                    bar's calendar                                    (github.com/liquid-de/liquid-widgets)
#   Liquid Glass     global theme: colours, Kvantum, icons, wallpaper (github.com/liquid-de/liquid-glass-theme)
#   Terminal         fish as your shell with a macOS-style prompt, Konsole with a macOS look
#                    (light and dark profiles that follow Plasma) and no toolbar
#   Firefox          macOS-style traffic-light window buttons (userChrome.css)
#
# After installing it sets up the desktop: Scouter as the default file manager and in the dock
# (it asks), the dock's pinned apps (it asks), only the Liquid Shell top bar as a panel, and at
# the end it offers to reboot.
# Run it as your normal user; it asks for sudo only to install packages and the built apps.
# Run with --help for the options.
set -euo pipefail

GITHUB="https://github.com"
SRC_DIR="${LIQUIDDE_SRC:-${XDG_DATA_HOME:-$HOME/.local/share}/liquidde/src}"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
SCRIPT_URL="https://liquid-de.github.io/lde/install.sh"

# How to run this script again: from the file, or with curl when it was piped into bash.
if [[ -f ${BASH_SOURCE[0]:-} ]]; then RERUN="bash ${BASH_SOURCE[0]}"; else RERUN="curl -fsSL $SCRIPT_URL | bash -s --"; fi

# Install order matters: the theme's panel layout uses the top bar from Liquid Shell.
ALL_PARTS=(dock corners scouter tidedrop beacon settings widgets theme terminal firefox)

declare -A REPO=(
    [dock]=liquid-de/liquid-dock
    [corners]=liquid-de/liquid-rounded-corners
    [scouter]=liquid-de/scouter
    [tidedrop]=liquid-de/tidedrop
    [beacon]=liquid-de/beacon
    [settings]=liquid-de/liquid-settings
    [widgets]=liquid-de/liquid-widgets
    [theme]=liquid-de/liquid-glass-theme
)
declare -A NAME=(
    [dock]="Liquid Shell (dock, top bar, glass effect)"
    [corners]="Liquid Rounded Corners (window corners and shadows)"
    [scouter]="Scouter (file manager)"
    [tidedrop]="TideDrop (shared clipboard)"
    [beacon]="Beacon (search, Meta+Space)"
    [settings]="Liquid Settings (settings app)"
    [widgets]="Liquid Widgets (calendar widget, Google Calendar)"
    [theme]="Liquid Glass (Plasma theme)"
    [terminal]="Terminal (fish prompt, Konsole)"
    [firefox]="Firefox (traffic-light window buttons)"
)

YES=0 DEPS=1 UNINSTALL=0 AUTO_REBUILD=1
ONLY="" SKIP=""
THEME_ARGS=()

usage() {
    cat <<EOF
Usage: bash install.sh [options] [-- theme options]

Downloads, builds and installs LiquidDE: Liquid Shell (dock, top bar and glass effect),
Liquid Rounded Corners, Scouter, TideDrop (shared clipboard), Liquid Settings, Liquid Widgets
(calendar widget with Google Calendar) and the Liquid Glass
theme, and sets up the terminal (fish with a macOS-style prompt, Konsole with a macOS look in
light and dark, without its toolbar) and Firefox's window buttons (macOS-style traffic lights).
Then it sets up the desktop: Scouter as the default file manager and in the dock, the dock's
pinned apps and the panels (only the Liquid Shell top bar). Run it again to update everything.

  -y, --yes           Don't ask questions: take the default answers (install dependencies,
                      start the dock at login, apply the theme (keeping your desktop widgets) and KWin
                      tweaks, Scouter as the default file manager and in the dock; keep the
                      dock's pinned apps, don't reboot)
      --no-deps       Don't install build dependencies with the package manager
      --no-auto-rebuild
                      Don't rebuild the compiled parts automatically after KWin, Qt and Plasma updates
      --only LIST     Only these parts, comma separated: ${ALL_PARTS[*]}
      --skip LIST     Everything except these parts
      --src DIR       Where to keep the sources (default: $SRC_DIR)
      --uninstall     Remove the selected parts again
  -h, --help          Show this help

Anything after -- goes to the theme's own installer, for example:
  bash install.sh -y -- --no-tweaks
  bash install.sh -- --layout             # replace panels AND desktop widgets with the theme's layout
  bash install.sh -y -- --login-screen    # also the Mac-style login screen (switches to SDDM)

Examples:
  bash install.sh                     # everything
  bash install.sh --only dock,corners # rebuild the KWin effects by hand
  bash install.sh --skip theme        # the apps, but keep your current theme
EOF
}

# ---------------------------------------------------------------- output helpers

if [[ -t 1 ]]; then
    B=$'\e[1m' DIM=$'\e[2m' RED=$'\e[31m' GRN=$'\e[32m' YEL=$'\e[33m' BLU=$'\e[34m' R=$'\e[0m'
else
    B="" DIM="" RED="" GRN="" YEL="" BLU="" R=""
fi
step() { printf '\n%s==>%s %s%s%s\n' "$BLU" "$R" "$B" "$*" "$R"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✓%s %s\n' "$GRN" "$R" "$*"; }
warn() { printf '    %s!%s %s\n' "$YEL" "$R" "$*" >&2; }
die()  { printf '%serror:%s %s\n' "$RED" "$R" "$*" >&2; exit 1; }

# ask "Question?" [y|n]: the second argument is the default answer (and the answer with --yes).
# Reads from the terminal, so it also works when the script is piped into bash.
ask() {
    local def="${2:-y}" hint reply
    [[ $def == y ]] && hint="[Y/n]" || hint="[y/N]"
    if (( YES )) || ! { : </dev/tty; } 2>/dev/null; then
        [[ $def == y ]]
        return
    fi
    read -r -p "    $1 $hint " reply </dev/tty || reply=""
    reply="${reply:-$def}"
    [[ ${reply,,} == y* ]]
}

have() { command -v "$1" >/dev/null 2>&1; }

# Runs a command that may prompt with the terminal as its input, so a prompt never reads the
# script itself when it's piped into bash (curl ... | bash).
with_tty() {
    if { : </dev/tty; } 2>/dev/null; then "$@" </dev/tty; else "$@" </dev/null; fi
}

# ---------------------------------------------------------------- options

while (( $# )); do
    case "$1" in
        -y|--yes) YES=1 ;;
        --no-deps) DEPS=0 ;;
        --no-auto-rebuild) AUTO_REBUILD=0 ;;
        --only) ONLY="${2:?--only needs a list}"; shift ;;
        --only=*) ONLY="${1#*=}" ;;
        --skip) SKIP="${2:?--skip needs a list}"; shift ;;
        --skip=*) SKIP="${1#*=}" ;;
        --src) SRC_DIR="${2:?--src needs a directory}"; shift ;;
        --src=*) SRC_DIR="${1#*=}" ;;
        --uninstall) UNINSTALL=1 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; THEME_ARGS=("$@"); break ;;
        *) usage >&2; echo >&2; die "unknown option: $1" ;;
    esac
    shift
done

PARTS=()
for p in "${ALL_PARTS[@]}"; do
    if [[ -n $ONLY && ",$ONLY," != *",$p,"* ]]; then continue; fi
    if [[ ",$SKIP," == *",$p,"* ]]; then continue; fi
    PARTS+=("$p")
done
for p in ${ONLY//,/ } ${SKIP//,/ }; do
    [[ " ${ALL_PARTS[*]} " == *" $p "* ]] || die "unknown part '$p' (choose from: ${ALL_PARTS[*]})"
done
(( ${#PARTS[@]} )) || die "nothing to do: --only/--skip left no parts"

wants() { [[ " ${PARTS[*]} " == *" $1 "* ]]; }
needs_build() { wants dock || wants corners || wants scouter || wants tidedrop || wants settings || wants widgets; }
srcdir() { printf '%s/%s' "$SRC_DIR" "${REPO[$1]##*/}"; }

# ---------------------------------------------------------------- checks

preflight() {
    [[ $(uname -s) == Linux ]] || die "LiquidDE runs on Linux with KDE Plasma 6."
    (( EUID != 0 )) || die "run this as your normal user, not root (it uses sudo where it needs to)."
    have git || die "git is missing. Install it with your package manager and run this again."
    have sudo || die "sudo is missing; it's needed to install the apps into /usr."
    have pacman || die "for now LiquidDE's installer supports Arch-based distributions only (Arch, CachyOS, EndeavourOS, Manjaro)."

    if have plasmashell; then
        local ver major
        ver="$(plasmashell --version 2>/dev/null | awk '{print $2}')"
        major="${ver%%.*}"
        if [[ $major =~ ^[0-9]+$ ]] && (( major < 6 )); then
            die "found Plasma $ver; LiquidDE needs Plasma 6."
        fi
        ok "KDE Plasma ${ver:-6}"
    else
        warn "plasmashell not found. LiquidDE is made for KDE Plasma 6."
        ask "Continue anyway?" n || exit 1
    fi

    if { wants dock || wants corners; } && [[ ${XDG_SESSION_TYPE:-} != wayland ]]; then
        warn "This isn't a Wayland session (XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unset})."
        warn "The dock, its glass effect and the rounded corners are built for Plasma (Wayland); pick it at the login screen."
    fi
}

# ---------------------------------------------------------------- dependencies

# Packages the selected parts need (Arch package names): build dependencies, and fish for the
# terminal part.
pacman_pkgs() {
    local pk=()
    needs_build && pk+=(base-devel git cmake ninja extra-cmake-modules
                        qt6-base qt6-declarative qt6-svg qt6-shadertools qt6-tools)
    wants dock && pk+=(kwin wayland wayland-protocols plasma-wayland-protocols libepoxy
                       vulkan-headers vulkan-icd-loader kconfig kcoreaddons kwindowsystem kio
                       kservice plasma-activities-stats layer-shell-qt libplasma plasma-workspace)
    wants corners && pk+=(kwin kconfig kcoreaddons kwindowsystem kcmutils libepoxy libdrm wayland
                          vulkan-headers vulkan-icd-loader)
    wants scouter && pk+=(ki18n kxmlgui kparts kconfigwidgets kcolorscheme kiconthemes kbookmarks
                          solid kitemviews kwidgetsaddons kdbusaddons kfilemetadata baloo
                          baloo-widgets kcompletion kjobwidgets kio kservice)
    wants tidedrop && pk+=(libsodium qtkeychain-qt6 qt6-websockets kcoreaddons kconfig ki18n
                           kguiaddons knotifications kstatusnotifieritem prison)
    wants beacon && pk+=(kcoreaddons ki18n kconfig kservice kglobalaccel kdbusaddons kio krunner
                         kwindowsystem baloo appstream-qt layer-shell-qt kirigami)
    wants settings && pk+=(kcoreaddons ki18n kconfig kconfigwidgets kcolorscheme kiconthemes
                           kwindowsystem kdbusaddons kservice kio solid networkmanager-qt bluez-qt
                           pulseaudio-qt libkscreen)
    wants widgets && pk+=(qt6-networkauth qtkeychain-qt6 kconfig kcoreaddons ki18n libplasma kirigami)
    wants terminal && pk+=(fish)
    printf '%s\n' "${pk[@]}" | sort -u
}

install_deps() {
    needs_build || wants terminal || return 0
    step "Packages"
    if (( ! DEPS )); then
        info "Skipped (--no-deps). CMake will name anything that's missing."
        return 0
    fi

    local -a pkgs missing
    mapfile -t pkgs < <(pacman_pkgs)
    mapfile -t missing < <(pacman -T "${pkgs[@]}" || true)
    if (( ${#missing[@]} == 0 )); then ok "All installed"; return 0; fi
    info "Missing: ${missing[*]}"
    ask "Install them with pacman?" y || { warn "Not installing; the build may fail."; return 0; }
    local confirm=(); (( YES )) && confirm=(--noconfirm)
    with_tty sudo pacman -S --needed "${confirm[@]}" "${missing[@]}"
}

# The theme installs the WhiteSur GTK theme, icons and cursors and Apple's SF fonts
# (apple-sf-fonts) from the AUR with yay. yay is in the CachyOS, EndeavourOS and Manjaro
# repositories; on plain Arch it's built from the AUR (yay-bin).
install_yay() {
    wants theme || return 0
    step "AUR helper (yay)"
    if have yay; then ok "yay is installed"; return 0; fi
    if (( ! DEPS )); then
        warn "Skipped (--no-deps). Without yay the theme builds WhiteSur from git and skips the SF fonts."
        return 0
    fi
    info "The theme installs WhiteSur and Apple's SF fonts from the AUR with yay."
    if ! ask "Install yay?" y; then
        warn "Without yay the theme builds WhiteSur from git and skips the SF fonts."
        return 0
    fi

    local confirm=(); (( YES )) && confirm=(--noconfirm)
    if pacman -Si yay >/dev/null 2>&1; then
        with_tty sudo pacman -S --needed "${confirm[@]}" yay
    else
        info "yay isn't in your repositories; building yay-bin from the AUR"
        with_tty sudo pacman -S --needed "${confirm[@]}" base-devel git
        local tmp; tmp="$(mktemp -d)"
        if git clone --quiet --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"; then
            (cd "$tmp/yay-bin" && with_tty makepkg -si "${confirm[@]}") || true
        fi
        rm -rf -- "$tmp"
    fi
    if have yay; then
        ok "yay is installed"
    else
        warn "Couldn't install yay. The theme builds WhiteSur from git and skips the SF fonts."
    fi
}

# ---------------------------------------------------------------- sources

fetch() {
    local part="$1" dir; dir="$(srcdir "$1")"
    mkdir -p "$SRC_DIR"
    if [[ -d $dir/.git ]]; then
        info "Updating $dir"
        git -C "$dir" pull --ff-only --quiet \
            || warn "couldn't update ${REPO[$part]} (local changes?); building what's there."
    else
        info "Cloning $GITHUB/${REPO[$part]}"
        git clone --quiet "$GITHUB/${REPO[$part]}.git" "$dir"
    fi
}

build_and_install() {
    local dir; dir="$(srcdir "$1")"
    info "Building (this takes a few minutes)"
    cmake -S "$dir" -B "$dir/build" -G Ninja \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_BUILD_TYPE=RelWithDebInfo \
        -DBUILD_TESTING=OFF \
        >"$dir/build.log" 2>&1 || { tail -n 30 "$dir/build.log" >&2; die "configuring ${REPO[$1]} failed (full log: $dir/build.log)"; }
    # --clean-first: pacman gives installed headers the package's build time, which can be older
    # than our object files, so an incremental build can miss a KWin or Qt update (and keep an
    # effect built for the old KWin).
    cmake --build "$dir/build" --clean-first >>"$dir/build.log" 2>&1 \
        || { tail -n 30 "$dir/build.log" >&2; die "building ${REPO[$1]} failed (full log: $dir/build.log)"; }
    info "Installing into /usr (sudo)"
    sudo cmake --install "$dir/build" >>"$dir/build.log" 2>&1 \
        || { tail -n 30 "$dir/build.log" >&2; die "installing ${REPO[$1]} failed (full log: $dir/build.log)"; }
    BUILT+=("$1")
}

kwin_effect() { # kwin_effect load|unload EFFECT_ID: succeeds only if KWin says it did
    have dbus-send || return 1
    local reply
    if [[ $1 == load ]] && dbus-send --session --print-reply --dest=org.kde.KWin /Effects \
            org.kde.kwin.Effects.isEffectLoaded "string:$2" 2>/dev/null | grep -q 'boolean true'; then
        return 0
    fi
    reply="$(dbus-send --session --print-reply --dest=org.kde.KWin /Effects \
        "org.kde.kwin.Effects.${1}Effect" "string:$2" 2>/dev/null)" || return 1
    # loadEffect answers a boolean (false: KWin refused it, e.g. built for another KWin version);
    # unloadEffect answers nothing.
    [[ $1 == unload || $reply == *"boolean true"* ]] || return 1
    dbus-send --session --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------- parts

install_dock() {
    fetch dock
    build_and_install dock

    if kwin_effect load liquidglass; then
        ok "Loaded the liquidglass effect into KWin"
    else
        warn "Couldn't load the effect into the running KWin; it loads at your next login."
    fi

    if pgrep -x liquid-dock >/dev/null; then
        info "The dock is already running; log out and back in to get the new version."
    elif [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        (setsid liquid-dock </dev/null >/dev/null 2>&1 &) && ok "Started the dock"
    fi

    local autostart="$CONFIG/autostart/org.kde.liquiddock.desktop"
    if [[ -f $autostart ]]; then
        ok "The dock starts at login"
    elif ask "Start the dock at login?" y; then
        mkdir -p "$CONFIG/autostart"
        if cp /usr/share/applications/org.kde.liquiddock.desktop "$autostart" 2>/dev/null; then
            ok "The dock starts at login"
        else
            warn "Couldn't find org.kde.liquiddock.desktop in /usr/share/applications to add to autostart."
        fi
    fi
}

install_app() { fetch "$1"; build_and_install "$1"; ok "Installed"; }

# Stops the calendar service. Its name is 16 characters and Linux shortens process names to 15,
# so `pkill -x liquid-calendard` never matches; match the command line instead.
stop_calendar_service() { pkill -f '(^|/)liquid-calendard$' 2>/dev/null || true; }

# The calendar widget, the top bar's events and the liquid-calendard service. A running service
# is restarted so it's the new version (D-Bus starts it again when something asks).
install_widgets() {
    fetch widgets
    build_and_install widgets
    stop_calendar_service
    ok "Installed"
    info "For Google Calendar, add your own Google sign-in client in Liquid Settings → Internet Accounts"
    info "(how: https://github.com/liquid-de/liquid-widgets#google-sign-in)."
}

# Beacon: runs in the background from login (/etc/xdg/autostart) so Meta+Space opens it at
# once. A running copy is restarted so it's the new version.
install_beacon() {
    fetch beacon
    build_and_install beacon
    pkill -x beacon 2>/dev/null || true
    if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        setsid beacon >/dev/null 2>&1 < /dev/null &
    fi
    ok "Installed"
}

# TideDrop: the tidedropd daemon (clipboard sync, tray icon, file sending) and the "Send to
# TideDrop" entry in Dolphin's and Scouter's context menus. It starts at login from
# /etc/xdg/autostart; the top bar and Liquid Settings start it through D-Bus too.
install_tidedrop() {
    fetch tidedrop
    build_and_install tidedrop

    # Restart a running daemon so it's the new version.
    if pgrep -x tidedropd >/dev/null; then
        pkill -x tidedropd || true
        for _ in {1..30}; do pgrep -x tidedropd >/dev/null || break; sleep 0.1; done
    fi
    if [[ -n ${WAYLAND_DISPLAY:-}${DISPLAY:-} ]]; then
        (setsid tidedropd </dev/null >/dev/null 2>&1 &) && ok "Started TideDrop"
    fi
    info "TideDrop needs a TideDrop server (yours, or one you've been invited to):"
    info "see $GITHUB/${REPO[tidedrop]}#server. Set it up in Liquid Settings → TideDrop."
}

# Earlier versions installed KDE Rounded Corners (kwin4_effect_shapecorners) instead. Both round
# the same windows, so take it out: unload it, turn it off, and remove what this script installed.
remove_shapecorners() {
    local old="$SRC_DIR/KDE-Rounded-Corners"
    kwin_effect unload kwin4_effect_shapecorners || true
    if [[ -n $(kreadconfig6 --file kwinrc --group Plugins --key kwin4_effect_shapecornersEnabled 2>/dev/null) ]] \
            || compgen -G '/usr/lib*/qt6/plugins/kwin/effects/plugins/kwin4_effect_shapecorners.so' >/dev/null; then
        kwriteconfig6 --file kwinrc --group Plugins --key kwin4_effect_shapecornersEnabled false
    fi
    if [[ -f $old/build/install_manifest.txt ]]; then
        sudo xargs -d '\n' rm -f -- <"$old/build/install_manifest.txt"
        rm -rf "$old"
        ok "Removed KDE Rounded Corners (replaced by Liquid Rounded Corners)"
    elif have pacman && pacman -Qq kwin-effect-rounded-corners-git >/dev/null 2>&1; then
        warn "KDE Rounded Corners is installed as a package; it's turned off now. Remove it with:"
        warn "  sudo pacman -Rns kwin-effect-rounded-corners-git"
    fi
}

install_corners() {
    remove_shapecorners
    fetch corners
    build_and_install corners
    # On by default; this turns it on in the running KWin too.
    kwriteconfig6 --file kwinrc --group Plugins --key liquidroundedcornersEnabled true
    if kwin_effect load liquidroundedcorners; then
        ok "Loaded the Liquid Rounded Corners effect into KWin"
    else
        warn "Couldn't load Liquid Rounded Corners into the running KWin; it loads at your next login."
    fi
    info "Settings: System Settings → Window Management → Desktop Effects → Liquid Rounded Corners."
}

install_theme() {
    fetch theme
    local args=("${THEME_ARGS[@]}")
    # The theme's layout (plasma-apply-lookandfeel --resetLayout) replaces every panel AND every
    # desktop widget. setup_panels sets up the top bar without touching the widgets, so keep the
    # layout unless it's asked for with `-- --layout`.
    [[ " ${args[*]} " == *" --layout "* || " ${args[*]} " == *" --no-layout "* ]] || args=(--no-layout "${args[@]}")
    (( YES )) && args=(-y "${args[@]}")
    # The dock's autostart is handled above, so the theme installer doesn't need --dock.
    with_tty bash "$(srcdir theme)/install.sh" "${args[@]}"
}

uninstall_cmake() {
    local dir; dir="$(srcdir "$1")"
    if [[ -f $dir/build/install_manifest.txt ]]; then
        sudo xargs -d '\n' rm -f -- <"$dir/build/install_manifest.txt"
        sudo rm -f "$dir/build/install_manifest.txt"
        ok "Removed the installed files"
    else
        warn "No install manifest in $dir/build, so nothing to remove (was it installed with this script?)"
    fi
}

uninstall_part() {
    step "Removing ${NAME[$1]}"
    case "$1" in
        dock)
            rm -f "$CONFIG/autostart/org.kde.liquiddock.desktop"
            pkill -x liquid-dock 2>/dev/null || true
            kwin_effect unload liquidglass || true
            uninstall_cmake dock
            info "Remove the Liquid Shell Top Bar panel yourself if you added it (right-click it → Remove Panel)."
            ;;
        corners)
            kwin_effect unload liquidroundedcorners || true
            kwriteconfig6 --file kwinrc --group Plugins --key liquidroundedcornersEnabled --delete
            uninstall_cmake corners
            ;;
        scouter)
            # Hand folders back to the previous file manager (Dolphin) first.
            if have scouter && scouter --unset-default-file-manager 2>/dev/null; then
                ok "Scouter is no longer the default file manager"
            fi
            uninstall_cmake scouter
            ;;
        beacon)
            pkill -x beacon 2>/dev/null || true
            uninstall_cmake beacon
            ;;
        settings) uninstall_cmake settings ;;
        widgets)
            stop_calendar_service
            uninstall_cmake widgets
            info "Remove the calendar widget from your desktop yourself if you added it. Your Google login"
            info "stays in KWallet (folder \"LiquidDE Calendar\"); unlink it first in Liquid Settings → Internet Accounts."
            ;;
        tidedrop)
            pkill -x tidedropd 2>/dev/null || true
            uninstall_cmake tidedrop
            info "This device is still in your TideDrop group. To leave it, run TideDrop again and choose"
            info "Leave, or remove this device from another one. Its keys are in KWallet (folder TideDrop)."
            ;;
        theme)
            if [[ -f "$(srcdir theme)/install.sh" ]]; then
                with_tty bash "$(srcdir theme)/install.sh" --uninstall
                info "Your earlier settings were backed up in $CONFIG/liquid-glass-backup/."
            else
                warn "Theme sources not found in $SRC_DIR; nothing to remove."
            fi
            ;;
        terminal) uninstall_terminal ;;
        firefox) uninstall_firefox ;;
    esac
}

# ---------------------------------------------------------------- desktop setup

DOCK_CONF="$CONFIG/liquid-dock/liquid-dock.conf"
FISH_CONF="$CONFIG/fish/config.fish"
TOPBAR=org.kde.liquidshell.topbar

# desktop_file ID: prints the path of an installed .desktop file (fails if there's none).
desktop_file() {
    local d id="$1"
    local IFS=:
    for d in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share} \
             /var/lib/flatpak/exports/share "$HOME/.local/share/flatpak/exports/share"; do
        [[ -f $d/applications/$id ]] && { printf '%s\n' "$d/applications/$id"; return 0; }
    done
    return 1
}

# app_name ID: the app's name from its .desktop file, or the ID without ".desktop".
app_name() {
    # Liquid Settings calls itself "System Settings"; say which one.
    [[ $1 == org.kde.liquidsettings.desktop ]] && { echo "Liquid Settings"; return 0; }
    local f name=""
    f="$(desktop_file "$1")" && name="$(grep -m1 '^Name=' "$f" | cut -d= -f2-)"
    printf '%s\n' "${name:-${1%.desktop}}"
}

# Where the dock and panel configs are copied before they're changed (one folder per run).
BACKUP="$CONFIG/liquidde-backup/$(date +%Y%m%d-%H%M%S)"
backup_dir() {
    mkdir -p "$BACKUP"
    printf '%s\n' "$BACKUP"
}

# Scouter as the default file manager: folders open in it, and "Show in folder" in other apps
# goes to it (scouter --set-default-file-manager; --unset-default-file-manager undoes it).
setup_file_manager() {
    have scouter || { warn "Scouter isn't installed; keeping your file manager."; return 0; }
    local cur; cur="$(xdg-mime query default inode/directory 2>/dev/null || true)"
    if [[ $cur == org.kde.scouter.desktop ]]; then
        scouter --set-default-file-manager >/dev/null 2>&1 || true   # also "Show in folder"
        ok "Scouter is your default file manager"
        return 0
    fi
    if ask "Make Scouter your default file manager instead of $(app_name "${cur:-org.kde.dolphin.desktop}")?" y; then
        if scouter --set-default-file-manager; then
            ok "Scouter is your default file manager"
        else
            warn "Couldn't make Scouter the default. Turn it on in Scouter's settings instead."
        fi
    else
        info "Keeping $(app_name "${cur:-org.kde.dolphin.desktop}") as your file manager."
    fi
}

# The dock's pinned apps: "[Dock] launchers=" in liquid-dock.conf, a comma separated list of
# applications:<desktop id>. Without the file the dock uses its built-in defaults.
dock_launchers() {
    [[ -f $DOCK_CONF ]] || return 0
    sed -n 's/^launchers=//p' "$DOCK_CONF" | head -n 1 | sed 's/, */\n/g' | sed '/^$/d'
}

# dock_write_launchers ENTRY...: replaces the pinned apps. The dock must not be running (it
# writes its config when it quits).
dock_write_launchers() {
    local list; list="$(printf '%s, ' "$@")"; list="${list%, }"
    mkdir -p "${DOCK_CONF%/*}"
    if [[ -f $DOCK_CONF ]] && grep -q '^launchers=' "$DOCK_CONF"; then
        local tmp; tmp="$(mktemp)"
        awk -v l="launchers=$list" '/^launchers=/ && !done { print l; done = 1; next } { print }' "$DOCK_CONF" >"$tmp"
        cat "$tmp" >"$DOCK_CONF"; rm -f "$tmp"
    elif [[ -f $DOCK_CONF ]] && grep -q '^\[Dock\]' "$DOCK_CONF"; then
        sed -i "/^\[Dock\]/a launchers=$list" "$DOCK_CONF"
    else
        printf '[Dock]\nlaunchers=%s\n' "$list" >>"$DOCK_CONF"
    fi
}

# The glass look, as Liquid Settings → Glass sets it in kwinrc [Effect-liquidglass]. Clearing
# these keys gives the effect's built-in defaults back, like that page's Restore Defaults.
GLASS_KEYS=(CornerRadius Squircle BezelWidth Refraction Aberration BlurRadius Saturation Highlight
            Tint ShapeInsetTop PopupSpring PopupSpringDuration PopupAnimationDuration
            NotificationAnimationDuration)

# Offers to put the glass back to the defaults. Asks only if some of it was changed, and the
# answer is no unless the user says yes (also with --yes).
setup_glass() {
    local k; local -a set=()
    for k in "${GLASS_KEYS[@]}"; do
        [[ -n $(kreadconfig6 --file kwinrc --group Effect-liquidglass --key "$k" 2>/dev/null) ]] && set+=("$k")
    done
    if (( ! ${#set[@]} )); then
        ok "The glass uses the default settings"
        return 0
    fi
    if ! ask "Reset your glass settings (rim, refraction, tint, animations...) to the LiquidDE defaults?" n; then
        info "Keeping your glass settings."
        return 0
    fi
    cp "$CONFIG/kwinrc" "$(backup_dir)/kwinrc"
    for k in "${set[@]}"; do
        kwriteconfig6 --file kwinrc --group Effect-liquidglass --key "$k" --delete
    done
    have dbus-send && dbus-send --session --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure >/dev/null 2>&1 || true
    ok "Reset the glass to the defaults (your old kwinrc is in $BACKUP)"
}

setup_dock() {
    # Which file manager goes in the dock.
    local fm=org.kde.dolphin.desktop
    if desktop_file org.kde.scouter.desktop >/dev/null; then
        ask "Use Scouter in the dock instead of Dolphin?" y && fm=org.kde.scouter.desktop
    fi

    # The default terminal (Liquid Settings → Default Apps) and the default web browser.
    local term browser
    term="$(kreadconfig6 --group General --key TerminalService 2>/dev/null || true)"
    [[ -z $term || $term == *.desktop ]] || term="$term.desktop"
    { [[ -n $term ]] && desktop_file "$term" >/dev/null; } || term=org.kde.konsole.desktop
    browser="$(xdg-settings get default-web-browser 2>/dev/null || true)"
    { [[ -n $browser ]] && desktop_file "$browser" >/dev/null; } || browser=firefox.desktop

    local id; local -a pins=() names=()
    for id in "$fm" org.kde.liquidsettings.desktop "$term" "$browser"; do
        desktop_file "$id" >/dev/null || continue
        [[ " ${pins[*]} " == *" applications:$id "* ]] && continue
        pins+=("applications:$id")
        names+=("$(app_name "$id")")
    done

    local -a current
    mapfile -t current < <(dock_launchers)
    local -a new=()
    if (( ! ${#pins[@]} )); then
        :   # none of those apps are installed
    elif ask "Replace the dock's pinned apps with $(printf '%s, ' "${names[@]}" | sed 's/, $//')?" n; then
        new=("${pins[@]}")
    elif (( ${#current[@]} )); then
        # Keep the pins as they are; only swap Dolphin for Scouter where it's pinned.
        if [[ $fm == org.kde.scouter.desktop && " ${current[*]} " == *" applications:org.kde.dolphin.desktop "* ]]; then
            for id in "${current[@]}"; do
                [[ $id == applications:org.kde.dolphin.desktop ]] && id=applications:org.kde.scouter.desktop
                [[ " ${new[*]} " == *" $id "* ]] || new+=("$id")
            done
        fi
    elif [[ $fm == org.kde.dolphin.desktop ]]; then
        # No pins yet: the dock's defaults start with Scouter; use Dolphin there instead.
        new=(applications:org.kde.dolphin.desktop applications:org.kde.liquidsettings.desktop
             applications:org.kde.konsole.desktop applications:firefox.desktop)
    fi
    if (( ! ${#new[@]} )) || [[ "${new[*]}" == "${current[*]}" ]]; then
        ok "Kept the dock's pinned apps"
        return 0
    fi

    local running=0
    if pgrep -x liquid-dock >/dev/null; then
        running=1
        pkill -x liquid-dock || true
        for _ in {1..30}; do pgrep -x liquid-dock >/dev/null || break; sleep 0.1; done
    fi
    [[ -f $DOCK_CONF ]] && cp -- "$DOCK_CONF" "$(backup_dir)/"
    dock_write_launchers "${new[@]}"
    ok "Pinned in the dock: $(for id in "${new[@]}"; do printf '%s, ' "$(app_name "${id#applications:}")"; done | sed 's/, $//')"
    if (( running )) && [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        (setsid liquid-dock </dev/null >/dev/null 2>&1 &) && ok "Restarted the dock"
    fi
}

# Panels: only the Liquid Shell top bar (the dock is an app, not a panel). Removes every other
# panel and adds the top bar if there's none; desktop widgets and the wallpaper stay.
setup_panels() {
    local qdbus; qdbus="$(command -v qdbus6 || command -v qdbus || true)"
    if [[ -z $qdbus ]] || ! pgrep -x plasmashell >/dev/null; then
        warn "Plasma isn't running, so the panels weren't changed. In your Plasma session, right-click"
        warn "the desktop → Add Panel → Liquid Shell Top Bar, and remove the other panels."
        return 0
    fi
    local f
    for f in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        [[ -f $CONFIG/$f ]] && cp -- "$CONFIG/$f" "$(backup_dir)/"
    done
    local script result
    script=$(cat <<EOF
var topbar = "$TOPBAR";
if (knownPanelTypes.indexOf(topbar) < 0 && knownWidgetTypes.indexOf(topbar) < 0) {
    print("missing");
} else {
    var removed = 0;
    panels().forEach(function (p) { if (p.type !== topbar) { p.remove(); ++removed; } });
    var added = false;
    if (!panels().some(function (p) { return p.type === topbar; })) {
        var p = new Panel(topbar);
        p.screen = 0;
        p.location = "top";
        p.height = 32;
        p.hiding = "none";
        p.floating = false;
        p.alignment = "center";
        p.lengthMode = "fill";
        added = true;
    }
    print("removed=" + removed + " added=" + added);
}
EOF
)
    if ! result="$("$qdbus" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$script" 2>&1)"; then
        warn "Couldn't change the panels: $result"
        return 0
    fi
    case "$result" in
        missing)
            warn "Plasma doesn't know the Liquid Shell top bar yet, so the panels weren't changed."
            warn "Restart Plasma (systemctl --user restart plasma-plasmashell) and run: $RERUN --only dock"
            ;;
        *"removed=0 added=false"*) ok "Panels: just the Liquid Shell top bar" ;;
        *)
            ok "Panels: just the Liquid Shell top bar ($(sed 's/removed=\([0-9]*\).*/removed \1 other panel(s)/' <<<"$result"))"
            info "The old panel setup is backed up in $(backup_dir)"
            ;;
    esac
}

# fish's config: the macOS-style greeting ("Last login: ... on pts/N") and prompt (the git
# branch above "user@host dir % ").
fish_config() {
    if [[ -f /usr/share/cachyos-fish-config/cachyos-config.fish ]]; then
        echo 'source /usr/share/cachyos-fish-config/cachyos-config.fish'
        echo
    fi
    cat <<'EOF'
# overwrite greeting
# potentially disabling fastfetch
function fish_greeting
    set line (last -n 2 -R $USER | sed -n 2p | string replace -ra '\s+' ' ')
    set parts (string split ' ' $line)
    echo "Welcome to CahcyOS"
    echo "Last login: $parts[3..6] on $parts[2]"
end

function fish_prompt
    set -l vcs (fish_vcs_prompt)
    if test -n "$vcs"
        set_color brblack
        echo (string trim $vcs)
        set_color normal
    end
    printf '%s@%s %s %% ' $USER (prompt_hostname) (prompt_pwd)
end
EOF
}

# Konsole's toolbars ("New Tab", "Split View", ... and the session toolbar), hidden. KXmlGui no
# longer reads "[Toolbar ...] Hidden" from konsolerc: the toolbars show or hide as the window's
# saved State (Qt's QMainWindow::saveState) in konsolestaterc says. This one has both toolbars
# and the Quick Commands and SSH Manager panels hidden.
KONSOLE_TOOLBARS=(mainToolBar sessionToolbar)
KONSOLE_STATERC="${XDG_STATE_HOME:-$HOME/.local/state}/konsolestaterc"
KONSOLE_STATE=AAAA/wAAAAD9AAAAAQAAAAAAAAAAAAAAAPwCAAAAAvsAAAAiAFEAdQBpAGMAawBDAG8AbQBtAGEAbgBkAHMARABvAGMAawAAAAAA/////wAAAXsA////+wAAABwAUwBTAEgATQBhAG4AYQBnAGUAcgBEAG8AYwBrAAAAAAD/////AAABDQD///8AAAQ5AAACXAAAAAQAAAAEAAAACAAAAAj8AAAAAQAAAAIAAAACAAAAFgBtAGEAaQBuAFQAbwBvAGwAQgBhAHIAAAAAAP////8AAAAAAAAAAAAAABwAcwBlAHMAcwBpAG8AbgBUAG8AbwBsAGIAYQByAAAAAAD/////AAAAAAAAAAA=
# A Konsole window that's open during the install saves its State when it closes, toolbars shown;
# this sets it again once, at the next login.
KONSOLE_ONCE="$CONFIG/autostart/liquidde-konsole-toolbars.desktop"
KONSOLE_ONCE_SH="${XDG_DATA_HOME:-$HOME/.local/share}/liquidde/konsole-toolbars.sh"

# Konsole's look: the "MacOS" profile (dark) and "MacOS Light", each with its color scheme and an
# 8px margin. Konsole switches between them when Plasma goes light or dark (a Konsole too old
# for that keeps MacOS).
KONSOLE_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/konsole"
KONSOLE_FILES=(MacOS.colorscheme MacOSLight.colorscheme MacOS.profile "MacOS Light.profile")

# Each color as Section=r,g,b: background, foreground and the 8 ANSI colors (normal, faint, intense).
# The backgrounds are macOS Terminal's: #1E1E1E in dark mode, white in light mode.
MACOS_DARK=(
    Background=30,30,30 BackgroundFaint=30,30,30 BackgroundIntense=30,30,30
    Foreground=255,255,255 ForegroundFaint=255,255,255 ForegroundIntense=255,255,255
    Color0=87,109,132 Color0Faint=65,80,98 Color0Intense=132,162,191
    Color1=164,60,60 Color1Faint=113,58,56 Color1Intense=232,109,97
    Color2=85,168,97 Color2Faint=77,116,81 Color2Intense=107,218,122
    Color3=189,169,117 Color3Faint=130,116,81 Color3Intense=250,229,152
    Color4=103,154,182 Color4Faint=66,101,118 Color4Intense=115,191,245
    Color5=172,126,191 Color5Faint=96,70,107 Color5Intense=215,157,247
    Color6=128,195,200 Color6Faint=78,119,122 Color6Intense=153,240,240
    Color7=183,189,206 Color7Faint=111,114,125 Color7Intense=227,235,253
)
# The same colors made darker, so they read on a white background.
MACOS_LIGHT=(
    Background=255,255,255 BackgroundFaint=255,255,255 BackgroundIntense=255,255,255
    Foreground=29,29,31 ForegroundFaint=110,110,115 ForegroundIntense=0,0,0
    Color0=59,66,82 Color0Faint=120,128,140 Color0Intense=102,112,128
    Color1=192,57,43 Color1Faint=214,140,132 Color1Intense=224,82,67
    Color2=40,134,58 Color2Faint=128,176,136 Color2Intense=52,168,77
    Color3=166,120,8 Color3Faint=196,170,110 Color3Intense=200,150,20
    Color4=30,100,180 Color4Faint=120,160,205 Color4Intense=0,122,255
    Color5=142,68,173 Color5Faint=185,145,205 Color5Intense=175,82,222
    Color6=22,130,140 Color6Faint=120,175,180 Color6Intense=30,160,175
    Color7=160,165,175 Color7Faint=200,203,210 Color7Intense=214,218,226
)

# konsole_scheme DESCRIPTION Section=r,g,b...: a Konsole .colorscheme, opaque like macOS Terminal.
konsole_scheme() {
    local kv
    for kv in "${@:2}"; do printf '[%s]\nColor=%s\n\n' "${kv%%=*}" "${kv#*=}"; done
    printf '[General]\nAnchor=0.5,0.5\nBlur=false\nColorRandomization=false\nDescription=%s\n' "$1"
    printf 'FillStyle=Tile\nOpacity=1\nWallpaper=\nWallpaperFlipType=NoFlip\nWallpaperOpacity=1\n'
}

# konsole_profile NAME SCHEME: a Konsole .profile.
konsole_profile() {
    printf '[Appearance]\nColorScheme=%s\n\n' "$2"
    printf '[General]\nName=%s\nParent=FALLBACK/\nTerminalCenter=false\nTerminalMargin=8\n' "$1"
}

konsolerc() { # konsolerc GROUP KEY [VALUE]: reads KEY, or writes VALUE
    if (( $# == 2 )); then kreadconfig6 --file konsolerc --group "$1" --key "$2" 2>/dev/null || true
    else kwriteconfig6 --file konsolerc --group "$1" --key "$2" "$3"; fi
}

setup_konsole() {
    mkdir -p "$KONSOLE_DATA"
    konsole_scheme "MacOS" "${MACOS_DARK[@]}" >"$KONSOLE_DATA/MacOS.colorscheme"
    konsole_scheme "MacOS Light" "${MACOS_LIGHT[@]}" >"$KONSOLE_DATA/MacOSLight.colorscheme"
    konsole_profile "MacOS" MacOS >"$KONSOLE_DATA/MacOS.profile"
    konsole_profile "MacOS Light" MacOSLight >"$KONSOLE_DATA/MacOS Light.profile"

    # Remember the default profile it had, for --uninstall.
    local cur; cur="$(konsolerc "Desktop Entry" DefaultProfile)"
    if [[ -n $cur && $cur != MacOS.profile && -z $(konsolerc LiquidDE PreviousDefaultProfile) ]]; then
        konsolerc LiquidDE PreviousDefaultProfile "$cur"
    fi
    konsolerc "Desktop Entry" DefaultProfile MacOS.profile
    konsolerc LightDarkTheme SyncProfileWithSystemTheme true
    konsolerc LightDarkTheme LightThemeProfile "MacOS Light"
    konsolerc LightDarkTheme DarkThemeProfile MacOS
    ok "Konsole uses the MacOS profile, and MacOS Light when Plasma is light"

    local tb
    for tb in "${KONSOLE_TOOLBARS[@]}"; do   # what earlier versions of this script set
        kwriteconfig6 --file konsolerc --group MainWindow --group "Toolbar $tb" --key Hidden --delete 2>/dev/null || true
    done
    mkdir -p "${KONSOLE_STATERC%/*}"
    kwriteconfig6 --file "$KONSOLE_STATERC" --group MainWindow --key State "$KONSOLE_STATE"
    if pgrep -x konsole >/dev/null; then
        mkdir -p "${KONSOLE_ONCE%/*}" "${KONSOLE_ONCE_SH%/*}"
        printf '#!/bin/sh\n# From LiquidDE'"'"'s install.sh: hides Konsole'"'"'s toolbars, then removes itself.\n' >"$KONSOLE_ONCE_SH"
        printf 'kwriteconfig6 --file %q --group MainWindow --key State %q\nrm -f %q "$0"\n' \
            "$KONSOLE_STATERC" "$KONSOLE_STATE" "$KONSOLE_ONCE" >>"$KONSOLE_ONCE_SH"
        printf '[Desktop Entry]\nType=Application\nName=LiquidDE Konsole toolbars\nExec=sh "%s"\nNoDisplay=true\nX-KDE-autostart-phase=1\n' \
            "$KONSOLE_ONCE_SH" >"$KONSOLE_ONCE"
        ok "Konsole's toolbars are hidden (Konsole is open: from your next login)"
    else
        ok "Konsole's toolbars are hidden"
    fi
}

uninstall_konsole() {
    local f prev
    for f in "${KONSOLE_FILES[@]}"; do rm -f -- "$KONSOLE_DATA/$f"; done
    prev="$(konsolerc LiquidDE PreviousDefaultProfile)"
    if [[ -n $prev ]]; then
        konsolerc "Desktop Entry" DefaultProfile "$prev"
    elif [[ $(konsolerc "Desktop Entry" DefaultProfile) == MacOS.profile ]]; then
        kwriteconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile --delete 2>/dev/null || true
    fi
    kwriteconfig6 --file konsolerc --group LiquidDE --key PreviousDefaultProfile --delete 2>/dev/null || true
    for f in SyncProfileWithSystemTheme LightThemeProfile DarkThemeProfile; do
        kwriteconfig6 --file konsolerc --group LightDarkTheme --key "$f" --delete 2>/dev/null || true
    done
    ok "Removed the MacOS Konsole profiles${prev:+ (default profile is $prev again)}"
    for f in "${KONSOLE_TOOLBARS[@]}"; do
        kwriteconfig6 --file konsolerc --group MainWindow --group "Toolbar $f" --key Hidden --delete 2>/dev/null || true
    done
    rm -f -- "$KONSOLE_ONCE" "$KONSOLE_ONCE_SH"
    [[ -f $KONSOLE_STATERC ]] && kwriteconfig6 --file "$KONSOLE_STATERC" --group MainWindow --key State --delete 2>/dev/null || true
    ok "Konsole's toolbars are back (new windows)"
}

setup_terminal() {
    local fish; fish="$(command -v fish || true)"
    if [[ -z $fish ]]; then
        warn "fish isn't installed (sudo pacman -S fish), so the shell wasn't set up."
    else
        mkdir -p "${FISH_CONF%/*}"
        if [[ -f $FISH_CONF ]] && cmp -s <(fish_config) "$FISH_CONF"; then
            ok "fish prompt is set up"
        else
            if [[ -f $FISH_CONF ]]; then
                cp -- "$FISH_CONF" "$FISH_CONF.liquidde-bak-$(date +%Y%m%d-%H%M%S)"
                info "Backed up your config.fish next to it (config.fish.liquidde-bak-*)"
            fi
            fish_config >"$FISH_CONF"
            ok "fish prompt is set up ($FISH_CONF)"
        fi
        if [[ "$(getent passwd "$(id -un)" | cut -d: -f7)" == */fish ]]; then
            ok "fish is your shell"
        else
            info "Making fish your shell (chsh asks for your password)"
            if with_tty chsh -s "$fish"; then
                ok "fish is your shell (from your next login)"
            else
                warn "Couldn't change your shell. Run: chsh -s $fish"
            fi
        fi
    fi

    if have konsole || [[ -f $CONFIG/konsolerc ]]; then
        setup_konsole
    fi
}

uninstall_terminal() {
    local bak
    bak="$(ls -1t "$FISH_CONF".liquidde-bak-* 2>/dev/null | head -n 1 || true)"
    if [[ -n $bak ]]; then
        mv -f -- "$bak" "$FISH_CONF" && ok "Restored your earlier config.fish"
    elif [[ -f $FISH_CONF ]] && cmp -s <(fish_config) "$FISH_CONF"; then
        rm -f -- "$FISH_CONF" && ok "Removed the LiquidDE config.fish"
    fi
    uninstall_konsole
    info "Your login shell wasn't changed. To switch back: chsh -s /bin/bash"
}

# ---------------------------------------------------------------- firefox

# macOS-style traffic-light window buttons for Firefox. They go in their own file in the
# profile's chrome folder, which userChrome.css imports, so your own userChrome.css stays as it
# is. The prefs go in user.js, between the two marker lines.
FIREFOX_CSS=liquidde-traffic-lights.css
FIREFOX_IMPORT="@import url(\"$FIREFOX_CSS\"); /* LiquidDE traffic lights */"
FIREFOX_PREFS_BEGIN="// LiquidDE begin: traffic-light window buttons"
FIREFOX_PREFS_END="// LiquidDE end"

firefox_css() {
    cat <<'EOF'
/* Traffic-light window buttons only.
 * Standalone userChrome.css: restyles the title bar buttons (close/minimise/maximise)
 * as macOS-style circles and touches nothing else.
 * Needs toolkit.legacyUserProfileCustomizations.stylesheets = true. */

@media (-moz-platform: linux) {
  .titlebar-buttonbox {
    display: flex !important;
    flex-direction: row !important;
    align-items: center !important;
    gap: 9px !important;
    padding: 0 !important;
  }

  /* breathing room around the button group (tweak these two numbers) */
  .titlebar-buttonbox-container {
    padding-inline: 12px 10px !important;
    align-items: center !important;
  }

  /* red, yellow, green order */
  .titlebar-close { order: 1 !important; }
  .titlebar-min { order: 2 !important; }
  .titlebar-max, .titlebar-restore { order: 3 !important; }

  /* Each button is a glossy disc, like the Liquid Glass window decoration: a fill that
   * brightens towards the bottom, a thin rim that is darkest on the sides and fades out at
   * the bottom, and a soft glow underneath. The colours come from these variables. */
  .titlebar-close {
    --ldtl-fill: #fd6f6b, #f77368 45%, #f2827a 85%;
    --ldtl-rim: #d9605f, #b83a38 22%, #a32a27 60%, #c0504c 80%, #cc6d68;
    --ldtl-glow: rgba(255, 59, 48, .24);
  }
  .titlebar-min {
    --ldtl-fill: #fdbd2c, #fec432 45%, #fdd142 85%;
    --ldtl-rim: #dba640, #b98420 22%, #996707 60%, #b8891e 80%, #d4ad45;
    --ldtl-glow: rgba(255, 170, 0, .24);
  }
  .titlebar-max, .titlebar-restore {
    --ldtl-fill: #69cf39, #78d24c 45%, #95d872 85%;
    --ldtl-rim: #63b343, #52983a 22%, #4b9325 60%, #5e9e3e 80%, #7cbc62;
    --ldtl-glow: rgba(52, 192, 48, .24);
  }
  /* inactive window: grey discs, in colour again while hovered */
  :root:-moz-window-inactive .titlebar-button:not(:hover) {
    --ldtl-fill: light-dark(#d2d2d6, #575761), light-dark(#d6d6da, #5a5a64) 45%,
                 light-dark(#dedee2, #62626c) 85%;
    --ldtl-rim: light-dark(#c6c6cb, #4c4c55), light-dark(#b8b8be, #43434c) 22%,
                light-dark(#b0b0b6, #3e3e46) 60%, light-dark(#c2c2c7, #494952) 80%,
                light-dark(#d6d6da, #5e5e68);
    --ldtl-glow: light-dark(rgba(142, 142, 150, .16), rgba(0, 0, 0, .24));
  }
  /* pressed: a darker shade over the disc */
  .titlebar-button:hover:active { --ldtl-shade: rgba(0, 0, 0, .2); }

  .titlebar-button {
    appearance: none !important;
    -moz-appearance: none !important;
    list-style-image: none !important;
    background: linear-gradient(var(--ldtl-shade, transparent), var(--ldtl-shade, transparent)) border-box,
                linear-gradient(to bottom, var(--ldtl-fill)) padding-box,
                linear-gradient(to bottom, var(--ldtl-rim)) border-box !important;
    border: 0.75px solid transparent !important;
    outline: none !important;
    box-shadow: 0 1.2px 2px var(--ldtl-glow) !important;
    filter: none !important;
    width: 14px !important;
    height: 14px !important;
    min-width: 14px !important;
    min-height: 14px !important;
    margin: 0 !important;
    padding: 0 !important;
    border-radius: 50% !important;
    position: relative !important;
    opacity: 1 !important;
  }

  /* hide Firefox's own icon image */
  .titlebar-button > .toolbarbutton-icon,
  .titlebar-button > image {
    display: none !important;
  }

  /* glyph appears only on the button being hovered */
  .titlebar-button::before {
    content: "" !important;
    position: absolute !important;
    inset: 0 !important;
    background-size: 9px !important;
    background-repeat: no-repeat !important;
    background-position: center !important;
    opacity: 0 !important;
    transition: opacity .15s ease !important;
  }
  .titlebar-button:hover::before { opacity: 1 !important; }

  .titlebar-close::before { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 8 8'%3E%3Cpath d='M1.5 1.5l5 5M6.5 1.5l-5 5' stroke='%23860209' stroke-width='1.3' stroke-linecap='round'/%3E%3C/svg%3E") !important; }
  .titlebar-min::before { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 8 2'%3E%3Cpath d='M1 1h6' stroke='%23784800' stroke-width='1.3' stroke-linecap='round'/%3E%3C/svg%3E") !important; }
  .titlebar-max::before, .titlebar-restore::before { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 8 8'%3E%3Cpath d='M4 1.5v5M1.5 4h5' stroke='%23006500' stroke-width='1.3' stroke-linecap='round'/%3E%3C/svg%3E") !important; }
}
EOF
}

firefox_prefs() {
    cat <<EOF
$FIREFOX_PREFS_BEGIN
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("browser.tabs.inTitlebar", 1);
$FIREFOX_PREFS_END
EOF
}

# Prints the folder of each profile Firefox opens by default (native, Flatpak and Snap):
# the Default= of its [Install...] sections, or else the profile marked Default=1.
firefox_profiles() {
    local root p
    for root in "$CONFIG/mozilla/firefox" "$HOME/.mozilla/firefox" \
                "$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox" \
                "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox" \
                "$HOME/snap/firefox/common/.mozilla/firefox"; do
        [[ -f $root/profiles.ini ]] || continue
        while IFS= read -r p; do
            [[ -n $p ]] || continue
            [[ $p == /* ]] || p="$root/$p"
            [[ -d $p ]] && printf '%s\n' "$p"
        done < <(awk '
            /^\[/ { sec = $0; next }
            { k = substr($0, 1, index($0, "=") - 1); v = substr($0, index($0, "=") + 1) }
            sec ~ /^\[Install/ && k == "Default" { inst[v] = 1 }
            sec ~ /^\[Profile/ && k == "Path" { path[sec] = v }
            sec ~ /^\[Profile/ && k == "Default" && v == "1" { def[sec] = 1 }
            END { n = 0; for (p in inst) { print p; n++ }; if (!n) for (s in def) print path[s] }
        ' "$root/profiles.ini" | sort -u)
    done
}

# Drops the LiquidDE block from a profile's user.js (and the file, if that leaves it empty).
firefox_drop_prefs() {
    local js="$1/user.js"
    [[ -f $js ]] || return 0
    local rest
    rest="$(awk -v b="$FIREFOX_PREFS_BEGIN" -v e="$FIREFOX_PREFS_END" '
        $0 == b { skip = 1; next }  skip && $0 == e { skip = 0; next }  !skip' "$js")"
    if [[ -z ${rest//[$'\n\t ']/} ]]; then rm -f -- "$js"; else printf '%s\n' "$rest" >"$js"; fi
}

setup_firefox() {
    local -a profiles
    mapfile -t profiles < <(firefox_profiles)
    if (( ! ${#profiles[@]} )); then
        if have firefox || have firefox-esr; then
            info "Firefox has no profile yet. Start it once, close it, then run: $RERUN --only firefox"
        else
            info "Firefox isn't installed; skipped."
        fi
        return 0
    fi
    local dir chrome uc bak
    for dir in "${profiles[@]}"; do
        chrome="$dir/chrome" uc="$dir/chrome/userChrome.css"
        mkdir -p "$chrome"
        firefox_css >"$chrome/$FIREFOX_CSS"
        if [[ ! -f $uc ]] || cmp -s <(firefox_css) "$uc"; then
            # None yet, or a copy of these same buttons: just the import.
            printf '%s\n' "$FIREFOX_IMPORT" >"$uc"
        elif ! grep -qxF "$FIREFOX_IMPORT" "$uc"; then
            # @import has to come before the other rules, so it goes at the top.
            bak="$uc.liquidde-bak-$(date +%Y%m%d-%H%M%S)"
            cp -- "$uc" "$bak"
            { printf '%s\n' "$FIREFOX_IMPORT"; cat -- "$bak"; } >"$uc"
            info "Added the buttons to your own userChrome.css (backup next to it: userChrome.css.liquidde-bak-*)"
        fi
        firefox_drop_prefs "$dir"
        firefox_prefs >>"$dir/user.js"
        ok "Traffic-light window buttons in Firefox (${dir##*/})"
    done
    if pgrep -x firefox >/dev/null || pgrep -x firefox-bin >/dev/null; then
        info "Restart Firefox to see them."
    fi
}

uninstall_firefox() {
    local -a profiles
    mapfile -t profiles < <(firefox_profiles)
    local dir uc rest
    for dir in "${profiles[@]}"; do
        uc="$dir/chrome/userChrome.css"
        [[ -f $dir/chrome/$FIREFOX_CSS ]] || grep -qsxF "$FIREFOX_IMPORT" "$uc" || continue
        rm -f -- "$dir/chrome/$FIREFOX_CSS"
        if [[ -f $uc ]]; then
            rest="$(grep -vxF "$FIREFOX_IMPORT" "$uc" || true)"
            if [[ -z ${rest//[$'\n\t ']/} ]]; then rm -f -- "$uc"; else printf '%s\n' "$rest" >"$uc"; fi
        fi
        firefox_drop_prefs "$dir"
        ok "Removed the traffic-light buttons from Firefox (${dir##*/})"
    done
    info "Firefox keeps drawing its own title bar; untick it back in Customize Toolbar → Title Bar if you like."
}

# ---------------------------------------------------------------- automatic rebuilds

# The compiled parts are tied to the exact versions they were built against:
#   - KWin only loads effects built for its exact version (the plugin's IID carries it), so a
#     KWin update turns the glass and the rounded corners off until they're rebuilt;
#   - Scouter, Beacon and Liquid Settings use Qt's private API, which can change in any Qt update;
#   - the top bar and the widgets use Plasma libraries without a stable ABI.
# This installs a root helper, liquidde-rebuild, that rebuilds whatever a KWin, Qt or Plasma update
# made stale or broke, from the sources in $SRC_DIR. A pacman hook runs it right after such an
# update, a systemd service at boot (before the login screen) catches anything that was missed,
# and at login it shows a notification if something still needs rebuilding.

REBUILD_BIN=/usr/local/bin/liquidde-rebuild
REBUILD_CONF=/etc/liquidde/rebuild.conf
REBUILD_UNIT=/etc/systemd/system/liquidde-rebuild.service
REBUILD_HOOK=/etc/pacman.d/hooks/90-liquidde-rebuild.hook
REBUILD_AUTOSTART=/etc/xdg/autostart/liquidde-rebuild-check.desktop
REBUILD_STATE=/var/lib/liquidde
# Files of the earlier version, which only covered the two effects.
OLD_REBUILD_FILES=(/usr/local/bin/liquidde-rebuild-effects /etc/liquidde/effects.conf
                   /etc/systemd/system/liquidde-effects.service
                   /etc/pacman.d/hooks/90-liquidde-effects.hook /var/lib/liquidde/effects.stamp)

# What each compiled part has to be rebuilt for, in build order (widgets use Liquid Settings'
# library, so they come after it). TideDrop only uses stable APIs: it's rebuilt only if a library
# it needs is gone.
COMPILED_PARTS=(dock corners scouter tidedrop beacon settings widgets)
declare -A REBUILD_ON=(
    [dock]="kwin qt plasma"
    [corners]="kwin qt"
    [scouter]="qt"
    [tidedrop]=""
    [beacon]="qt"
    [settings]="qt"
    [widgets]="qt plasma"
)
BUILT=()   # parts built in this run (build_and_install adds to it)

# sudo_write MODE FILE: writes stdin to FILE as root.
sudo_write() {
    sudo mkdir -p "$(dirname "$2")"
    sudo tee "$2" >/dev/null
    sudo chmod "$1" "$2"
}

rebuild_helper() {
    cat <<'EOF'
#!/usr/bin/env bash
# liquidde-rebuild: rebuilds the LiquidDE parts that a KWin, Qt or Plasma update made stale or broke.
# Installed by LiquidDE's install.sh. A pacman hook runs it after those updates, and
# liquidde-rebuild.service at boot. Sources are built as their owner and installed as root.
#
#   sudo liquidde-rebuild                    rebuild what's stale or broken
#   sudo liquidde-rebuild --force [PART...]  rebuild every part (or these) now
#   sudo liquidde-rebuild --mark-current PART...
#                                            record PARTs as built for what's installed now
#   liquidde-rebuild --status                show each part's state
#   liquidde-rebuild --notify                notify if something needs rebuilding (runs at login)
#
# A part is rebuilt when KWin, Qt or Plasma (whichever it depends on) changed since it was built,
# when one of its KWin effects was built for another KWin version, or when a library it links
# against is gone. Logs: journalctl -t liquidde-rebuild (and -u liquidde-rebuild).
set -uo pipefail

CONF=/etc/liquidde/rebuild.conf
STATE=/var/lib/liquidde
TAG=liquidde-rebuild

mode="${1:-check}"
(( $# )) && shift
case "$mode" in
    check|--force|--mark-current|--status|--notify) ;;
    *) sed -n '6,11s/^# //p' "$0" >&2; exit 2 ;;
esac
if [[ ! -r $CONF ]]; then
    [[ $mode == --notify ]] || echo "$CONF is missing; nothing to rebuild."
    exit 0
fi
OWNER="" PARTS=()
# shellcheck source=/dev/null
source "$CONF"   # OWNER, and PARTS=("name|source dir|depends on" ...)

say() { # to the terminal or the service's journal, and to the journal when run from pacman
    echo "$*"
    [[ -n ${INVOCATION_ID:-} ]] || logger -t "$TAG" -- "$*" 2>/dev/null || true
}

# The version a CMake package was installed with, from its <Name>ConfigVersion*.cmake file.
cmake_version() {
    local f
    for f in /usr/lib*/cmake/"$1"/"$1"ConfigVersion*.cmake /usr/lib/*/cmake/"$1"/"$1"ConfigVersion*.cmake; do
        [[ -f $f ]] || continue
        grep -ho 'set(PACKAGE_VERSION "[^"]*")' "$f" | head -n 1 | cut -d'"' -f2
        return
    done
}
# The KWin version an effect plugin was built for: KWin refuses it unless its IID,
# org.kde.kwin.EffectPluginFactory<version>, matches its own version.
effect_built_for() {
    grep -aoE 'org\.kde\.kwin\.EffectPluginFactory[0-9]+(\.[0-9]+)*' "$1" 2>/dev/null |
        head -n 1 | sed 's/^org\.kde\.kwin\.EffectPluginFactory//'
}

# The version KWin expects in an effect's IID. libkwin compares against that string itself, so
# read it from there (falling back to the version KWin's CMake files give).
kwin_plugin_version() {
    local lib v
    for lib in /usr/lib*/libkwin.so.6* /usr/lib/*/libkwin.so.6*; do
        [[ -f $lib ]] || continue
        v="$(effect_built_for "$lib")"
        [[ -n $v ]] && { echo "$v"; return; }
    done
    cmake_version KWin
}
declare -A VER=(
    [kwin]="$(kwin_plugin_version)"
    [qt]="$(cmake_version Qt6Core)/$(cmake_version Qt6Qml)"
    [plasma]="$(cmake_version Plasma)"
)
key_for() { local d out=""; for d in $1; do out+="$d=${VER[$d]:-?} "; done; printf '%s' "${out% }"; }

# why_broken DIR: prints why something the part installed can't work any more, if it can't.
why_broken() {
    local manifest="$1/build/install_manifest.txt" f v lib
    [[ -r $manifest ]] || return 0
    while IFS= read -r f || [[ -n $f ]]; do
        [[ -e $f ]] || { echo "$f is missing"; return; }
        case "$f" in
            */kwin/effects/plugins/*.so)
                v="$(effect_built_for "$f")"
                if [[ -n $v && -n ${VER[kwin]} && $v != "${VER[kwin]}" ]]; then
                    echo "${f##*/} was built for KWin $v, but KWin is ${VER[kwin]}"; return
                fi ;;
        esac
        case "$f" in
            *.so|*.so.*|*/bin/*)
                lib="$(ldd "$f" 2>/dev/null | awk '/not found/ {print $1; exit}')"
                [[ -z $lib ]] || { echo "${f##*/} needs $lib, which is gone"; return; } ;;
        esac
    done <"$manifest"
}

# Runs a command in the owner's desktop session, if they're logged in.
in_session() {
    local uid; uid="$(id -u "$OWNER" 2>/dev/null)" || return 1
    [[ -S /run/user/$uid/bus ]] || return 1
    if (( EUID == 0 )); then
        runuser -u "$OWNER" -- env DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
            XDG_RUNTIME_DIR="/run/user/$uid" "$@"
    else
        "$@"
    fi
}
notify() { # notify ICON TITLE BODY
    command -v gdbus >/dev/null || return 0
    in_session gdbus call --session --dest org.freedesktop.Notifications \
        --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify \
        LiquidDE 0 "$1" "$2" "$3" '[]' '{}' 0 >/dev/null 2>&1 || true
}

# KWin effects outside every part's manifest, built for another KWin and not from a package:
# built by hand, so this can't rebuild them, only say so.
untracked_stale_effects() {
    local f real v tracked=() seen=" "
    # Compare real paths: /usr/lib64 is a link to /usr/lib on Arch.
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r _ dir _ <<<"$entry"
        [[ -r $dir/build/install_manifest.txt ]] || continue
        while IFS= read -r f || [[ -n $f ]]; do tracked+=("$(readlink -f -- "$f" 2>/dev/null || echo "$f")"); done \
            <"$dir/build/install_manifest.txt"
    done
    for f in /usr/lib*/qt6/plugins/kwin/effects/plugins/*.so /usr/local/lib*/qt6/plugins/kwin/effects/plugins/*.so; do
        [[ -f $f ]] || continue
        real="$(readlink -f -- "$f")"
        [[ $seen == *" $real "* ]] && continue
        seen+="$real "
        [[ " ${tracked[*]} " == *" $real "* ]] && continue
        pacman -Qoq "$real" >/dev/null 2>&1 && continue
        v="$(effect_built_for "$real")"
        [[ -n $v && -n ${VER[kwin]} && $v != "${VER[kwin]}" ]] &&
            echo "$real: built by hand for KWin $v, not by the installer (delete it, or rebuild it from its own source)"
    done
}

# ---- --status and --notify don't need root

if [[ $mode == --status ]]; then
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r name dir deps <<<"$entry"
        if [[ ! -r $dir/build/install_manifest.txt ]]; then printf '%-10s not installed\n' "$name"; continue; fi
        broken="$(why_broken "$dir")"
        built="$(cat "$STATE/stamps/$name" 2>/dev/null || echo unknown)"
        if [[ -n $broken ]]; then state="BROKEN: $broken"
        elif [[ $built != "$(key_for "$deps")" ]]; then state="stale: built for [$built], now [$(key_for "$deps")]"
        else state="ok${deps:+ [$built]}"; fi
        printf '%-10s %s\n' "$name" "$state"
    done
    untracked_stale_effects | sed 's/^/untracked  /'
    [[ -f $STATE/failed ]] && { echo; echo "Last rebuild failed:"; sed 's/^/  /' "$STATE/failed"; }
    exit 0
fi

if [[ $mode == --notify ]]; then
    problems=()
    [[ -f $STATE/failed ]] && mapfile -t problems <"$STATE/failed"
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r name dir _ <<<"$entry"
        broken="$(why_broken "$dir")"
        [[ -n $broken ]] && problems+=("$name: $broken")
    done
    mapfile -t -O "${#problems[@]}" problems < <(untracked_stale_effects)
    (( ${#problems[@]} )) || exit 0
    notify dialog-warning "LiquidDE needs a rebuild" \
        "Needs rebuilding: $(printf '%s\n' "${problems[@]%%:*}" | sort -u | paste -sd, | sed 's/,/, /g').
Run: sudo liquidde-rebuild (details: liquidde-rebuild --status)"
    exit 0
fi

# ---- everything else does

(( EUID == 0 )) || { echo "run it as root: sudo $0 $mode $*" >&2; exit 1; }
mkdir -p "$STATE/stamps"

if [[ $mode == --mark-current ]]; then
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r name _ deps <<<"$entry"
        [[ " $* " == *" $name "* ]] && key_for "$deps" >"$STATE/stamps/$name"
    done
    exit 0
fi

exec 9>/run/liquidde-rebuild.lock
flock 9

home="$(getent passwd "$OWNER" | cut -d: -f6)"
as_owner() { runuser -u "$OWNER" -- env HOME="$home" "$@"; }
build() {
    as_owner cmake -S "$1" -B "$1/build" >>"$1/build.log" 2>&1 &&
        as_owner cmake --build "$1/build" --clean-first >>"$1/build.log" 2>&1   # see install.sh
}
rebuild() {
    local dir="$1" name="$2"
    as_owner sh -c ': >"$1"' sh "$dir/build.log"
    if ! build "$dir"; then
        # A new KWin or Qt sometimes needs newer source; try the latest once.
        say "  $name: build failed, updating the source and trying again"
        as_owner git -C "$dir" pull --ff-only --quiet >>"$dir/build.log" 2>&1 && build "$dir" || return 1
    fi
    cmake --install "$dir/build" >>"$dir/build.log" 2>&1
}

failed=() rebuilt=() effects=()
for entry in "${PARTS[@]}"; do
    IFS='|' read -r name dir deps <<<"$entry"
    [[ -r $dir/build/install_manifest.txt ]] || continue   # not installed
    key="$(key_for "$deps")" stamp="$STATE/stamps/$name"
    if [[ $mode == --force ]] && { (( $# == 0 )) || [[ " $* " == *" $name "* ]]; }; then
        why="asked to"
    elif why="$(why_broken "$dir")"; [[ -n $why ]]; then
        :
    elif [[ ! -f $stamp ]]; then
        echo "$key" >"$stamp"   # built before this kept track, and it still works
        continue
    elif [[ $(<"$stamp") != "$key" ]]; then
        why="built for [$(<"$stamp")], now [$key]"
    else
        continue
    fi

    say "Rebuilding $name: $why"
    if rebuild "$dir" "$name" && [[ -z $(why_broken "$dir") ]]; then
        echo "$key" >"$stamp"
        rebuilt+=("$name")
        while IFS= read -r f || [[ -n $f ]]; do
            [[ $f == */kwin/effects/plugins/*.so ]] && effects+=("$(basename "$f" .so)")
        done <"$dir/build/install_manifest.txt"
        say "  $name: rebuilt"
    else
        failed+=("$name: rebuild failed, see $dir/build.log")
        say "  $name: FAILED, see $dir/build.log"
        tail -n 15 "$dir/build.log" | sed 's/^/    /'
    fi
done

mapfile -t -O "${#failed[@]}" failed < <(untracked_stale_effects)

if (( ${#failed[@]} )); then
    printf '%s\n' "${failed[@]}" >"$STATE/failed"
    say "Not everything could be rebuilt: $(printf '%s; ' "${failed[@]}" | sed 's/; $//')"
    notify dialog-warning "LiquidDE couldn't rebuild everything" \
        "Not rebuilt: $(printf '%s, ' "${failed[@]%%:*}" | sed 's/, $//').
Details: journalctl -t liquidde-rebuild"
    exit 1
fi
rm -f "$STATE/failed"
(( ${#rebuilt[@]} )) || { echo "LiquidDE is up to date."; exit 0; }

# Load the rebuilt effects into a running KWin that's already the new version. An older KWin
# refuses them, and keeps the ones it has loaded: they come back at the next login.
for e in "${effects[@]}"; do
    in_session gdbus call --session --dest org.kde.KWin --object-path /Effects \
        --method org.kde.kwin.Effects.isEffectLoaded "$e" 2>/dev/null | grep -q true && continue
    in_session gdbus call --session --dest org.kde.KWin --object-path /Effects \
        --method org.kde.kwin.Effects.loadEffect "$e" >/dev/null 2>&1 || true
done
say "Rebuilt: ${rebuilt[*]}. Log out and back in to use the new versions."
notify system-software-update "LiquidDE rebuilt" \
    "Rebuilt ${rebuilt[*]} for the updated system. Log out and back in to use them."
EOF
}

rebuild_service() {
    cat <<EOF
[Unit]
Description=Rebuild LiquidDE parts after a KWin, Qt or Plasma update
# Before the login screen, so everything works at login. It only builds what's stale or broken
# (normally the pacman hook has done that already), otherwise it's done in a moment.
Before=display-manager.service
After=local-fs.target

[Service]
Type=oneshot
ExecStart=$REBUILD_BIN
TimeoutStartSec=45min

[Install]
WantedBy=multi-user.target
EOF
}

rebuild_hook() {
    cat <<EOF
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = kwin
Target = qt6-base
Target = qt6-declarative
Target = libplasma
Target = plasma-workspace

[Action]
Description = Rebuilding LiquidDE for the updated KWin/Qt/Plasma...
When = PostTransaction
Exec = $REBUILD_BIN
EOF
}

rebuild_autostart() {
    cat <<EOF
[Desktop Entry]
Type=Application
Name=LiquidDE rebuild check
Comment=Shows a notification if a LiquidDE part needs rebuilding after a system update
Exec=$REBUILD_BIN --notify
NoDisplay=true
OnlyShowIn=KDE;
X-KDE-autostart-phase=2
EOF
}

# The compiled parts that are installed (their build has an install manifest), in build order.
installed_compiled_parts() {
    local p
    for p in "${COMPILED_PARTS[@]}"; do
        [[ -f "$(srcdir "$p")/build/install_manifest.txt" ]] && printf '%s\n' "$p"
    done
    return 0
}

remove_old_rebuild_files() {
    local f found=0
    for f in "${OLD_REBUILD_FILES[@]}"; do [[ -e $f ]] && found=1; done
    (( found )) || return 0
    if have systemctl; then sudo systemctl disable --quiet liquidde-effects.service 2>/dev/null || true; fi
    sudo rm -f "${OLD_REBUILD_FILES[@]}"
}

# Sets up, updates or removes the automatic rebuilds to match the compiled parts that are
# installed, then repairs anything already stale or broken (an install from before this kept
# track, or one rebuilt by hand that the last KWin update broke).
sync_auto_rebuild() {
    local -a parts
    mapfile -t parts < <(installed_compiled_parts)
    remove_old_rebuild_files

    if (( ${#parts[@]} == 0 )); then
        [[ -e $REBUILD_CONF || -e $REBUILD_BIN ]] || return 0
        if have systemctl; then sudo systemctl disable --quiet liquidde-rebuild.service 2>/dev/null || true; fi
        sudo rm -f "$REBUILD_BIN" "$REBUILD_CONF" "$REBUILD_UNIT" "$REBUILD_HOOK" "$REBUILD_AUTOSTART"
        sudo rm -rf "$REBUILD_STATE"
        sudo rmdir "${REBUILD_CONF%/*}" 2>/dev/null || true
        have systemctl && sudo systemctl daemon-reload
        ok "Removed the automatic rebuilds"
        return 0
    fi

    if [[ ! -e $REBUILD_CONF ]]; then
        [[ ${1:-} == --no-repair ]] && return 0
        (( AUTO_REBUILD )) || { info "Automatic rebuilds are off (--no-auto-rebuild)."; return 0; }
        info "KWin only loads effects built for its exact version, and the apps use Qt and Plasma"
        info "interfaces that change between versions. After a KWin, Qt or Plasma update, the glass,"
        info "the rounded corners or an app stop working until they're rebuilt."
        ask "Rebuild them automatically after those updates?" y || {
            info "OK. After such an update, run this again, or: $RERUN --only ${parts[*]// /,}"
            return 0
        }
    fi

    local p
    {
        echo "# Written by LiquidDE's install.sh; read by $REBUILD_BIN."
        printf 'OWNER=%q\n' "$(id -un)"
        echo 'PARTS=('
        for p in "${parts[@]}"; do printf '    %q\n' "$p|$(srcdir "$p")|${REBUILD_ON[$p]}"; done
        echo ')'
    } | sudo_write 644 "$REBUILD_CONF"
    rebuild_helper | sudo_write 755 "$REBUILD_BIN"
    rebuild_autostart | sudo_write 644 "$REBUILD_AUTOSTART"
    rebuild_hook | sudo_write 644 "$REBUILD_HOOK"
    ok "Rebuilt right after pacman updates KWin, Qt or Plasma"
    if have systemctl; then
        rebuild_service | sudo_write 644 "$REBUILD_UNIT"
        sudo systemctl daemon-reload
        sudo systemctl enable --quiet liquidde-rebuild.service
        ok "Checked again at boot, and you get a notification if something still needs a rebuild"
    fi

    # What this run built is up to date; the helper checks the rest and repairs what's broken
    # (not when uninstalling: then it only updates the list).
    [[ ${1:-} == --no-repair ]] && return 0
    (( ${#BUILT[@]} )) && sudo "$REBUILD_BIN" --mark-current "${BUILT[@]}"
    sudo "$REBUILD_BIN" | sed 's/^/    /' || warn "Not everything could be rebuilt; see: liquidde-rebuild --status"
}

# ---------------------------------------------------------------- main

# Everything runs from main, called on the last line: when the script is piped into bash,
# bash has then read all of it before any command starts.
main() {
printf '%sLiquidDE%s %s- Liquid Glass, without the ass%s\n' "$B" "$R" "$DIM" "$R"

if (( UNINSTALL )); then
    for p in "${PARTS[@]}"; do uninstall_part "$p"; done
    step "Automatic rebuilds"
    sync_auto_rebuild --no-repair
    printf '\nDone. The sources are still in %s; delete that folder if you like.\n' "$SRC_DIR"
    exit 0
fi

step "Checking the system"
preflight
info "Installing: $(for p in "${PARTS[@]}"; do printf '%s; ' "${NAME[$p]}"; done | sed 's/; $//')"
info "Sources go to $SRC_DIR"
ask "Go ahead?" y || exit 0

install_deps
install_yay

for p in "${PARTS[@]}"; do
    step "${NAME[$p]}"
    case "$p" in
        dock) install_dock ;;
        corners) install_corners ;;
        scouter|settings) install_app "$p" ;;
        widgets) install_widgets ;;
        tidedrop) install_tidedrop ;;
        beacon) install_beacon ;;
        theme) install_theme ;;
        terminal) setup_terminal ;;
        firefox) setup_firefox ;;
    esac
done

# Every run, whatever parts were picked: tracks all installed compiled parts and repairs any that
# an update broke since they were built.
step "Automatic rebuilds"
sync_auto_rebuild

if wants scouter; then
    step "Default file manager"
    setup_file_manager
fi
if wants dock; then
    step "Dock"
    setup_dock
    step "Glass"
    setup_glass
    step "Panels"
    setup_panels
fi

step "Done"
if [[ -e $REBUILD_CONF ]]; then
    info "Everything rebuilds itself after KWin, Qt and Plasma updates. To check or rebuild by hand:"
    info "    liquidde-rebuild --status        sudo liquidde-rebuild --force [dock ...]"
    echo
fi
wants scouter && info "Scouter is in your app menu (or run: scouter)."
wants tidedrop && info "TideDrop: set it up in Liquid Settings → TideDrop, or from its icon in the top bar."
wants beacon && info "Beacon: press Meta+Space to search. Change the shortcut and its animations in Liquid Settings → Beacon."
wants settings && info "Liquid Settings is in your app menu (or run: liquid-settings)."
wants widgets && info "Calendar widget: Liquid Settings → Widgets → Calendar → Add, and link Google in Internet Accounts."
info "To update later, run this again: ${RERUN% -s --}"
echo
if ask "Reboot now so everything starts fresh?" n; then
    info "Rebooting..."
    systemctl reboot
else
    info "Reboot (or log out and back in) when you're ready, so everything picks up the new look."
fi
}

main
