// One screen's bar, a pill floating 14 px over the bottom edge, and what opens from it: quick
// settings and the calendar at its right end, the tray icons over the chevron, a pill's window
// list or folder, window previews, the tag panel. Its strip is kept clear of windows unless it
// auto-hides (always, or while the focused window is maximised); then, a few seconds after
// the shell starts, it slides down and fades, leaving a small handle at the edge, and comes
// back when the pointer touches the bottom edge.
//
// One pointer area covers the pills: a click starts or brings forward, a pill with several
// windows (or a folder) opens its list, a right click its menu, a middle click a new window;
// hovering a running app shows its windows; dragging moves a pill, and holding it over the
// middle of another for half a second makes a folder of the two.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services

Scope {
    id: scope

    required property var modelData
    readonly property string screenName: modelData.name

    // ---------- hiding ----------

    readonly property var taskbar: ShellSettings.taskbar || {}
    readonly property bool maximisedHere: {
        const active = Hyprland.activeToplevel;
        if (!active || !active.lastIpcObject || !active.monitor || active.monitor.name !== screenName) return false;
        const workspace = active.lastIpcObject.workspace;
        return active.lastIpcObject.fullscreen > 0 && !(workspace && String(workspace.name).startsWith("special:"));
    }
    // An empty workspace has nothing the bar would be in the way of: it stays.
    readonly property var workspaceHere: {
        const monitor = Hyprland.monitorFor(modelData);
        return monitor ? monitor.activeWorkspace : null;
    }
    readonly property bool emptyHere: workspaceHere !== null && Array.from(workspaceHere.toplevels.values).length === 0
    readonly property bool autoHide: !emptyHere && (!!taskbar.alwaysAutoHide || (!!taskbar.autoHideWhenMaximised && maximisedHere))
    // Shown for a moment when the shell starts, so it can be found, then hidden if it auto-hides.
    property bool revealed: true
    Timer {
        interval: 3200
        running: true
        onTriggered: if (!pillHover.hovered && !edgeMouse.containsMouse) scope.revealed = false
    }
    readonly property bool inUse: ShellState.launcherOpen || ShellState.launcherShown || (ShellState.barBusy && (ShellState.panelScreen === screenName || (ShellState.popover && ShellState.popover.screen === screenName)
        || (ShellState.menu && ShellState.menu.screen === screenName) || (ShellState.tagPanel && ShellState.tagPanel.screen === screenName)))
        || (Menus.trayAt !== null && Menus.trayAt.screen === screenName) || previewRef !== "" || dragRef !== ""
        || genie.busy
        // Up until what poured out of it has been drawn back in.
        || quickPanel.visible || calendarPanel.visible || trayPanel.visible || popoverPanel.visible || tagPanel.visible
        || (ShellState.barMenuShown === screenName)
    // Held down while the desktop is revealed at sign-in (Reveal.qml), so it rises in after.
    readonly property bool shown: !ShellState.introducing && (!autoHide || revealed || inUse)

    onShownChanged: if (!shown) ShellState.closePanels()

    // A fullscreen window (a game, say) covers Hyprland's Top layer, even while another window
    // has the focus over it. While the bar is wanted over one (the launcher, a panel, the edge
    // touched), it and what pours out of it go up to the Overlay layer, and stay there until it
    // has drained away again; otherwise the launcher would rise out of a bar that isn't there.
    readonly property bool fullscreenHere: workspaceHere !== null && !!workspaceHere.hasFullscreen
    // (Brought back by the edge, not just shown for a moment as the shell starts.)
    property bool edgeBrought: false
    onRevealedChanged: if (!revealed) edgeBrought = false
    readonly property bool wantedOver: inUse || (autoHide && revealed && edgeBrought)
    property bool overFullscreen: wantedOver
    onWantedOverChanged: {
        if (wantedOver) {
            settleUnder.stop();
            overFullscreen = true;
        } else {
            settleUnder.restart();
        }
    }
    Timer {
        id: settleUnder
        interval: Math.max(Theme.durationBarMove, Theme.durationLiquidOut, Theme.durationBarFade) + 200
        onTriggered: scope.overFullscreen = false
    }
    readonly property int layer: fullscreenHere && overFullscreen ? WlrLayer.Overlay : WlrLayer.Top

    // Brought back by the edge, it goes again once the pointer is not on it.
    Timer {
        id: hideAgain
        interval: 700
        onTriggered: {
            if (pillHover.hovered || edgeMouse.containsMouse) return;
            scope.revealed = false;
        }
    }

    // ---------- previews ----------

    property string previewRef: ""
    property real previewX: 0
    property bool previewsHovered: false
    property string hoverRef: ""

    Timer {
        id: showPreviews
        onTriggered: {
            const item = scope.itemByRef(scope.hoverRef);
            if (!item || item.type !== "app" || !item.running || ShellState.popover || scope.dragRef) return;
            scope.previewRef = scope.hoverRef;
            scope.previewX = scope.hoverX;
        }
    }

    Timer {
        id: closePreviews
        interval: 600
        onTriggered: {
            if (scope.previewsHovered || (scope.hoverRef !== "" && scope.hoverRef === scope.previewRef)) return;
            scope.previewRef = "";
        }
    }

    property real hoverX: 0

    function hoverChanged(ref, x) {
        if (ref === hoverRef) return;
        hoverRef = ref;
        hoverX = x;
        if (ref === "") {
            showPreviews.stop();
            closePreviews.restart();
            return;
        }
        if (previewRef !== "" && ref !== previewRef) {
            const item = itemByRef(ref);
            if (!item || item.type !== "app" || !item.running) {
                closePreviews.restart();
                return;
            }
        }
        showPreviews.interval = previewRef !== "" ? 80 : 450;
        showPreviews.restart();
    }

    // ---------- dragging ----------

    property string dragRef: ""
    property var dragOrder: null   // refs, while dragging
    property string mergeRef: ""
    property string mergeCandidate: ""
    property real ghostX: 0

    readonly property var shownItems: {
        const items = Taskbar.items;
        if (!dragOrder) return items;
        const byRef = {};
        for (const item of items) byRef[item.ref] = item;
        return dragOrder.map(ref => byRef[ref]).filter(Boolean);
    }

    function itemByRef(ref) {
        return Taskbar.items.find(item => item.ref === ref) || null;
    }

    Timer {
        id: mergeHold
        interval: 500
        onTriggered: scope.mergeRef = scope.mergeCandidate
    }

    // Pills seen before do not grow in again when the bar is rebuilt.
    property var seenRefs: ({})

    // ---------- the bar ----------

    PanelWindow {
        id: bar

        screen: scope.modelData
        // Along its edge of the screen (Theme.barEdge), the whole length of it.
        anchors {
            bottom: Theme.barEdge !== "top"
            top: Theme.barEdge !== "bottom"
            left: Theme.barEdge !== "right"
            right: Theme.barEdge !== "left"
        }
        // Room beside the pill for its shadow; only the pill takes the pointer (mask, below).
        implicitHeight: Theme.barTop + shadowRoom
        implicitWidth: Theme.barTop + shadowRoom
        readonly property real shadowRoom: 32
        exclusiveZone: scope.autoHide ? 0 : Theme.barTop
        color: "transparent"
        WlrLayershell.namespace: "graphite-bar"
        WlrLayershell.layer: scope.layer
        // Only the bar itself takes the pointer; the strip around it shows the backdrop.
        // Attached and drained away, nothing of it takes the pointer.
        mask: Region { item: Theme.barFloating || scope.shown ? pill : noInput }
        Item { id: noInput }

        // Its shadow falls towards its edge, and goes while something pours out of it (over
        // the join it drew a line).
        RectangularShadow {
            anchors.fill: pill
            readonly property bool pouring: quickPanel.visible || calendarPanel.visible || trayPanel.visible || popoverPanel.visible
                || tagPanel.visible || ShellState.barMenuShown === scope.screenName || genie.busy
            opacity: Theme.barFloating ? pill.opacity * (pouring ? 0 : 1) : 0
            Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
            offset.x: Theme.barEdge === "left" ? -16 : Theme.barEdge === "right" ? 16 : 0
            offset.y: Theme.barEdge === "top" ? -16 : Theme.barEdge === "bottom" ? 16 : 0
            blur: 40
            spread: -8
            radius: Theme.radiusBar
            color: Qt.rgba(0, 0, 0, Theme.dark ? 0.5 : 0.18)
        }

        // Attached to the edge (not floating), the bar is liquid welling up out of the edge of the
        // screen, joined to it by fillets at its ends (Liquid.qml): it pours out narrow and
        // spreads along the edge, and drains back into it to hide. The pill above it holds the
        // buttons and takes the pointer.
        Liquid {
            id: edgeLiquid
            visible: !Theme.barFloating
            // Stretched out (on a spring) to reach under anything poured out of it that's wider
            // than it is, with room for that one's fillets and its own rounded end.
            readonly property real margin: Theme.liquidFillet + Theme.radiusBar
            readonly property var reach: {
                let from = Infinity, to = -Infinity;
                for (const key in ShellState.barReach) {
                    const entry = ShellState.barReach[key];
                    if (entry.screen !== scope.screenName) continue;
                    from = Math.min(from, entry.from - margin);
                    to = Math.max(to, entry.to + margin);
                }
                return { from: from, to: to };
            }
            readonly property real pillFrom: pill.vertical ? pill.y : pill.x
            readonly property real pillTo: pillFrom + (pill.vertical ? pill.height : pill.width)
            property real growFrom: Math.max(0, Math.min(pillFrom, reach.from))
            property real growTo: Math.min(pill.vertical ? bar.height : bar.width, Math.max(pillTo, reach.to))
            // While something's poured out of it, its ends move with that, frame for frame;
            // otherwise (its own size changing) they settle on a spring.
            readonly property bool following: reach.from !== Infinity
            Behavior on growFrom { enabled: !Theme.reducedMotion && !edgeLiquid.following; SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
            Behavior on growTo { enabled: !Theme.reducedMotion && !edgeLiquid.following; SpringAnimation { spring: 4; damping: 0.4; epsilon: 0.25 } }
            x: pill.vertical ? pill.x : growFrom
            y: pill.vertical ? growFrom : pill.y
            width: pill.vertical ? pill.width : growTo - growFrom
            height: pill.vertical ? growTo - growFrom : pill.height
            edge: Theme.barEdge
            radius: Theme.radiusBar
            shadow: false
            open: !Theme.barFloating && scope.shown
        }

        // Out (all but settled): something can pour out of it now.
        readonly property bool barReady: scope.shown && (Theme.barFloating ? pill.opacity > 0.9 : edgeLiquid.pour >= 0.85 && edgeLiquid.settle >= 0.75)
        onBarReadyChanged: ShellState.setBarReady(scope.screenName, barReady)
        Component.onCompleted: ShellState.setBarReady(scope.screenName, barReady)

        // Hiding: 84 px off its edge and faded out; back the same way. The pill itself moves
        // (not something around it), so the input region (mask) follows it.
        Rectangle {
            id: pill

            readonly property bool vertical: Theme.barVertical
            readonly property string edge: Theme.barEdge
            // Its length along the edge, and where along it it sits (Theme.barAlign).
            readonly property real length: Math.min((vertical ? row.implicitHeight : row.implicitWidth) + Theme.barPadding * 2,
                (vertical ? parent.height : parent.width) - Theme.space4 * 2)
            readonly property real room: vertical ? parent.height : parent.width
            readonly property real endGap: Theme.barFloating ? Theme.space4 : 0
            readonly property real start: Theme.barAlign === "start" ? endGap
                : Theme.barAlign === "end" ? room - length - endGap
                : (room - length) / 2
            // Across: the inset from its edge, and off the edge while hidden.
            // (Attached, it doesn't move: it pours out of the edge and drains back into it.)
            readonly property real away: scope.shown || !Theme.barFloating ? 0 : Theme.move(84)
            readonly property real across: edge === "bottom" || edge === "right"
                ? (vertical ? parent.width : parent.height) - Theme.taskbarHeight - Theme.barInset + away
                : Theme.barInset - away

            // The liquid everything else pours out of (Liquid.qml): it comes back with a
            // little bounce under its own weight, and stretches and settles as apps come and go.
            x: vertical ? across : start
            y: vertical ? start : across
            Behavior on x {
                enabled: pill.vertical && !Theme.reducedMotion
                NumberAnimation { duration: scope.shown ? Theme.durationLiquidIn : Theme.durationBarMove; easing.type: scope.shown ? Easing.OutBack : Easing.InBack; easing.overshoot: 1.2 }
            }
            Behavior on y {
                enabled: !pill.vertical && !Theme.reducedMotion
                NumberAnimation { duration: scope.shown ? Theme.durationLiquidIn : Theme.durationBarMove; easing.type: scope.shown ? Easing.OutBack : Easing.InBack; easing.overshoot: 1.2 }
            }
            opacity: scope.shown || !Theme.barFloating ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.durationBarFade; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
            width: vertical ? Theme.taskbarHeight : length
            height: vertical ? length : Theme.taskbarHeight
            Behavior on width {
                enabled: !pill.vertical && !Theme.reducedMotion
                NumberAnimation { duration: Theme.durationLiquidIn; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
            Behavior on height {
                enabled: pill.vertical && !Theme.reducedMotion
                NumberAnimation { duration: Theme.durationLiquidIn; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
            // Attached to the edge, its side against the edge is square.
            readonly property real outer: Theme.barFloating ? Theme.radiusBar : 0
            topLeftRadius: edge === "top" || edge === "left" ? outer : Theme.radiusBar
            topRightRadius: edge === "top" || edge === "right" ? outer : Theme.radiusBar
            bottomLeftRadius: edge === "bottom" || edge === "left" ? outer : Theme.radiusBar
            bottomRightRadius: edge === "bottom" || edge === "right" ? outer : Theme.radiusBar
            color: Theme.barFloating ? Theme.liquid : "transparent"

            HoverHandler {
                id: pillHover
                onHoveredChanged: {
                    if (hovered) hideAgain.stop();
                    else if (scope.autoHide) hideAgain.restart();
                }
            }

            // A right click on the bar's empty part: its own menu.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: event => Menus.open(scope.at(pill.vertical ? event.y + pill.y : event.x + pill.x), Menus.barItems())
            }

            // Across the bar, or down it on a side.
            GridLayout {
                id: row
                // Attached, it shows as the liquid fills.
                opacity: Theme.barFloating || Theme.reducedMotion ? 1 : Math.max(0, Math.min(1, (Math.min(edgeLiquid.pour, edgeLiquid.spread) - 0.5) / 0.4))
                anchors.centerIn: parent
                flow: pill.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: Theme.space1
                columnSpacing: Theme.space1

                BarButton {
                    id: launcherButton
                    implicitWidth: Theme.barButton
                    implicitHeight: Theme.barButton
                    glyph: "view-app-grid-symbolic"
                    label: "Launcher"
                    active: ShellState.launcherOpen
                    onClicked: ShellState.toggleLauncher()

                    // Where the bar's middle is, for the launcher to pour out of it.
                    function tell() {
                        const centre = pill.mapToItem(null, pill.width / 2, pill.height / 2);
                        const along = Object.assign({}, ShellState.launcherAlong);
                        along[scope.screenName] = pill.vertical ? centre.y : centre.x;
                        ShellState.launcherAlong = along;
                    }
                    Connections {
                        target: ShellState
                        function onLauncherOpenChanged() { if (ShellState.launcherOpen) launcherButton.tell(); }
                    }
                }

                // The dividers: 1 x 24 px hairlines.
                Rectangle {
                    visible: apps.visible
                    Layout.margins: 2
                    Layout.alignment: Qt.AlignCenter
                    implicitWidth: pill.vertical ? 24 : 1
                    implicitHeight: pill.vertical ? 1 : 24
                    color: Theme.border
                }

                Item {
                    id: apps
                    implicitWidth: pill.vertical ? Theme.barButton : pills.implicitWidth
                    implicitHeight: pill.vertical ? pills.implicitHeight : Theme.barButton
                    visible: scope.shownItems.length > 0

                    Grid {
                        id: pills
                        spacing: Theme.space1
                        columns: pill.vertical ? 1 : Math.max(1, repeater.count)

                        Repeater {
                            id: repeater
                            model: scope.shownItems

                            TaskButton {
                                hovered: scope.hoverRef === modelData.ref && scope.dragRef === ""
                                pressed: pointer.pressed && pointer.pressRef === modelData.ref && scope.dragRef === ""
                                lifted: scope.dragRef === modelData.ref
                                mergeTarget: scope.mergeRef === modelData.ref
                                fresh: {
                                    const seen = scope.seenRefs[modelData.ref] === true;
                                    scope.seenRefs[modelData.ref] = true;
                                    return !seen;
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: pointer

                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        property real pressX: 0
                        property string pressRef: ""

                        // Positions along the bar: x across the screen, y down a side.
                        function alongOf(event) {
                            return pill.vertical ? event.y : event.x;
                        }

                        function startOf(button) {
                            return pill.vertical ? button.y : button.x;
                        }

                        function sizeOf(button) {
                            return pill.vertical ? button.height : button.width;
                        }

                        function pillAt(at) {
                            for (let index = 0; index < repeater.count; index++) {
                                const button = repeater.itemAt(index);
                                if (button && at >= startOf(button) && at < startOf(button) + sizeOf(button)) return button;
                            }
                            return null;
                        }

                        // Where the bar's apps start, along the screen.
                        function origin() {
                            return pill.vertical ? pill.y + row.y + apps.y : pill.x + row.x + apps.x;
                        }

                        function centreOf(button) {
                            return origin() + startOf(button) + sizeOf(button) / 2;
                        }

                        onPositionChanged: event => {
                            const button = pillAt(alongOf(event));
                            if (scope.dragRef === "") {
                                scope.hoverChanged(button ? button.item.ref : "", button ? centreOf(button) : 0);
                                if (pressed && pressRef !== "" && Math.abs(alongOf(event) - pressX) > 5 && (event.buttons & Qt.LeftButton)) {
                                    scope.dragRef = pressRef;
                                    scope.dragOrder = Taskbar.items.map(item => item.ref);
                                    scope.previewRef = "";
                                    ShellState.closePanels();
                                }
                                return;
                            }
                            scope.ghostX = origin() + alongOf(event);
                            if (!button || button.item.ref === scope.dragRef) {
                                mergeHold.stop();
                                scope.mergeCandidate = "";
                                scope.mergeRef = "";
                                return;
                            }
                            // The middle half of another pill: hold to make a folder. Its outer
                            // quarters: move past it.
                            const within = (alongOf(event) - startOf(button)) / sizeOf(button);
                            if (within > 0.25 && within < 0.75) {
                                if (scope.mergeCandidate !== button.item.ref) {
                                    scope.mergeCandidate = button.item.ref;
                                    scope.mergeRef = "";
                                    mergeHold.restart();
                                }
                                return;
                            }
                            mergeHold.stop();
                            scope.mergeCandidate = "";
                            scope.mergeRef = "";
                            const order = scope.dragOrder.filter(ref => ref !== scope.dragRef);
                            const target = order.indexOf(button.item.ref);
                            order.splice(within >= 0.75 ? target + 1 : target, 0, scope.dragRef);
                            if (order.join("\n") !== scope.dragOrder.join("\n")) scope.dragOrder = order;
                        }

                        onPressed: event => {
                            const button = pillAt(alongOf(event));
                            pressX = alongOf(event);
                            pressRef = button ? button.item.ref : "";
                        }

                        onReleased: event => {
                            if (scope.dragRef !== "") {
                                const source = scope.dragRef;
                                const target = scope.mergeRef;
                                const order = scope.dragOrder;
                                scope.dragRef = "";
                                scope.dragOrder = null;
                                scope.mergeRef = "";
                                scope.mergeCandidate = "";
                                mergeHold.stop();
                                if (target) {
                                    const result = Taskbar.merge(source, target);
                                    if (result && result.created) scope.openFolder("folder:" + result.id, true);
                                } else {
                                    Taskbar.reorder(order);
                                }
                                return;
                            }
                            const button = pillAt(alongOf(event));
                            if (!button || button.item.ref !== pressRef) return;
                            scope.press(button.item, event.button, centreOf(button));
                        }

                        onExited: if (scope.dragRef === "") scope.hoverChanged("", 0)
                    }

                    // The dragged pill, under the pointer.
                    Rectangle {
                        visible: scope.dragRef !== ""
                        x: pill.vertical ? -4 : scope.ghostX - pill.x - row.x - apps.x - width / 2
                        y: pill.vertical ? scope.ghostX - pill.y - row.y - apps.y - height / 2 : -4
                        width: Theme.barButton
                        height: Theme.barButton
                        radius: Theme.radiusCard
                        color: Theme.raised
                        border.color: Theme.border
                        border.width: 1
                        opacity: 0.92

                        Glyph {
                            anchors.centerIn: parent
                            implicitSize: 20
                            readonly property var item: scope.itemByRef(scope.dragRef)
                            source: item ? (item.type === "folder" ? Quickshell.iconPath("folder", "folder") : Apps.iconFor(item.key, item.icon)) : ""
                        }
                    }
                }

                Rectangle {
                    Layout.margins: 2
                    Layout.alignment: Qt.AlignCenter
                    implicitWidth: pill.vertical ? 24 : 1
                    implicitHeight: pill.vertical ? 1 : 24
                    color: Theme.border
                }

                BarButton {
                    id: chevron
                    implicitWidth: Theme.barButton
                    implicitHeight: Theme.barButton
                    glyph: ({ bottom: "pan-up-symbolic", top: "pan-down-symbolic", left: "pan-end-symbolic", right: "pan-start-symbolic" })[Theme.barEdge]
                    label: "Show hidden icons"
                    active: ShellState.panel === "tray" && ShellState.panelScreen === scope.screenName
                    onClicked: ShellState.togglePanel("tray", scope.screenName)
                }

                StatusButton {
                    active: ShellState.panel === "quick" && ShellState.panelScreen === scope.screenName
                    onClicked: ShellState.togglePanel("quick", scope.screenName)
                }

                // Notifications live in the calendar panel, with the month. A right (or middle)
                // click turns do not disturb on and off; the bell is struck through while on.
                BarButton {
                    implicitWidth: Theme.barButton
                    implicitHeight: Theme.barButton
                    glyph: Notifs.quiet ? "notifications-disabled-symbolic" : "notifications-symbolic"
                    label: Notifs.quiet ? "Notifications (do not disturb is on)" : "Notifications"
                    active: ShellState.panel === "calendar" && ShellState.panelScreen === scope.screenName
                    takesRightClick: true
                    onClicked: ShellState.togglePanel("calendar", scope.screenName)
                    onRightClicked: Notifs.toggleQuiet()

                    Rectangle {
                        visible: Notifs.unseen && !Notifs.quiet
                        x: parent.width / 2 + 4
                        y: 11
                        width: 7
                        height: 7
                        radius: 3.5
                        color: Theme.accent
                        border.color: Theme.panel
                        border.width: 1.5
                    }
                }

                Clock {
                    active: ShellState.panel === "calendar" && ShellState.panelScreen === scope.screenName
                    onClicked: ShellState.togglePanel("calendar", scope.screenName)
                }

                BarButton {
                    implicitWidth: Theme.barButton
                    implicitHeight: Theme.barButton
                    glyph: "system-lock-screen-symbolic"
                    label: "Lock"
                    onClicked: {
                        ShellState.closePanels();
                        ShellState.locked = true;
                    }
                }
            }
        }
    }

    // While the bar auto-hides: the screen's edge it's on, which brings it back when touched
    // (and keeps it while the pointer rests there), with a handle in the middle while hidden.
    // A few pixels only: it takes the clicks meant for windows beneath it.
    PanelWindow {
        screen: scope.modelData
        visible: scope.autoHide
        anchors {
            bottom: Theme.barEdge !== "top"
            top: Theme.barEdge !== "bottom"
            left: Theme.barEdge !== "right"
            right: Theme.barEdge !== "left"
        }
        implicitHeight: 4
        implicitWidth: 4
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "graphite-bar-edge"

        Rectangle {
            anchors.centerIn: parent
            width: Theme.barVertical ? 4 : 56
            height: Theme.barVertical ? 56 : 4
            radius: 2
            color: Theme.handle
            opacity: scope.shown ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.durationBarFade } }
        }

        MouseArea {
            id: edgeMouse
            anchors.fill: parent
            hoverEnabled: true
            onEntered: {
                scope.revealed = true;
                scope.edgeBrought = true;
                hideAgain.restart();
            }
            onExited: hideAgain.restart()
        }
    }

    // Windows flying to and from their buttons (services/Genie.qml), with the bar up meanwhile.
    GenieLayer {
        id: genie
        screen: scope.modelData
        barHidden: !scope.shown
        targetFor: hwnd => scope.genieTarget(hwnd)
    }

    // The pill where it sits when up, on the screen: its rectangle.
    function pillPlace() {
        const thickness = Theme.taskbarHeight;
        const edge = Theme.barEdge;
        const across = edge === "bottom" ? modelData.height - Theme.barInset - thickness
            : edge === "right" ? modelData.width - Theme.barInset - thickness
            : Theme.barInset;
        return Theme.barVertical
            ? { x: across, y: pill.start, width: thickness, height: pill.length }
            : { x: pill.start, y: across, width: pill.length, height: thickness };
    }

    // Where a window lands on the bar: its button's icon (whichever button holds it, a folder's
    // included), measured where the bar sits when up; the middle of the bar without one. With
    // it, the bar's edge and its inner face (the line the liquid rises from).
    function genieTarget(hwnd) {
        const size = 32;
        const place = pillPlace();
        const edge = Theme.barEdge;
        const face = edge === "bottom" ? place.y : edge === "top" ? place.y + place.height : edge === "left" ? place.x + place.width : place.x;
        const buttons = Array.from({ length: repeater.count }, (_, index) => repeater.itemAt(index)).filter(Boolean);
        const button = buttons.find(candidate => (candidate.item.windows || []).some(window => window.hwnd === hwnd))
            || buttons.find(candidate => JSON.stringify(candidate.item).includes(hwnd));
        let centreX = place.x + place.width / 2;
        let centreY = place.y + place.height / 2;
        if (button) {
            const origin = pill.mapFromItem(button, 0, 0);
            centreX = place.x + origin.x + (Theme.barVertical ? button.width / 2 : button.iconCentre);
            centreY = place.y + origin.y + button.height / 2;
        }
        return { x: centreX - size / 2, y: centreY - size / 2, width: size, height: size, edge: edge, face: face };
    }

    // Where a menu opens from the bar, centred on a point along it: poured out of the bar's
    // inner side (Menu.qml).
    function at(along) {
        const edge = Theme.barEdge;
        const gap = Theme.barTop + Theme.space2;
        if (edge === "bottom") return { screen: screenName, x: along - 110, y: modelData.height - gap, above: true, fromBar: true };
        if (edge === "top") return { screen: screenName, x: along - 110, y: gap, above: false, fromBar: true };
        if (edge === "left") return { screen: screenName, x: gap, y: along - 24, above: false, fromBar: true };
        return { screen: screenName, x: modelData.width - gap - 220, y: along - 24, above: false, fromBar: true };
    }

    function openFolder(ref, rename) {
        const item = itemByRef(ref);
        const button = Array.from({ length: repeater.count }, (_, index) => repeater.itemAt(index)).find(candidate => candidate && candidate.item.ref === ref);
        const along = button ? pointer.centreOf(button) : (Theme.barVertical ? modelData.height : modelData.width) / 2;
        ShellState.openPopover(screenName, ref, along);
        if (rename && item) ShellState.renaming = item.id;
        else if (rename) ShellState.renaming = ref.slice("folder:".length);
    }

    // A pill pressed with a mouse button.
    function press(item, button, x) {
        previewRef = "";
        if (button === Qt.RightButton) {
            Menus.open(at(x), item.type === "folder" ? Menus.folderItems(item) : Menus.appItems(item, at(x), null));
            return;
        }
        if (button === Qt.MiddleButton) {
            if (item.type === "app") Apps.launchKey(item.key);
            return;
        }
        if (item.type === "folder" || item.windows.length > 1) {
            if (ShellState.popover && ShellState.popover.ref === item.ref) ShellState.popover = null;
            else ShellState.openPopover(screenName, item.ref, x);
            return;
        }
        ShellState.closePanels();
        Taskbar.activate(item);
    }

    // ---------- what opens from it ----------

    // From the screen's far end (right, or bottom for a side) to the bar's: the panels line up
    // with the bar's end.
    readonly property real barRightInset: pill.room - pill.start - pill.length

    QuickSettings {
        id: quickPanel
        WlrLayershell.layer: scope.layer
        screen: scope.modelData
        screenName: scope.screenName
        barWindow: bar
        rightInset: scope.barRightInset
    }

    CalendarPanel {
        id: calendarPanel
        WlrLayershell.layer: scope.layer
        screen: scope.modelData
        screenName: scope.screenName
        barWindow: bar
        rightInset: scope.barRightInset
    }

    TrayPanel {
        id: trayPanel
        WlrLayershell.layer: scope.layer
        screen: scope.modelData
        screenName: scope.screenName
        barWindow: bar
        centreX: Theme.barVertical ? pill.start + row.y + chevron.y + chevron.height / 2 : pill.start + row.x + chevron.x + chevron.width / 2
    }

    Popover {
        id: popoverPanel
        WlrLayershell.layer: scope.layer
        screen: scope.modelData
        screenName: scope.screenName
        barWindow: bar
        bar: scope
    }

    Previews {
        screen: scope.modelData
        WlrLayershell.layer: scope.layer
        bar: scope
    }

    TagPanel {
        id: tagPanel
        WlrLayershell.layer: scope.layer
        screen: scope.modelData
        screenName: scope.screenName
        barWindow: bar
    }
}
