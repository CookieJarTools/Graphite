// A surface made of the bar's thick liquid: it pours out of the side it's attached to (`edge`:
// "bottom" rises out of the bar below it, "top" hangs from what's above, "left"/"right" from
// the side, "" is a drop that lands and spreads out from `originX`/`originY`), joined to it by
// concave fillets so the two read as one body. Opening, it pushes out narrow and fast, then
// spreads, overshooting a little and settling under its own weight; closing, it's drawn back
// in. What it holds is revealed as it fills, from the side it pours from.
//
// Put it where the card would be, the size of the card: the fillets reach `fillet` px past its
// sides along the edge, so leave that much room in the window. `shown` is true while any of it
// is still to be seen (keep the window up while it is).
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.config

Item {
    id: root

    property bool open: false
    property string edge: "bottom"
    property real fillet: Theme.liquidFillet
    property real radius: Theme.radiusLg
    property color colour: Theme.liquid
    property bool shadow: true
    // Set to "left" or "right" with a "top" or "bottom" edge, it fills that corner of the
    // screen: attached to the side as well, it spreads out of the corner, and its second
    // fillet runs along the side instead.
    property string corner: ""
    // Attached to an edge, it wells out through a narrow neck that widens as it spreads (and
    // narrows again as it's drawn back in), rather than coming out the full width at once
    // (Neck.qml).
    property bool goo: true
    property real neckLength: 34
    // Where a drop ("" edge) lands from, in this item's coordinates.
    property real originX: width / 2
    property real originY: height / 2
    default property alias content: holder.data

    // How far it has poured out (0 to 1, a little past while it overshoots), and how far it has
    // spread across (it lags the pour, so it comes out as a narrow column first).
    property real pour: 0
    property real spread: 0
    readonly property bool shown: pour > 0.001
    readonly property bool settled: !pourIn.running && !pourOut.running && pour >= 0.999
    signal closed()

    readonly property bool vertical: edge === "bottom" || edge === "top"
    readonly property bool horizontal: edge === "left" || edge === "right"
    // In a corner it comes out of both edges at once: narrow along its edge to begin with, and
    // spreading out along it from the corner as it pours.
    readonly property real narrow: corner !== "" ? 0.12 : 0.42

    function mix(a, b, t) {
        return a + (b - a) * t;
    }

    function ramp(a, b, t) {
        const x = Math.max(0, Math.min(1, (t - a) / (b - a)));
        return x * x * (3 - 2 * x);
    }

    // How far it has settled on to its edge: 0 while it's still welling out through its neck,
    // 1 once it's joined along its whole width.
    readonly property bool necked: goo && edge !== "" && corner === ""
    readonly property real settle: necked ? ramp(0.5, 1, Math.min(spread, pour)) : 1
    readonly property real neckGap: necked ? neckLength * (1 - settle) * Math.min(1, Math.max(0, pour)) : 0

    // The body's rectangle now.
    readonly property real bodyWidth: vertical ? width * mix(narrow, 1, spread)
        : horizontal ? Math.max(0, width * Math.max(0, pour) - neckGap)
        : width * mix(0.18, 1, spread)
    readonly property real bodyHeight: vertical ? Math.max(0, height * Math.max(0, pour) - neckGap)
        : horizontal ? height * mix(narrow, 1, spread)
        : height * mix(0.18, 1, Math.max(0, pour))
    readonly property real bodyX: edge === "left" ? neckGap
        : edge === "right" ? width - width * Math.max(0, pour)
        : vertical && corner === "right" ? width - bodyWidth
        : vertical && corner === "left" ? 0
        : vertical ? (width - bodyWidth) / 2
        : mix(originX - bodyWidth / 2, (width - bodyWidth) / 2, Math.min(1, spread))
    readonly property real bodyY: edge === "top" ? neckGap
        : edge === "bottom" ? height - height * Math.max(0, pour)
        : horizontal ? (height - bodyHeight) / 2
        : mix(originY - bodyHeight / 2, (height - bodyHeight) / 2, Math.min(1, pour))
    // Rounder while it's still a column, to a pill's ends at most.
    readonly property real bodyRadius: Math.max(0, Math.min(radius * mix(2.2, 1, Math.min(1, spread)), bodyWidth / 2, bodyHeight / 2))
    // The fillets shrink with a body too short (or too narrow) to carry them.
    readonly property real filletSize: edge === "" ? 0
        : ramp(0.85, 1, settle) * Math.max(0, Math.min(fillet, (vertical ? bodyHeight : bodyWidth) * 0.7, (vertical ? bodyWidth : bodyHeight) * 0.25))
    // Its corners on the edge's side: round while it's on its neck, square once it's settled.
    readonly property real nearRadius: bodyRadius * (1 - settle)

    onOpenChanged: open ? fill() : drain()
    Component.onCompleted: if (open) fill()

    function fill() {
        pourOut.stop();
        if (Theme.reducedMotion) {
            pour = 1;
            spread = 1;
            return;
        }
        pourIn.restart();
    }

    // Pours out afresh (a new menu in place of the one open).
    function again() {
        pourIn.stop();
        pourOut.stop();
        pour = 0;
        spread = 0;
        fill();
    }

    function drain() {
        pourIn.stop();
        if (Theme.reducedMotion) {
            pour = 0;
            spread = 0;
            closed();
            return;
        }
        pourOut.restart();
    }

    ParallelAnimation {
        id: pourIn
        NumberAnimation {
            target: root
            property: "pour"
            to: 1
            duration: Theme.durationLiquidIn
            easing.type: Easing.OutBack
            easing.overshoot: Theme.liquidOvershoot
        }
        SequentialAnimation {
            PauseAnimation { duration: root.corner !== "" ? 0 : Theme.durationLiquidIn * 0.12 }
            NumberAnimation {
                target: root
                property: "spread"
                to: 1
                duration: Theme.durationLiquidIn * 1.05
                easing.type: Easing.OutBack
                easing.overshoot: Theme.liquidOvershoot * 0.8
            }
        }
    }

    SequentialAnimation {
        id: pourOut
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "spread"
                to: 0.25
                duration: Theme.durationLiquidOut
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "pour"
                to: 0
                duration: Theme.durationLiquidOut
                easing.type: Easing.InBack
                easing.overshoot: 1.1
            }
        }
        ScriptAction { script: { root.spread = 0; root.closed(); } }
    }

    // ---------- drawing ----------

    RectangularShadow {
        // Attached to what it pours out of, it casts none: a shadow over the join drew a line.
        visible: root.shadow && root.shown && root.edge === ""
        x: root.bodyX
        y: root.bodyY
        width: root.bodyWidth
        height: root.bodyHeight
        radius: root.bodyRadius
        offset.y: root.edge === "bottom" ? 6 : 14
        blur: 36
        spread: -6
        opacity: Math.min(1, root.pour)
        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.42 : 0.14)
    }

    Rectangle {
        id: body
        visible: root.shown
        x: root.bodyX
        y: root.bodyY
        width: root.bodyWidth
        height: root.bodyHeight
        color: root.colour
        // Square where it joins what it pours from.
        topLeftRadius: root.corner === "left" ? 0 : root.edge === "top" || root.edge === "left" ? root.nearRadius : root.bodyRadius
        topRightRadius: root.corner === "right" ? 0 : root.edge === "top" || root.edge === "right" ? root.nearRadius : root.bodyRadius
        bottomLeftRadius: root.corner === "left" ? 0 : root.edge === "bottom" || root.edge === "left" ? root.nearRadius : root.bodyRadius
        bottomRightRadius: root.corner === "right" ? 0 : root.edge === "bottom" || root.edge === "right" ? root.nearRadius : root.bodyRadius

        // A soft light along the top of a drop. (Not on one attached to something: along the
        // bar it drew a line where the bar and what pours out of it meet.)
        Rectangle {
            visible: root.edge === ""
            x: body.topLeftRadius
            y: 0
            width: Math.max(0, body.width - body.topLeftRadius - body.topRightRadius)
            height: 1
            color: Theme.liquidSheen
        }
    }

    // Welling out: the neck between the edge and the body.
    Neck {
        anchors.fill: parent
        visible: root.necked && root.shown && root.settle < 0.999 && joined
        colour: root.colour
        edge: root.edge
        face: root.edge === "bottom" ? root.height : root.edge === "right" ? root.width : 0
        centre: root.vertical ? root.bodyX + root.bodyWidth / 2 : root.bodyY + root.bodyHeight / 2
        half: (root.vertical ? root.bodyWidth : root.bodyHeight) / 2
        gap: root.neckGap
        waist: root.mix(0.34, 1, root.settle)
        flare: root.fillet * root.mix(0.6, 1, root.settle)
        // Into the body past its round near corners' start, narrower than it is there.
        topHalf: Math.max(waistHalf, half - root.nearRadius * 0.55)
        into: Math.min(root.nearRadius * 0.5 + 2, (root.vertical ? root.bodyHeight : root.bodyWidth) / 2)
    }

    // The fillets: where the body meets its source, the liquid curves out to it.
    Fillet {
        visible: root.filletSize > 0.5 && root.corner !== "left"
        size: root.filletSize
        // Before the body's first side along the edge.
        x: root.vertical ? root.bodyX - size : root.edge === "left" ? 0 : root.width - size
        y: root.vertical ? (root.edge === "bottom" ? root.height - size : 0) : root.bodyY - size
        flipX: root.edge === "right"
        flipY: root.edge === "top"
        turned: root.horizontal
    }

    Fillet {
        visible: root.filletSize > 0.5 && root.corner !== "right"
        size: root.filletSize
        x: root.vertical ? root.bodyX + root.bodyWidth : root.edge === "left" ? 0 : root.width - size
        y: root.vertical ? (root.edge === "bottom" ? root.height - size : 0) : root.bodyY + root.bodyHeight
        flipX: root.vertical || root.edge === "right"
        flipY: root.edge === "top" || root.horizontal
        turned: root.horizontal
    }

    // In a corner, the fillet along the side: below (or above) the body, against the screen's
    // side.
    Fillet {
        visible: root.filletSize > 0.5 && root.vertical && root.corner !== ""
        size: root.filletSize
        x: root.corner === "right" ? root.width - size : 0
        y: root.edge === "top" ? root.bodyY + root.bodyHeight : root.bodyY - size
        flipX: root.corner === "right"
        flipY: root.edge === "top"
        turned: true
    }

    component Fillet: Shape {
        id: fillet

        property real size: 0
        property bool flipX: false
        property bool flipY: false
        // For the left and right edges: the curve turned a quarter, to meet a side.
        property bool turned: false

        width: size
        height: size
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
            origin.x: fillet.size / 2
            origin.y: fillet.size / 2
            xScale: fillet.flipX ? -1 : 1
            yScale: fillet.flipY ? -1 : 1
        }

        // The corner square less a quarter circle: filled along the source (the bottom) and
        // the body (the right), hollow towards the outside. Turned, it runs along the left
        // (the source) and the bottom (the body).
        ShapePath {
            strokeWidth: -1
            fillColor: root.colour
            startX: 0
            startY: fillet.turned ? 0 : fillet.size
            PathLine { x: fillet.turned ? 0 : fillet.size; y: fillet.size }
            PathLine { x: fillet.size; y: fillet.turned ? fillet.size : 0 }
            PathArc {
                x: 0
                y: fillet.turned ? 0 : fillet.size
                radiusX: fillet.size
                radiusY: fillet.size
            }
        }
    }

    // What it holds, uncovered as the body reaches it.
    Item {
        x: root.bodyX
        y: root.bodyY
        width: root.bodyWidth
        height: root.bodyHeight
        clip: root.pour < 0.999 || root.spread < 0.999
        visible: root.shown

        Item {
            id: holder
            x: -root.bodyX
            y: -root.bodyY
            width: root.width
            height: root.height
            opacity: Theme.reducedMotion ? 1 : Math.max(0, Math.min(1, (Math.min(root.pour, root.spread) - 0.55) / 0.4))
        }
    }
}
