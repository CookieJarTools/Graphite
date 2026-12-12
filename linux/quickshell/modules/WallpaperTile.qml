// One wallpaper to choose on the Personalisation page: its picture (or a play mark for a
// video), its name, and a ring with "Desktop", "Lock" or both while it's in use.
import QtQuick
import QtQuick.Layouts
import qs.config

Item {
    id: root

    property string title
    property string kind        // "image", "video" or "engine" (a Wallpaper Engine scene)
    property string thumb
    property bool chosenDesktop: false
    property bool chosenLock: false
    signal clicked()

    implicitWidth: 152
    implicitHeight: 86 + 22

    Accessible.role: Accessible.Button
    Accessible.name: title

    Rectangle {
        id: frame
        width: parent.width
        height: 86
        radius: Theme.radiusRow
        color: Theme.cardFill
        border.color: root.chosenDesktop || root.chosenLock ? Theme.accent : mouse.containsMouse ? Theme.controlHover : Theme.cardBorder
        border.width: root.chosenDesktop || root.chosenLock ? 2 : 1
        clip: true

        Image {
            anchors.fill: parent
            anchors.margins: 2
            source: root.thumb ? "file://" + root.thumb.split("/").map(part => encodeURIComponent(part)).join("/") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 300
            sourceSize.height: 170
        }

        Glyph {
            visible: root.kind === "video" || root.kind === "engine"
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Theme.space2
            name: "media-playback-start-symbolic"
            implicitSize: 16
            tint: Theme.ink
        }

        UiText {
            visible: (root.chosenDesktop || root.chosenLock)
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: Theme.space2
            text: root.chosenDesktop && root.chosenLock ? "Desktop · Lock" : root.chosenDesktop ? "Desktop" : "Lock"
            font.pixelSize: Theme.sectionSize
            font.weight: Theme.labelWeight
            color: Theme.ink
            style: Text.Outline
            styleColor: "#80000000"
        }
    }

    UiText {
        anchors.top: frame.bottom
        anchors.topMargin: 4
        width: parent.width
        text: root.title
        elide: Text.ElideRight
        color: Theme.inkMuted
        font.pixelSize: Theme.hintSize
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
