local fn   = require("utils.functions")

-- Flags
local locked = { locked = true }

-- Which machine is this? (the same USB drive boots both the PC and the iMac)
-- Uses the firmware vendor, so it doesn't matter which monitor or port is in use.
local function read_line(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("*l")
    f:close()
    return line
end

local is_imac = (read_line("/sys/class/dmi/id/sys_vendor") or ""):find("Apple", 1, true) ~= nil

-- Finds the NVIDIA card (vendor 0x10de); its card number can change between boots
local function find_nvidia_card()
    for i = 0, 9 do
        if read_line("/sys/class/drm/card" .. i .. "/device/vendor") == "0x10de" then
            return "card" .. i
        end
    end
end

-- My personal Apple Magic Mouse, disable this
hl.device({
    name = "magic-mouse-omarchy",
    accel_profile = "flat",
    sensitivity = 0,

})

hl.device({
    name = "magic-mouse-trackpad",
    accel_profile = "flat",
    sensitivity = 0,
})


------------------
---- ENV OPTIONS -
------------------

local nvidia_card = not is_imac and find_nvidia_card()
if nvidia_card then
    -- NVIDIA RTX 4060 PC Environment Variables
    hl.env("AQ_DRM_DEVICES", "/dev/dri/" .. nvidia_card)
    hl.env("DRM_CARD", nvidia_card)
    hl.env("LIBVA_DRIVER_NAME", "nvidia")
    hl.env("NVD_BACKEND", "direct")
end

-- Global Hyprland Config (Applies to both PC and iMac)
hl.config({
    input = {
        repeat_rate = 50,            -- Repeats per second (default is 25)
        repeat_delay = 250,          -- Delay in ms before repeat starts (default is 600)
        scroll_method = "on_button_down",
        scroll_button = 274,         -- Standard middle mouse click ID (BTN_MIDDLE)
        scroll_button_lock = false,  -- true=click toggle auto-scroll but lose middle click fn in web
        scroll_factor = 1.0,         -- Scroll speed 1.0=normal
    },
    misc = {
        middle_click_paste = false,   -- won't work when auto-scroll (scroll_button_down) is on
        vrr = 2,                     -- Enables G-Sync / Adaptive Sync in fullscreen apps & games
        allow_session_lock_restore = true,
    },
    cursor = {
        no_hardware_cursors = true,
        use_cpu_buffer = true,
    },
})

------------------
----- Monitor ----
------------------

-- PC monitors are matched by model ("desc:"), so they work on any HDMI/DP port.
-- Anything not listed here falls back to "preferred" in hypr/hyprland.lua.
if is_imac then
    -- iMac Internal Display Configuration
    hl.monitor({
        output   = "eDP-1",
        mode     = "preferred",
        position = "0x0",
        scale    = 1.5,
    })
else
    -- 1. Main Monitor: Koorui 27" (1440p, 144Hz, 10-bit Color)
    hl.monitor({
        output   = "desc:HKC OVERSEAS LIMITED E2721K",
        mode     = "2560x1440@144",
        position = "0x0",
        scale    = 1,
        bitdepth = 10,
    })

    -- 2. Secondary Monitor: Philips 193V5 (Right side, rotated, 8-bit sRGB)
    hl.monitor({
        output    = "desc:Philips",
        mode      = "preferred",
        position  = "auto-center-right", -- auto=calculates pixels | center align | left/right/up/down
        scale     = 0.67,        -- default=1
        transform = 1,        -- 1 = 90° clockwise | 3 = 90° counter-clockwise | 0 = Normal
        bitdepth  = 8,        -- Standard 8-bit color for HDMI
        cm        = "srgb",   -- Clamps color space to sRGB
    })
end

------------------
---- AUTOSTART ---
------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("kdeconnect-indicator &")
    -- hl.exec_cmd("openLightsSync &")
    -- hl.exec_cmd("qbittorrent &")
    -- Lock on login (SDDM autologin). Retries until the shell is up, for up to ~60s.
    hl.exec_cmd("sh -c 'for i in $(seq 120); do qs -c caelestia ipc call lock lock && break; sleep 0.5; done'")
    hl.exec_cmd("crystal-dock &")

    -- Separate wallpaper for the rotated Philips; the shell draws the main one
    for _, m in ipairs(hl.get_monitors()) do
        if m.description:find("^Philips") then
            hl.exec_cmd("sh -c 'sleep 1 && swaybg -o " .. m.name .. " -i /home/toitoi/Pictures/Wallpapers/v-purple-floating-islands-fantasy-landscape.jpg -m fill'")
        end
    end
    -- iMac fan control runs as mbpfan.service (only starts on Apple hardware)
end)

------------------
-- WINDOW RULES --
------------------

hl.window_rule({
    match = { class = "^(org.qbittorrent.qBittorrent)$" },
    workspace = "special:torrent"
})

hl.window_rule({
    match = { class = "^(openLightsSync)$" },
    workspace = "special:lights"
})

hl.window_rule({
    match = { class = "^(notion-calendar)$" },
    float = true,
    -- Size: 1000px wide by 650px high (separated by a space)
    size  = "1000 650",
    -- Moves it relative to your display dimensions to sit in the bottom right corner
    move  = "(monitor_w-window_w-20) (monitor_h-window_h-50)",
})

------------------
---- KEYBINDS ----
------------------

-- Override Brightness Keys to Repeat on Hold
local locked_repeating = { locked = true, repeating = true }

hl.unbind("XF86MonBrightnessUp")
hl.unbind("XF86MonBrightnessDown")

hl.bind("XF86MonBrightnessUp", hl.dsp.global("caelestia:brightnessUp"), locked_repeating)
hl.bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), locked_repeating)

-- Custom App Binds
hl.bind("SUPER + H", hl.dsp.exec_cmd("heroic"))
hl.bind("SUPER + SHIFT + X", hl.dsp.global("caelestia:nexus"))
hl.bind("SUPER + SHIFT + W", hl.dsp.global("caelestia:wallpaper"))
hl.bind("SUPER + D", hl.dsp.exec_cmd("equibop"))
hl.bind("SUPER + M", hl.dsp.exec_cmd("spotify"))
hl.bind("SUPER + C", hl.dsp.exec_cmd("notion-calendar"))

-- Special Workspaces
hl.bind("SUPER + ALT + Q", hl.dsp.workspace.toggle_special("torrent"))
-- Disabled: clashes with Caelestia's "restore lock" shortcut
-- hl.bind("SUPER + ALT + L", hl.dsp.workspace.toggle_special("lights"))

-- Clear Upstream Screenshot Binds
-- hl.unbind("Print")
-- hl.unbind("SUPER + Print")
hl.unbind("SUPER + SHIFT + S")

-- Custom Screenshot Binds
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("env HYPRSHOT_MINIMUM_ARGS='--color=202020aa --border-color=3b4252ff' hyprshot -m region --clipboard-only"), locked)
hl.bind("SUPER + Print", hl.dsp.exec_cmd("env HYPRSHOT_MINIMUM_ARGS='--color=202020aa --border-color=3b4252ff' hyprshot -m region"), locked)

-- Toggle Magic Mouse Trackpad
hl.bind("SUPER + ALT + M", hl.dsp.exec_cmd("/home/toitoi/.local/bin/toggle-trackpad.sh"))
-- END
