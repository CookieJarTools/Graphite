-- Graphite on Hyprland (0.55+, Lua config). linux/setup.sh links this file to
-- ~/.config/hypr/hyprland.lua; Hyprland reloads it on save.
--
-- The shell (Quickshell, linux/quickshell) draws the desktop, the bar, the launcher, Alt+Tab
-- and notifications; this file starts it, styles windows in the same look (Vesper, as
-- config/Theme.qml), and hands it its keys as global shortcuts ("quickshell:<name>", see
-- modules/Shortcuts.qml).

local shell = "qs -c graphite"

-- Title bars (below): Hyprland's hyprbars plugin, built for this version of Hyprland.
local titlebars = (os.getenv("HOME") or "") .. "/.local/share/graphite/hyprbars-" .. hl.version() .. ".so"
local function exists(path)
    local file = io.open(path)
    if file then file:close() end
    return file ~= nil
end

-- ---------- start-up ----------

hl.on("hyprland.start", function()
    -- First, the session's environment for what systemd and D-Bus start (the portals apps open
    -- files and links through): without them reaching the screen, apps wait half a minute.
    -- Password prompts are the shell's own (PasswordPrompt.qml): hyprpolkitagent's window crashed.
    hl.exec_cmd("dbus-update-activation-environment --systemd --all; systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE XDG_DATA_DIRS PATH; systemctl --user restart xdg-desktop-portal-hyprland.service xdg-desktop-portal.service; systemctl --user stop hyprpolkitagent")
    -- The shell, started again whenever it stops (system/shell.sh).
    hl.exec_cmd("bash \"$HOME/.config/quickshell/graphite/../system/shell.sh\"")
    -- Idle (lock, screen off, sleep: the Control Panel writes its settings) and startup apps.
    hl.exec_cmd("hypridle")
    -- Files, started in the background so its window opens at once when asked for. It starts
    -- as the portal does, and the portal asks it what it can pick while it asks the portal for
    -- the light or dark look: each would wait on the other for 25 seconds, and every app opened
    -- meanwhile with them. It reads the look from GNOME's settings instead (as session.sh has
    -- it do when the portal starts it).
    hl.exec_cmd("env GDK_DEBUG=no-portals ADW_DISABLE_PORTAL=1 nautilus --gapplication-service")
    hl.exec_cmd("bash \"$HOME/.config/quickshell/graphite/../system/autostart.sh\"")
    -- Apps from Flathub stop opening when the document portal's folder goes: it's put back.
    hl.exec_cmd("bash \"$HOME/.config/quickshell/graphite/../system/portal-guard.sh\"")
    -- Title bars (below): built again whenever they didn't load, as after an update to Hyprland
    -- or its libraries (build.sh returns at once when its build is current).
    hl.exec_cmd("bash \"$HOME/.config/quickshell/graphite/../hypr/titlebars/build.sh\" >/dev/null 2>&1 && { hyprctl plugin list | grep -q hyprbars || { hyprctl plugin load \"" .. titlebars .. "\" && hyprctl reload; }; }")
    -- The VM's guest tools: shared clipboard and resizing with the window (VirtualBox or VMware).
    hl.exec_cmd("command -v VBoxClient-all >/dev/null && VBoxClient-all; command -v vmware-user >/dev/null && vmware-user")
end)

-- ---------- environment ----------

-- The pointer: Capitaine (light), cleaner resize shapes than Adwaita's (linux/gtk/apply.sh
-- sets the same for apps).
hl.env("XCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "capitaine-cursors-light")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")

-- In VirtualBox, Hyprland itself draws on the virtual GPU, but the GPU buffers apps hand it
-- are refused ("invalid arguments for wl_surface.attach") and the app is disconnected, so
-- apps (the shell among them) draw with Mesa's software GL instead.
-- Text, the MacType way: FreeType's stem darkening gives smoother, fuller strokes (with
-- fonts/fonts.conf). Settings' "Smoother text" writes "standard" to ~/.config/graphite/text
-- to turn it off; apps opened afterwards follow.
local text = io.open((os.getenv("HOME") or "") .. "/.config/graphite/text")
local textMode = text and text:read("l") or "smooth"
if text then text:close() end
if textMode ~= "standard" then
    hl.env("FREETYPE_PROPERTIES", "cff:no-stem-darkening=0 autofitter:no-stem-darkening=0 type1:no-stem-darkening=0 t1cid:no-stem-darkening=0")
