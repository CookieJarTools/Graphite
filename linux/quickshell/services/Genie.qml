pragma Singleton
// Windows that shrink into their button on the bar as they're minimised, and grow back out of it
// when they're restored. Hyprland can't aim a window at a button, so the shell does it: a
// picture of the window (taken as it goes, or from where it waits on the minimized
// workspace) is drawn over the screen, shrinking toward the button (GenieLayer.qml, one per
// screen, inside Bar.qml, which comes up while one flies).
// Hyprland is told not to animate the window itself meanwhile, so the picture is all that's seen.
//
// Minimising from the shell (the bar, its menus, Super + Down) takes the picture first and
// then sends the window away; a window sent away by anything else (an app's own minimise
// button, hyprbars') is seen leaving and flies from where it was. With window animations off
// (Personalisation) or reduced motion, windows go and come back at once, as before.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.config

Singleton {
    id: root

    readonly property bool enabled: Look.windowAnimations && !Theme.reducedMotion

    // The screens with a layer to fly over (GenieLayer.qml), by name.
    property var layers: ({})
    // The windows in flight, by address: "minimize" or "restore".
    property var flying: ({})
    property int serial: 0

    // One flight: { id, hwnd, kind, external, screen, wayland, from, after }. `from` is the
    // window's rectangle on its screen; the layer of that screen takes it.
    signal launched(var flight)

    function minimize(hwnd) {
        return launch("minimize", hwnd, null, false);
    }

    // `after` runs once the window is back (focusing it, say): not before, as a window still
    // on the minimized workspace that is focused brings that workspace up.
    function restore(hwnd, after) {
        return launch("restore", hwnd, after || null, false);
    }

    function launch(kind, hwnd, after, external) {
        if (!enabled || flying[hwnd]) return false;
        const toplevel = Taskbar.toplevelFor(hwnd);
        if (!toplevel || !toplevel.wayland || !toplevel.monitor) return false;
        const screen = toplevel.monitor.name;
        const from = boundsOf(toplevel);
        if (!layers[screen] || !from) return false;
        flying[hwnd] = kind;
        serial += 1;
        launched({ id: serial, hwnd: hwnd, kind: kind, external: external, screen: screen, wayland: toplevel.wayland, from: from, after: after });
        return true;
    }

    function boundsOf(toplevel) {
        const ipc = toplevel.lastIpcObject || {};
        const monitor = toplevel.monitor;
        const origin = monitor.lastIpcObject || {};
        if (!ipc.at || !ipc.size || ipc.size[0] < 8 || ipc.size[1] < 8) return null;
        const left = monitor.x !== undefined ? monitor.x : origin.x || 0;
        const top = monitor.y !== undefined ? monitor.y : origin.y || 0;
        return { x: ipc.at[0] - left, y: ipc.at[1] - top, width: ipc.size[0], height: ipc.size[1] };
    }

    // ---------- a flight's moments (GenieFlight.qml) ----------

    // The picture is up over the window: the window goes, at once.
    function hide(flight) {
        quiet(flight.hwnd);
        Taskbar.moveToMinimized(flight.hwnd);
    }

    // The picture has landed where the window was: the window comes back, at once.
    function show(flight) {
        quiet(flight.hwnd);
        Taskbar.moveBack(flight.hwnd);
        if (flight.after) flight.after();
    }

    // No picture came (the window closed, or capture isn't to be had): as without animations.
    function failed(flight) {
        delete flying[flight.hwnd];
        if (flight.kind === "minimize" && !flight.external) Taskbar.moveToMinimized(flight.hwnd);
        if (flight.kind === "restore") {
            Taskbar.moveBack(flight.hwnd);
            if (flight.after) flight.after();
        }
    }

    function finished(flight) {
        delete flying[flight.hwnd];
    }

    // Hyprland fades a window out as it leaves and in as it comes back; while the picture
    // stands in for it that's switched off for that window, and back on a moment later.
    property var quieted: []

    function quiet(hwnd) {
        Hyprland.dispatch(`hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = "address:${hwnd}" })`);
        if (!quieted.includes(hwnd)) quieted.push(hwnd);
        unquiet.restart();
    }

    Timer {
        id: unquiet
        interval: 250
        onTriggered: {
            for (const hwnd of root.quieted) Hyprland.dispatch(`hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = "address:${hwnd}" })`);
            root.quieted = [];
        }
    }

    // A window minimised by something other than the shell: it flies from where it was.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "movewindowv2") return;
            const parts = String(event.data).split(",");
            if (parts.length < 3 || parts.slice(2).join(",") !== Taskbar.minimizedWorkspace) return;
            const hwnd = Taskbar.addressOf({ address: parts[0] });
            if (!root.flying[hwnd]) root.launch("minimize", hwnd, null, true);
        }
    }
}
