// The launcher (the Super key) and the compact search (Alt+Space), on the screen with the
// focused window, over a dimmed screen. The launcher is liquid poured out of the taskbar at its
// launcher button (Liquid.qml), and leaves the taskbar uncovered so it can still be used; the
// compact search is a 560 px panel 190 px from the top that drops in from 8 px above, growing
// from 98%. Escape or a click outside closes them.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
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
    readonly property real lift: 0.32
    NumberAnimation {
        id: flowOut
        target: root
        property: "flow"
        to: 1
        duration: Theme.reducedMotion ? 1 : Theme.ms(760)
        easing.type: Easing.Linear
    }
    NumberAnimation {
        id: flowIn
        target: root
        property: "flow"
        to: 0
        duration: Theme.reducedMotion ? 1 : Theme.ms(460)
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

    // Where along the taskbar it comes from: the bar's middle (Bar.qml tells it).
    readonly property real along: {
        const at = ShellState.launcherAlong[screen ? screen.name : ""];
        return at !== undefined ? at : (Theme.barVertical ? height : width) / 2;
    }
    readonly property bool barVertical: Theme.barVertical
    // The bar's face, in this window (it stops at the bar).
    readonly property real face: Theme.barEdge === "bottom" ? height : Theme.barEdge === "right" ? width : 0
    // Where it settles: the middle of the screen.
    readonly property var homeRect: {
        const w = Math.min(Theme.launcherWidth, width - Theme.space4 * 2);
        const top = Math.min(Theme.launcherTop, height * 0.18);
        const h = Math.min(600, height - top - Theme.space10);
        return { x: (width - w) / 2, y: top, width: w, height: h };
    }

    // A rectangle `off` px out from the bar's face, `thick` deep, centred on `centre` along the
    // bar and `long` along it.
    function fromFace(centre, off, long, thick) {
        switch (Theme.barEdge) {
        case "top": return { x: centre - long / 2, y: face + off, width: long, height: thick };
        case "left": return { x: face + off, y: centre - long / 2, width: thick, height: long };
        case "right": return { x: face - off - thick, y: centre - long / 2, width: thick, height: long };
        default: return { x: centre - long / 2, y: face - off - thick, width: long, height: thick };
        }
    }

    // The drop that wells out of the bar: `size` across, its near side `off` px out.
    readonly property real dropSize: 74
    function dropAt(off, size) {
        return fromFace(along, off, size, size);
    }

    // The launcher's liquid, necked to the bar (below) until it pinches free like a drip:
    // welling out of the bar as a drop (to `lift`), then rising to the middle, its far side
    // leading, and spreading into the launcher's shape with a little overshoot.
    function mainAt(t) {
        if (t < lift) {
            const u = easeOut(t / lift);
            return dropAt(mix(-dropSize, dropSize * 0.35, u), dropSize);
        }
        const u = (t - lift) / (1 - lift);
        const lead = easeOutBack(clamp(u * 1.15));
        const follow = easeOutBack(clamp((u - 0.14) / 0.86));
        const a = dropAt(dropSize * 0.35, dropSize), b = homeRect;
        // Along the way out, the far side leads; across it, both sides follow.
        const out = barVertical ? "x" : "y";
        const side = barVertical ? "y" : "x";
        const size = barVertical ? "width" : "height";
        const span = barVertical ? "height" : "width";
        const toward = Theme.barEdge === "bottom" || Theme.barEdge === "right";
        const aNear = toward ? a[out] + a[size] : a[out], aFar = toward ? a[out] : a[out] + a[size];
        const bNear = toward ? b[out] + b[size] : b[out], bFar = toward ? b[out] : b[out] + b[size];
        const far = mix(aFar, bFar, lead), near = mix(aNear, bNear, follow);
        const start = mix(a[side], b[side], follow), end = mix(a[side] + a[span], b[side] + b[span], follow);
        const rect = {};
        rect[out] = Math.min(far, near);
        rect[size] = Math.abs(near - far);
        rect[side] = start;
        rect[span] = end - start;
        return rect;
    }

    // A point `out` px out from the bar's face, `at` along it.
    function point(at, out) {
        switch (Theme.barEdge) {
        case "top": return Qt.point(at, face + out);
        case "left": return Qt.point(face + out, at);
        case "right": return Qt.point(face - out, at);
        default: return Qt.point(at, face - out);
        }
    }

    // The neck of liquid joining the drop to the bar: flared where it leaves the bar, waisted,
    // and joined to the drop's near side. As the drop pulls away the waist thins, and past
    // `snapGap` it snaps and is gone; coming back it reaches out again as the drop nears.
    readonly property real snapGap: 150
    readonly property var neck: {
        const r = mainAt(flow);
        const out = barVertical ? "x" : "y";
        const size = barVertical ? "width" : "height";
        const side = barVertical ? "y" : "x";
        const span = barVertical ? "height" : "width";
        const toward = Theme.barEdge === "bottom" || Theme.barEdge === "right";
        // How far its near side is from the bar, and where its middle is along the bar.
        const gap = toward ? face - (r[out] + r[size]) : r[out] - face;
        const centre = r[side] + r[span] / 2;
        const half = Math.min(r[span] / 2, dropSize / 2);
        if (flow <= 0.002 || gap > snapGap || r[span] < 4) return null;
        const s = clamp(gap / snapGap);
        const waist = half * 0.62 * Math.pow(1 - s, 1.4);
        if (waist < 1.2) return null;
        const g = Math.max(gap, 0);
        const top = Math.max(waist, half * 0.9 * (1 - s * 0.55));
        const base = waist + 16 * (1 - s * 0.5) + g * 0.22;
        // Into the drop a little, so the join doesn't show.
        const into = gap + Math.min(10, r[size] / 3);
        return {
            start: point(centre - base, -2),
            c1: point(centre - waist, g * 0.18),
            c2: point(centre - waist, g * 0.82),
            leftTop: point(centre - top, into),
            rightTop: point(centre + top, into),
            c3: point(centre + waist, g * 0.82),
            c4: point(centre + waist, g * 0.18),
            end: point(centre + base, -2)
        };
    }

    Shape {
        id: neckShape
        anchors.fill: parent
        visible: root.neck !== null
        preferredRendererType: Shape.CurveRenderer
        readonly property var n: root.neck || { start: Qt.point(0, 0), c1: Qt.point(0, 0), c2: Qt.point(0, 0), leftTop: Qt.point(0, 0), rightTop: Qt.point(0, 0), c3: Qt.point(0, 0), c4: Qt.point(0, 0), end: Qt.point(0, 0) }

        ShapePath {
            strokeWidth: -1
            fillColor: Theme.liquid
            startX: neckShape.n.start.x
            startY: neckShape.n.start.y
            PathCubic {
                control1X: neckShape.n.c1.x; control1Y: neckShape.n.c1.y
                control2X: neckShape.n.c2.x; control2Y: neckShape.n.c2.y
                x: neckShape.n.leftTop.x; y: neckShape.n.leftTop.y
            }
            PathLine { x: neckShape.n.rightTop.x; y: neckShape.n.rightTop.y }
            PathCubic {
                control1X: neckShape.n.c3.x; control1Y: neckShape.n.c3.y
                control2X: neckShape.n.c4.x; control2Y: neckShape.n.c4.y
                x: neckShape.n.end.x; y: neckShape.n.end.y
            }
        }
    }

    // The drop, and then the launcher's body.
    Rectangle {
        readonly property var r: root.mainAt(root.flow)
        visible: root.flow > 0.002
        color: Theme.liquid
        x: r.x; y: r.y; width: Math.max(0, r.width); height: Math.max(0, r.height)
        radius: Math.min(Theme.radiusLg * 1.6, width / 2, height / 2)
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
