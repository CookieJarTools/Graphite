// The launcher (the Super key) and the compact search (Alt+Space), on the screen with the
// focused window, over a dimmed screen. The launcher is liquid poured out of the taskbar at its
// launcher button (Liquid.qml), and leaves the taskbar uncovered so it can still be used; the
// compact search is a 560 px panel 190 px from the top that drops in from 8 px above, growing
// from 98%. Escape or a click outside closes them.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

PanelWindow {
    id: root

    readonly property bool open: ShellState.launcherOpen || ShellState.paletteOpen
    readonly property bool palette: ShellState.paletteOpen

    screen: {
        const focused = Hyprland.focusedMonitor;
        const screens = Array.from(Quickshell.screens);
        return screens.find(candidate => focused && candidate.name === focused.name) || screens[0];
    }
    readonly property bool poured: open && !palette
    visible: open || card.opacity > 0 || pool.shown
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    // Clear of the taskbar, so it stays in reach.
    margins {
        bottom: Theme.barEdge === "bottom" ? Theme.barTop : 0
        top: Theme.barEdge === "top" ? Theme.barTop : 0
        left: Theme.barEdge === "left" ? Theme.barTop : 0
        right: Theme.barEdge === "right" ? Theme.barTop : 0
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "graphite-launcher"
    WlrLayershell.keyboardFocus: open && ShellState.menu === null ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) { view.reset(); poolView.reset(); }
    onPaletteChanged: if (open) { view.reset(); poolView.reset(); }

    // A window coming forward (one clicked on the taskbar, say) puts the launcher away.
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { if (root.open) ShellState.closeLaunchers(); }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: root.open ? Theme.durationScrim : Theme.durationFast } }

        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closeLaunchers()
        }
    }

    RectangularShadow {
        anchors.fill: card
        opacity: card.opacity
        scale: card.scale
        transform: Translate { y: drop.y }
        offset.y: 32
        blur: 80
        spread: -12
        radius: card.radius
        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.6 : 0.2)
    }

    Rectangle {
        id: card

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.min(Theme.launcherTop, parent.height * 0.18)
        width: Math.min(Theme.launcherWidth, parent.width - Theme.space4 * 2)
        height: Math.min(root.palette ? 440 : 600, parent.height - y - Theme.space10)
        radius: Theme.radiusLg
        color: Theme.glass(Theme.panel, 0.96)
        border.color: Theme.border
        border.width: 1
        clip: true
        readonly property bool up: root.open && root.palette
        visible: opacity > 0
        opacity: up ? 1 : 0
        scale: up ? 1 : Theme.grow(0.98)
        transform: Translate {
            id: drop
            y: card.up ? 0 : -Theme.rise
            Behavior on y { NumberAnimation { duration: card.up ? Theme.durationLauncherIn : Theme.durationFast; easing.type: Easing.BezierSpline; easing.bezierCurve: card.up ? Theme.easeOut : Theme.easeIn } }
        }
        Behavior on opacity { NumberAnimation { duration: card.up ? Theme.durationLauncherIn : Theme.durationFast; easing.type: Easing.BezierSpline; easing.bezierCurve: card.up ? Theme.easeOut : Theme.easeIn } }
        Behavior on scale { NumberAnimation { duration: card.up ? Theme.durationLauncherIn : Theme.durationFast; easing.type: Easing.BezierSpline; easing.bezierCurve: card.up ? Theme.easeOut : Theme.easeIn } }

        MouseArea { anchors.fill: parent } // clicks on the card stay on it

        LauncherView {
            id: view
            anchors.fill: parent
            mode: "palette"
            onDone: ShellState.closeLaunchers()
        }
    }

    // The launcher: poured out of the taskbar at its button, joined to it.
    property string reachKey: ""
    Component.onCompleted: reachKey = ShellState.newReachKey()
    function report() {
        if (pool.shown && screen) {
            const from = Theme.barVertical ? margins.top + pool.y : margins.left + pool.x;
            ShellState.setReach(reachKey, screen.name, from, from + (Theme.barVertical ? pool.height : pool.width));
        } else ShellState.clearReach(reachKey);
    }
    Connections {
        target: pool
        function onShownChanged() { root.report(); }
        function onXChanged() { root.report(); }
        function onYChanged() { root.report(); }
    }

    Liquid {
        id: pool

        readonly property real along: {
            const at = ShellState.launcherAlong[root.screen ? root.screen.name : ""];
            return at !== undefined ? at : (Theme.barVertical ? root.height : root.width) / 2;
        }
        // How far it is along its edge, kept clear of the screen's ends (its fillets need room).
        function place(length, room) {
            return Math.max(Theme.liquidFillet + Theme.space2, Math.min(along - length / 2, room - length - Theme.liquidFillet - Theme.space2));
        }

        edge: Theme.barEdge
        open: root.poured
        width: Math.min(Theme.launcherWidth, root.width - Theme.space4 * 2)
        height: Math.min(640, root.height - Theme.space10)
        x: Theme.barVertical ? (Theme.barEdge === "right" ? root.width - width : 0) : place(width, root.width)
        y: Theme.barVertical ? place(height, root.height) : (Theme.barEdge === "bottom" ? root.height - height : 0)

        MouseArea { anchors.fill: parent } // clicks on it stay on it

        LauncherView {
            id: poolView
            anchors.fill: parent
            mode: "launcher"
            onDone: ShellState.closeLaunchers()
        }
    }
}
