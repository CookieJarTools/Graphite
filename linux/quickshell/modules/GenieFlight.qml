// One window going into its button on the bar or coming out of it (services/Genie.qml): the
// bar's liquid wells up out of the bar over the button (Liquid.qml) and the window, pictured,
// shrinks into the top of it as it fades, keeping its shape; then the liquid sinks back into
// the bar. Coming back, the liquid wells up first and the window grows out of its top into
// place as it sinks again. `progress` 0 is the window, 1 the top of the liquid.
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
        readonly property var place: root.placeAt(root.progress)

        visible: root.ready
        // Gone by the time it's into the liquid.
        opacity: 1 - root.progress * root.progress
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

    // The bar's inner face at the button, and the column of liquid that rises from it there,
    // away from the bar's edge (Bar.genieTarget gives both).
    readonly property string edge: to.edge || "bottom"
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property real face: to.face !== undefined ? to.face : to.y + to.height / 2 - Theme.taskbarHeight / 2
    readonly property real iconX: to.x + to.width / 2
    readonly property real iconY: to.y + to.height / 2
    readonly property real columnHeight: 76
    // Out from the face, towards the middle of the screen.
    readonly property real outward: edge === "bottom" || edge === "right" ? -1 : 1
    readonly property var tip: {
        const reach = face + outward * columnHeight * 0.62;
        return vertical
            ? { x: reach - to.width / 2, y: iconY - to.height / 2, width: to.width, height: to.height }
            : { x: iconX - to.width / 2, y: reach - to.height / 2, width: to.width, height: to.height };
    }

    Liquid {
        id: column
        z: 1
        edge: root.edge
        x: root.vertical ? (root.outward < 0 ? root.face - width : root.face) : root.iconX - width / 2
        y: root.vertical ? root.iconY - height / 2 : (root.outward < 0 ? root.face - height : root.face)
        width: root.vertical ? root.columnHeight : 46
        height: root.vertical ? 46 : root.columnHeight
        radius: 23
        fillet: 12
        shadow: false
    }

    // ---------- the shape ----------

    function mix(a, b, t) {
        return a + (b - a) * t;
    }

    // The window's rectangle shrunk, keeping its shape, to fit the icon, and centred on the
    // top of the liquid.
    readonly property var landing: {
        const scale = Math.min(tip.width / from.width, tip.height / from.height);
        const width = from.width * scale;
        const height = from.height * scale;
        return { x: tip.x + (tip.width - width) / 2, y: tip.y + (tip.height - height) / 2, width: width, height: height };
    }

    function placeAt(progress) {
        return {
            x: mix(from.x, landing.x, progress),
            y: mix(from.y, landing.y, progress),
            width: mix(from.width, landing.width, progress),
            height: mix(from.height, landing.height, progress)
        };
    }

    // ---------- the flight ----------

    NumberAnimation {
        id: fly
        target: root
        property: "progress"
        to: root.restoring ? 0 : 1
        duration: Theme.ms(root.restoring ? 300 : 340)
        easing.type: root.restoring ? Easing.OutCubic : Easing.InOutCubic
        onFinished: root.land()
    }

    // Coming back: the liquid wells up first, and the window comes out of it once it's mostly
    // out, the liquid sinking back as the window grows away.
    Timer {
        id: delay
        interval: Math.max(1, root.wait + Theme.durationLiquidIn * 0.4)
        onTriggered: {
            fly.start();
            sink.start();
        }
    }

    Timer {
        id: sink
        interval: Theme.ms(110)
        onTriggered: column.open = false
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
                column.open = true;
                delay.start();
                return;
            }
            if (!root.flight.external) Genie.hide(root.flight);
            column.open = true;
            startAfterHide.start();
        }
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
        // In: the liquid sinks back into the bar with it.
        Genie.finished(flight);
        column.open = false;
        settle.start();
    }

    Timer {
        id: settle
        interval: Math.max(90, Theme.durationLiquidOut + 40)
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
