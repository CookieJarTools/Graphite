// A neck of liquid between a surface (the taskbar's face, or the side a panel pours from) and a
// body of liquid near it: flared where it leaves the surface, waisted in the middle, and joined
// to the body's near side. Give it the gap between them; as the gap grows the waist thins, and
// past `snapGap` it snaps and is gone (and as a body comes back, the neck reaches out to it).
// `waist` can also be set outright (0 to 1 of `half`), for a body still attached that's
// welling out through a narrow neck.
//
// Fill the item the body and the surface are in. `edge` is the surface's side ("bottom": the
// surface runs along the bottom at `face`, the body is above it; "top", "left", "right"
// likewise); `centre` is where along the surface the neck is, `half` half the body's width there.
import QtQuick
import QtQuick.Shapes
import qs.config

Shape {
    id: neck

    property string edge: "bottom"
    property real face: 0
    property real centre: 0
    property real half: 30
    property real gap: 0
    property real snapGap: 150
    // How far into the body it reaches, so the join doesn't show.
    property real into: 10
    // Set (0 to 1) to fix the waist rather than have it follow the gap.
    property real waist: -1
    property real flare: 16
    // Set, how wide it is where it meets the body (half of it); otherwise from the gap.
    property real topHalf: -1
    property color colour: Theme.liquid

    function clamp(t) {
        return Math.max(0, Math.min(1, t));
    }

    // A point `out` px out from the surface, `at` along it.
    function point(at, out) {
        switch (edge) {
        case "top": return Qt.point(at, face + out);
        case "left": return Qt.point(face + out, at);
        case "right": return Qt.point(face - out, at);
        default: return Qt.point(at, face - out);
        }
    }

    readonly property real stretch: clamp(gap / snapGap)
    readonly property real waistHalf: waist >= 0 ? half * waist : half * 0.62 * Math.pow(1 - stretch, 1.4)
    readonly property bool joined: half > 1 && (waist >= 0 || gap <= snapGap) && waistHalf >= 1.2

    readonly property var shape: {
        const g = Math.max(gap, 0);
        const top = topHalf >= 0 ? topHalf : waist >= 0 ? half : Math.max(waistHalf, half * 0.9 * (1 - stretch * 0.55));
        const base = waistHalf + flare * (1 - stretch * 0.5) + g * 0.22;
        const reach = gap + into;
        return {
            start: point(centre - base, -2),
            c1: point(centre - waistHalf, g * 0.18),
            c2: point(centre - waistHalf, g * 0.82),
            leftTop: point(centre - top, reach),
            rightTop: point(centre + top, reach),
            c3: point(centre + waistHalf, g * 0.82),
            c4: point(centre + waistHalf, g * 0.18),
            end: point(centre + base, -2)
        };
    }

    visible: joined
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: -1
        fillColor: neck.colour
        startX: neck.shape.start.x
        startY: neck.shape.start.y
        PathCubic {
            control1X: neck.shape.c1.x; control1Y: neck.shape.c1.y
            control2X: neck.shape.c2.x; control2Y: neck.shape.c2.y
            x: neck.shape.leftTop.x; y: neck.shape.leftTop.y
        }
        PathLine { x: neck.shape.rightTop.x; y: neck.shape.rightTop.y }
        PathCubic {
            control1X: neck.shape.c3.x; control1Y: neck.shape.c3.y
            control2X: neck.shape.c4.x; control2Y: neck.shape.c4.y
            x: neck.shape.end.x; y: neck.shape.end.y
        }
    }
}
