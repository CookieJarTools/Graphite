// The desktop itself: the wallpaper on the background layer of each screen, under every
// window: Graphite's glow (BackdropGlow), or the picture or video chosen (Wallpaper.qml,
// WallpaperView), which pauses while a window is fullscreen on the screen or it's locked. A
// Wallpaper Engine scene draws itself (linux-wallpaperengine), and this steps aside for it.
// No desktop icons. The live
// wallpaper (Personalisation) moves only while nothing covers it: no window on the screen's
// workspace, not locked, and window animations on.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Theme.backdrop
    visible: !Wallpaper.engineUp
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "graphite-backdrop"

    readonly property var monitor: Hyprland.monitorFor(modelData)
    readonly property var workspace: monitor ? monitor.activeWorkspace : null
    readonly property bool empty: workspace !== null && Array.from(workspace.toplevels.values).length === 0

    // A maximised or fullscreen window here (a game, say): nothing behind it needs to move.
    readonly property bool coveredHere: {
        const active = Hyprland.activeToplevel;
        if (!active || !active.lastIpcObject || !active.monitor || active.monitor.name !== modelData.name) return false;
        return active.lastIpcObject.fullscreen > 0;
    }

    BackdropGlow {
        anchors.fill: parent
        strength: Theme.dark ? 0.3 : 0.16
        live: Look.liveWallpaper && root.empty && !ShellState.locked && !Theme.reducedMotion
    }

    WallpaperView {
        anchors.fill: parent
        spec: Wallpaper.desktop
        playing: !ShellState.locked && !root.coveredHere
    }
}
