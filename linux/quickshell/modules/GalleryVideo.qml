// A video in the Gallery (GalleryWindow.qml loads it while a video is shown, so the rest of the
// Gallery works without Qt's multimedia module). It plays as soon as it is shown, and stops at
// the end; the window's controls go through togglePlayback(), seekTo() and seekBy().
import QtQuick
import QtMultimedia
import qs.services

Item {
    id: video

    readonly property string path: Gallery.currentPath
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property real position: player.position
    readonly property real duration: player.duration
    readonly property bool seekable: player.seekable
    readonly property bool ended: player.mediaStatus === MediaPlayer.EndOfMedia
    // The frame's size once the video has started; 0 until then.
    readonly property real frameWidth: output.sourceRect.width
    readonly property real frameHeight: output.sourceRect.height
    property string errorText: ""

    signal finished()

    function togglePlayback() {
        if (playing) {
            player.pause();
            return;
        }
        if (ended) player.setPosition(0);
        player.play();
    }

    function seekTo(milliseconds) {
        player.setPosition(Math.max(0, Math.min(player.duration, milliseconds)));
    }

    function seekBy(seconds) {
        seekTo(player.position + seconds * 1000);
    }

    // The window may move on to a picture a moment before this is unloaded: only videos start.
    function startPath() {
        errorText = "";
        if (!Gallery.isVideo(path)) {
            player.stop();
            return;
        }
        player.source = Gallery.fileUrl(path);
        player.play();
    }

    onPathChanged: startPath()
    Component.onCompleted: startPath()

    MediaPlayer {
        id: player
        videoOutput: output
        // Cubed, as the Music player's volume, so the slider moves with loudness as heard.
        audioOutput: AudioOutput {
            volume: Gallery.muted ? 0 : Math.pow(Gallery.volume, 3)
        }
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia) video.finished()
        onErrorOccurred: (error, errorString) => {
            console.warn("Gallery couldn't play", video.path + ":", errorString);
            video.errorText = errorString || "This video can't be played.";
        }
    }

    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
    }
}
