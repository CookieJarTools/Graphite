// One screen's layer for windows flying to and from the bar (services/Genie.qml): over
// everything, taking no clicks, there only while something flies. Bar.qml has one per screen
// and stays up while it's busy, and a little after, so the window is seen arriving.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: layer

    // Where the window goes on the bar: (hwnd) => { x, y, width, height } on this screen.
    required property var targetFor
    // The bar is down: a restored window waits a moment for it to come up.
    property bool barHidden: false

    readonly property string screenName: screen ? screen.name : ""
    property int count: 0
    readonly property bool busy: count > 0 || linger.running

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: count > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "graphite-bar-genie" // no fade of its own (hyprland.lua: graphite-bar.*)
    mask: Region {}

    Timer {
        id: linger
        interval: 500
    }

    Component {
        id: flightComponent
        GenieFlight {}
    }

    Connections {
        target: Genie
        function onLaunched(flight) {
            if (flight.screen !== layer.screenName) return;
            const wait = flight.kind === "restore" && layer.barHidden ? 200 : 0;
            layer.count += 1;
            const item = flightComponent.createObject(layer.contentItem, { flight: flight, to: layer.targetFor(flight.hwnd), wait: wait });
            item.done.connect(() => {
                layer.count -= 1;
                linger.restart();
                item.destroy();
            });
        }
    }

    function register() {
        if (screenName) Genie.layers[screenName] = true;
    }
    onScreenNameChanged: register()
    Component.onCompleted: register()
    Component.onDestruction: if (screenName) delete Genie.layers[screenName]
}
