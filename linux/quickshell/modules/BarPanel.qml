// A window that opens from the taskbar, whichever edge it's on (Theme.barEdge): liquid poured
// out of the bar's inner side (Liquid.qml), sitting right on it. Along the bar it's either
// centred on a point (`along`, clear of the screen's ends) or kept `endInset` px from the
// screen's far end (right for a bar across the screen, bottom for one down its side). Its
// contents go in the liquid, `contentWidth` by `contentHeight`; the window leaves room around
// that for the fillets.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config

PanelWindow {
    id: panel

    property bool open: false
    property real along: -1
    property real endInset: -1
    property real contentWidth: 300
    property real contentHeight: 100
    readonly property alias liquid: card
    default property alias content: card.content

    readonly property string edge: Theme.barEdge
    readonly property bool vertical: Theme.barVertical
    readonly property real fillet: Theme.liquidFillet
    readonly property bool fromEnd: endInset >= 0
    readonly property real size: vertical ? implicitHeight : implicitWidth
    readonly property real room: screen ? (vertical ? screen.height : screen.width) : 1920
    readonly property real start: Math.max(Theme.space2, Math.min(along - size / 2, room - size - Theme.space2))

    // Where the window is on its screen (for menus opened from inside it).
    readonly property real originX: anchors.left ? margins.left : (screen ? screen.width : 0) - margins.right - implicitWidth
    readonly property real originY: anchors.top ? margins.top : (screen ? screen.height : 0) - margins.bottom - implicitHeight

    visible: open || card.shown
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: Math.ceil(vertical ? contentWidth : contentWidth + fillet * 2)
    implicitHeight: Math.ceil(vertical ? contentHeight + fillet * 2 : contentHeight)

    anchors {
        bottom: edge === "bottom" || (vertical && fromEnd)
        top: edge === "top" || (vertical && !fromEnd)
        left: edge === "left" || (!vertical && !fromEnd)
        right: edge === "right" || (!vertical && fromEnd)
    }
    margins {
        bottom: edge === "bottom" ? Theme.barTop : vertical && fromEnd ? endInset : 0
        top: edge === "top" ? Theme.barTop : vertical && !fromEnd ? start : 0
        left: edge === "left" ? Theme.barTop : !vertical && !fromEnd ? start : 0
        right: edge === "right" ? Theme.barTop : !vertical && fromEnd ? endInset : 0
    }

    Liquid {
        id: card
        edge: panel.edge
        open: panel.open
        x: panel.vertical ? (panel.edge === "right" ? panel.width - width : 0) : panel.fillet
        y: panel.vertical ? panel.fillet : (panel.edge === "bottom" ? panel.height - height : 0)
        width: panel.contentWidth
        height: panel.contentHeight
    }
}
