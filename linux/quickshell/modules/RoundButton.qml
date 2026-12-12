// A round icon button in see-through white, brighter under the pointer, as the Music player's
// transport buttons; `primary` is the larger one in the middle. It presses in a little.
import QtQuick
import qs.config

Rectangle {
    id: button

    property string glyph
    property string label
    property bool primary: false
    signal clicked()

    implicitWidth: 40
    implicitHeight: 40
    radius: width / 2
    color: buttonMouse.containsMouse ? Theme.controlHover : Theme.control
    opacity: enabled ? 1 : 0.45
    scale: buttonMouse.pressed ? Theme.grow(0.92) : 1
    Behavior on color { ColorAnimation { duration: Theme.durationInstant; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
    Behavior on scale { NumberAnimation { duration: Theme.durationInstant; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: button.clicked()

    Glyph {
        anchors.centerIn: parent
        name: button.glyph
        implicitSize: button.primary ? 22 : Math.round(button.width * 0.45)
        tint: Theme.ink
    }

    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
