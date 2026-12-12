pragma Singleton
// The wallpapers, chosen on the Control Panel's Personalisation page, for the desktop and,
// separately or the same, the lock screen. Each is one of:
//   glow     Graphite's own (BackdropGlow.qml), the default
//   image    a picture (an animated GIF moves)
//   video    a live wallpaper: a video, looped and silent
//   engine   a Wallpaper Engine wallpaper from Steam's Workshop. A video one plays here like
//            any video; a scene or web one is drawn by linux-wallpaperengine (when it's
//            installed) on the desktop, and stands still as its preview on the lock screen,
//            which nothing else may draw on.
// Kept in settings.json as wallpaper { desktop: { kind, path, id }, lock: { ... } or null
// for the desktop's }.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var values: ShellSettings.values && ShellSettings.values.wallpaper ? ShellSettings.values.wallpaper : ({})
    readonly property var desktopChoice: values.desktop || ({ kind: "glow" })
    readonly property var lockChoice: values.lock || null
    readonly property bool lockSame: lockChoice === null

    readonly property var imageTypes: ["jpg", "jpeg", "png", "webp", "bmp", "gif", "avif", "jxl"]
    readonly property var videoTypes: ["mp4", "webm", "mkv", "mov", "m4v", "avi"]

    function typeOf(path) {
        const ending = String(path || "").split(".").pop().toLowerCase();
        return videoTypes.includes(ending) ? "video" : imageTypes.includes(ending) ? "image" : "";
    }

    // ---------- what to draw ----------

    // { kind: "glow" | "image" | "video" | "engine", path, dir, preview } for a choice; for
    // the lock screen ("still"), a scene becomes its preview.
    function resolve(choice, still) {
        if (!choice || !choice.kind || choice.kind === "glow") return { kind: "glow" };
        if (choice.kind === "image" || choice.kind === "video") return choice.path ? { kind: choice.kind, path: choice.path } : { kind: "glow" };
        if (choice.kind !== "engine") return { kind: "glow" };
        const item = engineItems.find(candidate => candidate.id === choice.id);
        if (!item) return { kind: "glow" };
        if (item.type === "video" && item.file) return { kind: "video", path: item.dir + "/" + item.file };
        if (still || !engineAvailable) return item.preview ? { kind: "image", path: item.dir + "/" + item.preview } : { kind: "glow" };
        return { kind: "engine", dir: item.dir, preview: item.preview ? item.dir + "/" + item.preview : "" };
    }

    readonly property var desktop: resolve(desktopChoice, false)
    readonly property var lock: resolve(lockSame ? desktopChoice : lockChoice, true)

    function setDesktop(choice) {
        ShellSettings.update(settings => {
            settings.wallpaper = Object.assign({}, settings.wallpaper || {}, { desktop: choice });
        });
    }

    // null: the same as the desktop.
    function setLock(choice) {
        ShellSettings.update(settings => {
            settings.wallpaper = Object.assign({}, settings.wallpaper || {}, { lock: choice });
        });
    }

    function choose(choice, where) {
        if (where !== "lock") setDesktop(choice);
        if (where === "lock") setLock(choice);
        else if (where === "both") setLock(null);
    }

    // ---------- what there is to choose from ----------

    // Pictures and videos in the usual places: ~/Pictures/Wallpapers, ~/Pictures and
    // ~/Videos/Wallpapers, newest first. [{ path, kind, name }]
    property var files: []
    // Wallpaper Engine's Workshop items. [{ id, title, type, dir, file, preview }]
    property var engineItems: []
    property bool engineInstalled: false
    readonly property bool engineAvailable: engineInstalled
    readonly property string workshop: Quickshell.env("HOME") + "/.local/share/Steam/steamapps/workshop/content/431960"

    function refresh() {
        scan.running = true;
    }

    Process {
        id: scan
        command: ["python3", "-c", `
import json, os, sys
home = os.path.expanduser("~")
images = ${JSON.stringify(root.imageTypes)}
videos = ${JSON.stringify(root.videoTypes)}
files = []
for folder in ["Pictures/Wallpapers", "Pictures", "Videos/Wallpapers", "Videos"]:
    base = os.path.join(home, folder)
    if not os.path.isdir(base): continue
    for name in os.listdir(base):
        path = os.path.join(base, name)
        ending = name.rsplit(".", 1)[-1].lower()
        kind = "video" if ending in videos else "image" if ending in images else ""
        if not kind or not os.path.isfile(path) or any(f["path"] == path for f in files): continue
        files.append({"path": path, "kind": kind, "name": name.rsplit(".", 1)[0], "time": os.path.getmtime(path)})
files.sort(key=lambda f: -f["time"])
engine = []
workshop = sys.argv[1]
if os.path.isdir(workshop):
    for item in os.listdir(workshop):
        directory = os.path.join(workshop, item)
        try:
            with open(os.path.join(directory, "project.json"), encoding="utf-8") as handle:
                project = json.load(handle)
        except Exception:
            continue
        engine.append({"id": item, "title": project.get("title") or item, "type": str(project.get("type") or "").lower(),
            "dir": directory, "file": project.get("file") or "", "preview": project.get("preview") or ""})
engine.sort(key=lambda e: e["title"].lower())
installed = any(os.access(os.path.join(p, "linux-wallpaperengine"), os.X_OK) for p in os.environ.get("PATH", "").split(":"))
print(json.dumps({"files": files[:120], "engine": engine, "installed": installed}))
`, root.workshop]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const found = JSON.parse(this.text);
                    root.files = found.files;
                    root.engineItems = found.engine;
                    root.engineInstalled = found.installed;
                } catch (error) {}
            }
        }
    }

    Component.onCompleted: refresh()

    // A file from anywhere, through the file picker (zenity's, which the portal also uses).
    signal picked(string path)
    property string pickingFor: "desktop"

    function pickFile(where) {
        pickingFor = where;
        picker.running = true;
    }

    Process {
        id: picker
        command: ["zenity", "--file-selection", "--title=Choose a wallpaper",
            "--file-filter=Pictures and videos | " + root.imageTypes.concat(root.videoTypes).map(ending => "*." + ending + " *." + ending.toUpperCase()).join(" ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = this.text.trim();
                const kind = root.typeOf(path);
                if (!path || !kind) return;
                root.choose({ kind: kind, path: path }, root.pickingFor);
                root.refresh();
            }
        }
    }

    // ---------- Wallpaper Engine ----------

    // Draws a scene or web wallpaper behind everything, on every screen, while one is chosen
    // (Backdrop.qml steps aside). It pauses itself while a window is fullscreen.
    readonly property bool engineRunning: desktop.kind === "engine"
    readonly property bool engineUp: engineRunning && engine.running

    Process {
        id: engine
        running: root.engineRunning
        command: {
            const args = ["linux-wallpaperengine", "--silent", "--fps", "30"];
            for (const screen of Quickshell.screens) args.push("--screen-root", screen.name, "--bg", root.desktop.dir || "");
            return args;
        }
        // Gone (it crashed, or a screen came or went): again a moment later.
        // A few times at most: one that can't start stays off, and the wallpaper's preview shows.
        onRunningChanged: if (!running && root.engineRunning && root.engineRetries < 5) restartEngine.restart()
    }
    property int engineRetries: 0
    onDesktopChanged: engineRetries = 0

    Timer {
        id: restartEngine
        interval: 3000
        onTriggered: {
            root.engineRetries += 1;
            if (root.engineRunning) engine.running = true;
        }
    }
}
