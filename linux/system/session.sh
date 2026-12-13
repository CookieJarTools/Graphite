#!/usr/bin/env bash
# The person's desktop, started by the login screen (greeter.qml, through greetd, which has
# already read the system's profile): Hyprland, with its start-up messages kept off the text
# console, so nothing but the desktop shows. Its own log is in $XDG_RUNTIME_DIR/hypr as always.
# Before it, what makes apps open quickly and at all:
#   - folders apps from Flathub appear in, made now so the launcher watches them from the start;
#   - which helpers answer apps' requests (file pickers, settings): without this, GTK apps such
#     as Files can wait out a timeout before their window shows;
#   - with NVIDIA's driver: apps from Flathub get the part that matches it (they don't open
#     without it), and WebKit apps (the Modrinth App) skip a way of drawing that NVIDIA lacks;
#   - a keyring for apps' saved sign-ins (Unity Hub, VS Code), as Windows' Credential Manager:
#     without one they sign out whenever they close. It has no password of its own, so it opens
#     whether the person signed in with the PIN or the password, and never asks: it's locked
#     with a key kept beside it and opened here (keyring-open.py), since a keyring with no
#     password at all is kept as plain text that gnome-keyring can break. Chromium and Electron
#     apps (Claude, VS Code, Chrome) don't know this desktop and so don't use it, keeping no
#     sign-in at all: they're told to, in the flags file each one's launcher reads;
mkdir -p "$HOME/.local/share/flatpak/exports/share/applications" "$HOME/.local/share/applications"

keyrings="$HOME/.local/share/keyrings"
if command -v gnome-keyring-daemon >/dev/null && [ ! -e "$keyrings/default" ]; then
    mkdir -p -m 700 "$keyrings"
    [ -e "$keyrings/login.keyring" ] ||
        printf '[keyring]\ndisplay-name=Login\nctime=%s\nmtime=0\nlock-on-idle=false\nlock-after=false\n' "$(date +%s)" > "$keyrings/login.keyring"
    echo login > "$keyrings/default"
fi
command -v gnome-keyring-daemon >/dev/null && python3 "$(dirname "$0")/keyring-open.py"
for app in claude-desktop:claude-desktop code:code chromium:chromium google-chrome-stable:chrome electron:electron; do
    flags="$HOME/.config/${app#*:}-flags.conf"
    command -v "${app%%:*}" >/dev/null && ! grep -qs -- '--password-store' "$flags" &&
        echo "--password-store=gnome-libsecret" >> "$flags"
done

# Files is the file picker: when an app asks for a file to open or a place to save (Flathub
# apps, browsers, Electron apps, and GTK apps told to in hyprland.lua), Files opens to pick it.
# Nautilus answers the portal's FileChooser itself (as GNOME's portal asks it to);
# files/nautilus.portal makes it a portal of its own, so no GNOME portal is needed. GTK's own
# picker stands in should Files not answer.
mkdir -p "$HOME/.local/share/xdg-desktop-portal/portals"
command -v nautilus >/dev/null &&
    ln -sfn "$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)/files/nautilus.portal" "$HOME/.local/share/xdg-desktop-portal/portals/nautilus.portal"
portals="$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"
if [ ! -f "$portals" ]; then
    mkdir -p "$(dirname "$portals")"
    printf '[preferred]\ndefault=hyprland;gtk\norg.freedesktop.impl.portal.Settings=gtk\norg.freedesktop.impl.portal.FileChooser=nautilus;gtk\n' > "$portals"
fi
sed -i 's/^org.freedesktop.impl.portal.FileChooser=gtk$/org.freedesktop.impl.portal.FileChooser=nautilus;gtk/' "$portals"
# The portal starts Files as it starts (asking it what it can pick), and Files, as it starts,
# asks the portal for the light or dark look: each waits on the other until Files gives up 25
# seconds later, and until then no app that asks the portal anything (most of them, as they
# open) shows a window. Files started by the portal reads the look from GNOME's settings
# instead, which is where the portal reads it from anyway.
services="$HOME/.local/share/dbus-1/services"
nautilus_service='[D-BUS Service]
Name=org.gnome.Nautilus
Exec=/usr/bin/env GDK_DEBUG=no-portals ADW_DISABLE_PORTAL=1 /usr/bin/nautilus --gapplication-service'
if command -v nautilus >/dev/null && [ "$(cat "$services/org.gnome.Nautilus.service" 2>/dev/null)" != "$nautilus_service" ]; then
    mkdir -p "$services"
    printf '%s\n' "$nautilus_service" > "$services/org.gnome.Nautilus.service"
    busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig >/dev/null 2>&1
fi

# One document portal only. A second D-Bus session (dbus-run-session, as tests start) would
# start its own on the same folder, $XDG_RUNTIME_DIR/doc, unmounting the session's as it
# starts and its own as it ends: no app from Flathub opens after that, and the ones open lose
# their files. The session's bus starts the portal through systemd (SystemdService) and never
# reads Exec; any other bus does, and is refused. portal-guard.sh puts the folder back should
# it go some other way.
if [ ! -f "$services/org.freedesktop.portal.Documents.service" ]; then
    mkdir -p "$services"
    printf '[D-BUS Service]\nName=org.freedesktop.portal.Documents\nExec=/bin/false\nSystemdService=xdg-document-portal.service\n' > "$services/org.freedesktop.portal.Documents.service"
fi

if [ -e /sys/module/nvidia ] && command -v flatpak >/dev/null; then
    (
        flatpak override --user --env=WEBKIT_DISABLE_DMABUF_RENDERER=1 com.modrinth.ModrinthApp 2>/dev/null
        want="GL.nvidia-$(tr . - < /sys/module/nvidia/version)"
        if flatpak list --app --columns=application 2>/dev/null | grep -q . &&
            ! flatpak list --runtime --columns=application 2>/dev/null | grep -q "$want"; then
            nice flatpak update --user -y --noninteractive >/dev/null 2>&1
        fi
    ) &
fi

exec start-hyprland > /dev/null 2>&1
