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
import qs.services

PanelWindow {
    id: panel

    property bool open: false
    property real along: -1
    property real endInset: -1
    property real contentWidth: 300
    property real contentHeight: 100
    // Spanning the whole bar, the liquid slides along it to a new `along` rather than the
    // window jumping there: on a spring, stretched by how far it still has to go, so it drags
    // like something thick (the window previews, moving from app to app).
    property bool slides: false
    // Set, the window keeps this depth out from the bar whatever the liquid's size, and only
    // the liquid inside grows and shrinks: a window resized on every frame as its contents
    // came and went stuttered (the calendar, as notifications arrive).
    property real depth: -1
    readonly property bool fixedDepth: depth > 0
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
    implicitWidth: Math.ceil(vertical ? (fixedDepth ? Math.max(depth, contentWidth) : contentWidth) : slides ? room : contentWidth + fillet * 2)
    implicitHeight: Math.ceil(vertical ? (slides ? room : contentHeight + fillet * 2) : fixedDepth ? Math.max(depth, contentHeight) : contentHeight)
    // Spanning the bar, or deeper than the liquid, only the liquid takes the pointer.
    property Region slideMask: Region { item: card }
    mask: slides || fixedDepth ? slideMask : null

    // The sliding liquid's centre along the bar; it jumps there while nothing is showing.
    property real slideAt: along
    property bool jump: false
    onAlongChanged: {
        jump = !card.shown;
        slideAt = along;
        jump = false;
    }
    Behavior on slideAt {
        id: slideSpring
        enabled: panel.slides && !panel.jump && !Theme.reducedMotion
        SpringAnimation { spring: 3.2; damping: 0.32; epsilon: 0.25 }
    }
    property real slideLag: 0
    onSlideAtChanged: slideLag = Math.min(Theme.space4 * 4, Math.abs(along - slideAt) * 0.35)
    // Sliding, it's kept within the bar as it is now (ShellState.barExtent), clear of its
    // rounded ends: the bar stretches out first and the liquid follows, never hanging over.
    readonly property var barNow: screen && slides ? ShellState.barExtent[screen.name] : undefined
    readonly property real barLo: barNow ? barNow.from + Theme.liquidFillet + Theme.radiusBar : -Infinity
    readonly property real barHi: barNow ? barNow.to - Theme.liquidFillet - Theme.radiusBar : Infinity
    readonly property real freeSize: (vertical ? contentHeight : contentWidth) + (slides ? slideLag : 0)
    readonly property real cardSize: barNow ? Math.max(0, Math.min(freeSize, barHi - barLo)) : freeSize
    readonly property real slideStart: Math.max(barLo, Math.min(Math.max(fillet + Theme.space2, Math.min(slideAt - cardSize / 2, room - cardSize - fillet - Theme.space2)), barHi - cardSize))

    anchors {
        bottom: edge === "bottom" || (vertical && fromEnd)
        top: edge === "top" || (vertical && !fromEnd)
        left: edge === "left" || (!vertical && !fromEnd)
        right: edge === "right" || (!vertical && fromEnd)
    }
    margins {
        bottom: edge === "bottom" ? Theme.barTop : vertical && fromEnd ? endInset : 0
        top: edge === "top" ? Theme.barTop : vertical && !fromEnd && !slides ? start : 0
        left: edge === "left" ? Theme.barTop : !vertical && !fromEnd && !slides ? start : 0
        right: edge === "right" ? Theme.barTop : !vertical && fromEnd ? endInset : 0
    }

    // Tells the taskbar how far along it this reaches while it shows (ShellState.barReach).
    property string reachKey: ""
    Component.onCompleted: reachKey = ShellState.newReachKey()
    // Sliding, it also takes in where it's going, so the bar is there before it is.
    readonly property real slideTo: Math.max(fillet + Theme.space2, Math.min(along - (vertical ? contentHeight : contentWidth) / 2, room - (vertical ? contentHeight : contentWidth) - fillet - Theme.space2))
    readonly property real reachFrom: Math.min(vertical ? originY + card.y : originX + card.x, slides ? (vertical ? originY : originX) + slideTo : Infinity)
    readonly property real reachTo: Math.max((vertical ? originY + card.y + card.height : originX + card.x + card.width), slides ? (vertical ? originY : originX) + slideTo + (vertical ? contentHeight : contentWidth) : -Infinity)
    function report() {
        if (card.shown && screen) ShellState.setReach(reachKey, screen.name, reachFrom, reachTo);
        else ShellState.clearReach(reachKey);
    }
    onReachFromChanged: report()
    onReachToChanged: report()
    Connections {
        target: card
        function onShownChanged() { panel.report(); }
    }
    Component.onDestruction: ShellState.clearReach(reachKey)

    Liquid {
        id: card
        edge: panel.edge
        open: panel.open
        x: panel.vertical ? (panel.edge === "right" ? panel.width - width : 0) : panel.slides ? panel.slideStart : panel.fillet
        y: panel.vertical ? (panel.slides ? panel.slideStart : panel.fillet) : (panel.edge === "bottom" ? panel.height - height : 0)
        width: panel.vertical ? panel.contentWidth : panel.cardSize
        height: panel.vertical ? panel.cardSize : panel.contentHeight
    }
}
