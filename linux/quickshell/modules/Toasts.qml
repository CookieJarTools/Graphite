// Notification pop-ups in the top-right corner of the focused screen: bordered cards held in
// a pool of the shell's liquid that pours down out of the top edge (Liquid.qml), the newest at
// the bottom. The pool stretches and settles as cards come and go, and is drawn back up once
// the last one has gone. The window keeps one height, room for the most toasts there can be:
// grown or shrunk as toasts came and went, Hyprland stretched what was showing for a frame.
// Only the cards take the pointer.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

PanelWindow {
    id: root

    screen: {
        const focused = Hyprland.focusedMonitor;
        const screens = Array.from(Quickshell.screens);
        return screens.find(candidate => focused && candidate.name === focused.name) || screens[0];
    }
    readonly property bool any: Notifs.popups.length > 0
    visible: any || pool.shown
    // The corner chosen in the Control Panel (notificationCorner: "top-right", "top-left",
    // "bottom-right" or "bottom-left").
    readonly property string corner: ShellSettings.values && ShellSettings.values.notificationCorner || "top-right"
    readonly property string endEdge: corner.indexOf("bottom") === 0 ? "bottom" : "top"
    readonly property string sideEdge: corner.indexOf("left") > 0 ? "left" : "right"
    anchors {
        top: endEdge === "top"
        bottom: endEdge === "bottom"
        left: sideEdge === "left"
        right: sideEdge === "right"
    }
    // Clear of the taskbar on either of its edges.
    margins {
        top: Theme.barEdge === "top" && endEdge === "top" ? Theme.barTop : 0
        bottom: Theme.barEdge === "bottom" && endEdge === "bottom" ? Theme.barTop : 0
        left: Theme.barEdge === "left" && sideEdge === "left" ? Theme.barTop : 0
        right: Theme.barEdge === "right" && sideEdge === "right" ? Theme.barTop : 0
    }
    exclusiveZone: 0
    // The pool: its padding round the cards, and room beside it for its fillets.
    readonly property real pad: Theme.space2
    readonly property real fillet: Theme.liquidFillet
    // Hanging from the screen's top (or bottom) edge, and filling the corner when the side is
    // free too; with the taskbar along that edge it's a drop of its own.
    readonly property bool hanging: Theme.barEdge !== endEdge
    readonly property bool cornered: hanging && Theme.barEdge !== sideEdge
    implicitWidth: Theme.toastWidth + pad * 2 + fillet * 2
    implicitHeight: Math.min(screen ? screen.height - Theme.barTop : 900, 900)
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "graphite-toasts"
    mask: Region { item: stack }

    property var shown: ({})

    Liquid {
        id: pool
        // In the corner, flush with both edges of the screen.
        x: root.cornered ? (root.sideEdge === "right" ? root.width - width : 0) : root.fillet
        y: root.endEdge === "top" ? (root.hanging ? 0 : Theme.space2) : root.height - height - (root.hanging ? 0 : Theme.space2)
        width: Theme.toastWidth + root.pad * 2
        edge: root.hanging ? root.endEdge : ""
        corner: root.cornered ? root.sideEdge : ""
        originX: root.sideEdge === "right" ? width : 0
        originY: root.endEdge === "top" ? 0 : height
        radius: Theme.radiusLg
        open: root.any
        // Its height follows the cards with the liquid's weight; while it drains it keeps the
        // last.
        property real cardsHeight: Math.max(stack.implicitHeight, 40) + root.pad * 2
        height: cardsHeight
        Behavior on height {
            enabled: pool.settled
            NumberAnimation { duration: Theme.durationLiquidIn * 0.8; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
    }

    ColumnLayout {
        id: stack

        x: pool.x + root.pad
        y: pool.y + root.pad
        width: Theme.toastWidth
        spacing: root.pad
        // Shown as the pool fills.
        opacity: Math.max(0, Math.min(1, (Math.min(pool.pour, pool.spread) - 0.5) / 0.4))

        // A ScriptModel keeps the toasts already up as they are when one comes or goes
        // (rebuilt whole, each was made again, its icon and its wait starting over).
        Repeater {
            model: ScriptModel { values: Notifs.popups.slice().reverse() }

            Toast {
                Layout.fillWidth: true
                gap: stack.spacing
                // Only a notification not shown before slides in.
                fresh: {
                    const id = modelData.notification ? modelData.notification.id : -1;
                    const seen = root.shown[id] === true;
                    root.shown[id] = true;
                    return !seen;
                }
            }
        }
    }
}
