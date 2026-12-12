// The music player's window (MusicPlayer.qml loads it): the list on the left (the folder the
// song came from, Favourites, a playlist, or the Library of all of them) and what's playing on
// the right, its cover, a waveform to scrub along, the controls, volume, shuffle and repeat.
// Space plays and pauses, the arrows skip back and on five seconds, Ctrl+F searches the list.
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Widgets
import qs.config
import qs.services

FloatingWindow {
    id: root

    visible: true
    title: "Music"
    implicitWidth: 780
    implicitHeight: 600
    minimumSize: Qt.size(420, 520)
    color: Theme.paneBottom

    onVisibleChanged: if (!visible) Music.windowOpen = false

    property bool sidebarShown: true
    property bool searching: false
    // The right-click menu: { items, x, y } in the window.
    property var menu: null
    // The playlist being renamed in the Library.
    property string renaming: ""
    // Where a drag along the waveform is (0 to 1), or -1.
    property real scrubbing: -1

    readonly property real elapsed: player.position / 1000
    readonly property real length: player.duration > 0 ? player.duration / 1000 : (Music.current ? Music.current.duration : 0)
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property string query: searchField.text.trim().toLowerCase()

    readonly property var shownPaths: {
        const paths = Music.pathsOf(Music.viewing);
        if (!query) return paths;
        return paths.filter(path => {
            const track = Music.trackFor(path);
            return (track.title + " " + track.artist + " " + track.album).toLowerCase().includes(query);
        });
    }

    // 3:07, or 1:02:09 past an hour.
    function clock(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const two = value => String(value).padStart(2, "0");
        if (total >= 3600) return Math.floor(total / 3600) + ":" + two(Math.floor(total % 3600 / 60)) + ":" + two(total % 60);
        return Math.floor(total / 60) + ":" + two(total % 60);
    }

    function minutes(seconds) {
        const count = Math.round(seconds / 60);
        if (seconds > 0 && count === 0) return "Under a minute";
        return count + (count === 1 ? " minute" : " minutes");
    }

    readonly property string listSummary: {
        if (Music.viewing === "library") return (Music.playlists.length + 1) + (Music.playlists.length === 0 ? " list" : " lists");
        const paths = Music.pathsOf(Music.viewing);
        if (Music.viewing === Music.queueSource && Music.currentPath) return minutes(Music.secondsLeft(elapsed)) + " remaining";
        if (!paths.length) return "No songs";
        return paths.length + (paths.length === 1 ? " song, " : " songs, ") + minutes(Music.secondsIn(paths)).toLowerCase();
    }

    // Hands a drag to Hyprland, which moves the window as it would by a title bar.
    function startMove(item) {
        if (item.Window.window) item.Window.window.startSystemMove();
    }

    // Two players take turns, so the next song can start under the end of this one: `player` is
    // the one heard as current (the controls, the clock and the waveform follow it), `outgoing`
    // the other, silent but for the few seconds it fades out.
    property bool onA: true
    readonly property MediaPlayer player: onA ? deckA : deckB
    readonly property MediaPlayer outgoing: onA ? deckB : deckA
    // How far the crossfade has gone, 0 to 1; 1 when none is under way. Equal-power, so the
    // middle of the overlap is as loud as either end.
    property real blend: 1
    readonly property real gainIn: Math.sin(blend * Math.PI / 2)
    readonly property real gainOut: Math.cos(blend * Math.PI / 2)
    readonly property real loudness: Math.pow(Music.volume, 3)
    // Set while the next song is started by a crossfade rather than a press or the song ending;
    // `fadeAsked` once one has been tried for the song playing, so it isn't asked for twice.
    property bool fadingIn: false
    property bool fadeAsked: false
    property int fadeLength: 0

    function startCurrent() {
        Music.startPending = false;
        fadeAsked = false;
        const url = Music.fileUrl(Music.currentPath);
        const deck = fadingIn ? outgoing : player;
        if (fadingIn) {
            fadingIn = false;
            deck.stop();
            onA = !onA;
            blend = 0;
            crossfader.duration = fadeLength;
            crossfader.restart();
        } else {
            endFade();
        }
        if (deck.source.toString() === url) deck.setPosition(0);
        else deck.source = url;
        deck.play();
    }

    // A song picked, skipped to, paused or sought out of mid-fade: the old one stops at once.
    function endFade() {
        crossfader.stop();
        blend = 1;
        outgoing.stop();
    }

    // Near the end of a song, the next one starts under it, if there is one: Music.next() keeps
    // to shuffle and repeat, and says false at the end of the list, which then ends as before.
    function maybeCrossfade() {
        if (fadeAsked || Music.crossfade <= 0 || !playing || player.duration <= 0) return;
        const span = Math.min(Music.crossfade * 1000, player.duration / 3);
        if (player.duration - player.position > span) return;
        fadeAsked = true;
        fadeLength = Math.max(500, player.duration - player.position);
        fadingIn = true;
        if (!Music.next(true)) fadingIn = false;
    }

    function togglePlayback() {
        if (playing) {
            endFade();
            player.pause();
        }
        else if (Music.currentPath) player.play();
        else if (shownPaths.length) Music.play(Music.viewing, Music.pathsOf(Music.viewing).indexOf(shownPaths[0]));
    }

    // Back to the start of the song a few seconds in, as most players do; else the one before.
    function goBack() {
        if (elapsed > 3) player.setPosition(0);
        else Music.previous();
    }

    function seekBy(seconds) {
        endFade();
        player.setPosition(Math.max(0, Math.min(player.duration, player.position + seconds * 1000)));
    }

    function playFromList(path) {
        const index = Music.pathsOf(Music.viewing).indexOf(path);
        if (index >= 0) Music.play(Music.viewing, index);
    }

    function trackMenu(path, item, x, y) {
        const point = item.mapToItem(keys, x, y);
        const items = [
            { text: "Play", action: () => root.playFromList(path) },
            { text: Music.isFavourite(path) ? "Remove from favourites" : "Add to favourites", action: () => Music.toggleFavourite(path) },
            { separator: true }
        ];
        for (const playlist of Music.playlists) {
            items.push({ text: "Add to " + playlist.name, enabled: !playlist.paths.includes(path), action: () => Music.addToPlaylist(playlist.name, [path]) });
        }
        items.push({ text: "Add to a new playlist", action: () => Music.createPlaylist([path]) });
        if (Music.viewing.startsWith("playlist:")) {
            const name = Music.viewing.slice(9);
            items.push({ separator: true }, { text: "Remove from " + name, danger: true, action: () => Music.removeFromPlaylist(name, path) });
        }
        items.push({ separator: true }, { text: "Show in Files", action: () => Music.showInFiles(path) });
        menu = { items: items, x: point.x, y: point.y };
    }

    function playlistMenu(name, item, x, y) {
        const point = item.mapToItem(keys, x, y);
        menu = {
            items: [
                { text: "Play", enabled: Music.pathsOf("playlist:" + name).length > 0, action: () => Music.play("playlist:" + name, 0) },
                { text: "Rename", action: () => root.renaming = name },
                { separator: true },
                { text: "Delete playlist", danger: true, action: () => Music.deletePlaylist(name) }
            ],
            x: point.x,
            y: point.y
        };
    }

    // The volume is cubed, as PipeWire's own sliders do, so the slider moves with loudness as
    // heard rather than the signal's level (most of a linear slider's travel sounds the same).
    // Only the current player's ending or failing moves the list on; the outgoing one just stops.
    component Deck: MediaPlayer {
        id: deck
        // An inline component can't see the window's ids, so it is handed the window.
        required property var owner
        readonly property bool heard: owner.player === deck
        audioOutput: AudioOutput {
            volume: owner.loudness * (deck.heard ? owner.gainIn : owner.gainOut)
        }
        onPositionChanged: if (heard) owner.maybeCrossfade()
        onMediaStatusChanged: {
            if (heard && mediaStatus === MediaPlayer.EndOfMedia && !Music.next(true)) stop();
        }
        // A file gone or unreadable: on to the next, unless it's the only one.
        onErrorOccurred: (error, errorString) => {
            if (!heard) return;
            console.warn("Music couldn't play", Music.currentPath + ":", errorString);
            if (Music.order.length > 1) Music.next(false);
        }
    }

    Deck { id: deckA; owner: root }
    Deck { id: deckB; owner: root }

    NumberAnimation {
        id: crossfader
        target: root
        property: "blend"
        to: 1
        onFinished: root.outgoing.stop()
    }

    // For `qs -c graphite ipc call music status`.
    Binding {
        target: Music
        property: "status"
        value: ["state " + player.playbackState, "media " + player.mediaStatus, "position " + root.clock(root.elapsed), "length " + root.clock(root.length), "error " + (player.errorString || "none"), "file " + Music.currentPath].join("\n")
    }

    Connections {
        target: Music
        function onStartsChanged() { root.startCurrent(); }
        function onPlayPauseRequested() { root.togglePlayback(); }
    }

    Component.onCompleted: {
        if (Music.startPending) startCurrent();
        else if (Music.currentPath) player.source = Music.fileUrl(Music.currentPath);
        Music.describeMissing(Music.pathsOf(Music.viewing));
    }

    component Label: UiText {
        color: Theme.ink
    }

    // A song's cover, or a note on a tile when it has none.
    component Cover: ClippingRectangle {
        id: cover

        property string art
        property real glyphSize: 20

        color: Theme.control

        Glyph {
            anchors.centerIn: parent
            visible: coverImage.status !== Image.Ready
            name: "audio-x-generic-symbolic"
            implicitSize: cover.glyphSize
            tint: Theme.inkFaint
        }

        Image {
            id: coverImage
            anchors.fill: parent
            source: cover.art ? Music.fileUrl(cover.art) : ""
            sourceSize: Qt.size(cover.width * 2, cover.height * 2)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                root.searching = true;
                root.sidebarShown = true;
                searchField.focusField();
            } else if (event.key === Qt.Key_Escape) {
                if (root.menu) root.menu = null;
                else if (root.searching) {
                    root.searching = false;
                    searchField.text = "";
                } else Music.windowOpen = false;
            } else if (event.key === Qt.Key_Space) {
                root.togglePlayback();
            } else if (event.key === Qt.Key_Left) {
                root.seekBy(-5);
            } else if (event.key === Qt.Key_Right) {
                root.seekBy(5);
            } else {
                return;
            }
            event.accepted = true;
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---------- the list ----------

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 300
                visible: root.sidebarShown
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.sidebarTop }
                    GradientStop { position: 1; color: Theme.sidebarBottom }
                }

                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Theme.divider
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 1
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: Theme.space2
                        Layout.topMargin: Theme.space3
                        spacing: Theme.space1

                        BarButton {
                            glyph: Music.viewing === "library" ? "go-previous-symbolic" : "system-search-symbolic"
                            label: Music.viewing === "library" ? "Back to the list" : "Search"
                            active: root.searching
                            visible: Music.viewing !== "library" || Music.queueSource !== ""
                            onClicked: {
                                if (Music.viewing === "library") {
                                    Music.show(Music.queueSource);
                                    return;
                                }
                                root.searching = !root.searching;
                                searchField.text = "";
                                if (root.searching) searchField.focusField();
                                else keys.forceActiveFocus();
                            }
                        }

                        Item {
                            Layout.preferredWidth: 32
                            visible: Music.viewing === "library" && Music.queueSource === ""
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            DragHandler {
                                target: null
                                onActiveChanged: if (active) root.startMove(this.parent)
                            }

                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: Music.titleOf(Music.viewing)
                                font.pixelSize: Theme.labelSize
                                font.weight: Theme.headingWeight
                            }

                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.listSummary
                                color: Theme.inkFaint
                                font.pixelSize: Theme.hintSize
                            }
                        }

                        BarButton {
                            glyph: "view-list-bullet-symbolic"
                            label: "Favourites and playlists"
                            active: Music.viewing === "library"
                            onClicked: {
                                root.searching = false;
                                searchField.text = "";
                                Music.show(Music.viewing === "library" ? (Music.queueSource || "favourites") : "library");
                            }
                        }
                    }

                    FieldBox {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.space3
                        Layout.rightMargin: Theme.space3
                        Layout.bottomMargin: Theme.space2
                        implicitHeight: 32
                        visible: root.searching && Music.viewing !== "library"
                        placeholder: "Search " + Music.titleOf(Music.viewing)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.divider
                    }

                    // ---- songs ----

                    ListView {
                        id: songList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Music.viewing !== "library"
                        clip: true
                        topMargin: Theme.space1
                        bottomMargin: Theme.space1
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.shownPaths

                        WheelScroll { flickable: songList; step: 124 }

                        delegate: Item {
                            id: songRow
                            required property string modelData
                            readonly property var track: Music.trackFor(modelData)
                            readonly property bool current: Music.isPlaying(modelData, Music.viewing)

                            width: songList.width
                            height: 62

                            // Hover from a HoverHandler, which the ... button inside the row
                            // doesn't take away as a MouseArea's would (that hid the button
                            // under the pointer, over and over).
                            HoverHandler { id: songHover }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space2
                                anchors.rightMargin: Theme.space2
                                radius: Theme.radiusCard
                                color: songRow.current ? Theme.activeRow : songHover.hovered ? Theme.hoverRow : "transparent"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space4
                                anchors.rightMargin: Theme.space4
                                spacing: Theme.space3

                                Cover {
                                    Layout.preferredWidth: 46
                                    Layout.preferredHeight: 46
                                    radius: Theme.radiusRow
                                    art: songRow.track.art
                                    glyphSize: 18
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Label {
                                        Layout.fillWidth: true
                                        text: songRow.track.title
                                        color: songRow.current ? Theme.ink : Theme.ink
                                        font.weight: Theme.headingWeight
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: songRow.track.artist || songRow.track.album || root.clock(songRow.track.duration)
                                        color: Theme.inkMuted
                                        font.pixelSize: Theme.hintSize
                                    }
                                }

                                Glyph {
                                    visible: Music.isFavourite(songRow.modelData) && !songHover.hovered
                                    name: "starred-symbolic"
                                    implicitSize: 14
                                    tint: Theme.inkFaint
                                }

                                Glyph {
                                    visible: songRow.current && !songHover.hovered
                                    name: root.playing ? "audio-volume-high-symbolic" : "media-playback-pause-symbolic"
                                    implicitSize: 16
                                    tint: Theme.ink
                                }

                                BarButton {
                                    visible: songHover.hovered
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    glyph: "view-more-symbolic"
                                    label: "More for " + songRow.track.title
                                    onClicked: root.trackMenu(songRow.modelData, this, 0, height)
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                z: -1
                                onClicked: event => {
                                    if (event.button === Qt.RightButton) root.trackMenu(songRow.modelData, songRow, event.x, event.y);
                                    else root.playFromList(songRow.modelData);
                                }
                            }
                        }

                        Label {
                            anchors.centerIn: parent
                            width: parent.width - Theme.space6 * 2
                            visible: songList.count === 0
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: Theme.inkMuted
                            text: root.query ? "Nothing here matches \"" + searchField.text.trim() + "\"."
                                : Music.viewing === "favourites" ? "No favourites yet. Press the heart while a song plays to keep it here."
                                : Music.viewing === "folder" ? "No audio files in this folder."
                                : "This playlist is empty. Add songs from the … beside any song."
                        }
                    }

                    // ---- the Library: the folder, Favourites and the playlists ----

                    ListView {
                        id: libraryList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Music.viewing === "library"
                        clip: true
                        topMargin: Theme.space1
                        boundsBehavior: Flickable.StopAtBounds
                        model: (Music.folderPaths.length ? ["folder"] : []).concat(["favourites"], Music.playlists.map(playlist => "playlist:" + playlist.name))

                        WheelScroll { flickable: libraryList; step: 124 }

                        delegate: Item {
                            id: listRow
                            required property string modelData
                            readonly property var paths: Music.pathsOf(modelData)
                            readonly property bool isPlaylist: modelData.startsWith("playlist:")
                            readonly property string name: Music.titleOf(modelData)
                            readonly property bool editing: isPlaylist && root.renaming === name

                            width: libraryList.width
                            height: 56

                            HoverHandler { id: listHover }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space2
                                anchors.rightMargin: Theme.space2
                                radius: Theme.radiusCard
                                color: listHover.hovered ? Theme.hoverRow : "transparent"
                            }

                            MouseArea {
                                id: listMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: event => {
                                    if (event.button === Qt.RightButton && listRow.isPlaylist) root.playlistMenu(listRow.name, listRow, event.x, event.y);
                                    else if (event.button === Qt.LeftButton) Music.show(listRow.modelData);
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space4
                                anchors.rightMargin: Theme.space4
                                spacing: Theme.space3

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: Theme.radiusRow
                                    color: listRow.modelData === "favourites" ? Theme.control : Theme.control

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: listRow.modelData === "favourites" ? "starred-symbolic" : listRow.modelData === "folder" ? "folder-symbolic" : "view-list-bullet-symbolic"
                                        implicitSize: 18
                                        tint: listRow.modelData === "favourites" ? Theme.ink : Theme.inkMuted
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    visible: !listRow.editing

                                    Label {
                                        Layout.fillWidth: true
                                        text: listRow.name
                                        font.weight: Theme.headingWeight
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: listRow.paths.length + (listRow.paths.length === 1 ? " song" : " songs") + (Music.queueSource === listRow.modelData && Music.currentPath ? ", playing" : "")
                                        color: Theme.inkMuted
                                        font.pixelSize: Theme.hintSize
                                    }
                                }

                                FieldBox {
                                    id: renameField
                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    visible: listRow.editing
                                    onVisibleChanged: if (visible) {
                                        text = listRow.name;
                                        focusField();
                                    }
                                    onAccepted: {
                                        Music.renamePlaylist(listRow.name, text);
                                        root.renaming = "";
                                        keys.forceActiveFocus();
                                    }
                                }

                                BarButton {
                                    visible: listRow.isPlaylist && listHover.hovered && !listRow.editing
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    glyph: "view-more-symbolic"
                                    label: "More for " + listRow.name
                                    onClicked: root.playlistMenu(listRow.name, this, 0, height)
                                }
                            }
                        }

                        footer: Item {
                            width: libraryList.width
                            height: 56

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space2
                                anchors.rightMargin: Theme.space2
                                radius: Theme.radiusCard
                                color: newMouse.containsMouse ? Theme.hoverRow : "transparent"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space4
                                anchors.rightMargin: Theme.space4
                                spacing: Theme.space3

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: Theme.radiusRow
                                    color: "transparent"
                                    border.color: Theme.control
                                    border.width: 1

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: "list-add-symbolic"
                                        implicitSize: 18
                                        tint: Theme.inkMuted
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: "New playlist"
                                    color: Theme.inkMuted
                                }
                            }

                            MouseArea {
                                id: newMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.renaming = Music.createPlaylist([])
                            }
                        }
                    }
                }
            }

            // ---------- what's playing ----------

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.paneTop }
                    GradientStop { position: 1; color: Theme.paneBottom }
                }

                // The window has no title bar (hyprland.lua): its top moves it.
                Item {
                    anchors.top: parent.top
                    width: parent.width
                    height: 56

                    DragHandler {
                        target: null
                        onActiveChanged: if (active) root.startMove(this.parent)
                    }
                }

                BarButton {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: Theme.space3
                    implicitWidth: 28
                    implicitHeight: 28
                    round: true
                    glyph: "window-close-symbolic"
                    label: "Close"
                    onClicked: Music.windowOpen = false
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - Theme.space6 * 2, 320)
                    spacing: 0

                    Cover {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Math.min(200, root.height - 400)
                        Layout.preferredHeight: Layout.preferredWidth
                        Layout.bottomMargin: Theme.space7
                        visible: Layout.preferredWidth >= 80
                        radius: Theme.radiusLg
                        art: Music.current ? Music.current.art : ""
                        glyphSize: 48
                    }

                    // The waveform: the part played in the text colour, the rest faint; a click
                    // or a drag along it moves through the song.
                    Item {
                        id: waveform
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44

                        readonly property int barCount: Math.max(12, Math.floor(width / 5))
                        readonly property real progress: root.scrubbing >= 0 ? root.scrubbing : root.length > 0 ? root.elapsed / root.length : 0
                        // The song's heights, as many as there are bars; while they're worked
                        // out (or for no song), a low, even line.
                        readonly property var heights: {
                            const peaks = Music.peaks;
                            const list = [];
                            for (let index = 0; index < barCount; index++) {
                                if (!peaks.length) {
                                    list.push(0.12);
                                    continue;
                                }
                                const from = Math.floor(index * peaks.length / barCount);
                                const to = Math.max(from + 1, Math.floor((index + 1) * peaks.length / barCount));
                                list.push(Math.max(0.08, Math.max(...peaks.slice(from, to))));
                            }
                            return list;
                        }

                        Row {
                            anchors.fill: parent
                            spacing: 2

                            Repeater {
                                model: waveform.heights

                                Rectangle {
                                    required property real modelData
                                    required property int index
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: (waveform.width - (waveform.barCount - 1) * 2) / waveform.barCount
                                    height: Math.max(3, waveform.height * modelData)
                                    radius: width / 2
                                    color: (index + 0.5) / waveform.barCount <= waveform.progress ? Theme.ink : Theme.tint(Theme.ink, 0.37)
                                    Behavior on height { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: player.seekable
                            cursorShape: Qt.PointingHandCursor
                            function fraction(x) { return Math.max(0, Math.min(1, x / width)); }
                            onPressed: event => root.scrubbing = fraction(event.x)
                            onPositionChanged: event => { if (pressed) root.scrubbing = fraction(event.x); }
                            onReleased: {
                                root.endFade();
                                player.setPosition(root.scrubbing * player.duration);
                                root.scrubbing = -1;
                            }
                            onCanceled: root.scrubbing = -1
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space2

                        Label {
                            text: root.clock(root.scrubbing >= 0 ? root.scrubbing * root.length : root.elapsed)
                            color: Theme.inkMuted
                            font.pixelSize: Theme.hintSize
                            font.features: { "tnum": 1 }
                        }

                        Item { Layout.fillWidth: true }

                        Label {
                            text: "-" + root.clock(root.length - (root.scrubbing >= 0 ? root.scrubbing * root.length : root.elapsed))
                            color: Theme.inkMuted
                            font.pixelSize: Theme.hintSize
                            font.features: { "tnum": 1 }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space5
                        horizontalAlignment: Text.AlignHCenter
                        text: Music.current ? Music.current.title : "Nothing playing"
                        font.pixelSize: Theme.headingSize
                        font.weight: Theme.headingWeight
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space1
                        horizontalAlignment: Text.AlignHCenter
                        text: Music.current ? Music.current.artist || "Unknown artist" : "Open an audio file, or pick a song from the list"
                        color: Theme.inkMuted
                        font.pixelSize: Theme.labelSize
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        horizontalAlignment: Text.AlignHCenter
                        visible: text !== ""
                        text: Music.current ? Music.current.album : ""
                        color: Theme.inkFaint
                        font.pixelSize: Theme.hintSize
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Theme.space6
                        spacing: Theme.space5

                        RoundButton {
                            glyph: "media-skip-backward-symbolic"
                            label: "Previous"
                            onClicked: root.goBack()
                        }

                        RoundButton {
                            implicitWidth: 52
                            implicitHeight: 52
                            primary: true
                            glyph: root.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            label: root.playing ? "Pause" : "Play"
                            onClicked: root.togglePlayback()
                        }

                        RoundButton {
                            glyph: "media-skip-forward-symbolic"
                            label: "Next"
                            onClicked: Music.next(false)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space5
                        spacing: Theme.space3

                        Glyph {
                            name: "audio-volume-low-symbolic"
                            tint: Theme.inkMuted
                        }

                        SliderBar {
                            Layout.fillWidth: true
                            value: Music.volume
                            onMoved: value => Music.setVolume(value)
                        }

                        Glyph {
                            name: "audio-volume-high-symbolic"
                            tint: Theme.inkMuted
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space4
                        spacing: Theme.space1

                        BarButton {
                            glyph: "sidebar-show-symbolic"
                            label: root.sidebarShown ? "Hide the list" : "Show the list"
                            active: root.sidebarShown
                            onClicked: root.sidebarShown = !root.sidebarShown
                        }

                        BarButton {
                            glyph: "media-playlist-shuffle-symbolic"
                            label: Music.shuffle ? "Shuffle is on" : "Shuffle"
                            active: Music.shuffle
                            onClicked: Music.setShuffle(!Music.shuffle)
                        }

                        Item { Layout.fillWidth: true }

                        BarButton {
                            glyph: Music.isFavourite(Music.currentPath) ? "starred-symbolic" : "emblem-favorite-symbolic"
                            label: Music.isFavourite(Music.currentPath) ? "Remove from favourites" : "Add to favourites"
                            active: Music.isFavourite(Music.currentPath)
                            enabled: Music.currentPath !== ""
                            opacity: enabled ? 1 : 0.4
                            onClicked: Music.toggleFavourite(Music.currentPath)
                        }

                        BarButton {
                            glyph: Music.crossfade > 0 ? "crossfade-symbolic" : "crossfade-off-symbolic"
                            label: Music.crossfade > 0 ? "Crossfading " + Music.crossfade + " seconds" : "Crossfade is off"
                            active: Music.crossfade > 0
                            onClicked: Music.cycleCrossfade()

                            // The seconds, small in the corner, as the button has no words.
                            Label {
                                visible: Music.crossfade > 0
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: 2
                                text: Music.crossfade
                                font.pixelSize: 9
                                color: Theme.inkMuted
                            }
                        }

                        BarButton {
                            glyph: Music.repeat === "one" ? "media-playlist-repeat-song-symbolic" : "media-playlist-repeat-symbolic"
                            label: Music.repeat === "one" ? "Repeating this song" : Music.repeat === "all" ? "Repeating the list" : "Repeat"
                            active: Music.repeat !== "off"
                            onClicked: Music.cycleRepeat()
                        }
                    }
                }
            }
        }

        // ---------- the right-click menu ----------

        Item {
            anchors.fill: parent
            visible: root.menu !== null
            z: 10

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: root.menu = null
            }

            Rectangle {
                width: 228
                height: menuColumn.implicitHeight + 5 * 2
                // Inside the window: to the left of the pointer near the right edge, above it near the bottom.
                x: root.menu ? Math.max(Theme.space2, Math.min(root.menu.x, parent.width - width - Theme.space2)) : 0
                y: root.menu ? (root.menu.y + height > parent.height - Theme.space2 ? Math.max(Theme.space2, root.menu.y - height) : root.menu.y) : 0
                radius: Theme.radiusCard
                color: Theme.raised
                border.color: Theme.border
                border.width: 1

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }

                ColumnLayout {
                    id: menuColumn
                    x: 5
                    y: 5
                    width: parent.width - 5 * 2
                    spacing: 0

                    Repeater {
                        model: root.menu ? root.menu.items : []

                        Item {
                            id: menuItem
                            required property var modelData
                            readonly property bool usable: modelData.enabled !== false
                            Layout.fillWidth: true
                            implicitHeight: modelData.separator ? 9 : 30

                            Rectangle {
                                visible: menuItem.modelData.separator === true
                                anchors.verticalCenter: parent.verticalCenter
                                x: -5
                                width: parent.width + 10
                                height: 1
                                color: Theme.divider
                            }

                            Rectangle {
                                visible: !menuItem.modelData.separator
                                anchors.fill: parent
                                radius: Theme.radiusSm
                                color: itemMouse.containsMouse && menuItem.usable ? (menuItem.modelData.danger ? Theme.tint(Theme.danger, 0.12) : Theme.controlHover) : "transparent"

                                Label {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.space2 + 2
                                    anchors.rightMargin: Theme.space2
                                    text: menuItem.modelData.text || ""
                                    color: menuItem.modelData.danger ? Theme.danger : Theme.ink
                                    opacity: menuItem.usable ? 1 : 0.45
                                }

                                MouseArea {
                                    id: itemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: menuItem.usable
                                    onClicked: {
                                        root.menu = null;
                                        menuItem.modelData.action();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
