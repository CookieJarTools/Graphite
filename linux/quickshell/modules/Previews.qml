// Live pictures of a running app's windows (up to four), over its pill after a moment's
// hover; a click brings that window forward, its × closes just that window. They stay while
// the pointer is on the pill or on them, and go a little after it leaves both (Bar.qml
// times that).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.services

PanelWindow {
    id: root

    property var bar: null

    readonly property var item: bar && bar.previewRef !== "" ? Taskbar.items.find(candidate => candidate.ref === bar.previewRef) || null : null
    readonly property var windows: item ? item.windows.slice(0, 4) : []
    readonly property bool open: windows.length > 0

    visible: open || frame.shown
    anchors {
        bottom: true
        left: true
    }
    // Poured out of the bar's top over the pill (Liquid.qml); kept in place while it drains.
    property real heldWidth: 200
    property real heldHeight: 100
    readonly property real cardsWidth: cards.implicitWidth + Theme.space2 * 2
    readonly property real cardsHeight: cards.implicitHeight + Theme.space2 * 2
    onCardsWidthChanged: if (open && cardsWidth > Theme.space2 * 2) heldWidth = cardsWidth
    onCardsHeightChanged: if (open && cardsHeight > Theme.space2 * 2) heldHeight = cardsHeight
    property real lastX: 0
    readonly property real centreX: bar && bar.previewRef !== "" ? bar.previewX : lastX
    onCentreXChanged: if (bar && bar.previewRef !== "") lastX = bar.previewX
    margins {
        bottom: Theme.barTop
        left: Math.max(Theme.space2, Math.min(centreX - implicitWidth / 2, screen.width - implicitWidth - Theme.space2))
    }
    exclusiveZone: 0
    implicitWidth: heldWidth + Theme.liquidFillet * 2
    implicitHeight: heldHeight
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "graphite-panel"


    HoverHandler {
        onHoveredChanged: {
            if (!root.bar) return;
            root.bar.previewsHovered = hovered;
            if (!hovered) root.bar.hoverChanged("", 0);
        }
    }

    Liquid {
        id: frame
        x: Theme.liquidFillet
        width: root.heldWidth
        height: root.heldHeight
        open: root.open

        RowLayout {
            id: cards
            anchors.centerIn: parent
            spacing: Theme.space2

            Repeater {
                model: root.windows

                Rectangle {
                    id: card

                    required property var modelData
                    readonly property var toplevel: Taskbar.toplevelFor(modelData.hwnd)

                    implicitWidth: 220
                    implicitHeight: 156
                    radius: Theme.radiusMd
                    color: cardHover.hovered ? Theme.surface300 : "transparent"

                    // A HoverHandler rather than the MouseArea's hover, so the card stays lit
                    // while the pointer is on its close button.
                    HoverHandler {
                        id: cardHover
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Theme.space2
                        spacing: Theme.space2

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.rightMargin: closeButton.width
                            spacing: Theme.space2

                            IconImage {
                                implicitSize: 16
                                source: Apps.iconFor(root.item ? root.item.key : "", root.item ? root.item.icon : "")
                            }

                            UiText {
                                Layout.fillWidth: true
                                text: card.modelData.title || "Untitled window"
                                font.pixelSize: Theme.hintSize
                            }

                            Rectangle {
                                visible: !!card.modelData.tag
                                implicitWidth: 8
                                implicitHeight: 8
                                radius: 4
                                color: card.modelData.tag ? Taskbar.tagColour(card.modelData.tag.color) : "transparent"
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Theme.radiusSm
                            color: Theme.surface100
                            clip: true

                            ScreencopyView {
                                anchors.fill: parent
                                visible: !card.modelData.minimized
                                captureSource: root.open && !card.modelData.minimized && card.toplevel ? card.toplevel.wayland : null
                                live: true
                                constraintSize: Qt.size(width, height)
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                visible: card.modelData.minimized
                                spacing: Theme.space1

                                IconImage {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitSize: 32
                                    source: Apps.iconFor(root.item ? root.item.key : "", root.item ? root.item.icon : "")
                                }

                                UiText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "Minimised"
                                    color: Theme.inkMuted
                                    font.pixelSize: Theme.hintSize
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.bar.previewRef = "";
                            Taskbar.focusWindow(card.modelData.hwnd);
                        }
                    }

                    // Above the MouseArea so its click closes the window instead of focusing it.
                    // The previews stay open, and the card goes once the window has closed.
                    Rectangle {
                        id: closeButton
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: Theme.space2 - 2
                        anchors.rightMargin: Theme.space2 - 2
                        width: 20
                        height: 20
                        radius: Theme.radiusSm
                        opacity: cardHover.hovered ? 1 : 0
                        color: closeMouse.containsMouse ? Theme.surface200 : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.durationInstant } }

                        Glyph {
                            anchors.centerIn: parent
                            implicitSize: 12
                            name: "window-close-symbolic"
                            tint: closeMouse.containsMouse ? Theme.ink : Theme.inkMuted
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: Taskbar.closeWindow(card.modelData.hwnd)
                        }
                    }
                }
            }
        }
    }
}
