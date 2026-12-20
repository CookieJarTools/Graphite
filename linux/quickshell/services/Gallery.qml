pragma Singleton
// The Gallery's folders and favourites (modules/GalleryWindow.qml shows them). Opening a picture
// or video lists the others in its folder beside it; favourites keep the ones to come back to.
// Kept in the shell's state folder as gallery.json:
//   favourites     [path]
//   volume         0 to 1, as the slider shows it
//   muted          true or false
//   slideSeconds   how long each picture stays up in a slideshow
//   lastFolder     the folder opened last, to open again with nothing asked for
// Sizes, lengths, thumbnails and previews come from gallery/gallery.py.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/../gallery/gallery.py"
    readonly property string home: Quickshell.env("HOME")

    property bool windowOpen: false

    property var saved: ({ favourites: [], volume: 0.8, muted: false, slideSeconds: 4, lastFolder: "" })
    readonly property var favourites: saved.favourites || []
    readonly property real volume: saved.volume === undefined ? 0.8 : saved.volume
    readonly property bool muted: saved.muted === true
    readonly property int slideSeconds: saved.slideSeconds || 4
    readonly property var slideChoices: [2, 4, 8, 15]

    // Each file looked at so far, by path: { path, kind, size, modified, width, height,
    // duration, thumb, preview }. `kind` is "picture", "video" or "converted" (a picture Qt
    // can't read, shown by its preview).
    property var known: ({})

    // The folder opened last: its pictures and videos, its path and its name.
    property var folderPaths: []
    property string folderPath: ""
    readonly property string folderName: folderPath ? folderPath.split("/").pop() || "/" : ""

    // The sidebar: "folder", "favourites", or "library" for the places to look.
    property string viewing: "folder"

    // What is shown, and the list it is shown from (next and previous go along it).
    property string currentPath: ""
    property string source: "folder"
    readonly property var current: currentPath ? itemFor(currentPath) : null
    readonly property var sourcePaths: pathsOf(source)
    readonly property int currentIndex: sourcePaths.indexOf(currentPath)

    // The places in the Library besides the folder and Favourites.
    readonly property var places: [
        { id: "place:" + home + "/Pictures", name: "Pictures", glyph: "image-x-generic-symbolic" },
        { id: "place:" + home + "/Videos", name: "Videos", glyph: "video-x-generic-symbolic" },
        { id: "place:" + home + "/Pictures/Screenshots", name: "Screenshots", glyph: "view-fullscreen-symbolic" }
    ]

    readonly property var videoEndings: ["mp4", "m4v", "mkv", "webm", "mov", "avi", "wmv", "flv", "mpg", "mpeg", "ts", "m2ts", "mts", "3gp", "ogv"]
    readonly property var convertedEndings: ["heic", "heif", "avif", "jxl"]

    function fileUrl(path) {
        return path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "";
    }

    function fileName(path) {
        return String(path).split("/").pop();
    }

    function kindOf(path) {
        const ending = String(path).split(".").pop().toLowerCase();
        return videoEndings.includes(ending) ? "video" : convertedEndings.includes(ending) ? "converted" : "picture";
    }

    function itemFor(path) {
        return known[path] || { path: path, kind: kindOf(path), size: 0, modified: 0, width: 0, height: 0, duration: 0 };
    }

    function isVideo(path) {
        return kindOf(path) === "video";
    }

    // What a picture is shown from: the file, or for one Qt can't read, its preview.
    function displayUrl(path) {
        const item = itemFor(path);
        if (item.kind === "converted") return item.preview ? fileUrl(item.preview) : "";
        return fileUrl(path);
    }

    function thumbUrl(path) {
        const item = itemFor(path);
        if (item.thumb) return fileUrl(item.thumb);
        return item.kind === "picture" ? fileUrl(path) : "";
    }

    // ---------- the lists ----------

    function pathsOf(listId) {
        if (listId === "folder") return folderPaths;
        if (listId === "favourites") return favourites;
        return [];
    }

    function titleOf(listId) {
        if (listId === "folder") return folderName || "Folder";
        if (listId === "favourites") return "Favourites";
        if (listId === "library") return "Library";
        return listId;
    }

    // "24 photos, 3 videos", or "No photos or videos".
    function countOf(paths) {
        const videos = paths.filter(path => isVideo(path)).length;
        const photos = paths.length - videos;
        const parts = [];
        if (photos) parts.push(photos + (photos === 1 ? " photo" : " photos"));
        if (videos) parts.push(videos + (videos === 1 ? " video" : " videos"));
        return parts.length ? parts.join(", ") : "No photos or videos";
    }

    function show(listId) {
        if (listId.startsWith("place:")) {
            open(listId.slice(6));
            return;
        }
        viewing = listId;
        describeMissing(pathsOf(listId));
    }

    function showItem(listId, path) {
        source = listId;
        currentPath = path;
    }

    // Along the list it came from, round from the end to the start.
    function step(by) {
        const paths = sourcePaths;
        if (!paths.length) return;
        const at = currentIndex < 0 ? 0 : currentIndex;
        currentPath = paths[(at + by + paths.length) % paths.length];
    }

    // From a double click on a file (gallery/open.sh): that file shows, with its folder beside
    // it; a folder shows its first; nothing opens the last folder, or Pictures.
    function open(path) {
        if (windowOpen) ShellState.raise("Gallery");
        windowOpen = true;
        if (!path) {
            if (currentPath) return;
            path = saved.lastFolder || home + "/Pictures";
        }
        const isFile = /\.[A-Za-z0-9]{2,5}$/.test(path);
        opening = path;
        if (isFile) {
            folderPaths = [path];
            folderPath = path.split("/").slice(0, -1).join("/");
            viewing = "folder";
            showItem("folder", path);
            describeMissing([path]);
        }
        run(["folder", path], output => {
            if (root.opening !== path) return;
            const listing = JSON.parse(output);
            root.remember(listing.items);
            root.folderPaths = listing.paths;
            root.folderPath = isFile ? path.split("/").slice(0, -1).join("/") : path.replace(/\/+$/, "");
            root.viewing = "folder";
            root.change(settings => { settings.lastFolder = root.folderPath; });
            if (!isFile) root.showItem("folder", listing.paths[0] || "");
            root.describeMissing(listing.paths);
        });
    }

    // The path opened last: a slower folder read from before doesn't replace its list.
    property string opening: ""

    // ---------- settings ----------

    function change(update) {
        const copy = JSON.parse(JSON.stringify(saved));
        update(copy);
        saved = copy;
        saveSoon.restart();
    }

    function setVolume(value) {
        change(settings => {
            settings.volume = Math.max(0, Math.min(1, value));
            settings.muted = false;
        });
    }

    function toggleMuted() {
        change(settings => { settings.muted = !root.muted; });
    }

    // A little longer each press, then round to the shortest.
    function cycleSlideSeconds() {
        const at = slideChoices.indexOf(slideSeconds);
        change(settings => { settings.slideSeconds = root.slideChoices[(at + 1) % root.slideChoices.length]; });
    }

    // ---------- favourites ----------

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

    // ---------- elsewhere ----------

    function showInFiles(path) {
        Quickshell.execDetached(["nautilus", "--select", path]);
    }

    function useAsWallpaper(path) {
        Wallpaper.setDesktop({ kind: isVideo(path) ? "video" : "image", path: path });
    }

    // ---------- gallery.py ----------

    function remember(items) {
        const copy = Object.assign({}, known);
        for (const item of items) copy[item.path] = Object.assign({}, copy[item.path] || {}, item);
        known = copy;
    }

    // Videos and pictures Qt can't read need gallery.py's thumbnails, and favourites from
    // elsewhere their size and date: a few dozen at a time, so the first of a big folder come
    // back soon.
    property var described: ({})

    function describeMissing(paths) {
        const missing = paths.filter(path => !described[path] && !(known[path] && kindOf(path) === "picture"));
        if (!missing.length) return;
        const marked = Object.assign({}, described);
        for (const path of missing) marked[path] = true;
        described = marked;
        for (let from = 0; from < missing.length; from += 24) {
            run(["describe"].concat(missing.slice(from, from + 24)), output => remember(JSON.parse(output)));
        }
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
                        console.warn("gallery.py's answer couldn't be read:", error);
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

    // ---------- gallery.json ----------

    FileView {
        id: store
        path: Quickshell.statePath("gallery.json")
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
    }
}
