// Signing in: the desktop comes up out of the dark the login screen fades to (greeter.qml),
// which is also Hyprland's own background, rather than appearing all at once. A cover of that
// colour sits over every screen while the shell draws its first frames, then fades away as the
// taskbar rises into place and Home greets (both wait on ShellState.introducing). Only on the
// first start of a session (ShellState decides): restarting the shell shows the desktop at once.
// Unlocking plays it again: the lock screen fades to the same dark, and the desktop comes up
// out of it.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services

Scope {
    id: root

    // Hyprland's background_color (hypr/hyprland.lua): the screen before the shell runs.
    readonly property color dark: "#08090b"
    property bool lifting: false
    property real cover: 1

    Component.onCompleted: if (ShellState.introducing) reveal.restart()

    // Unlocking (LockScreen.qml): the same, from the dark the lock screen faded to.
    Connections {
        target: ShellState
        function onUnveil() {
            root.lifting = false;
            root.cover = 1;
            reveal.restart();
        }
    }

    SequentialAnimation {
        id: reveal
        // The shell's first frames (the wallpaper, the taskbar, Home) are drawn under it.
        PauseAnimation { duration: 400 }
        ScriptAction {
            script: {
                root.lifting = true;
                ShellState.introducing = false;
            }
        }
        NumberAnimation {
            target: root
            property: "cover"
            to: 0
            duration: Theme.ms(700)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeInOut
        }
        ScriptAction { script: root.lifting = false }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            visible: ShellState.introducing || root.lifting
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "graphite-reveal"

            Rectangle {
                anchors.fill: parent
                color: root.dark
                opacity: root.cover
            }
        }
    }
}
