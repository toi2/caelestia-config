-- The volume keys use the same limit as the shell ("Max volume" in Nexus > Services)
local function max_volume()
    local f = io.open(os.getenv("HOME") .. "/.config/caelestia/shell.json", "r")
    if not f then return 100 end
    local limit = tonumber(f:read("a"):match('"maxVolume"%s*:%s*([%d.]+)'))
    f:close()
    return limit and math.floor(limit * 100 + 0.5) or 100
end

return {
    -- Apps
    terminal                   = "kitty",
    browser                    = "brave",
    audioSettings              = "pavucontrol",

    -- Blur
    blurPasses                 = 1,

    -- Shadow
    shadowEnabled              = true,

    -- Window styling
    windowOpacity              = 0.9,
    windowBorderSize           = 2,

    -- Misc
    volumeStep                 = 5,

    -- Custom
    music                      = "spotify",
    volumeMax                  = max_volume(),
    cursorSize                 = 24,
    shadowRenderPower          = 4,
}
