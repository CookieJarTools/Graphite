// A square icon button, on the bar (44 px, set there) or in a panel or window (32 px): a glyph
// in the muted text colour, a tint under the pointer, the see-through control fill while
// active; `round` makes it a circle. It presses in a little. `label` names it for screen readers, as it has no words of its own.
import QtQuick
import qs.config

Rectangle {
    id: root

    property string glyph
    property string label
    property bool active: false
    property bool round: false
    property real glyphSize: width >= 40 ? 20 : width <= 24 ? 14 : 16
    // Takes a right click too (rightClicked); off, a right click goes to what's under it.
    property bool takesRightClick: false
    signal clicked()
    signal rightClicked()

    implicitWidth: 32
    implicitHeight: 32
    radius: round ? width / 2 : width >= 40 ? Theme.radiusCard : Theme.radiusRow
    color: active ? (mouse.containsMouse ? Theme.controlHover : Theme.control) : mouse.containsMouse ? Theme.hoverIcon : "transparent"
    scale: mouse.pressed ? Theme.grow(0.94) : 1
    Behavior on color { ColorAnimation { duration: Theme.durationInstant; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
    Behavior on scale { NumberAnimation { duration: Theme.durationInstant; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: root.clicked()

    Glyph {
        anchors.centerIn: parent
        name: root.glyph
        implicitSize: root.glyphSize
        tint: root.active || mouse.containsMouse ? Theme.ink : Theme.inkMuted
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.takesRightClick ? Qt.LeftButton | Qt.RightButton | Qt.MiddleButton : Qt.LeftButton
        onClicked: event => event.button === Qt.LeftButton ? root.clicked() : root.rightClicked()
    }
}
