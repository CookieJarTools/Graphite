// A window's pane or sidebar: the Music player's soft top-to-bottom gradient, lighter at the
// top. `sidebar` is the lighter of the two; `edge` draws the shadow line down its right side.
import QtQuick
import qs.config

Rectangle {
    property bool sidebar: false
    property bool edge: sidebar

    gradient: Gradient {
        GradientStop { position: 0; color: sidebar ? Theme.sidebarTop : Theme.paneTop }
        GradientStop { position: 1; color: sidebar ? Theme.sidebarBottom : Theme.paneBottom }
    }

    Rectangle {
        visible: parent.edge
        anchors.right: parent.right
        width: 1
        height: parent.height
        color: Theme.divider
    }
}
