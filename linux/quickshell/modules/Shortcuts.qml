// The keys hyprland.lua passes to the shell, as Hyprland global shortcuts
// (quickshell:<name>), and the same actions from the command line:
//   qs -c graphite ipc call launcher toggle
//   qs -c graphite ipc call switcher next
//   qs -c graphite ipc call panel toggle calendar
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.config
import qs.services

Scope {
    id: root

    required property var switcher

    function focusedScreenName() {
        return Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
    }

    GlobalShortcut {
        name: "launcher"
        description: "Open or close the launcher"
        onPressed: ShellState.toggleLauncher()
    }

    // Shortcuts that open an app (Hotkeys.qml) come in here, so it opens as from the launcher.
    IpcHandler {
        target: "apps"

        function launch(id: string): void { Apps.launchKey(id); }
    }

    GlobalShortcut {
        name: "taskview"
        description: "Show all windows and desktops (Super+Tab)"
        onPressed: {
            ShellState.closeLaunchers();
            ShellState.closePanels();
            ShellState.taskViewOpen = !ShellState.taskViewOpen;
        }
    }

    IpcHandler {
        target: "taskview"

        function toggle(): void { ShellState.taskViewOpen = !ShellState.taskViewOpen; }
    }

    GlobalShortcut {
        name: "taskmanager"
        description: "Open Task Manager (Ctrl+Shift+Esc)"
        onPressed: {
            ShellState.closeLaunchers();
            ShellState.openTaskManager();
        }
    }

    IpcHandler {
        target: "taskmanager"

        function open(): void { ShellState.openTaskManager(); }
        function close(): void { ShellState.taskManagerOpen = false; }
    }

    GlobalShortcut {
        name: "lock"
        description: "Lock the screen (Super+L)"
        onPressed: ShellState.locked = true
    }

    IpcHandler {
        target: "lock"

        function lock(): void { ShellState.locked = true; }
    }

    GlobalShortcut {
        name: "palette"
        description: "Open or close quick search (Alt+Space)"
        onPressed: { if (!ShellSettings.values || ShellSettings.values.paletteHotkey !== false) ShellState.togglePalette(); }
    }

    // Window zones (Zones.qml): the left button, Shift and Ctrl going down and up, passed on
    // without taking them from apps: the button by Graphite's title-bar plugin
    // (hypr/titlebars/graphite-drags.cpp; by hyprland.lua without it), the keys by hyprland.lua.
    // The button's release arrives on the same shortcut; "pointer-up" is there too, as a second
    // way in (Zones ignores a repeat). Shift and Ctrl come over IPC (zones, below).
    GlobalShortcut { name: "pointer-down"; onPressed: Zones.buttonDown(); onReleased: Zones.buttonUp() }
    GlobalShortcut { name: "pointer-up"; onPressed: Zones.buttonUp() }

    IpcHandler {
        target: "zones"

        function shift(down: bool): void { Zones.setShift(down); }
        function ctrl(down: bool): void { Zones.setCtrl(down); }
    }

    // Super + arrows: snap the focused window (Taskbar.snap).
    Variants {
        model: ["left", "right", "up", "down"]

        GlobalShortcut {
            required property string modelData
            name: "snap-" + modelData
            description: "Snap the window " + modelData
            onPressed: {
                Hyprland.refreshMonitors();
                Taskbar.snap(modelData);
            }
        }
    }

    GlobalShortcut {
        name: "switcher-next"
        description: "Switch to the next window (Alt+Tab)"
        onPressed: root.switcher.step(1)
    }

    GlobalShortcut {
        name: "switcher-previous"
        description: "Switch to the previous window (Alt+Shift+Tab)"
        onPressed: root.switcher.step(-1)
    }

    // Letting go of Alt; whichever of the two arrives first switches.
    GlobalShortcut {
        name: "switcher-commit"
        description: "Finish switching windows"
        onPressed: root.switcher.commit()
        onReleased: root.switcher.commit()
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void { ShellState.toggleLauncher(); }
        function open(): void { ShellState.closePanels(); ShellState.launcherOpen = true; }
        function close(): void { ShellState.launcherOpen = false; }
        // An app (its desktop entry id) among the launcher's Pinned or not.
        function pin(appId: string, on: bool): void { Search.setPinned(appId, on); }
        // A file or folder (an absolute path) among the launcher's Favourites or not (Files' menu,
        // ../files/favourites.py).
        function favourite(path: string, folder: bool, on: bool): void { Search.setFavourite(path, folder, on); }
        function favourites(): string { return JSON.stringify(Search.settings.pinned || []); }
    }

    IpcHandler {
        target: "switcher"

        function next(): void { root.switcher.step(1); }
        function previous(): void { root.switcher.step(-1); }
        function commit(): void { root.switcher.commit(); }
        function cancel(): void { root.switcher.cancel(); }
    }

    IpcHandler {
        target: "palette"

        function toggle(): void { ShellState.togglePalette(); }
    }

    IpcHandler {
        target: "settings"

        function open(): void { ShellState.openSettings(""); }
        function page(name: string): void { ShellState.openSettings(name); }
        function close(): void { ShellState.settingsOpen = false; }
        function tiling(on: bool): void { Taskbar.setTiling(on); }
        function autohide(on: bool): void { ShellSettings.setTaskbar("alwaysAutoHide", on); }
        function reload(): void { Quickshell.reload(true); }
        function zones(): void { ShellState.zoneEditorOpen = true; }
        function apps(page: string): void { ShellState.openSettings(page === "get" ? "apps-get" : "apps-installed"); }
        function zoneState(): string { return JSON.stringify({ pointerDown: Zones.pointerDown, shift: Zones.shift, ctrl: Zones.ctrl }); }
    }

    // For scripts and checks: what the bar holds, and its menus opened as a right click would.
    IpcHandler {
        target: "menu"

        function bar(): void {
            const screen = Quickshell.screens[0];
            Menus.open({ screen: screen.name, x: screen.width / 2 - 100, y: screen.height - 72, above: true }, Menus.barItems());
        }
        function app(index: int): void {
            const screen = Quickshell.screens[0];
            const item = Taskbar.items[index];
            const at = { screen: screen.name, x: screen.width / 2 - 100, y: screen.height - 72, above: true };
            if (item) Menus.open(at, item.type === "folder" ? Menus.folderItems(item) : Menus.appItems(item, at, null));
        }
        function tray(index: int): void {
            const screen = Quickshell.screens[0];
            Menus.openTrayMenu(SystemTray.items.values[index], { screen: screen.name, x: screen.width / 2, y: screen.height - Theme.barTop - Theme.space2, above: true });
        }
        function popover(index: int): void {
            const screen = Quickshell.screens[0];
            const item = Taskbar.items[index];
            if (item) ShellState.openPopover(screen.name, item.ref, screen.width / 2);
        }
        function close(): void { ShellState.closePanels(); }
    }

    // For scripts and checks: what the bar holds.
    IpcHandler {
        target: "taskbar"

        function items(): string { return JSON.stringify(Taskbar.items); }
        // Its place: position bottom|top|left|right, alignment start|center|end.
        function position(edge: string): void { ShellSettings.setTaskbar("position", edge); }
        function alignment(align: string): void { ShellSettings.setTaskbar("alignment", align); }
        function windows(): string { return JSON.stringify(Taskbar.windows); }
        function settings(): string { return JSON.stringify(ShellSettings.values); }
        function rebuild(): void { Taskbar.refresh(); }
        // A click on the pill at this place on the bar.
        function activate(index: int): void { Taskbar.activate(Taskbar.items[index]); }
        // An app's windows with or without the desktop's title bar (by app id, as Hyprland's class).
        function titlebar(appId: string, on: bool): void { Taskbar.setTitleBar(appId, on); }
        // An app (its desktop entry id) pinned to the bar or not.
        function pin(appId: string, on: bool): void {
            const entry = DesktopEntries.byId(appId);
            Taskbar.setPinned({ key: entry ? entry.id : appId, name: entry ? entry.name : appId, icon: entry ? entry.icon : appId }, on);
        }
        function merge(source: int, target: int): string {
            const result = Taskbar.merge(Taskbar.items[source].ref, Taskbar.items[target].ref);
            return JSON.stringify(result);
        }
        function tag(index: int, name: string): void {
            const item = Taskbar.items[index];
            if (item && item.windows.length) Taskbar.createTag(item.windows[0].hwnd, name, "");
        }
    }

    IpcHandler {
        target: "notifications"

        function toggleQuiet(): void { Notifs.toggleQuiet(); }
        function setQuiet(on: bool): void { Notifs.setQuiet(on); }
        // top-right, top-left, bottom-right or bottom-left.
        function corner(where: string): void { ShellSettings.set("notificationCorner", where); }
    }

    // Wallpapers: qs -c graphite ipc call wallpaper set /path/to/file both (desktop, lock or
    // both); glow puts Graphite's own back.
    IpcHandler {
        target: "wallpaper"

        function set(path: string, where: string): void {
            const kind = Wallpaper.typeOf(path);
            if (kind) Wallpaper.choose({ kind: kind, path: path }, where || "both");
        }
        function glow(where: string): void { Wallpaper.choose({ kind: "glow" }, where || "both"); }
        function rescan(): void { Wallpaper.refresh(); }
    }

    IpcHandler {
        target: "panel"

        function toggle(name: string): void { ShellState.togglePanel(name, root.focusedScreenName()); }
        function close(): void { ShellState.closePanels(); }
    }
}
