// One window going into its button on the bar or coming out of it (services/Genie.qml): the
// window, pictured, melts into the bar's liquid as it gathers into a drop over its button, and
// the drop drains into the bar (Liquid.qml). Coming back, liquid wells up out of the button,
// lifts off and spreads into the window. `progress` 0 is the window, 1 drained into the bar.
import QtQuick
import QtQuick.Effects
import Quickshell.Wayland
import qs.config
import qs.services

Item {
    id: root

    required property var flight
    required property var to
    property int wait: 0

    signal done()

    readonly property var from: flight.from
    readonly property bool restoring: flight.kind === "restore"
    property real progress: restoring ? 1 : 0
    property bool ready: false

    anchors.fill: parent

    // ---------- the picture ----------

    Item {
        id: picture

        // Off the screen: it's seen only through `shown`, below.
        x: -width - 100
        width: root.from.width
        height: root.from.height

        ScreencopyView {
            id: capture
            anchors.fill: parent
            captureSource: root.flight.wayland
            live: false
            onHasContentChanged: if (hasContent && !root.ready) root.begin()
        }

        // The window's rounded corners (hyprland.lua: rounding 12).
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: corners
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    Item {
        id: corners
        width: picture.width
        height: picture.height
        visible: false
        layer.enabled: true

        Rectangle {
            anchors.fill: parent
            radius: 12
        }
    }

    // The window's own shadow (hyprland.lua: 0 24 px, 56 px, 55 % black), which Hyprland
    // drops at once with the window: it fades as the window starts to move, and back as it lands.
    RectangularShadow {
        x: root.from.x
        y: root.from.y
        width: root.from.width
        height: root.from.height
        visible: root.ready
        opacity: Math.max(0, 1 - root.progress / 0.25)
        offset.y: 24
        blur: 56
        radius: 12
        color: Qt.rgba(0, 0, 0, 0.55)
    }

    ShaderEffectSource {
        id: shown
        readonly property var place: root.pictureAt(root.progress)

        visible: root.ready
        // Melting into the liquid as it goes.
        opacity: 1 - root.ramp(0.08, 0.42, root.progress)
        sourceItem: picture
        hideSource: true
        smooth: true
        mipmap: true // stays smooth as it shrinks, not blocky
        x: place.x
        y: place.y
        width: place.width
        height: place.height
    }

    // ---------- the liquid ----------

    // The bar's inner face at the button (Bar.genieTarget), and which way is out from it.
    readonly property string edge: to.edge || "bottom"
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property real face: to.face !== undefined ? to.face : to.y + to.height / 2 - Theme.taskbarHeight / 2
    readonly property real iconX: to.x + to.width / 2
    readonly property real iconY: to.y + to.height / 2
    readonly property real outward: edge === "bottom" || edge === "right" ? -1 : 1

    // The window turns to the bar's liquid as it shrinks, gathering into a drop that hangs
    // over its button; the drop then drains into the bar, joined to it by fillets. Coming back
    // it's the other way round: liquid wells up out of the button, lifts off as a drop and
    // spreads into the window.
    readonly property real contact: 0.62
    Liquid {
        id: blob
        readonly property var place: root.blobAt(root.progress)
        z: 1
        visible: root.ready && root.progress > 0.04
        // Free while it's a drop; part of the bar once it touches it.
        edge: root.progress >= root.contact ? root.edge : ""
        shadow: false
        fillet: 14
        radius: Math.min(28, Math.min(width, height) / 2)
        pour: 1
        spread: 1
        opacity: root.ramp(0.04, 0.3, root.progress)
        x: place.x
        y: place.y
        width: place.width
        height: place.height
    }

    // Before it touches the bar, the bar reaches out for the drop (and, coming back, holds on
    // to it on a stretching neck until it snaps free): Neck.qml.
    Neck {
        anchors.fill: parent
        readonly property var r: blob.place
        readonly property bool toward: root.outward < 0
        visible: joined && root.ready && root.progress > 0.04 && root.progress < root.contact
        edge: root.edge
        face: root.face
        centre: root.vertical ? r.y + r.height / 2 : r.x + r.width / 2
        half: Math.min((root.vertical ? r.height : r.width) / 2, root.dropAlong / 2)
        gap: root.vertical ? (toward ? root.face - (r.x + r.width) : r.x - root.face) : (toward ? root.face - (r.y + r.height) : r.y - root.face)
        snapGap: 170
        into: Math.min(10, (root.vertical ? r.width : r.height) / 3)
        opacity: blob.opacity
    }

    // ---------- the shape ----------

    function mix(a, b, t) {
        return a + (b - a) * t;
    }

    function clamp(t) {
        return Math.max(0, Math.min(1, t));
    }

    // 0 before `a`, 1 after `b`, smooth between.
    function ramp(a, b, t) {
        const x = clamp((t - a) / (b - a));
        return x * x * (3 - 2 * x);
    }

    function easeInOut(t) {
        return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    }

    // The drop over the button, just touching the bar: narrow along it, deep out from it.
    readonly property real dropAlong: 52
    readonly property real dropDepth: 96
    readonly property var drop: vertical
        ? { x: outward < 0 ? face - dropDepth : face, y: iconY - dropAlong / 2, width: dropDepth, height: dropAlong }
        : { x: iconX - dropAlong / 2, y: outward < 0 ? face - dropDepth : face, width: dropAlong, height: dropDepth }

    function rectMix(a, b, t) {
        return { x: mix(a.x, b.x, t), y: mix(a.y, b.y, t), width: mix(a.width, b.width, t), height: mix(a.height, b.height, t) };
    }

    // The liquid's rectangle: the window gathering into the drop (to `contact`), and then the
    // drop drawn down into the bar. Along the bar it narrows sooner than it shortens, so it
    // stretches out towards the button like something being sucked in.
    function blobAt(progress) {
        if (progress < contact) {
            const t = progress / contact;
            const along = easeInOut(clamp(t * 1.25));
            const across = easeInOut(Math.pow(t, 1.3));
            const a = from, b = drop;
            return vertical
                ? { x: mix(a.x, b.x, across), width: mix(a.width, b.width, across), y: mix(a.y, b.y, along), height: mix(a.height, b.height, along) }
                : { x: mix(a.x, b.x, along), width: mix(a.width, b.width, along), y: mix(a.y, b.y, across), height: mix(a.height, b.height, across) };
        }
        const t = (progress - contact) / (1 - contact);
        // Drained in, it's a sliver at the face, a little wider than it was (it spreads as it
        // goes in).
        const sunk = easeInOut(t);
        const depth = dropDepth * (1 - sunk);
        const along = dropAlong * (1 + 0.3 * Math.sin(Math.PI * t));
        return vertical
            ? { x: outward < 0 ? face - depth : face, y: iconY - along / 2, width: depth, height: along }
            : { x: iconX - along / 2, y: outward < 0 ? face - depth : face, width: along, height: depth };
    }

    // The window's picture: its own shape, kept inside the liquid as that gathers.
    function pictureAt(progress) {
        const box = blobAt(Math.min(progress, contact));
        const scale = Math.min(box.width / from.width, box.height / from.height);
        const width = from.width * scale;
        const height = from.height * scale;
        return { x: box.x + (box.width - width) / 2, y: box.y + (box.height - height) / 2, width: width, height: height };
    }

    // ---------- the flight ----------

    NumberAnimation {
        id: fly
        target: root
        property: "progress"
        to: root.restoring ? 0 : 1
        duration: Theme.ms(root.restoring ? 480 : 540)
        easing.type: root.restoring ? Easing.OutQuad : Easing.InQuad
        onFinished: root.land()
    }

    // The picture is in. It's drawn first, in place, for a few frames (its texture is made on
    // the first); only then does the window under it go, and the flight start.
    function begin() {
        ready = true;
        drawn.restart();
    }

    property int frames: 0

    FrameAnimation {
        id: drawn
        running: false
        onTriggered: {
            root.frames += 1;
            if (root.frames < 4) return;
            stop();
            if (root.restoring) {
                restoreAfter.start();
                return;
            }
            if (!root.flight.external) Genie.hide(root.flight);
            startAfterHide.start();
        }
    }

    // Coming back after another window's flight (`wait`).
    Timer {
        id: restoreAfter
        interval: Math.max(1, root.wait)
        onTriggered: fly.start()
    }

    // The window is gone from under the picture before the picture moves.
    Timer {
        id: startAfterHide
        interval: root.flight.external ? 1 : 34
        onTriggered: fly.start()
    }

    function land() {
        if (restoring) {
            Genie.show(flight);
            // The window draws itself under the picture before the picture goes.
            settle.start();
            return;
        }
        Genie.finished(flight);
        settle.start();
    }

    Timer {
        id: settle
        interval: root.restoring ? 90 : 30
        onTriggered: {
            Genie.finished(root.flight);
            root.done();
        }
    }

    // A window that won't be pictured in time goes (or comes) without flying.
    Timer {
        interval: 400
        running: !root.ready
        onTriggered: {
            Genie.failed(root.flight);
            root.done();
        }
    }
}
