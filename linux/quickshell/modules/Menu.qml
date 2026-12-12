// The shell's menus (ShellState.menu): 220 px cards of 30 px rows with ticks, shortcuts (mono,
// at the right), separators and submenus that open beside their row on hover; destructive rows
// in red. One per screen, over everything; a click outside, Escape, or
// choosing a row closes it. Arrows and Enter work too.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

PanelWindow {
    id: root

    required property var modelData
    screen: modelData

    // The menu shown, kept while its liquid is drawn back in after it closes.
    readonly property bool open: ShellState.menu !== null && ShellState.menu.screen === modelData.name
    property var menu: null
    readonly property var current: ShellState.menu
    onCurrentChanged: if (open) menu = current
    property var submenu: null
    property real submenuY: 0
    property int selected: -1

    visible: open || main.shown
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "graphite-menu"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    // Only the menus take the pointer, and nothing once closed (while it drains).
    mask: Region {
        Region { item: root.open ? main : nothing }
        Region { item: root.open ? side : nothing }
    }
    Item { id: nothing }

    Binding {
        target: ShellState
        property: "barMenuShown"
        value: root.modelData.name
        when: root.fromBar && main.shown
        restoreMode: Binding.RestoreValue
    }

    onMenuChanged: {
        submenu = null;
        selected = -1;
        if (open) {
            keys.forceActiveFocus();
            if (main.open) main.again();
            else main.open = true;
        }
    }
    onOpenChanged: if (!open) main.open = false

    HyprlandFocusGrab {
        windows: [root]
        active: root.open
        onCleared: ShellState.menu = null
    }

    function choose(item) {
        if (!item || item.separator || item.enabled === false) return;
        if (item.submenu) return;
        ShellState.menu = null;
        if (item.action) item.action();
    }

    function rows() {
        return menu ? menu.items.filter(item => item && item.visible !== false) : [];
    }

    function step(delta) {
        const list = rows();
        for (let index = selected + delta, tries = 0; tries < list.length; index += delta, tries++) {
            const wrapped = (index + list.length) % list.length;
            if (!list[wrapped].separator && list[wrapped].enabled !== false) {
                selected = wrapped;
                return;
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            const list = root.rows();
            if (event.key === Qt.Key_Escape) ShellState.menu = null;
            else if (event.key === Qt.Key_Down) root.step(1);
            else if (event.key === Qt.Key_Up) root.step(-1);
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && list[root.selected]) {
                if (list[root.selected].submenu) root.submenu = list[root.selected].submenu;
                else root.choose(list[root.selected]);
            } else return;
            event.accepted = true;
        }
    }

    // A menu is a drop of the liquid (Liquid.qml): it lands where it was asked for and spreads
    // out; a menu from the bar pours out of the bar's top instead.
    component MenuList: Liquid {
        id: box

        property var items: []
        property bool isSide: false

        width: Math.max(220, column.implicitWidth + 5 * 2)
        height: column.implicitHeight + 5 * 2
        radius: Theme.radiusCard

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 5
            spacing: 0

            Repeater {
                model: box.items.filter(item => item && item.visible !== false)

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool highlighted: (mouse.containsMouse || (!box.isSide && root.selected === index)) && modelData.enabled !== false

                    Layout.fillWidth: true
                    implicitWidth: line.implicitWidth + Theme.space3 * 2
                    implicitHeight: modelData.separator ? 9 : 30

                    // 1 px, with 4 px above and below.
                    Rectangle {
                        visible: row.modelData.separator === true
                        anchors.verticalCenter: parent.verticalCenter
                        x: -5
                        width: parent.width + 10
                        height: 1
                        color: Theme.divider
                    }

                    Rectangle {
                        visible: !row.modelData.separator
                        anchors.fill: parent
                        radius: Theme.radiusSm
                        color: row.highlighted || (!box.isSide && root.submenu !== null && root.submenu === row.modelData.submenu) ? (row.modelData.danger ? Theme.tint(Theme.danger, 0.12) : Theme.hoverIcon) : "transparent"

                        RowLayout {
                            id: line
                            anchors.fill: parent
                            anchors.leftMargin: Theme.space2
                            anchors.rightMargin: Theme.space2
                            spacing: Theme.space2

                            Item {
                                implicitWidth: 16
                                implicitHeight: 16
                                visible: box.items.some(item => item && item.checked !== undefined) || row.modelData.colour !== undefined

                                Glyph {
                                    anchors.centerIn: parent
                                    visible: row.modelData.checked === true
                                    name: "object-select-symbolic"
                                    implicitSize: 14
                                    tint: Theme.accentText
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: row.modelData.colour !== undefined && row.modelData.checked !== true
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: row.modelData.colour || "transparent"
                                }
                            }

                            UiText {
                                Layout.fillWidth: true
                                text: row.modelData.text || ""
                                color: row.modelData.danger ? Theme.danger : Theme.ink
                                opacity: row.modelData.enabled === false ? 0.4 : 1
                            }

                            UiText {
                                visible: !!row.modelData.hint
                                text: row.modelData.hint || ""
                                color: Theme.inkFaint
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.sectionSize
                            }

                            Glyph {
                                visible: !!row.modelData.submenu
                                name: "go-next-symbolic"
                                implicitSize: 14
                                tint: Theme.inkFaint
                            }
                        }
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !row.modelData.separator && row.modelData.enabled !== false
                        onEntered: {
                            if (box.isSide) return;
                            root.selected = row.index;
                            if (row.modelData.submenu) {
                                root.submenu = row.modelData.submenu;
                                root.submenuY = box.y + row.y;
                            } else {
                                root.submenu = null;
                            }
                        }
                        onClicked: {
                            if (row.modelData.submenu) {
                                root.submenu = row.modelData.submenu;
                                root.submenuY = box.y + row.y;
                            } else {
                                root.choose(row.modelData);
                            }
                        }
                    }
                }
            }
        }
    }

    // Opened from the bar (Bar.qml's at()), it sits on the bar's inner side and pours out of it.
    readonly property bool fromBar: !!menu && !!menu.fromBar
    readonly property real fillet: fromBar ? Theme.liquidFillet : 0

    MenuList {
        id: main
        edge: root.fromBar ? Theme.barEdge : ""
        items: root.menu ? root.menu.items : []
        x: !root.menu ? 0
            : root.fromBar && Theme.barEdge === "left" ? Theme.barTop
            : root.fromBar && Theme.barEdge === "right" ? root.width - Theme.barTop - width
            : Math.max(Theme.space2 + root.fillet, Math.min(root.menu.x, root.width - width - Theme.space2 - root.fillet))
        y: !root.menu ? 0
            : root.fromBar && Theme.barEdge === "bottom" ? root.height - Theme.barTop - height
            : root.fromBar && Theme.barEdge === "top" ? Theme.barTop
            : Math.max(Theme.space2 + root.fillet, Math.min(root.menu.above ? root.menu.y - height : root.menu.y, root.height - height - Theme.space2 - root.fillet))
        // A drop lands from the corner it was opened at.
        originX: root.menu ? Math.max(0, Math.min(width, root.menu.x - x)) : 0
        originY: root.menu && root.menu.above ? height : 0
    }

    // Beside its row: to the right when there is room, else to the left.
    MenuList {
        id: side
        isSide: true
        open: root.open && root.submenu !== null
        property var lastItems: []
        items: root.submenu || lastItems
        onItemsChanged: if (root.submenu) lastItems = root.submenu
        x: main.x + main.width + width + 4 <= root.width ? main.x + main.width + 4 : main.x - width - 4
        originX: x > main.x ? 0 : width
        originY: Theme.space3
        // Off the screen while closed, so its part of the window's input region is nowhere.
        y: shown ? Math.max(Theme.space2, Math.min(root.submenuY - Theme.space1, root.height - height - Theme.space2)) : -10000
    }
}
