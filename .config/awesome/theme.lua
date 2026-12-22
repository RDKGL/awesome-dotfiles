-- =====================================================================
-- Larp Linux — AwesomeWM 4.3 Monochrome Hyprland-Noir Theme
-- Pure Black & White aesthetic with crisp white window borders
-- =====================================================================

local gears = require("gears")
local dpi   = require("beautiful.xresources").apply_dpi

local theme = {}

-- Typography
theme.font          = "JetBrainsMono Nerd Font 9.5"
theme.font_bold     = "JetBrainsMono Nerd Font Bold 9.5"
theme.font_icon     = "JetBrainsMono Nerd Font 11"

-- Monochrome Noir Palette (Hyprland-style)
theme.bg_normal     = "#0D0D0F"
theme.bg_pill       = "#0D0D0F"
theme.bg_focus      = "#FFFFFF"
theme.bg_urgent     = "#FF4D4D"
theme.bg_minimize   = "#1A1A1E"
theme.bg_systray    = "#0D0D0F"

theme.fg_normal     = "#E8E8EC"
theme.fg_dim        = "#7E7E88"
theme.fg_muted      = "#46464E"
theme.fg_focus      = "#0A0A0C"
theme.fg_urgent     = "#FFFFFF"
theme.fg_minimize   = "#666670"

-- Window Gaps & Crisp White Borders
theme.useless_gap           = dpi(6)
theme.gap_single_client     = true
theme.border_width          = dpi(2)
theme.border_normal         = "#2A2A30"
theme.border_focus          = "#FFFFFF"
theme.border_marked         = "#FFFFFF"

-- Pill / Bar styling
theme.pill_border           = "#2C2C32"
theme.pill_radius           = dpi(10)
theme.wibar_height          = dpi(34)

-- Taglist (Hyprland pill indicators)
theme.taglist_bg_focus      = "#FFFFFF"
theme.taglist_fg_focus      = "#0A0A0C"
theme.taglist_bg_occupied   = "#1A1A1F"
theme.taglist_fg_occupied   = "#D8D8E0"
theme.taglist_bg_empty      = "#00000000"
theme.taglist_fg_empty      = "#4E4E58"
theme.taglist_bg_urgent     = "#FF4D4D"
theme.taglist_fg_urgent     = "#FFFFFF"
theme.taglist_spacing       = dpi(4)

-- Notifications (Naughty — Monochrome Noir with white border)
theme.notification_font         = "JetBrainsMono Nerd Font 9.5"
theme.notification_bg           = "#0D0D0F"
theme.notification_fg           = "#F0F0F4"
theme.notification_border_width = dpi(1)
theme.notification_border_color = "#FFFFFF"
theme.notification_margin       = dpi(14)
theme.notification_max_width    = dpi(360)
theme.notification_icon_size    = dpi(44)
theme.notification_shape        = function(cr, w, h)
    gears.shape.rounded_rect(cr, w, h, dpi(10))
end

-- Tooltip / Calendar
theme.tooltip_bg            = "#0D0D0F"
theme.tooltip_fg            = "#F0F0F4"
theme.tooltip_border_width  = dpi(1)
theme.tooltip_border_color  = "#FFFFFF"

-- Systray spacing
theme.systray_icon_spacing  = dpi(6)

-- Wallpaper fallback (uses user's ~/wallpaper.png or Larp monochrome wallpaper if present)
local home = os.getenv("HOME") or ""
local candidates = {
    home .. "/wallpaper.png",
    "/usr/share/larplinux/wallpapers/wallpaperi3.png",
    "/mnt/hdd/LarpLinux/wallpaperi3.png",
}
for _, path in ipairs(candidates) do
    if gears.filesystem.file_readable(path) then
        theme.wallpaper = path
        break
    end
end

-- Snap preview border
theme.snap_bg           = "#FFFFFF"
theme.snap_border_width = dpi(2)
theme.snap_shape        = function(cr, w, h)
    gears.shape.rounded_rect(cr, w, h, dpi(12))
end

theme.icon_theme = "Papirus-Dark"

return theme
