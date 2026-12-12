pragma Singleton
// The music player's library and what it plays (modules/MusicWindow.qml has the player itself).
// Opening an audio file lists the other audio files in its folder and plays from it; favourites
// and playlists keep songs to play without finding their files. Kept in the shell's state folder
// as music.json:
//   favourites   [path]
//   playlists    [{ name, paths: [path] }]
//   volume       0 to 1, as the slider shows it
//   shuffle      true or false
//   repeat       "off", "all" (the list again from the top) or "one" (the same song again)
//   crossfade    seconds the end of one song overlaps the start of the next; 0 for none
// What each file is called, how long it is and its cover come from music/music.py.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/../music/music.py"

    // The player needs Qt's audio module (qt6-multimedia); without it the window can't load.
    property bool playable: true
    property bool windowOpen: false

    property var saved: ({ favourites: [], playlists: [], volume: 0.7, shuffle: false, repeat: "off", crossfade: 6 })
    readonly property var favourites: saved.favourites || []
    readonly property var playlists: saved.playlists || []
    readonly property real volume: saved.volume === undefined ? 0.7 : saved.volume
    readonly property bool shuffle: saved.shuffle === true
    readonly property string repeat: saved.repeat || "off"
    readonly property int crossfade: saved.crossfade === undefined ? 6 : saved.crossfade
    readonly property var crossfadeChoices: [0, 3, 6, 9, 12]

    // Each file looked at so far, by path: { path, title, artist, album, duration, art }.
    property var known: ({})

    // The folder opened last: its audio files, and its name.
    property var folderPaths: []
    property string folderName: ""

    // The sidebar's list: "folder", "favourites", "playlist:<name>", or "library" for the lists
    // themselves.
    property string viewing: "favourites"

    // What plays: the list's paths, which list they came from, the order they play in (indices
    // into queue, shuffled or not) and how far along that order it is.
    property var queue: []
    property string queueSource: ""
    property var order: []
    property int position: -1
    readonly property string currentPath: position >= 0 && position < order.length ? queue[order[position]] || "" : ""
    readonly property var current: currentPath ? trackFor(currentPath) : null

    // The player starts the current song (from the top) whenever this goes up, and starts it at
    // once when its window opens while this is set.
    property int starts: 0
    property bool startPending: false

    // The current song's waveform: heights from 0 to 1.
    property var peaks: []

    signal playPauseRequested()

    function fileUrl(path) {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }

    function fileName(path) {
        return String(path).split("/").pop().replace(/\.[^.]+$/, "");
    }

    function trackFor(path) {
        return known[path] || { path: path, title: fileName(path), artist: "", album: "", duration: 0, art: "" };
    }

    // ---------- the lists ----------

    function playlistNamed(name) {
        return playlists.find(playlist => playlist.name === name) || null;
    }

    function pathsOf(listId) {
        if (listId === "folder") return folderPaths;
        if (listId === "favourites") return favourites;
        if (listId.startsWith("playlist:")) {
            const playlist = playlistNamed(listId.slice(9));
            return playlist ? playlist.paths : [];
        }
        return [];
    }

    function titleOf(listId) {
        if (listId === "folder") return folderName || "Folder";
        if (listId === "favourites") return "Favourites";
        if (listId === "library") return "Library";
        return listId.slice(9);
    }

    function show(listId) {
        viewing = listId;
        describeMissing(pathsOf(listId));
    }

    // From a double click on a file (music/open.sh): that file plays, with its folder listed
    // beside it; a folder plays from its first song; nothing just opens the window.
    function open(path) {
        if (windowOpen) ShellState.raise("Music");
        windowOpen = true;
        if (!playable) {
            offerToInstall();
            return;
        }
        if (!path) {
            if (!currentPath) show(folderPaths.length ? "folder" : "favourites");
            return;
        }
        // The file plays at once; its folder, which can take a few seconds to read the first
        // time, joins the list around it once read.
        const parts = path.split("/");
        const isFile = /\.[A-Za-z0-9]{2,5}$/.test(path);
        opening = path;
        if (isFile) {
            folderPaths = [path];
            folderName = parts[parts.length - 2] || "Folder";
            viewing = "folder";
            play("folder", 0);
            describeMissing([path]);
        }
        run(["folder", path], output => {
            if (root.opening !== path) return;
            const listing = JSON.parse(output);
            root.remember(listing.tracks);
            root.folderPaths = listing.paths;
            const names = (listing.paths[0] || path).split("/");
            root.folderName = names[names.length - 2] || "Folder";
            root.viewing = "folder";
            if (isFile && root.queueSource === "folder" && root.currentPath === path) root.extendQueue(listing.paths, path);
            else if (!isFile) root.play("folder", 0);
        });
    }

    // The file being opened last: a slower folder read from before doesn't replace its list.
    property string opening: ""

    // The list grows around the song playing without restarting it.
    function extendQueue(paths, playingPath) {
        queue = paths.slice();
        arrange(Math.max(0, paths.indexOf(playingPath)));
    }

    // How the player is doing, for `ipc call music status` (MusicWindow.qml writes it).
    property string status: ""

    function play(listId, index) {
        queue = pathsOf(listId).slice();
        queueSource = listId;
        arrange(index);
        startCurrent();
    }

    function startCurrent() {
        if (!currentPath) return;
        startPending = true;
        starts++;
    }

    // The play order, starting from the song at `index`: in list order, or with shuffle on, that
    // song first and the rest mixed.
    function arrange(index) {
        const indices = queue.map((path, position) => position);
        if (!shuffle) {
            order = indices;
            position = Math.min(Math.max(0, index), indices.length - 1);
            return;
        }
        const rest = indices.filter(candidate => candidate !== index);
        for (let last = rest.length - 1; last > 0; last--) {
            const swap = Math.floor(Math.random() * (last + 1));
            [rest[last], rest[swap]] = [rest[swap], rest[last]];
        }
        order = index >= 0 && index < indices.length ? [index].concat(rest) : rest;
        position = order.length ? 0 : -1;
    }

    // The next song: after one ends (`finished`), repeat one plays it again; at the end of the
    // list, repeat all starts it over. False when there's nothing more to play.
    function next(finished) {
        if (!order.length) return false;
        if (finished && repeat === "one") {
            startCurrent();
            return true;
        }
        if (position + 1 < order.length) {
            position++;
        } else if (repeat === "all") {
            if (shuffle) arrange(-1);
            else position = 0;
        } else {
            return false;
        }
        startCurrent();
        return true;
    }

    function previous() {
        if (!order.length) return;
        if (position > 0) position--;
        else if (repeat === "all") position = order.length - 1;
        startCurrent();
    }

    function isPlaying(path, listId) {
        return path === currentPath && listId === queueSource;
    }

    // The time left in what plays, from `elapsed` seconds into the current song.
    function secondsLeft(elapsed) {
        if (position < 0) return 0;
        let total = Math.max(0, (current ? current.duration : 0) - elapsed);
        for (let index = position + 1; index < order.length; index++) total += trackFor(queue[order[index]]).duration;
        return total;
    }

    function secondsIn(paths) {
        return paths.reduce((total, path) => total + trackFor(path).duration, 0);
    }

    // ---------- settings ----------

    function change(update) {
        const copy = JSON.parse(JSON.stringify(saved));
        update(copy);
        saved = copy;
        saveSoon.restart();
    }

    function setVolume(value) {
        change(settings => { settings.volume = Math.max(0, Math.min(1, value)); });
    }

    function setShuffle(on) {
        change(settings => { settings.shuffle = on; });
        if (order.length) arrange(order[position]);
    }

    function cycleRepeat() {
        const modes = ["off", "all", "one"];
        change(settings => { settings.repeat = modes[(modes.indexOf(root.repeat) + 1) % modes.length]; });
    }

    // Off, then a few seconds longer each press, then off again.
    function cycleCrossfade() {
        const at = crossfadeChoices.indexOf(crossfade);
        setCrossfade(crossfadeChoices[(at + 1) % crossfadeChoices.length]);
    }

    function setCrossfade(seconds) {
        change(settings => { settings.crossfade = Math.max(0, Math.min(20, Math.round(seconds))); });
    }

    // ---------- favourites and playlists ----------

    function isFavourite(path) {
        return favourites.includes(path);
    }

    function toggleFavourite(path) {
        if (!path) return;
        change(settings => {
            const list = settings.favourites || [];
            settings.favourites = list.includes(path) ? list.filter(candidate => candidate !== path) : list.concat([path]);
        });
    }

    // A new playlist's name: "Playlist 1", or the next number not taken.
    function freshPlaylistName() {
        let number = 1;
        while (playlistNamed("Playlist " + number)) number++;
        return "Playlist " + number;
    }

    function createPlaylist(paths) {
        const name = freshPlaylistName();
        change(settings => { settings.playlists = (settings.playlists || []).concat([{ name: name, paths: paths || [] }]); });
        return name;
    }

    function renamePlaylist(name, newName) {
        const wanted = newName.trim();
        if (!wanted || wanted === name || playlistNamed(wanted)) return;
        change(settings => {
            const playlist = settings.playlists.find(candidate => candidate.name === name);
            if (playlist) playlist.name = wanted;
        });
        if (viewing === "playlist:" + name) viewing = "playlist:" + wanted;
        if (queueSource === "playlist:" + name) queueSource = "playlist:" + wanted;
    }

    function deletePlaylist(name) {
        change(settings => { settings.playlists = settings.playlists.filter(candidate => candidate.name !== name); });
        if (viewing === "playlist:" + name) viewing = "library";
    }

    // Songs already in the playlist aren't added twice.
    function addToPlaylist(name, paths) {
        change(settings => {
            const playlist = settings.playlists.find(candidate => candidate.name === name);
            if (playlist) playlist.paths = playlist.paths.concat(paths.filter(path => !playlist.paths.includes(path)));
        });
    }

    function removeFromPlaylist(name, path) {
        change(settings => {
            const playlist = settings.playlists.find(candidate => candidate.name === name);
            if (playlist) playlist.paths = playlist.paths.filter(candidate => candidate !== path);
        });
    }

    function showInFiles(path) {
        Quickshell.execDetached(["nautilus", "--select", path]);
    }

    // ---------- music.py ----------

    function remember(tracks) {
        const copy = Object.assign({}, known);
        for (const track of tracks) copy[track.path] = track;
        known = copy;
    }

    function describeMissing(paths) {
        const missing = paths.filter(path => !known[path]);
        if (missing.length) run(["describe"].concat(missing), output => remember(JSON.parse(output)));
    }

    onCurrentPathChanged: {
        peaks = [];
        if (!currentPath) return;
        const path = currentPath;
        run(["peaks", path], output => {
            if (root.currentPath === path) root.peaks = JSON.parse(output);
        });
    }

    Component {
        id: helperJob

        Process {
            id: job
            property var finished: null
            stdout: StdioCollector { id: jobOutput }
            onExited: code => {
                if (code === 0 && job.finished) {
                    try {
                        job.finished(jobOutput.text);
                    } catch (error) {
                        console.warn("music.py's answer couldn't be read:", error);
                    }
                }
                job.destroy();
            }
        }
    }

    function run(args, finished) {
        const job = helperJob.createObject(root, { command: ["python3", helper].concat(args), finished: finished });
        job.running = true;
    }

    // ---------- Qt's audio module ----------

    Process {
        id: moduleCheck
        running: true
        command: ["sh", "-c", "for folder in /usr/lib/qt6/qml /usr/lib64/qt6/qml /usr/lib/x86_64-linux-gnu/qt6/qml; do [ -f \"$folder/QtMultimedia/qmldir\" ] && exit 0; done; exit 1"]
        onExited: code => {
            root.playable = code === 0;
            if (root.playable && root.openOnceInstalled) root.windowOpen = true;
            root.openOnceInstalled = false;
        }
    }

    property bool openOnceInstalled: false

    // A notification that offers to install it; once in, the player opens.
    function offerToInstall() {
        windowOpen = false;
        Quickshell.execDetached(["sh", "-c",
            "[ \"$(notify-send -a 'Graphite' -i audio-x-generic --action=default=Install --wait 'Music needs one more part' 'Click to install Qt Multimedia, which plays the audio.')\" = default ] && pkexec pacman -S --needed --noconfirm qt6-multimedia qt6-multimedia-ffmpeg && qs -c graphite ipc call music recheck"]);
    }

    function recheck() {
        openOnceInstalled = true;
        moduleCheck.running = true;
    }

    // ---------- music.json ----------

    FileView {
        id: store
        path: Quickshell.statePath("music.json")
        blockLoading: true
        printErrors: false
    }

    Timer {
        id: saveSoon
        interval: 400
        onTriggered: store.setText(JSON.stringify(root.saved, null, 2))
    }

    Component.onCompleted: {
        try {
            const loaded = JSON.parse(store.text());
            if (loaded && typeof loaded === "object") saved = Object.assign({}, saved, loaded);
        } catch (error) {
            // the first time, or an unreadable file: the defaults
        }
        if (favourites.length === 0 && playlists.length) viewing = "library";
    }
}
