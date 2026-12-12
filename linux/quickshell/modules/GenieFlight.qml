// One window going into its button on the bar or coming out of it (services/Genie.qml): a
// picture of the window that shrinks straight into the button's icon as it fades, keeping its
// shape; coming back, it grows out of the icon into place. `progress` 0 is the window, 1 the icon.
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
    // Gone by the time it reaches the icon.
    opacity: 1 - progress * progress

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
        sourceItem: picture
        hideSource: true
        smooth: true
        mipmap: true // stays smooth as it shrinks, not blocky
        x: place.x
        y: place.y
        width: place.width
        height: place.height
    }

    // ---------- the shape ----------

    function mix(a, b, t) {
        return a + (b - a) * t;
    }

    // The window's rectangle shrunk, keeping its shape, to fit the icon, and centred on it.
    readonly property var landing: {
        const scale = Math.min(to.width / from.width, to.height / from.height);
        const width = from.width * scale;
        const height = from.height * scale;
        return { x: to.x + (to.width - width) / 2, y: to.y + (to.height - height) / 2, width: width, height: height };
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
        duration: Theme.ms(root.restoring ? 240 : 260)
        easing.type: root.restoring ? Easing.OutCubic : Easing.InOutCubic
        onFinished: root.land()
    }

    Timer {
        id: delay
        interval: Math.max(1, root.wait)
        onTriggered: fly.start()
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
                delay.start();
                return;
            }
            if (!root.flight.external) Genie.hide(root.flight);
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
        Genie.finished(flight);
        done();
    }

    Timer {
        id: settle
        interval: 90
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
