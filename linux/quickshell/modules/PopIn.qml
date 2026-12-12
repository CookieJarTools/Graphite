// A surface arriving: from nothing, a touch smaller, to where it sits, in Theme's arriving time
// and curve (only a short fade with reduced motion, and scaled by the animation speed). Restart
// it as the surface opens; set the target's transformOrigin to the side it opens from. Leaving
// needs nothing here: Hyprland fades the shell's surfaces out (hypr/hyprland.lua, layersOut).
import QtQuick
import qs.config

ParallelAnimation {
    id: root

    required property Item target
    property real from: Theme.grow(0.97)

    NumberAnimation {
        target: root.target
        property: "opacity"
        from: 0
        to: 1
        duration: Theme.durationBase
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOut
    }
    NumberAnimation {
        target: root.target
        property: "scale"
        from: root.from
        to: 1
        duration: Theme.durationBase
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOut
    }
}
