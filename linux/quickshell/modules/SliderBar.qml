// A slider as the Music player's volume: a thick rounded track that fills up to the value (0 to
// 1) and thickens under the pointer, in the slider grey, the accent with `accented`, or faint
// while `dimmed`. Dragging, a click or the wheel moves it. (`light` is kept for callers that
// asked for the text colour: the grey is already that.)
import QtQuick
import qs.config

Item {
    id: root

    property real value: 0
    property bool dimmed: false
    property bool light: false
    property bool accented: false
    signal moved(real value)

    implicitHeight: 24

    Accessible.role: Accessible.Slider

    function setFrom(x) {
        root.moved(Math.max(0, Math.min(1, x / track.width)));
    }

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: mouse.containsMouse || mouse.pressed ? 10 : 8
        radius: height / 2
        color: Theme.track
        Behavior on height { NumberAnimation { duration: Theme.durationInstant; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

        Rectangle {
            width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, root.value)))
            visible: root.value > 0
            height: parent.height
            radius: parent.radius
            color: root.dimmed ? Theme.inkFaint : root.accented ? Theme.accent : Theme.sliderFill
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => root.setFrom(event.x)
        onPositionChanged: event => { if (pressed) root.setFrom(event.x); }
        onWheel: event => root.moved(Math.max(0, Math.min(1, root.value + (event.angleDelta.y > 0 ? 0.02 : -0.02))))
    }
}
