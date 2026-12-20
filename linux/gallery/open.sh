#!/usr/bin/env bash
# Opens the shell's Gallery (quickshell/modules/GalleryViewer.qml): on a picture or video, which
# then shows with the rest of its folder, on a folder, or on nothing, for the last folder or
# Pictures. apps/register.sh makes this the opener for pictures and videos.
path=""
if [ -n "${1:-}" ]; then
    # A file manager may hand over a file:// link rather than a path.
    path="${1#file://}"
    path="$(realpath -- "$path" 2>/dev/null || printf '%s' "$path")"
fi
exec qs -c graphite ipc call gallery open "$path"
