// The music player (services/Music.qml): `qs -c graphite ipc call music open <path>` opens a
// file in it (music/open.sh, the opener for audio files). Its window (MusicWindow.qml) is only
// made while open, and only once Qt's audio module is installed, so the rest of the shell runs
// without it; closing the window stops the music.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    IpcHandler {
        target: "music"

        function open(path: string): void { Music.open(path); }
        function playPause(): void { Music.playPauseRequested(); }
        function next(): void { Music.next(false); }
        function previous(): void { Music.previous(); }
        function recheck(): void { Music.recheck(); }
        function status(): string { return Music.windowOpen ? Music.status : "closed"; }
    }

    LazyLoader {
        active: Music.windowOpen && Music.playable
        source: Qt.resolvedUrl("MusicWindow.qml")
    }
}
