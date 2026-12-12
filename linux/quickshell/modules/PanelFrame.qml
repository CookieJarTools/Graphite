// A panel that opens from the bar: liquid poured out of the bar's top (Liquid.qml), 14 px in,
// either near the bar's right end (rightInset) or centred over a point on it (centreX). It
// pours out and is drawn back in. It takes the keyboard while open (Escape closes it) and closes on
// a click anywhere else.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

PanelWindow {
    id: frame

    required property string name          // ShellState.panel while this one shows
    required property string screenName
    property var barWindow: null
    property real panelWidth: 300
    property real rightInset: -1
    property real centreX: -1
    default property alias content: column.data

    readonly property bool open: ShellState.panel === name && ShellState.panelScreen === screenName

    visible: open || card.shown
    anchors {
        bottom: true
        right: rightInset >= 0
        left: rightInset < 0
    }
    // Just above the bar's strip (the bar and a gap on each side of it), placed directly rather
    // than above the space the bar reserves: an auto-hiding bar reserves none, and the panel
    // then covered the bar.
    // It pours out of the bar's top, so it sits right on it, clear of the bar's rounded end
    // so its fillets land on the flat.
    margins {
        bottom: Theme.barTop
        right: Math.max(0, rightInset + Theme.radiusBar)
        left: Math.max(Theme.space2, centreX - implicitWidth / 2)
    }
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: panelWidth + Theme.liquidFillet * 2
    // Room for the liquid while it settles to a new height (a page of quick settings, say).
    implicitHeight: Math.ceil(Math.max(card.implicitHeight, card.height))
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "graphite-panel"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // A click outside the panel and the bar closes it (a click on the bar toggles it itself).
    HyprlandFocusGrab {
        windows: frame.barWindow ? [frame, frame.barWindow] : [frame]
        active: frame.open
        onCleared: ShellState.closePanels()
    }

    Liquid {
        id: card

        x: Theme.liquidFillet
        y: parent.height - height
        width: frame.panelWidth
        height: implicitHeight
        implicitHeight: column.implicitHeight + 14 * 2
        Behavior on height {
            enabled: card.settled
            NumberAnimation { duration: Theme.durationLiquidIn * 0.7; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
        }
        open: frame.open

        FocusScope {
            anchors.fill: parent
            focus: frame.open
            Keys.onEscapePressed: ShellState.closePanels()

            ColumnLayout {
                id: column
                anchors.fill: parent
                anchors.margins: 14
                spacing: Theme.space3
            }
        }
    }
}
