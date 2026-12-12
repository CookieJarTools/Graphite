// A wallpaper (Wallpaper.qml's resolve()), filling its parent over Graphite's glow: a picture
// (cropped to fill; a GIF moves), or a video, looped and silent, playing while `playing`.
// It fades in once it's ready, so a slow one never flashes half drawn. A "glow" or "engine"
// one draws nothing here (the glow is underneath; the engine draws its own, behind).
import QtQuick
import QtMultimedia
import qs.config

Item {
    id: root

    property var spec: ({ kind: "glow" })
    property bool playing: true
    readonly property string kind: spec ? spec.kind : "glow"
    readonly property string path: spec && spec.path ? spec.path : (spec && spec.preview ? spec.preview : "")
    readonly property url source: path ? "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/") : ""
    readonly property bool animated: path.toLowerCase().endsWith(".gif")
    // The engine's own surface is behind the shell's; its preview shows only until it's up.
    readonly property bool still: kind === "image" || (kind === "engine" && !!path)

    Image {
        id: picture
        anchors.fill: parent
        visible: root.still && !root.animated
        source: visible ? root.source : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: width
        sourceSize.height: height
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.durationSlow } }
    }

    AnimatedImage {
        anchors.fill: parent
        visible: root.still && root.animated
        source: visible ? root.source : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        playing: root.playing
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.durationSlow } }
    }

    Loader {
        anchors.fill: parent
        active: root.kind === "video" && !!root.path
        sourceComponent: Video {
            id: video
            source: root.source
            fillMode: VideoOutput.PreserveAspectCrop
            loops: MediaPlayer.Infinite
            muted: true
            autoPlay: true
            opacity: playbackState !== MediaPlayer.StoppedState ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.durationSlow } }
            Connections {
                target: root
                function onPlayingChanged() { root.playing ? video.play() : video.pause(); }
            }
        }
    }
}
