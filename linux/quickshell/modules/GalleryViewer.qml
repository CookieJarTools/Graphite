// The Gallery, for pictures and videos (services/Gallery.qml): `qs -c graphite ipc call gallery
// open <path>` opens a file or folder in it (gallery/open.sh, the opener for pictures and
// videos). Its window (GalleryWindow.qml) is only made while open; videos play in
// GalleryVideo.qml, loaded only once Qt's multimedia module is there, so pictures show without it.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    IpcHandler {
        target: "gallery"

        function open(path: string): void { Gallery.open(path); }
        function next(): void { Gallery.step(1); }
        function previous(): void { Gallery.step(-1); }
        function close(): void { Gallery.windowOpen = false; }
        function status(): string { return Gallery.windowOpen ? (Gallery.currentPath || "nothing shown") : "closed"; }
    }

    LazyLoader {
        active: Gallery.windowOpen
        source: Qt.resolvedUrl("GalleryWindow.qml")
    }
}
