#!/usr/bin/env bash
# Opens the shell's music player (quickshell/modules/MusicPlayer.qml): on an audio file or a
# folder, which then plays with the rest of its folder, or on nothing, to pick from favourites
# and playlists. apps/register.sh makes this the opener for audio files.
path=""
if [ -n "${1:-}" ]; then
    # A file manager may hand over a file:// link rather than a path.
    path="${1#file://}"
    path="$(realpath -- "$path" 2>/dev/null || printf '%s' "$path")"
fi
exec qs -c graphite ipc call music open "$path"
