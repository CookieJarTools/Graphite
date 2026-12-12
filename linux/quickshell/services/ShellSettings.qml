pragma Singleton
// Everything the shell keeps between sessions, in its state folder as settings.json (the
// Windows version's settings.json, the parts that apply here):
//   taskbar   { combine, separate, items, showLabels, alwaysAutoHide, autoHideWhenMaximised,
//               tags, tagged }  (taskbar-model.js and window-tags.js describe these), and its
//               place: position (bottom, top, left, right), alignment (start, center, end),
//               size (small, medium, large), floating (off the edge; attached to it otherwise)
//   clock     { twelveHour, seconds, hideDate } (Clocks.qml)
//   pinned    the launcher's Pinned apps (desktop entry ids)
//   labels    { entryId: "Dev" | "Media" | "Games" | "Social" | "System" }
//   aliases   { entryId: "XX" }, the user's own launcher aliases
//   recent    [{ kind: "app" | "path", id, time }], newest first
//   launchCounts, lastUsed   { entryId: number }
//   launches     { entryId: [time, ...] }, each launch of the last 30 days (Apps.qml)
//   quickLinks   folders listed as Places in the launcher (~ for home)
//   showHome     Home on an empty screen
//   dark         the dark colours (the light ones otherwise)
//   accent       "indigo", "blue", "mint", "amber" or "rose" (config/Theme.qml)
//   blur         see-through taskbar, toasts and launcher over a blur (solid otherwise)
//   animationSpeed   0.5 to 1.5: every animation's duration is divided by it
//   windowAnimations   off, windows and the shell only fade, briefly (Look.qml writes the
//              Hyprland side into desk.lua)
//   liveWallpaper   the wallpaper's glow drifts while no window is open (Backdrop.qml)
//   tiling       windows tile (Hyprland's way) rather than float (Windows' way)
//   smoothText   MacType-like text: FreeType's stem darkening
//   paletteHotkey   Alt+Space opens the compact search
//   notificationsSeen   when the calendar was last opened (ms)
//   doNotDisturb   notifications go straight to the calendar, without a sound (Notifs.qml)
//   notificationCorner   where pop-ups come: top-right (the default), top-left, bottom-right,
//              bottom-left (Toasts.qml)
//   displays   { output: { mode, scale, transform, hdr, enabled } } as chosen in the Control
//              Panel; nightLight { on, temperature }; input { sensitivity, naturalScroll,
//              touchpadNaturalScroll, tapToClick }; keyboard (a layout, "" for the installer's)
//              (Displays.qml writes these into Hyprland's desk.lua)
//   idle       { lock, screenOff, sleep } in minutes, 0 for never (Devices.qml: hypridle)
//   autoUpdates   updates install by themselves (Updates.qml)
//   shortcuts, appShortcuts   keyboard shortcuts changed or added (Hotkeys.qml)
//   soundOff   [{ name, description, input }], sound devices turned off (SoundDevices.qml)
//   soundOrder { outputs, inputs: [{ name, description }] }, the order to use them in (the same)
//   systemSounds   sounds for events: signing in, a password asked for, notifications (Sounds.qml)
//   titleBarOff   app ids whose windows go without Hyprland's title bar (Taskbar.setTitleBar)
//   zones      { enabled, layout, custom }, the window zones' layout (Zones.qml)
//   rememberWindows   windows open where they were last time (WindowMemory.qml)
//   securitySweep   { every: "day" | "week" | "off", malware }, the security sweep (Security.qml)
//   drivesConnected   file system ids of drives kept connected after a restart (Drives.qml)
// Changes go through update(), which saves a moment later.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Null until read from the file, a moment after the shell starts.
    property var values: null
    readonly property var taskbar: values ? values.taskbar : ({ items: [], tags: [], tagged: [], showLabels: true })
    property bool loaded: false

    function defaults() {
        return {
            taskbar: {
                combine: true,
                separate: [],
                items: ["firefox", "kitty", "org.gnome.Nautilus"].map(key => ({ type: "app", key: key, pinned: true })),
                showLabels: true,
                alwaysAutoHide: false,
                autoHideWhenMaximised: false,
                tags: [],
                tagged: []
            },
            pinned: [],
            labels: {},
            aliases: {},
            recent: [],
            launchCounts: {},
            lastUsed: {},
            launches: {},
            quickLinks: ["~", "~/Downloads", "~/Documents", "~/Pictures", "~/.config"],
            showHome: true,
            dark: true,
            accent: "graphite",
            blur: true,
            animationSpeed: 1,
            windowAnimations: true,
            liveWallpaper: true,
            tiling: false,
            smoothText: true,
            paletteHotkey: true,
            notificationsSeen: 0,
            displays: {},
            nightLight: { on: false, temperature: 4500 },
            input: { sensitivity: -0.4, naturalScroll: false, touchpadNaturalScroll: true, tapToClick: true },
            keyboard: "",
            idle: { lock: 10, screenOff: 15, sleep: 30 },
            autoUpdates: false,
            themeMode: "", // "auto" follows the time of day; otherwise `dark` decides
            shortcuts: {},
            appShortcuts: [],
            soundOff: [],
            soundOrder: { outputs: [], inputs: [] },
            systemSounds: true,
            titleBarOff: [],
            zones: { enabled: true, layout: "priority", custom: [] },
            rememberWindows: true,
            securitySweep: { every: "day", malware: false },
            drivesConnected: []
        };
    }

    // Runs change(copy) on a copy of the settings, then keeps the copy and saves it.
    function update(change) {
        const copy = JSON.parse(JSON.stringify(values));
        change(copy);
        values = copy;
        saveSoon.restart();
    }

    function set(key, value) {
        update(settings => { settings[key] = value; });
    }

    function setTaskbar(key, value) {
        update(settings => { settings.taskbar[key] = value; });
    }

    FileView {
        id: store
        path: Quickshell.statePath("settings.json")
        blockLoading: true
    }

    // The first version kept only the bar's pins, in pinned.json.
    FileView {
        id: oldPins
        path: Quickshell.statePath("pinned.json")
        blockLoading: true
        printErrors: false
    }

    // What the installer's "Look and feel" and "Privacy" steps chose (installer.qml writes it).
    FileView {
        id: firstRun
        path: Quickshell.env("HOME") + "/.config/graphite/first-run.json"
        blockLoading: true
        printErrors: false
    }

    Timer {
        id: saveSoon
        interval: 400
        onTriggered: store.setText(JSON.stringify(root.values, null, 2))
    }

    Component.onCompleted: {
        const settings = defaults();
        let saved = null;
        try {
            saved = JSON.parse(store.text());
        } catch (error) {
            saved = null; // first run, or an unreadable file
        }
        if (saved && typeof saved === "object") {
            // Everything saved is kept, also what isn't among the defaults above.
            for (const key of Object.keys(saved)) {
                if (saved[key] === undefined) continue;
                settings[key] = key === "taskbar" ? Object.assign(settings.taskbar, saved.taskbar) : saved[key];
            }
        } else {
            // A first start after installing: what was chosen in the installer.
            try {
                const chosen = JSON.parse(firstRun.text());
                for (const key of ["dark", "themeMode", "autoUpdates", "keyboard"]) {
                    if (chosen[key] !== undefined) settings[key] = chosen[key];
                }
            } catch (error) {
                // not installed by the installer
            }
            try {
                const pins = JSON.parse(oldPins.text());
                if (Array.isArray(pins)) settings.taskbar.items = pins.map(key => ({ type: "app", key: key, pinned: true }));
            } catch (error) {
                // no earlier pins
            }
        }
        values = settings;
        loaded = true;
    }
}
