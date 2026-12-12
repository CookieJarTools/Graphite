// A panel that opens from the bar: liquid poured out of the bar (BarPanel.qml, Liquid.qml),
// 14 px in, either near the bar's far end (rightInset: from the screen's right, or bottom for
// a bar down a side) or centred on a point along it (centreX). It pours out and is drawn back
// in. It takes the keyboard while open (Escape closes it) and closes on a click anywhere else.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

BarPanel {
    id: frame

    required property string name          // ShellState.panel while this one shows
    required property string screenName
    property var barWindow: null
    property real panelWidth: 300
    property real rightInset: -1
    property real centreX: -1
    default property alias content: column.data

    open: ShellState.panel === name && ShellState.panelScreen === screenName
    // Clear of the bar's rounded end, so its fillets land on the flat.
    endInset: rightInset >= 0 ? rightInset + Theme.radiusBar : -1
    along: centreX
    contentWidth: panelWidth
    // Settling to a new height (a page of quick settings, say) with the liquid's weight.
    contentHeight: shownHeight
    // Room for it at its tallest, so the window isn't resized as it grows and shrinks.
    depth: screen ? (vertical ? screen.width * 0.6 : screen.height - Theme.barTop - Theme.space4) : -1
    property real shownHeight: column.implicitHeight + 14 * 2
    Behavior on shownHeight {
        enabled: frame.liquid.settled && !Theme.reducedMotion
        SpringAnimation { spring: 2.6; damping: 0.34; epsilon: 0.25 }
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "graphite-panel"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // A click outside the panel and the bar closes it (a click on the bar toggles it itself).
    HyprlandFocusGrab {
        windows: frame.barWindow ? [frame, frame.barWindow] : [frame]
        active: frame.open
        onCleared: ShellState.closePanels()
    }

    FocusScope {
        anchors.fill: parent
        focus: frame.open
        Keys.onEscapePressed: ShellState.closePanels()

        ColumnLayout {
            id: column
            // Its own height, from the top, so the liquid uncovers or covers it as it settles
            // rather than squeezing it.
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            spacing: Theme.space3
        }
    }
}
