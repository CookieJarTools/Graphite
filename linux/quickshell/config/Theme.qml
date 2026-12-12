// The shell's look: soft neutral greys on gentle top-to-bottom gradients, rounded cards, muted
// type and round see-through controls, the Music player's look given to everything (it was
// Vesper's near-black and indigo before), with tight Inter type and short purposeful motion. Every surface draws its colours, type, spacing, radii and timings
// from here. Written by hand: it no longer comes from design/graphite/tokens.json, which still
// styles the Windows version. The apps' dark GTK colours (scripts/gen-gtk-theme.js) and the
// terminal's (linux/kitty/vesper.conf) copy these; services/Desktop.qml hands them the accent.
//
// shell.qml sets the four choices below from the Control Panel's Personalisation page
// (settings.json); the login screen keeps their defaults.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: theme

    // Dark unless the shell is told otherwise (Settings, or the time of day). The light
    // colours are Graphite's own: Vesper has no light theme yet.
    property bool dark: true
    // "graphite" (no colour: the greys and white of the Music player), "indigo", "blue",
    // "mint", "amber" or "rose".
    property string accentName: "graphite"
    // Off, the see-through surfaces (taskbar, toasts, launcher) turn solid.
    property bool blur: true
    // Every duration is divided by this: 0.5 is half as fast, 1.5 half as fast again.
    property real speed: 1
    // Window animations off: every transition becomes a short fade, nothing moves or scales.
    property bool reducedMotion: false

    // ---------- colour ----------

    // Each accent: the colour itself (indicators, progress, the selection tint), a fill for
    // buttons with `onFill` text on it (4.5:1 or better), and a lighter one for text and focus.
    // `knob` is a switch's knob while on; `light` replaces the set in light mode.
    readonly property var accents: ({
        graphite: { accent: "#d8d8dc", fill: "#e5e5e7", text: "#f4f4f5", onFill: "#1f1f21", knob: "#2c2c2e", name: "Graphite",
            light: { accent: "#48484a", fill: "#3a3a3c", text: "#2c2c2e", onFill: "#ffffff", knob: "#ffffff", name: "Graphite" } },
        indigo: { accent: "#6E79F2", fill: "#5B63E6", text: "#9AA2FF", onFill: "#FFFFFF", name: "Indigo" },
        blue: { accent: "#3B9BEB", fill: "#2A78C2", text: "#8CC4F5", onFill: "#FFFFFF", name: "Blue" },
        mint: { accent: "#3FBF9B", fill: "#3FBF9B", text: "#7FDDBF", onFill: "#08090B", name: "Mint" },
        amber: { accent: "#E0A24A", fill: "#E0A24A", text: "#F0C47F", onFill: "#08090B", name: "Amber" },
        rose: { accent: "#E5729A", fill: "#C24D78", text: "#F2A5BF", onFill: "#FFFFFF", name: "Rose" }
    })
    readonly property var accentNames: ["graphite", "indigo", "blue", "mint", "amber", "rose"]
    readonly property var accentSet: {
        const set = accents[accentName] || accents.graphite;
        return !dark && set.light ? set.light : set;
    }

    // Surfaces, darkest first. Windows draw their panes and sidebars as gradients, lighter at the
    // top (Surface.qml); the flat colours are those gradients' middles, for what sits on them.
    readonly property color wallpaper: dark ? "#111113" : "#dcdad6"
    readonly property color sidebar: dark ? "#3a3a3c" : "#eeeef0"
    readonly property color window: dark ? "#2c2c2e" : "#f7f7f8"
    readonly property color panel: dark ? "#333335" : "#ffffff"
    readonly property color raised: dark ? "#3a3a3c" : "#ffffff"
    readonly property color sidebarTop: dark ? "#4a4a4c" : "#f6f6f7"
    readonly property color sidebarBottom: dark ? "#2c2c2e" : "#e6e6e9"
    readonly property color paneTop: dark ? "#3b3b3d" : "#ffffff"
    readonly property color paneBottom: dark ? "#1f1f21" : "#f0f0f2"

    // Text: primary, secondary (and inactive icons), labels and hints.
    readonly property color ink: dark ? "#f4f4f5" : "#1c1c1e"
    readonly property color inkMuted: dark ? "#bdbdc1" : "#5a5a5f"
    readonly property color inkFaint: dark ? "#8e8e93" : "#6e6e73"

    readonly property color accent: dark ? accentSet.accent : accentSet.fill
    readonly property color accentFill: accentSet.fill
    readonly property color onAccent: accentSet.onFill
    readonly property color accentText: dark || accentSet.knob ? accentSet.text : Qt.darker(accentSet.fill, 1.25)
    readonly property color knobOn: accentSet.knob || "#ffffff"
    // A selected list row: the accent at 16%.
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.16)

    readonly property color success: dark ? "#7fd8ab" : "#2f7a55"
    readonly property color warning: dark ? "#f0c070" : "#8a5a12"
    readonly property color danger: dark ? "#ff8f87" : "#b0372c"

    // Hairlines: around windows, panels and toasts; rules inside them.
    // Lines: around pop-ups and menus (soft, see-through white); between a sidebar and its
    // pane and inside lists (a shadow line, as the Music player's).
    readonly property color border: dark ? "#24ffffff" : "#1a000000"
    readonly property color divider: dark ? "#40000000" : "#14000000"
    // Tints over any surface: a row under the pointer, an icon button under it, the chosen
    // sidebar item.
    readonly property color hoverRow: dark ? "#10ffffff" : "#0a000000"
    readonly property color hoverIcon: dark ? "#1effffff" : "#10000000"
    readonly property color activeRow: dark ? "#1effffff" : "#0f000000"
    // Round buttons, fields and covers: see-through white, a little more under the pointer.
    readonly property color control: dark ? "#24ffffff" : "#12000000"
    readonly property color controlHover: dark ? "#38ffffff" : "#1f000000"
    // Settings groups and stat tiles: soft cards with no hard edge.
    readonly property color cardFill: dark ? "#0cffffff" : "#08000000"
    readonly property color cardBorder: dark ? "#0affffff" : "#0d000000"
    // Controls: a switch while off, a segment while chosen, a quick-settings tile while off,
    // a slider's empty track and its fill.
    readonly property color switchOff: dark ? "#38ffffff" : "#24000000"
    readonly property color segmentOn: dark ? "#30ffffff" : "#ffffff"
    readonly property color tileOff: dark ? "#1affffff" : "#0d000000"
    readonly property color track: dark ? "#40ffffff" : "#1f000000"
    readonly property color sliderFill: dark ? "#cfcfd3" : "#3a3a3c"

    // The desktop: the glow from the top, the grid, the dimming behind the launcher, the
    // taskbar's running dot and its handle while hidden.
    // The glow takes the accent; with no accent (graphite) it's a soft white.
    readonly property color glow: accentName === "graphite" || !accents[accentName]
        ? (dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06))
        : tint(accents[accentName].accent, dark ? 0.24 : 0.12)
    readonly property color gridLine: dark ? "#07ffffff" : "#0d000000"
    readonly property color scrim: dark ? Qt.rgba(4 / 255, 5 / 255, 7 / 255, 0.5) : Qt.rgba(20 / 255, 20 / 255, 22 / 255, 0.3)
    readonly property color runningDot: dark ? "#73ffffff" : "#73000000"
    readonly property color handle: dark ? "#38ffffff" : "#38000000"
    readonly property color sheen: dark ? "#0affffff" : "#99ffffff"

    // The liquid: the one dark, thick body the taskbar, its panels, menus and notifications are
    // made of (Liquid.qml). Solid, so where two pieces meet they read as one, with no seam.
    readonly property color liquid: dark ? "#161618" : "#f3f3f5"
    readonly property color liquidSheen: dark ? "#0dffffff" : "#b3ffffff"
    // A card held in the liquid (a notification): a shade lighter, with a fine light border.
    readonly property color liquidCard: dark ? "#1e1e21" : "#ffffff"
    readonly property color liquidBorder: dark ? "#1fffffff" : "#14000000"
    readonly property real liquidFillet: 16

    // A surface over blur: see-through by `alpha` while blur is on, solid when it's off.
    function glass(colour, alpha) {
        return Qt.rgba(colour.r, colour.g, colour.b, blur ? alpha : 1);
    }

    // A colour at a given strength (the 16% tints behind toast and menu icons).
    function tint(colour, alpha) {
        return Qt.rgba(colour.r, colour.g, colour.b, alpha);
    }

    // Graphite's names, kept so every surface reads the new values.
    readonly property color backdrop: wallpaper
    readonly property color backdropGlow: glow
    readonly property color surface100: window
    readonly property color surface200: panel
    readonly property color surface300: activeRow
    readonly property color header: window
    readonly property color glassEdge: border
    readonly property color glassSheen: sheen
    readonly property color line: divider
    readonly property color lineStrong: dark ? "#30ffffff" : "#33000000"
    readonly property color key: dark ? "#1affffff" : "#ecebe8"
    readonly property color tagBlue: dark ? "#7ea6ea" : "#3a66b5"
    readonly property color tagGreen: dark ? "#6FD3A4" : "#357a45"
    readonly property color tagViolet: dark ? "#ad97e4" : "#6f55b5"
    readonly property color tagRose: dark ? "#E5729A" : "#a8445f"
    readonly property color tagTeal: dark ? "#6ec3c0" : "#27787a"

    // ---------- type ----------
    // Inter for the interface, JetBrains Mono for paths, PIDs and shortcuts. Qt sizes type in
    // whole pixels, so the half sizes round: 13.5 to 14, 12.5 to 12, 11.5 to 11 (mono 12).

    readonly property string fontSans: "Inter"
    readonly property string fontMono: "JetBrains Mono"

    readonly property real headingSize: 20     // window heading, 600
    readonly property real labelSize: 14       // a setting's or a result's label, 500
    readonly property real bodySize: 13        // body and list rows, 400
    readonly property real titleSize: 13       // window title, sidebar item, 500
    readonly property real hintSize: 12        // hints, inkFaint
    readonly property real sectionSize: 11     // section and column labels, 500, inkFaint
    readonly property real identifierSize: 12  // mono
    readonly property real clockSize: 132      // the lock screen's time, 300

    readonly property int bodyWeight: 400
    readonly property int labelWeight: 500
    readonly property int headingWeight: 600

    readonly property real displaySize: 24
    readonly property int displayWeight: 600
    readonly property real nameSize: headingSize
    readonly property real actionSize: 13      // buttons and fields
    readonly property real stripSize: 13       // the taskbar's labels and time
    readonly property int stripWeight: 500
    readonly property real keySize: 11

    // ---------- spacing, radius, size ----------

    readonly property real space1: 4
    readonly property real space2: 8
    readonly property real space3: 12
    readonly property real space4: 16
    readonly property real space5: 20
    readonly property real space6: 24
    readonly property real space7: 28
    readonly property real space9: 36
    readonly property real space10: 40

    readonly property real radiusSm: 6       // menu row
    readonly property real radiusRow: 8      // list row, icon button
    readonly property real radiusControl: 10 // button, field
    readonly property real radiusCard: 12    // card, taskbar button, menu
    readonly property real radiusMd: 14      // window, toast
    readonly property real radiusLg: 16      // launcher, quick settings, panels
    readonly property real radiusBar: 18     // taskbar
    readonly property real radiusFull: 999

    // The taskbar, as chosen on the Control Panel's Personalisation page (shell.qml binds
    // these): the screen edge it sits on, where along it it sits, its size, and whether it
    // floats a little off the edge or is attached to it.
    property string barEdge: "bottom"          // "bottom", "top", "left" or "right"
    property string barAlign: "center"         // "start", "center" or "end"
    property real barScale: 1                  // 0.82 small, 1, 1.18 large
    property bool barFloating: true
    readonly property bool barVertical: barEdge === "left" || barEdge === "right"

    readonly property real barButton: Math.round(44 * barScale)
    readonly property real barPadding: 6
    readonly property real barInset: barFloating ? 14 : 0    // the taskbar's gap from the screen's edge
    readonly property real taskbarHeight: barButton + barPadding * 2   // its thickness, whichever edge
    readonly property real barTop: taskbarHeight + barInset   // how far it reaches in from its edge
    readonly property real iconButton: 28
    readonly property real toastWidth: 340
    readonly property real launcherWidth: 560
    readonly property real launcherTop: 190
    readonly property real keyHeight: 20
    readonly property real appTile: 44
    readonly property real rowCompact: 30
    readonly property real rowComfy: 32
    readonly property real rowSpacious: 56
    readonly property real iconList: 16
    readonly property real iconListLarge: 24
    readonly property real sidebarWidth: 224

    // ---------- icons ----------
    // Outline icons drawn for the shell (assets/icons: a 24 px grid, 1.7 px strokes, round caps
    // and joins, in white for Glyph to tint). A glyph's name without "-symbolic" finds its
    // file; any other comes from the icon theme (Papirus).

    readonly property var drawnIcons: {
        const names = [
            "airplane-mode", "application-x-executable", "audio-volume-high", "audio-volume-low",
            "audio-volume-muted", "audio-x-generic",
            "avatar-default", "battery-good", "bluetooth-active", "computer", "dialog-error",
            "dialog-information", "dialog-warning", "drive-harddisk", "edit-clear-all",
            "edit-delete", "emblem-favorite", "emblem-system", "folder", "go-down", "go-next", "go-previous", "go-up",
            "input-keyboard", "list-add", "media-playback-pause", "media-playback-start",
            "media-playlist-repeat", "media-playlist-repeat-song", "media-playlist-shuffle",
            "media-skip-backward", "media-skip-forward", "network-wired", "network-wireless",
            "network-wireless-signal-excellent", "night-light", "notifications", "notifications-disabled", "object-select",
            "pan-down", "pan-end", "pan-start", "pan-up", "preferences-desktop-appearance",
            "preferences-system-time", "security-high", "sidebar-show", "software-update-available", "speedometer", "starred",
            "system-lock-screen", "system-log-out", "system-reboot", "system-run", "system-search",
            "system-shutdown", "system-software-install", "system-suspend",
            "utilities-system-monitor", "video-display", "view-app-grid", "view-list-bullet",
            "view-more", "window-close"
        ];
        const set = {};
        for (const name of names) set[name] = true;
        return set;
    }

    function iconFor(name) {
        // Wi-Fi at any strength is the one outline (its strength is said in words beside it).
        const base = String(name || "").replace(/-symbolic$/, "").replace(/^network-wireless-signal-(excellent|good|ok|weak)$/, "network-wireless");
        return drawnIcons[base] ? Qt.resolvedUrl("../assets/icons/" + base + ".svg") : "";
    }

    // ---------- motion ----------
    // Durations in milliseconds, through ms(): scaled by `speed`, and a short fade at most with
    // reduced motion. Distances and scales through move() and grow(), which drop to none.

    function ms(value) {
        return reducedMotion ? Math.min(value, 120) : Math.round(value / Math.max(0.25, speed));
    }

    function move(value) {
        return reducedMotion ? 0 : value;
    }

    function grow(value) {
        return reducedMotion ? 1 : value;
    }

    readonly property real durationInstant: ms(140)  // hover and press
    readonly property real durationFast: ms(160)     // what leaves
    readonly property real durationBase: ms(220)     // what arrives
    readonly property real durationSlow: ms(360)
    readonly property real durationIntro: ms(1600)

    readonly property real durationWindowOpen: ms(280)
    readonly property real durationWindowClose: ms(160)
    readonly property real durationToastIn: ms(360)
    readonly property real durationToastOut: ms(380)
    readonly property real durationLauncherIn: ms(220)
    readonly property real durationScrim: ms(180)
    readonly property real durationBarMove: ms(420)
    readonly property real durationBarFade: ms(260)
    readonly property real durationLift: ms(220)
    readonly property real durationIndicator: ms(260)
    readonly property real durationKnob: ms(240)
    readonly property real durationLock: ms(700)
    readonly property real lockStagger: ms(140)
    readonly property real durationBars: ms(600)
    readonly property real stagger: ms(30)
    readonly property real durationMerge: ms(280)
    // The liquid pouring out (with its overshoot and settle) and being drawn back in.
    readonly property real durationLiquidIn: ms(560)
    readonly property real durationLiquidOut: ms(300)
    readonly property real liquidOvershoot: 1.35

    readonly property real rise: move(8)
    readonly property real slide: move(28)

    // Bezier curves as QML takes them ([x1, y1, x2, y2, 1, 1]).
    readonly property var easeOut: [0.2, 0.9, 0.2, 1, 1, 1]        // entrances
    readonly property var easeToast: [0.2, 0.9, 0.2, 1.1, 1, 1]    // a toast arriving
    readonly property var easeSpring: [0.2, 0.9, 0.2, 1.2, 1, 1]   // hover lift, indicator, switch knob
    readonly property var easeInOut: [0.4, 0, 0.2, 1, 1, 1]        // a toast leaving
    readonly property var easeIn: [0.42, 0, 1, 1, 1, 1]            // exits
    readonly property var ease: [0.25, 0.1, 0.25, 1, 1, 1]         // hover and press
    readonly property var easeMinimise: [0.5, 0, 0.8, 0.4, 1, 1]

    readonly property var easeEnter: easeOut
    readonly property var easeExit: easeIn
    readonly property var easeStandard: easeInOut
}
