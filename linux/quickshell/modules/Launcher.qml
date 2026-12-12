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
    visible: open || card.opacity > 0 || flow > 0.002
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

    // The launcher: in the middle of the screen, where the compact search is, but poured there
    // out of the taskbar. Liquid wells up out of the launcher button (Liquid.qml), lifts off as
    // a drop and flows up and out into the launcher's shape, settling with a little overshoot;
    // then what it holds fades in. Closing, it runs back down into the button. `flow` 0 is in
    // the bar, 1 the launcher.
    property real flow: 0
    readonly property real lift: 0.3
    NumberAnimation {
        id: flowOut
        target: root
        property: "flow"
        to: 1
        duration: Theme.reducedMotion ? 1 : Theme.ms(620)
        easing.type: Easing.Linear
    }
    NumberAnimation {
        id: flowIn
        target: root
        property: "flow"
        to: 0
        duration: Theme.reducedMotion ? 1 : Theme.ms(380)
        easing.type: Easing.InQuad
    }
    onPouredChanged: {
        if (poured) {
            flowIn.stop();
            flowOut.restart();
        } else {
            flowOut.stop();
            flowIn.restart();
        }
    }

    function mix(a, b, t) {
        return a + (b - a) * t;
    }
    function clamp(t) {
        return Math.max(0, Math.min(1, t));
    }
    function easeOut(t) {
        return 1 - Math.pow(1 - t, 3);
    }
    function easeOutBack(t) {
        const c1 = 1.25, c3 = c1 + 1;
        return 1 + c3 * Math.pow(t - 1, 3) + c1 * Math.pow(t - 1, 2);
    }

    readonly property real along: {
        const at = ShellState.launcherAlong[screen ? screen.name : ""];
        return at !== undefined ? at : (Theme.barVertical ? height : width) / 2;
    }
    readonly property bool barVertical: Theme.barVertical
    // The bar's face, in this window (it stops at the bar).
    readonly property real face: Theme.barEdge === "bottom" ? height : Theme.barEdge === "right" ? width : 0
    readonly property real outward: Theme.barEdge === "bottom" || Theme.barEdge === "right" ? -1 : 1
    // The drop over the button, just touching the bar.
    readonly property real dropAlong: 54
    readonly property real dropDepth: 110
    readonly property var dropRect: barVertical
        ? { x: outward < 0 ? face - dropDepth : face, y: along - dropAlong / 2, width: dropDepth, height: dropAlong }
        : { x: along - dropAlong / 2, y: outward < 0 ? face - dropDepth : face, width: dropAlong, height: dropDepth }
    // Where it settles: the middle of the screen.
    readonly property var homeRect: {
        const w = Math.min(Theme.launcherWidth, width - Theme.space4 * 2);
        const top = Math.min(Theme.launcherTop, height * 0.18);
        const h = Math.min(600, height - top - Theme.space10);
        return { x: (width - w) / 2, y: top, width: w, height: h };
    }

    function shapeAt(t) {
        if (t < lift) {
            // Welling up out of the button.
            const u = easeOut(t / lift);
            const depth = dropDepth * u;
            const wide = dropAlong * mix(0.6, 1, u);
            return barVertical
                ? { x: outward < 0 ? face - depth : face, y: along - wide / 2, width: depth, height: wide }
                : { x: along - wide / 2, y: outward < 0 ? face - depth : face, width: wide, height: depth };
        }
        // Lifted off: flowing up into place, the far side leading and the sides following, then
        // settling.
        const u = (t - lift) / (1 - lift);
        const lead = easeOutBack(clamp(u * 1.15));
        const follow = easeOutBack(clamp((u - 0.12) / 0.88));
        const a = root.dropRect, b = root.homeRect;
        const near = barVertical ? (outward < 0 ? a.x + a.width : a.x) : (outward < 0 ? a.y + a.height : a.y);
        const far = barVertical ? (outward < 0 ? a.x : a.x + a.width) : (outward < 0 ? a.y : a.y + a.height);
        const nearTo = barVertical ? (outward < 0 ? b.x + b.width : b.x) : (outward < 0 ? b.y + b.height : b.y);
        const farTo = barVertical ? (outward < 0 ? b.x : b.x + b.width) : (outward < 0 ? b.y : b.y + b.height);
        const farNow = mix(far, farTo, lead);
        const nearNow = mix(near, nearTo, follow);
        const startNow = barVertical ? mix(a.y, b.y, follow) : mix(a.x, b.x, follow);
        const endNow = barVertical ? mix(a.y + a.height, b.y + b.height, follow) : mix(a.x + a.width, b.x + b.width, follow);
        const lo = Math.min(farNow, nearNow), hi = Math.max(farNow, nearNow);
        return barVertical
            ? { x: lo, width: hi - lo, y: startNow, height: endNow - startNow }
            : { x: startNow, width: endNow - startNow, y: lo, height: hi - lo };
    }

    Liquid {
        id: pool
        readonly property var place: root.shapeAt(root.flow)
        visible: root.flow > 0.002
        // Part of the bar while it wells out of it; a drop of its own once it lifts off.
        edge: root.flow < root.lift ? Theme.barEdge : ""
        pour: 1
        spread: 1
        fillet: 14
        radius: Math.min(Theme.radiusLg * 1.6, width / 2, height / 2)
        x: place.x
        y: place.y
        width: Math.max(0, place.width)
        height: Math.max(0, place.height)
    }

    // What it holds, in place in the middle, faded in once the liquid has got there.
    Item {
        x: root.homeRect.x
        y: root.homeRect.y
        width: root.homeRect.width
        height: root.homeRect.height
        opacity: root.clamp((root.flow - 0.72) / 0.22)
        visible: opacity > 0
        enabled: root.poured

        MouseArea { anchors.fill: parent } // clicks on it stay on it

        LauncherView {
            id: poolView
            anchors.fill: parent
            mode: "launcher"
            onDone: ShellState.closeLaunchers()
        }
    }
}
