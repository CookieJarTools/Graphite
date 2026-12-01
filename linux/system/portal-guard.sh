#!/usr/bin/env bash
# Keeps apps from Flathub able to open. Each one is started with the folder the document
# portal keeps at $XDG_RUNTIME_DIR/doc (the files it was handed through a file picker); a
# second D-Bus session (dbus-run-session, as tests and some AppImages start) brings up its own
# portal on the same folder and takes it away when it ends, while the session's own portal
# carries on without it. From then on no Flathub app starts ("bwrap: Can't find source path
# .../doc/by-app/<id>"). This waits for that folder to go and starts the portal again;
# hyprland.lua runs it once a session, and launch.sh checks the same before each app.
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
doc="$runtime/doc"
exec 9> "$runtime/graphite-portal-guard.lock"
flock -n 9 || exit 0

while :; do
    if ! mountpoint -q "$doc"; then
        systemctl --user restart xdg-document-portal.service
        sleep 2
    fi
    # Until it's unmounted, or a minute at most (one that went between the check and here).
    findmnt --poll=umount --first-only --timeout 60000 --mountpoint "$doc" >/dev/null 2>&1
    sleep 1
done