end

-- Which desktop this is, for apps, Flatpak and the portals (which pick their helpers by it).
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
-- Electron apps (Discord, VS Code...) drawn natively on Wayland.
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- GTK 3 apps ask the portal for files, so Files is their file picker too (system/session.sh).
hl.env("GTK_USE_PORTAL", "1")

-- NVIDIA on Wayland, whenever its driver is loaded (Hyprland's wiki for 0.56). GTK 4 apps use
-- its OpenGL renderer: the Vulkan one hangs on NVIDIA and starts slower (Arch sets the same,
-- but in a profile script a desktop started by greetd doesn't read).
local nvidia = io.open("/sys/module/nvidia_drm/version")
if nvidia then
    nvidia:close()
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
    hl.env("NVD_BACKEND", "direct")
    -- Apps drawn with WebKit (the Modrinth App, the Epic Games Launcher) keep its GPU drawing:
    -- turned off (WEBKIT_DISABLE_DMABUF_RENDERER), as older WebKit needed against a blank window,
    -- the Epic launcher drew only what was under the pointer, the rest flashing blank.
    hl.env("GSK_RENDERER", "ngl")
    -- Room for the shaders games have compiled (10 GB). The driver keeps 1 GB, which a big
    -- modded Minecraft with a shader pack fills, so it compiled them all again on every start
    -- and every join: minutes, and long enough for a server to time it out.
    hl.env("__GL_SHADER_DISK_CACHE_SIZE", "10737418240")
end

-- Apps installed from Flathub (theirs and everyone's), alongside the system's: the launcher
-- and the file manager find them by these folders.
local home = os.getenv("HOME") or ""
hl.env("XDG_DATA_DIRS", home .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")
hl.env("PATH", home .. "/.local/bin:" .. (os.getenv("PATH") or "/usr/local/bin:/usr/bin"))

local inVirtualBox = false
local vendor = io.open("/sys/class/dmi/id/sys_vendor")
if vendor then
    inVirtualBox = vendor:read("l") == "innotek GmbH"
    vendor:close()
end
if inVirtualBox then
    hl.env("LIBGL_ALWAYS_SOFTWARE", "1")
end

-- ---------- screens ----------

-- Every screen at its preferred size and scale 1 (Hyprland's guess for a VM window is 2).
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-- ---------- keyboard ----------

-- The layout chosen when installing (/etc/graphite/keyboard), else UK.
local keyboardLayout = "gb"
local keyboardFile = io.open("/etc/graphite/keyboard")
if keyboardFile then
    keyboardLayout = keyboardFile:read("l") or keyboardLayout
    keyboardFile:close()
end

-- ---------- look: Graphite's grey (linux/quickshell/config/Theme.qml) ----------

local edge = "0x17ffffff"          -- border: white at 9%, around every window
local edgeFocused = "0x24ffffff"   -- a touch brighter around the window in front
local surface = "0xff2a2a2c"       -- the GTK apps' window colour (gtk/graphite-dark.css): the title bar is the window's own colour
local surfaceRaised = "0xff3a3a3c" -- raised: the chosen tab
local ink = "0xfff4f4f5"           -- ink
local inkMuted = "0xffbdbdc1"      -- inkMuted: titles
local inkFaint = "0xff8e8e93"      -- inkFaint: the title bar's buttons
local terminalBody = "0xff252527"  -- kitty's background (kitty/vesper.conf): its title bar

hl.config({
    general = {
        gaps_in = 4,       -- space-1
        gaps_out = 8,      -- space-2: the snap gap between windows
        border_size = 1,
        resize_on_border = true,
        layout = "dwindle",
        allow_tearing = true, -- only for windows with the "immediate" rule: games (below)
        col = {
            active_border = edgeFocused,
            inactive_border = edge,
        },
    },

    decoration = {
        rounding = 12,     -- a window's radius
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        -- Behind the shell's see-through surfaces (layer rules below): heavy, a little more
        -- saturated (the design's 20-24 px blur at 140%). Personalisation can turn it off.
        blur = {
            enabled = true,
            size = 8,
            passes = 3,
            vibrancy = 0.4,
            noise = 0.01,
        },
        -- The window shadow: 0 24px 64px at 55% black.
        shadow = {
            enabled = true,
            range = 56,
            render_power = 3,
            offset = { 0, 24 },
            color = "0x8c000000",
            color_inactive = "0x66000000",
        },
    },

    animations = {
        enabled = true,
    },

    input = {
        kb_layout = keyboardLayout,
        -- As on Windows: a window takes the keyboard when it is clicked, not when the pointer
        -- passes over it (the wheel still scrolls the one under the pointer). Otherwise the bar
        -- takes the last window crossed on the way down for the one in front.
        follow_mouse = 2,
        sensitivity = -0.4, -- calmer than libinput's own; the Control Panel changes it
    },

    -- Window tabs are Hyprland's groups, drawn as a strip of titles over the window. As on
    -- Windows: drag a window by its title onto another to make them tabs, drag a tab off the
    -- strip to pull it out; a middle click on a tab closes it.
    group = {
        drag_into_group = 1,
        merge_groups_on_drag = true,
        merge_floated_into_tiled_on_groupbar = true,
        insert_after_current = true,
        col = {
            border_active = edgeFocused,
            border_inactive = edge,
        },
        groupbar = {
            enabled = true,
            height = 24,
            font_family = "Inter",
            font_size = 12,
            font_weight_active = "medium",
            render_titles = true,
            middle_click_close = true,
            gradients = true,
            gradient_rounding = 7, -- a row's radius
            rounding = 7,
            indicator_height = 0,
            gaps_in = 4,
            gaps_out = 4,
            text_color = ink,
            text_color_inactive = inkMuted,
            col = {
                active = surfaceRaised,
                inactive = surface,
            },
        },
    },

    misc = {
        allow_session_lock_restore = true, -- a restarted shell takes the lock screen back over
        -- Variable refresh rate stays off: switched on for fullscreen windows, it made an HDR
        -- screen on NVIDIA flash every time a window went fullscreen (F11 in the browser).
        vrr = 0,
        -- An app asking to come forward (a link opened in the browser, a second start) does.
        focus_on_activate = true,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        background_color = "0x08090b", -- the wallpaper's colour, should the shell not be running
    },

    -- VMware's cursor plane is unreliable; the cursor is drawn by Hyprland instead.
    cursor = {
        no_hardware_cursors = 1,
        -- The pointer stays where it is when a window is brought forward (from the bar, Alt+Tab).
        no_warps = true,
    },
})

-- ---------- title bars ----------

-- Apps that leave their title bar to the desktop (Kitty, GTK 3 dialogs, Qt apps) get one, as on
-- Windows: 32 px in the window's own colour, the title on the left (12 px, medium, muted), and
-- minimise, maximise and close on the right as 24 px buttons with a tint under the pointer
-- (titlebars/build.sh: rounded 7 px rather than round); drag it to move the window,
-- double-click it to maximise. It's Hyprland's hyprbars plugin, built for this version of
-- Hyprland by titlebars/build.sh (at start-up, above, when it isn't yet); apps that draw their own
-- title bar keep it, without a second one.
if exists(titlebars) then pcall(hl.plugin.load, titlebars) end
if hl.plugin.hyprbars then
    local maximise = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]
    hl.config({
        plugin = {
            hyprbars = {
                bar_height = 32,
                bar_color = surface,
                col = { text = inkMuted },
                bar_text_font = "Inter",
                bar_text_size = 12,
                bar_text_weight = "medium",
                bar_text_align = "left",
                bar_padding = 6,
                bar_button_padding = 4,
                bar_part_of_window = true,
                bar_precedence_over_border = true,
                on_double_click = maximise,
            },
        },
    })
    -- Right to left. Minimised windows wait on the shell's "minimized" workspace (services/Taskbar.qml).
    local clear = "0x00000000"
    hl.plugin.hyprbars.add_button({ bg_color = clear, fg_color = inkFaint, size = 24, icon = "✕", action = "hyprctl dispatch 'hl.dsp.window.close()'" })
    hl.plugin.hyprbars.add_button({ bg_color = clear, fg_color = inkFaint, size = 24, icon = "□", action = maximise })
    hl.plugin.hyprbars.add_button({ bg_color = clear, fg_color = inkFaint, size = 24, icon = "—", action = [[hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimized", follow = false })']] })
    -- Kitty's bar in its own body colour, so bar and terminal read as one surface.
    hl.window_rule({ match = { class = "^kitty$" }, ["hyprbars:bar_color"] = terminalBody })
    -- Steam draws its own and doesn't say so.
    hl.window_rule({ match = { class = "^steam$" }, ["hyprbars:no_bar"] = true })
    -- The shell's music player draws its own close button and moves by its top (MusicWindow.qml).
    hl.window_rule({ match = { class = "^org\\.quickshell$", title = "^Music$" }, ["hyprbars:no_bar"] = true })
    -- And so does the Gallery (GalleryWindow.qml).
    hl.window_rule({ match = { class = "^org\\.quickshell$", title = "^Gallery$" }, ["hyprbars:no_bar"] = true })
    -- Nor do the apps whose bar was hidden from the taskbar's menu (Taskbar.setTitleBar).
    local hidden = io.open((os.getenv("HOME") or "") .. "/.config/graphite/no-titlebar")
    if hidden then
        for app in hidden:lines() do
            -- The shell's windows share one app id; which of them go without a bar is decided above.
            if app ~= "" and app ~= "org.quickshell" then
                local exact = "^" .. app:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]", "\\%0") .. "$"
                hl.window_rule({ match = { class = exact }, ["hyprbars:no_bar"] = true })
            end
        end
        hidden:close()
    end
end

-- Windows behave as on Windows: every one floats, opening centred at the size it asks for,
-- moved by its title bar (or Super + drag) and resized from its edges. Super + arrows snap it
-- to a half of the screen or maximise it (Shortcuts.qml, "snap"). The shell's "Tile windows"
-- setting writes "tiling" to ~/.config/graphite/windows and reloads this file; then new
-- windows tile instead.
local function windowMode()
    local file = io.open((os.getenv("HOME") or "") .. "/.config/graphite/windows")
    if not file then return "floating" end
    local mode = file:read("l")
    file:close()
    return mode == "tiling" and "tiling" or "floating"
end

if windowMode() == "floating" then
    hl.window_rule({ match = { class = ".*" }, float = true })
    -- Centred, but not X11 menus (Steam's: windows without a title), which open where the app puts them,
    -- nor Unity's windows: its menus and drop-downs are titled windows, and it puts every window
    -- where it was (as on Windows).
    hl.window_rule({ match = { xwayland = false }, center = true })
    hl.window_rule({ match = { xwayland = true, title = ".+", class = "negative:^Unity$" }, center = true })
end

-- Kitty asks to open maximised again if it was closed maximised (~/.cache/kitty/main.json),
-- which filled the screen; it opens at its own size instead (kitty/vesper.conf). The title
-- bar's button and Super + Up still maximise it.
hl.window_rule({ match = { class = "^kitty$" }, suppress_event = "maximize" })

-- Games (Steam and Proton, Minecraft): frames go out as soon as they are drawn (tearing
-- allowed), for the least input lag.
hl.window_rule({ match = { class = "^(steam_app_.*|Minecraft.*|minecraft.*|gamescope)$" }, immediate = true })
-- Nor may a game (Steam's and Proton's, or another Windows one) take the keyboard back by
-- itself: it asks for it again the moment another window is chosen from the taskbar, Task
-- View or Alt+Tab, which left that window shown over the game but unusable. Its own popups
-- still get the keyboard while the game has it (services/Taskbar.qml, gameAsks), and the game
-- comes back from the taskbar like any window.
hl.window_rule({ match = { class = "^(steam_app_.*|.*\\.exe|Minecraft.*|minecraft.*|gamescope)$" }, suppress_event = "activatefocus" })

-- Modal dialogs carry the tag "graphite-dialog", so the shell knows them: it puts other windows
-- back where they were last time (services/WindowMemory.qml) but leaves these where they open.
-- Hyprland doesn't tell the shell which window belongs to which, but it knows a modal one.
hl.window_rule({ match = { modal = true }, tag = "+graphite-dialog" })

-- Motion, on the design's curves (speed is in tenths of a second): a window opens in 280 ms,
-- growing from 96% as it fades in; it closes in 160 ms, easing in, shrinking to 97% as it
-- fades. Entrances are slower than exits. look() runs again below with the speed and the
-- window-animations choice from Personalisation (desk.lua): every duration divided by the
-- speed; with window animations off, windows and the shell's surfaces only fade, briefly.
hl.curve("vesperOut", { type = "bezier", points = { {0.2, 0.9}, {0.2, 1} } })
hl.curve("vesperIn", { type = "bezier", points = { {0.42, 0}, {1, 1} } })
hl.curve("vesperStandard", { type = "bezier", points = { {0.4, 0}, {0.2, 1} } })

local function look(speed, motion)
    local function ds(milliseconds) return milliseconds / 100 / speed end
    -- (Each leaf set on its own: one set earlier keeps its own setting over its parent's.)
    if not motion then
        hl.animation({ leaf = "global", enabled = true, speed = 1.2, bezier = "vesperStandard" })
        for _, leaf in ipairs({ "windows", "windowsIn", "windowsOut", "windowsMove" }) do
            hl.animation({ leaf = leaf, enabled = false })
        end
        hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.2, bezier = "vesperStandard" })
        hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.2, bezier = "vesperStandard" })
        for _, leaf in ipairs({ "layers", "layersIn", "layersOut" }) do
            hl.animation({ leaf = leaf, enabled = true, speed = 1.2, bezier = "vesperStandard", style = "fade" })
        end
        hl.animation({ leaf = "workspaces", enabled = true, speed = 1.2, bezier = "vesperStandard", style = "fade" })
        hl.animation({ leaf = "border", enabled = true, speed = 1.2, bezier = "vesperStandard" })
        return
    end
    hl.animation({ leaf = "global", enabled = true, speed = ds(280), bezier = "vesperOut" })
    hl.animation({ leaf = "windows", enabled = true, speed = ds(280), bezier = "vesperOut" })
    hl.animation({ leaf = "windowsIn", enabled = true, speed = ds(280), bezier = "vesperOut", style = "popin 96%" })
    hl.animation({ leaf = "windowsOut", enabled = true, speed = ds(160), bezier = "vesperIn", style = "popin 97%" })
    hl.animation({ leaf = "windowsMove", enabled = true, speed = ds(280), bezier = "vesperOut" })
    hl.animation({ leaf = "fadeIn", enabled = true, speed = ds(280), bezier = "vesperOut" })
    hl.animation({ leaf = "fadeOut", enabled = true, speed = ds(160), bezier = "vesperIn" })
    -- The shell's surfaces move by themselves (QML); Hyprland only fades them on and off.
    hl.animation({ leaf = "layers", enabled = true, speed = ds(180), bezier = "vesperOut", style = "fade" })
    hl.animation({ leaf = "layersIn", enabled = true, speed = ds(180), bezier = "vesperOut", style = "fade" })
    hl.animation({ leaf = "layersOut", enabled = true, speed = ds(160), bezier = "vesperIn", style = "fade" })
    hl.animation({ leaf = "workspaces", enabled = true, speed = ds(280), bezier = "vesperOut", style = "slide" })
    hl.animation({ leaf = "border", enabled = true, speed = ds(140), bezier = "vesperStandard" })
end
look(1, true)

-- In VirtualBox everything is drawn by the CPU (see LIBGL_ALWAYS_SOFTWARE above), so the
-- costly effects go: blur, shadows and Hyprland's own window animations. Real hardware keeps them.
if inVirtualBox then
    hl.config({
        decoration = { blur = { enabled = false }, shadow = { enabled = false } },
        animations = { enabled = false },
    })
end

-- The shell's surfaces: blur behind the see-through ones (the taskbar at 82%, toasts, menus and
-- panels over 90%), and not behind what is fainter: the shadows, and the launcher's dimming
-- (at 50%, so it dims without blurring).
hl.layer_rule({ match = { namespace = "graphite-(bar|panel|menu|toasts|launcher|switcher)" }, blur = true, ignore_alpha = 0.6 })
-- The bar slides by itself; a reload of the shell (as an update to it brings) puts it back at
-- once rather than fading it out and in.
hl.layer_rule({ match = { namespace = "graphite-bar.*" }, no_anim = true })
-- The liquid surfaces (panels, menus, notifications: quickshell/modules/Liquid.qml) pour out
-- and are drawn back in by themselves, and stay up until they have; a fade on top blurred it.
hl.layer_rule({ match = { namespace = "graphite-(panel|menu|toasts|popover|liquid)" }, no_anim = true })
-- The sign-in cover (Reveal.qml) is there at once, over the desktop it then fades away from.
hl.layer_rule({ match = { namespace = "graphite-reveal" }, no_anim = true })

-- ---------- keys ----------

local terminal = "kitty"
local files = "nautilus"

-- The shell: the Super key alone opens the launcher (pressed and let go with nothing else in
-- between, as on Windows: watched in the keyboard event below, as a release bind on the key
-- never goes off); Alt+Tab switches windows; Ctrl+Shift+Esc opens the task manager.
hl.bind("ALT + Tab", hl.dsp.global("quickshell:switcher-next"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.global("quickshell:switcher-previous"))
hl.bind("ALT_L", hl.dsp.global("quickshell:switcher-commit"), { release = true })
hl.bind("ALT + space", hl.dsp.global("quickshell:palette"))
hl.bind("SUPER + L", hl.dsp.global("quickshell:lock"))

-- Window zones (Shift + drag a window, Ctrl to span): the shell hears the left button go down
-- and up, and Shift and Ctrl from the keyboard event below. Not binds for those: a bind going
-- off in the middle of a drag ends the drag. The button comes from Graphite's title-bar plugin
-- (titlebars/graphite-drags.cpp), as the title bars take their clicks before any bind; without
-- the plugin, from a bind that does not take the click from apps.
local passOn = { non_consuming = true, ignore_mods = true }
local passOnRelease = { non_consuming = true, ignore_mods = true, release = true }
local superAlone = false -- Super is down and nothing else has been pressed with it
if not hl.plugin.hyprbars then
    hl.bind("mouse:272", hl.dsp.global("quickshell:pointer-down"), passOn)
    hl.bind("mouse:272", hl.dsp.global("quickshell:pointer-up"), passOnRelease)
end
-- Super + drag moves a window; letting go of Super after it opens nothing.
hl.bind("mouse:272", function() superAlone = false end, passOn)
hl.bind("mouse:273", function() superAlone = false end, passOn)

local superKeys = { [133] = true, [134] = true } -- XKB codes, left and right
local modifierKeys = { [50] = "shift", [62] = "shift", [37] = "ctrl", [105] = "ctrl" }
local modifierState = { shift = false, ctrl = false }
hl.on("input.keyboard.key", function(keycode, _, state)
    local down = state == 1
    if superKeys[keycode] then
        if down then
            superAlone = true
        elseif superAlone then
            superAlone = false
            hl.exec_cmd(shell .. " ipc call launcher toggle")
        end
        return
    end
    if down then superAlone = false end
    local name = modifierKeys[keycode]
    if not name then return end
    if modifierState[name] == down then return end -- held keys repeat
    modifierState[name] = down
    hl.exec_cmd("qs -c graphite ipc call zones " .. name .. " " .. tostring(down))
end)

-- Apps
hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal))
hl.bind("SUPER + E", hl.dsp.exec_cmd(files))

-- Windows
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind("SUPER + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind("SUPER + V", hl.dsp.window.float())
-- Super + arrows snap as on Windows: halves, maximise, restore or minimise (the shell does it).
hl.bind("SUPER + left", hl.dsp.global("quickshell:snap-left"))
hl.bind("SUPER + right", hl.dsp.global("quickshell:snap-right"))
hl.bind("SUPER + up", hl.dsp.global("quickshell:snap-up"))
hl.bind("SUPER + down", hl.dsp.global("quickshell:snap-down"))
hl.bind("SUPER + SHIFT + left", hl.dsp.window.move({ direction = "l", group_aware = true }))
hl.bind("SUPER + SHIFT + right", hl.dsp.window.move({ direction = "r", group_aware = true }))
hl.bind("SUPER + SHIFT + up", hl.dsp.window.move({ direction = "u", group_aware = true }))
hl.bind("SUPER + SHIFT + down", hl.dsp.window.move({ direction = "d", group_aware = true }))

-- Window tabs (groups): make or break up a group, step through its tabs, pull one out.
hl.bind("SUPER + G", hl.dsp.group.toggle())
hl.bind("SUPER + grave", hl.dsp.group.next())
hl.bind("SUPER + SHIFT + grave", hl.dsp.group.prev())
hl.bind("SUPER + CTRL + O", hl.dsp.window.move({ out_of_group = true }))

-- Workspaces 1 to 9
for number = 1, 9 do
    hl.bind("SUPER + " .. number, hl.dsp.focus({ workspace = tostring(number) }))
    hl.bind("SUPER + SHIFT + " .. number, hl.dsp.window.move({ workspace = tostring(number) }))
end

-- Mouse: Super + drag moves a window, Super + right-drag resizes it.
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Screenshots and recordings, as on Windows: Print and Super+Shift+S open the Snipping Tool
-- (modules/CaptureTool.qml), Super+Shift+R opens it to record, or stops the recording. Its
-- surfaces come and go without fading: the still of the screen it opens over appears at once,
-- and nothing of it is left on the screen when the picture is taken.
hl.bind("Print", hl.dsp.global("quickshell:capture"))
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:capture"))
hl.bind("SUPER + SHIFT + R", hl.dsp.global("quickshell:capture-record"))
hl.layer_rule({ match = { namespace = "graphite-capture.*" }, no_anim = true })

-- The volume: the mouse's side scroll (tilting the wheel: right for up) and the keyboard's
-- volume keys, with a moment's pop-up over the bar (the shell's VolumePopup.qml).
hl.bind("mouse_right", hl.dsp.global("quickshell:volume-up"))
hl.bind("mouse_left", hl.dsp.global("quickshell:volume-down"))
hl.bind("XF86AudioRaiseVolume", hl.dsp.global("quickshell:volume-up"), { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.global("quickshell:volume-down"), { repeating = true, locked = true })
hl.bind("XF86AudioMute", hl.dsp.global("quickshell:volume-mute"), { locked = true })

-- Super+Tab: task view, every window and desktop, as on Windows.
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:taskview"))

-- Ctrl+Shift+Esc: the task manager, as on Windows.
hl.bind("CTRL + SHIFT + Escape", hl.dsp.global("quickshell:taskmanager"))

-- ---------- the Control Panel's choices ----------

-- Screens, the mouse and touchpad, the keyboard layout and the look as chosen in the Control
-- Panel (services/Displays.qml writes this file), over everything above. The look comes as
-- graphite_look = { speed, window_animations, blur } (services/Look.qml).
local desk = loadfile((os.getenv("HOME") or "") .. "/.config/graphite/desk.lua")
if desk then pcall(desk) end
if type(graphite_look) == "table" then
    local speed = tonumber(graphite_look.speed) or 1
    if speed ~= 1 or graphite_look.window_animations == false then
        look(math.max(0.5, math.min(1.5, speed)), graphite_look.window_animations ~= false)
    end
    if graphite_look.blur == false then
        hl.config({ decoration = { blur = { enabled = false } } })
    end
end
