-- =====================================================================
-- Larp Linux — AwesomeWM 4.3 Configuration (Hyprland Monochrome Noir)
-- Keybindings match user's i3wm layout 1:1 + Hyprland-style floating pills
-- =====================================================================

pcall(require, "luarocks.loader")

local gears     = require("gears")
local awful     = require("awful")
require("awful.autofocus")
local wibox     = require("wibox")
local beautiful = require("beautiful")
local naughty   = require("naughty")
local dpi       = beautiful.xresources.apply_dpi

-- ---------------------------------------------------------------------
-- Error handling (fallback safety)
-- ---------------------------------------------------------------------
if awesome.startup_errors then
    naughty.notify({
        preset = naughty.config.presets.critical,
        title  = "Ошибка запуска AwesomeWM",
        text   = awesome.startup_errors,
    })
end

do
    local in_error = false
    awesome.connect_signal("debug::error", function(err)
        if in_error then return end
        in_error = true
        naughty.notify({
            preset = naughty.config.presets.critical,
            title  = "Ошибка AwesomeWM",
            text   = tostring(err),
        })
        in_error = false
    end)
end

-- ---------------------------------------------------------------------
-- Load Theme
-- ---------------------------------------------------------------------
local config_dir = gears.filesystem.get_configuration_dir()
beautiful.init(config_dir .. "theme.lua")
local music_mod  = require("music")

-- Naughty defaults
naughty.config.defaults.timeout      = 6
naughty.config.defaults.position     = "top_right"
naughty.config.defaults.margin       = dpi(14)
naughty.config.defaults.border_width = dpi(1)
naughty.config.padding               = dpi(10)
naughty.config.spacing               = dpi(8)

local home       = os.getenv("HOME") or ""
local terminal   = os.getenv("TERMINAL") or "kitty"
local modkey     = "Mod4"
local altkey     = "Mod1"

-- ---------------------------------------------------------------------
-- Layouts (Hyprland-like dynamic tiling first: Dwindle + Tile + Max + Float)
-- ---------------------------------------------------------------------
awful.layout.layouts = {
    awful.layout.suit.spiral.dwindle,
    awful.layout.suit.tile,
    awful.layout.suit.max,
    awful.layout.suit.floating,
}

local layout_labels = {
    dwindle  = "󰕮 DWINDLE",
    tile     = "󰙀 TILE",
    max      = "󰊓 MAX",
    floating = "󰖲 FLOAT",
}

-- ---------------------------------------------------------------------
-- Helper: Hyprland-style Floating Pill Container
-- ---------------------------------------------------------------------
local function make_pill(widget, pad_lr, pad_tb)
    return wibox.widget {
        {
            widget,
            left   = dpi(pad_lr or 12),
            right  = dpi(pad_lr or 12),
            top    = dpi(pad_tb or 4),
            bottom = dpi(pad_tb or 4),
            widget = wibox.container.margin,
        },
        bg                 = beautiful.bg_pill,
        fg                 = beautiful.fg_normal,
        shape              = function(cr, w, h)
            gears.shape.rounded_rect(cr, w, h, beautiful.pill_radius)
        end,
        shape_border_width = dpi(1),
        shape_border_color = beautiful.pill_border,
        widget             = wibox.container.background,
    }
end

local function make_sep()
    return wibox.widget {
        markup = '<span foreground="' .. beautiful.fg_muted .. '">│</span>',
        align  = "center",
        valign = "center",
        widget = wibox.widget.textbox,
    }
end

-- ---------------------------------------------------------------------
-- Widgets (Volume, CPU, RAM, Keyboard, Clock + Calendar, Power)
-- ---------------------------------------------------------------------

-- Volume widget (live via pactl + clickable mute + scroll)
local vol_widget = wibox.widget {
    align  = "center",
    valign = "center",
    font   = beautiful.font,
    widget = wibox.widget.textbox,
}

local function update_volume()
    awful.spawn.easy_async_with_shell(
        "pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null; pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | head -n1",
        function(stdout)
            local muted = stdout:match("Mute:%s*yes")
            local pct   = stdout:match("(%d?%d?%d)%%") or "0"
            if muted then
                vol_widget.markup = '<span foreground="' .. beautiful.fg_dim .. '">󰖁 mute</span>'
            else
                vol_widget.markup = '<span foreground="#FFFFFF">󰕾</span> ' .. pct .. '%'
            end
        end
    )
end
update_volume()
gears.timer {
    timeout   = 3,
    autostart = true,
    callback  = update_volume,
}

vol_widget:buttons(gears.table.join(
    awful.button({}, 1, function()
        awful.spawn.easy_async("pactl set-sink-mute @DEFAULT_SINK@ toggle", update_volume)
    end),
    awful.button({}, 4, function()
        awful.spawn.easy_async("pactl set-sink-volume @DEFAULT_SINK@ +5%", update_volume)
    end),
    awful.button({}, 5, function()
        awful.spawn.easy_async("pactl set-sink-volume @DEFAULT_SINK@ -5%", update_volume)
    end)
))

-- Brightness widget (HDMI-1 software brightness via xrandr + scroll ±10%)
local brightness_level = 100
local brightness_widget = wibox.widget {
    markup = '<span foreground="#FFFFFF">󰃠</span> 100%',
    font   = beautiful.font,
    valign = "center",
    widget = wibox.widget.textbox,
}

local function set_brightness(val)
    brightness_level = math.max(20, math.min(100, val))
    awful.spawn.easy_async(
        string.format("xrandr --output HDMI-1 --brightness %.2f", brightness_level / 100),
        function()
            brightness_widget.markup = '<span foreground="#FFFFFF">󰃠</span> ' .. brightness_level .. '%'
        end
    )
end

brightness_widget:buttons(gears.table.join(
    awful.button({}, 4, function()
        set_brightness(brightness_level + 10)
    end),
    awful.button({}, 5, function()
        set_brightness(brightness_level - 10)
    end)
))

-- Real-time CPU delta widget (pure Lua, zero subshells)
local prev_total, prev_idle = 0, 0
local cpu_live = wibox.widget {
    align  = "center",
    valign = "center",
    font   = beautiful.font,
    markup = '<span foreground="#FFFFFF"></span> 0%',
    widget = wibox.widget.textbox,
}
gears.timer {
    timeout   = 2,
    autostart = true,
    callback  = function()
        local f = io.open("/proc/stat", "r")
        if not f then return end
        local line = f:read("*l")
        f:close()
        if not line then return end
        local user, nice, sys, idle, iowait, irq, softirq, steal =
            line:match("cpu%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)%s+(%d+)")
        if not user then return end
        local idle_all = tonumber(idle) + tonumber(iowait)
        local total    = tonumber(user) + tonumber(nice) + tonumber(sys) + idle_all +
                         tonumber(irq) + tonumber(softirq) + tonumber(steal)
        local diff_total = total - prev_total
        local diff_idle  = idle_all - prev_idle
        if prev_total > 0 and diff_total > 0 then
            local pct = math.floor((diff_total - diff_idle) * 100 / diff_total + 0.5)
            cpu_live.markup = '<span foreground="#FFFFFF"></span> ' .. pct .. '%'
        end
        prev_total, prev_idle = total, idle_all
    end,
}

-- RAM widget
local ram_widget = wibox.widget {
    align  = "center",
    valign = "center",
    font   = beautiful.font,
    markup = '<span foreground="#FFFFFF"></span> 0%',
    widget = wibox.widget.textbox,
}
local function update_ram()
    local f = io.open("/proc/meminfo", "r")
    if not f then return end
    local total, avail = 0, 0
    for line in f:lines() do
        local t = line:match("^MemTotal:%s+(%d+)")
        local a = line:match("^MemAvailable:%s+(%d+)")
        if t then total = tonumber(t) end
        if a then avail = tonumber(a) end
        if total > 0 and avail > 0 then break end
    end
    f:close()
    if total > 0 then
        local pct = math.floor((total - avail) * 100 / total + 0.5)
        ram_widget.markup = '<span foreground="#FFFFFF"></span> ' .. pct .. '%'
    end
end
update_ram()
gears.timer {
    timeout   = 3,
    autostart = true,
    callback  = update_ram,
}

-- Keyboard layout widget
local kbd_widget = wibox.widget {
    {
        markup = '<span foreground="#FFFFFF">󰌌</span> ',
        font   = beautiful.font,
        widget = wibox.widget.textbox,
    },
    awful.widget.keyboardlayout(),
    layout = wibox.layout.fixed.horizontal,
}

-- Clock + interactive calendar popup
local clock_widget = wibox.widget.textclock(
    '<span foreground="#FFFFFF">󰥔</span>  <b>%H:%M</b>  <span foreground="' .. beautiful.fg_dim .. '">·  %a %d %b</span>',
    1
)
clock_widget.font = beautiful.font

local month_calendar = awful.widget.calendar_popup.month({
    start_sunday = false,
    spacing      = dpi(6),
    margin       = dpi(10),
    style_month  = {
        border_width = dpi(1),
        border_color = "#FFFFFF",
        bg_color     = "#0D0D0F",
        padding      = dpi(10),
        shape        = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(10)) end,
    },
    style_header = { border_width = 0, bg_color = "#0D0D0F", fg_color = "#FFFFFF" },
    style_weekday = { border_width = 0, bg_color = "#0D0D0F", fg_color = "#888894" },
    style_normal = { border_width = 0, bg_color = "#0D0D0F", fg_color = "#E0E0E6" },
    style_focus  = {
        border_width = 0,
        bg_color     = "#FFFFFF",
        fg_color     = "#0A0A0C",
        shape        = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(6)) end,
    },
})
month_calendar:attach(clock_widget, "tc")

-- Power menu button (crisp monochrome pill with hover invert)
local power_icon = wibox.widget {
    markup = '<span foreground="#FFFFFF">󰐥</span>',
    font   = "JetBrainsMono Nerd Font 12",
    align  = "center",
    valign = "center",
    widget = wibox.widget.textbox,
}
local power_btn = wibox.widget {
    {
        power_icon,
        left   = dpi(11),
        right  = dpi(11),
        top    = dpi(4),
        bottom = dpi(4),
        widget = wibox.container.margin,
    },
    bg                 = beautiful.bg_pill,
    shape              = function(cr, w, h)
        gears.shape.rounded_rect(cr, w, h, beautiful.pill_radius)
    end,
    shape_border_width = dpi(1),
    shape_border_color = beautiful.pill_border,
    widget             = wibox.container.background,
}
power_btn:connect_signal("mouse::enter", function()
    power_btn.bg = "#FFFFFF"
    power_btn.shape_border_color = "#FFFFFF"
    power_icon.markup = '<span foreground="#0A0A0C">󰐥</span>'
    local w = mouse.current_wibox
    if w then w.cursor = "hand1" end
end)
power_btn:connect_signal("mouse::leave", function()
    power_btn.bg = beautiful.bg_pill
    power_btn.shape_border_color = beautiful.pill_border
    power_icon.markup = '<span foreground="#FFFFFF">󰐥</span>'
    local w = mouse.current_wibox
    if w then w.cursor = "left_ptr" end
end)
power_btn:buttons(gears.table.join(
    awful.button({}, 1, function()
        awful.spawn.with_shell(home .. "/.config/i3/powermenu.sh")
    end)
))

-- ---------------------------------------------------------------------
-- Wallpaper setter
-- ---------------------------------------------------------------------
local function set_wallpaper(s)
    if beautiful.wallpaper then
        local wp = beautiful.wallpaper
        if type(wp) == "function" then wp = wp(s) end
        gears.wallpaper.maximized(wp, s, true)
    end
end
screen.connect_signal("property::geometry", set_wallpaper)

-- ---------------------------------------------------------------------
-- Per-Screen Wibar (Hyprland Floating 3-Pill Bar)
-- ---------------------------------------------------------------------
local taglist_buttons = gears.table.join(
    awful.button({}, 1, function(t) t:view_only() end),
    awful.button({ modkey }, 1, function(t)
        if client.focus then client.focus:move_to_tag(t) end
    end),
    awful.button({}, 4, function(t) awful.tag.viewnext(t.screen) end),
    awful.button({}, 5, function(t) awful.tag.viewprev(t.screen) end)
)

awful.screen.connect_for_each_screen(function(s)
    set_wallpaper(s)

    -- 10 workspaces (1..9, 10) matching user's i3 setup
    awful.tag({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }, s, awful.layout.layouts[1])

    -- Hyprland-style pill taglist
    s.mytaglist = awful.widget.taglist {
        screen  = s,
        filter  = awful.widget.taglist.filter.all,
        buttons = taglist_buttons,
        style   = {
            shape = function(cr, w, h)
                gears.shape.rounded_rect(cr, w, h, dpi(6))
            end,
        },
        layout = {
            spacing = dpi(4),
            layout  = wibox.layout.fixed.horizontal,
        },
        widget_template = {
            {
                {
                    id     = "text_role",
                    align  = "center",
                    valign = "center",
                    widget = wibox.widget.textbox,
                },
                id     = "margin_role",
                left   = dpi(8),
                right  = dpi(8),
                top    = dpi(2),
                bottom = dpi(2),
                widget = wibox.container.margin,
            },
            id     = "background_role",
            widget = wibox.container.background,
            create_callback = function(self, t)
                local m = self:get_children_by_id("margin_role")[1]
                if t.selected then
                    m.left  = dpi(13)
                    m.right = dpi(13)
                else
                    m.left  = dpi(7)
                    m.right = dpi(7)
                end
            end,
            update_callback = function(self, t)
                local m = self:get_children_by_id("margin_role")[1]
                if t.selected then
                    m.left  = dpi(13)
                    m.right = dpi(13)
                else
                    m.left  = dpi(7)
                    m.right = dpi(7)
                end
            end,
        },
    }

    -- Text layout indicator (click to cycle layouts)
    local layout_txt = wibox.widget {
        align  = "center",
        valign = "center",
        font   = beautiful.font,
        widget = wibox.widget.textbox,
    }
    local function update_layout_label()
        local l = awful.layout.get(s)
        local name = l and l.name or "tile"
        layout_txt.markup = '<span foreground="' .. beautiful.fg_dim .. '">' .. (layout_labels[name] or name) .. '</span>'
    end
    update_layout_label()
    awful.tag.attached_connect_signal(s, "property::layout", update_layout_label)
    awful.tag.attached_connect_signal(s, "property::selected", update_layout_label)
    layout_txt:buttons(gears.table.join(
        awful.button({}, 1, function() awful.layout.inc(1) end),
        awful.button({}, 3, function() awful.layout.inc(-1) end)
    ))

    -- Floating transparent wibar holding 3 crisp monochrome pills
    s.mywibox = awful.wibar({
        position = "top",
        screen   = s,
        height   = beautiful.wibar_height,
        bg       = "#00000000",
        margins  = { top = dpi(8), left = dpi(12), right = dpi(12), bottom = 0 },
    })

    local left_pill = make_pill({
        s.mytaglist,
        make_sep(),
        layout_txt,
        spacing = dpi(10),
        layout  = wibox.layout.fixed.horizontal,
    }, 10, 4)

    local center_pill = make_pill(clock_widget, 14, 4)

    local sys_pill = make_pill({
        brightness_widget,
        make_sep(),
        vol_widget,
        make_sep(),
        kbd_widget,
        make_sep(),
        ram_widget,
        make_sep(),
        cpu_live,
        make_sep(),
        wibox.container.margin(wibox.widget.systray(), 0, 0, dpi(2), dpi(2)),
        spacing = dpi(10),
        layout  = wibox.layout.fixed.horizontal,
    }, 12, 4)

    local right_pill = wibox.widget {
        music_mod.create(),
        sys_pill,
        power_btn,
        spacing = dpi(8),
        layout  = wibox.layout.fixed.horizontal,
    }

    s.mywibox:setup {
        layout = wibox.layout.align.horizontal,
        expand = "none",
        left_pill,
        center_pill,
        right_pill,
    }
end)

-- ---------------------------------------------------------------------
-- Global Keybindings (1:1 match with user's i3wm layout)
-- ---------------------------------------------------------------------
local globalkeys = gears.table.join(
    -- Terminal (Mod4+Return)
    awful.key({ modkey }, "Return", function()
        awful.spawn(terminal)
    end, { description = "open terminal", group = "launcher" }),

    -- App launcher (Mod4+d)
    awful.key({ modkey }, "d", function()
        awful.spawn("orby")
    end, { description = "open orby launcher", group = "launcher" }),

    -- Focus by direction (arrows + j/k/semicolon)
    awful.key({ modkey }, "Left",  function() awful.client.focus.bydirection("left")  end, { description = "focus left",  group = "client" }),
    awful.key({ modkey }, "Down",  function() awful.client.focus.bydirection("down")  end, { description = "focus down",  group = "client" }),
    awful.key({ modkey }, "Up",    function() awful.client.focus.bydirection("up")    end, { description = "focus up",    group = "client" }),
    awful.key({ modkey }, "Right", function() awful.client.focus.bydirection("right") end, { description = "focus right", group = "client" }),
    awful.key({ modkey }, "j",         function() awful.client.focus.bydirection("left")  end, { description = "focus left",  group = "client" }),
    awful.key({ modkey }, "k",         function() awful.client.focus.bydirection("down")  end, { description = "focus down",  group = "client" }),
    awful.key({ modkey }, "semicolon", function() awful.client.focus.bydirection("right") end, { description = "focus right", group = "client" }),

    -- Move / Swap windows by direction (Shift + arrows / j/k/l/semicolon)
    awful.key({ modkey, "Shift" }, "Left",  function() awful.client.swap.bydirection("left")  end, { description = "move left",  group = "client" }),
    awful.key({ modkey, "Shift" }, "Down",  function() awful.client.swap.bydirection("down")  end, { description = "move down",  group = "client" }),
    awful.key({ modkey, "Shift" }, "Up",    function() awful.client.swap.bydirection("up")    end, { description = "move up",    group = "client" }),
    awful.key({ modkey, "Shift" }, "Right", function() awful.client.swap.bydirection("right") end, { description = "move right", group = "client" }),
    awful.key({ modkey, "Shift" }, "j",         function() awful.client.swap.bydirection("left")  end, { description = "move left",  group = "client" }),
    awful.key({ modkey, "Shift" }, "k",         function() awful.client.swap.bydirection("down")  end, { description = "move down",  group = "client" }),
    awful.key({ modkey, "Shift" }, "l",         function() awful.client.swap.bydirection("up")    end, { description = "move up",    group = "client" }),
    awful.key({ modkey, "Shift" }, "semicolon", function() awful.client.swap.bydirection("right") end, { description = "move right", group = "client" }),

    -- Smooth Hyprland-style resize (Mod4+Ctrl+Arrows)
    awful.key({ modkey, "Control" }, "Right", function() awful.tag.incmwfact( 0.05) end, { description = "grow master width",   group = "layout" }),
    awful.key({ modkey, "Control" }, "Left",  function() awful.tag.incmwfact(-0.05) end, { description = "shrink master width", group = "layout" }),
    awful.key({ modkey, "Control" }, "Up",    function() awful.client.incwfact( 0.05) end, { description = "grow client height",  group = "layout" }),
    awful.key({ modkey, "Control" }, "Down",  function() awful.client.incwfact(-0.05) end, { description = "shrink client height", group = "layout" }),

    -- Layout switching (Mod4+space / Mod4+e / Mod4+w)
    awful.key({ modkey }, "space", function() awful.layout.inc( 1) end, { description = "next layout", group = "layout" }),
    awful.key({ modkey }, "e",     function() awful.layout.set(awful.layout.suit.spiral.dwindle) end, { description = "dwindle layout", group = "layout" }),
    awful.key({ modkey }, "w",     function() awful.layout.set(awful.layout.suit.max) end, { description = "max layout", group = "layout" }),

    -- Alt+Tab window switcher
    awful.key({ altkey }, "Tab", function()
        awful.client.focus.byidx(1)
        if client.focus then client.focus:raise() end
    end, { description = "cycle windows", group = "client" }),

    -- Lock screen (Mod4+l)
    awful.key({ modkey }, "l", function()
        awful.spawn.with_shell('[ -f "$HOME/lock.png" ] && i3lock -i "$HOME/lock.png" || i3lock -c 0a0a0c')
    end, { description = "lock screen", group = "system" }),

    -- Power menu (Mod4+Shift+x)
    awful.key({ modkey, "Shift" }, "x", function()
        awful.spawn.with_shell(home .. "/.config/i3/powermenu.sh")
    end, { description = "power menu", group = "system" }),

    -- Screenshots (Print & Mod4+Shift+s)
    awful.key({}, "Print", function()
        awful.spawn.with_shell("maim | xclip -selection clipboard -t image/png")
    end, { description = "screenshot full", group = "screenshot" }),
    awful.key({ modkey, "Shift" }, "s", function()
        awful.spawn.with_shell("maim -s | xclip -selection clipboard -t image/png")
    end, { description = "screenshot area", group = "screenshot" }),

    -- Audio keys
    awful.key({}, "XF86AudioRaiseVolume", function()
        awful.spawn.easy_async("pactl set-sink-volume @DEFAULT_SINK@ +10%", update_volume)
    end, { description = "volume up", group = "media" }),
    awful.key({}, "XF86AudioLowerVolume", function()
        awful.spawn.easy_async("pactl set-sink-volume @DEFAULT_SINK@ -10%", update_volume)
    end, { description = "volume down", group = "media" }),
    awful.key({}, "XF86AudioMute", function()
        awful.spawn.easy_async("pactl set-sink-mute @DEFAULT_SINK@ toggle", update_volume)
    end, { description = "volume mute", group = "media" }),
    awful.key({}, "XF86AudioMicMute", function()
        awful.spawn("pactl set-source-mute @DEFAULT_SOURCE@ toggle")
    end, { description = "mic mute", group = "media" }),

    -- Brightness keys
    awful.key({}, "XF86MonBrightnessUp", function()
        awful.spawn.with_shell(home .. "/.config/i3/brightness.sh up")
    end, { description = "brightness up", group = "media" }),
    awful.key({}, "XF86MonBrightnessDown", function()
        awful.spawn.with_shell(home .. "/.config/i3/brightness.sh down")
    end, { description = "brightness down", group = "media" }),

    -- Restart & Quit AwesomeWM (Mod4+Shift+r / Mod4+Shift+c / Mod4+Shift+e)
    awful.key({ modkey, "Shift" }, "r", awesome.restart, { description = "restart awesome", group = "awesome" }),
    awful.key({ modkey, "Shift" }, "c", awesome.restart, { description = "reload awesome",  group = "awesome" }),
    awful.key({ modkey, "Shift" }, "e", awesome.quit,    { description = "quit awesome",    group = "awesome" })
)

-- Bind workspaces 1..9 and 0 (10)
for i = 1, 10 do
    local keycode = "#" .. (i + 9)
    globalkeys = gears.table.join(globalkeys,
        awful.key({ modkey }, keycode, function()
            local screen = awful.screen.focused()
            local tag = screen.tags[i]
            if tag then tag:view_only() end
        end, { description = "view tag #" .. i, group = "tag" }),

        awful.key({ modkey, "Shift" }, keycode, function()
            if client.focus then
                local tag = client.focus.screen.tags[i]
                if tag then client.focus:move_to_tag(tag) end
            end
        end, { description = "move focused client to tag #" .. i, group = "tag" })
    )
end

root.keys(globalkeys)

-- ---------------------------------------------------------------------
-- Client Keybindings & Mouse Buttons
-- ---------------------------------------------------------------------
local clientkeys = gears.table.join(
    -- Kill focused window (Mod4+q)
    awful.key({ modkey }, "q", function(c) c:kill() end,
        { description = "close window", group = "client" }),

    -- Fullscreen toggle (Mod4+f)
    awful.key({ modkey }, "f", function(c)
        c.fullscreen = not c.fullscreen
        c:raise()
    end, { description = "toggle fullscreen", group = "client" }),

    -- Toggle floating (Mod4+Shift+space)
    awful.key({ modkey, "Shift" }, "space", awful.client.floating.toggle,
        { description = "toggle floating", group = "client" }),

    -- Minimize / Scratchpad-like hide (Mod4+Shift+minus)
    awful.key({ modkey, "Shift" }, "minus", function(c) c.minimized = true end,
        { description = "minimize", group = "client" })
)

-- Restore minimized window (Mod4+minus)
globalkeys = gears.table.join(globalkeys,
    awful.key({ modkey }, "minus", function()
        local c = awful.client.restore()
        if c then
            c:emit_signal("request::activate", "key.unminimize", { raise = true })
        end
    end, { description = "restore minimized", group = "client" })
)
root.keys(globalkeys)

local clientbuttons = gears.table.join(
    awful.button({}, 1, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
    end),
    awful.button({ modkey }, 1, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
        awful.mouse.client.move(c)
    end),
    awful.button({ modkey }, 3, function(c)
        c:emit_signal("request::activate", "mouse_click", { raise = true })
        awful.mouse.client.resize(c)
    end)
)

-- ---------------------------------------------------------------------
-- Window Rules
-- ---------------------------------------------------------------------
awful.rules.rules = {
    {
        rule = {},
        properties = {
            border_width         = beautiful.border_width,
            border_color         = beautiful.border_normal,
            focus                = awful.client.focus.filter,
            raise                = true,
            keys                 = clientkeys,
            buttons              = clientbuttons,
            screen               = awful.screen.preferred,
            placement            = awful.placement.no_overlap + awful.placement.no_offscreen,
            size_hints_honor     = false,
            floating             = false,
            maximized            = false,
            maximized_horizontal = false,
            maximized_vertical   = false,
        },
    },
    {
        rule_any = {
            class = { "Arandr", "Blueman-manager", "Pavucontrol", "Nm-connection-editor" },
            role  = { "pop-up" },
        },
        properties = { floating = true, placement = awful.placement.centered },
    },
}

-- ---------------------------------------------------------------------
-- Signals (Hyprland-like focus follow, crisp white border, no border in fullscreen)
-- ---------------------------------------------------------------------
-- Crisp rounded white borders matching picom corner-radius (Hyprland-style)
local function apply_client_shape(c)
    if c.fullscreen then
        c.border_width = 0
        c.shape = nil
    else
        c.border_width = beautiful.border_width
        c.shape = function(cr, w, h)
            gears.shape.rounded_rect(cr, w, h, dpi(12))
        end
    end
end

client.connect_signal("manage", function(c)
    -- Open new windows as slave (Hyprland-like) and never let apps auto-maximize over tiling
    if not awesome.startup then
        awful.client.setslave(c)
    end
    c.maximized = false
    c.maximized_horizontal = false
    c.maximized_vertical = false
    apply_client_shape(c)

    if awesome.startup
        and not c.size_hints.user_position
        and not c.size_hints.program_position
    then
        awful.placement.no_offscreen(c)
    end
end)

client.connect_signal("property::size", function(c)
    if not c.fullscreen then
        apply_client_shape(c)
    end
end)

-- Sloppy focus (focus follows mouse like Hyprland)
client.connect_signal("mouse::enter", function(c)
    c:emit_signal("request::activate", "mouse_enter", { raise = false })
end)

client.connect_signal("focus", function(c)
    c.border_color = beautiful.border_focus
end)

client.connect_signal("unfocus", function(c)
    c.border_color = beautiful.border_normal
end)

-- Never allow apps (like kitty/browsers) to auto-maximize on top of tiling
client.connect_signal("property::maximized", function(c)
    if c.maximized then c.maximized = false end
end)
client.connect_signal("property::maximized_horizontal", function(c)
    if c.maximized_horizontal then c.maximized_horizontal = false end
end)
client.connect_signal("property::maximized_vertical", function(c)
    if c.maximized_vertical then c.maximized_vertical = false end
end)

-- Hide border when fullscreen, restore 2px crisp white rounded border otherwise
client.connect_signal("property::fullscreen", function(c)
    apply_client_shape(c)
end)

-- ---------------------------------------------------------------------
-- Autostart (User hardware setup + compositor + audio + wallpapers)
-- ---------------------------------------------------------------------
local autostart = {
    'sh -c \'xrandr --newmode "100Hz" 217.70 1920 1968 2000 2080 1080 1083 1088 1111 +hsync -vsync 2>/dev/null; xrandr --addmode HDMI-1 "100Hz" 2>/dev/null; xrandr --addmode HDMI-2 "100Hz" 2>/dev/null; xrandr --output LVDS-1 --off; xrandr --output HDMI-1 --mode "100Hz" 2>/dev/null; xrandr --output HDMI-2 --mode "100Hz" 2>/dev/null\'',
    'setxkbmap -layout us,ru -option grp:alt_shift_toggle',
    'pgrep -x picom >/dev/null || picom -b --config "' .. home .. '/.config/picom/picom.conf"',
    'nvidia-settings -a "[gpu:0]/GpuPowerMizerMode=1" 2>/dev/null',
    'pgrep -f polkit-gnome-authentication-agent-1 >/dev/null || /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1',
    'pgrep -x xss-lock >/dev/null || xss-lock --transfer-sleep-lock -- sh -c \'[ -f "$HOME/lock.png" ] && i3lock -i "$HOME/lock.png" || i3lock -c 0a0a0c\'',
    '[ -x "' .. home .. '/.config/i3/start-audio.sh" ] && "' .. home .. '/.config/i3/start-audio.sh"',
    'command -v larp-wallpapers >/dev/null && larp-wallpapers --restore --session awesome || ([ -f "$HOME/wallpaper.png" ] && feh --bg-fill "$HOME/wallpaper.png")',
    'pkill -x nm-applet 2>/dev/null || true',
}

for _, cmd in ipairs(autostart) do
    awful.spawn.with_shell(cmd)
end

-- ---------------------------------------------------------------------
-- Desktop Widgets (Weekday + Time on the left, slim Cava at the bottom)
-- ---------------------------------------------------------------------
local desktop_day = wibox.widget {
    markup = '<span font="Orbitron 42" letter_spacing="12288" foreground="#FFFFFFEE">WEDNESDAY</span>',
    align  = "center",
    widget = wibox.widget.textbox,
}

local desktop_date = wibox.widget {
    markup = '<span font="Orbitron 13" letter_spacing="3072" foreground="#FFFFFFCC">22 DECEMBER, 2026.</span>',
    align  = "center",
    widget = wibox.widget.textbox,
}

local desktop_time = wibox.widget {
    markup = '<span font="Orbitron 15" letter_spacing="3072" foreground="#FFFFFFBB">- 00:00 -</span>',
    align  = "center",
    widget = wibox.widget.textbox,
}

local function update_desktop_clock()
    local day  = os.date("%A"):upper()
    local date = os.date("%d %B, %Y."):upper()
    local hm   = os.date("%H:%M")
    desktop_day.markup  = '<span font="Orbitron 42" letter_spacing="12288" foreground="#FFFFFFEE">' .. day .. '</span>'
    desktop_date.markup = '<span font="Orbitron 13" letter_spacing="3072" foreground="#FFFFFFCC">' .. date .. '</span>'
    desktop_time.markup = '<span font="Orbitron 15" letter_spacing="3072" foreground="#FFFFFFBB">- ' .. hm .. ' -</span>'
end
update_desktop_clock()

gears.timer {
    timeout   = 10,
    autostart = true,
    callback  = update_desktop_clock,
}

local cava_bars = {}
local cava_bar_count = 48
for i = 1, cava_bar_count do cava_bars[i] = 0 end

local cava_widget = wibox.widget.base.make_widget()
cava_widget.fit = function(_, _, w, h)
    return w, h
end
cava_widget.draw = function(_, _, cr, width, height)
    local gap = dpi(6)
    local bar_w = math.max(dpi(3), (width - gap * (cava_bar_count - 1)) / cava_bar_count)
    local total_w = bar_w * cava_bar_count + gap * (cava_bar_count - 1)
    local start_x = (width - total_w) / 2
    for i = 1, cava_bar_count do
        local val = (cava_bars[i] or 0) / 100
        local bh = math.max(dpi(3), val * (height - dpi(4)))
        local x = start_x + (i - 1) * (bar_w + gap)
        local y = height - bh
        local alpha = 0.25 + val * 0.55
        cr:set_source_rgba(1, 1, 1, alpha)
        cr:rectangle(x, y, bar_w, bh)
        cr:fill()
    end
end

awful.screen.connect_for_each_screen(function(s)
    -- Left clock widget
    local clock_box = wibox({
        screen  = s,
        visible = true,
        ontop   = false,
        type    = "desktop",
        bg      = "#00000000",
        x       = s.geometry.x + dpi(8),
        y       = s.geometry.y + dpi(140),
        width   = dpi(580),
        height  = dpi(190),
    })
    clock_box:setup {
        desktop_day,
        desktop_date,
        desktop_time,
        spacing = dpi(8),
        layout  = wibox.layout.fixed.vertical,
    }
    clock_box.below = true

    -- Slim bottom cava strip
    local cava_h = dpi(58)
    local cava_pad_x = dpi(60)
    local cava_box = wibox({
        screen  = s,
        visible = true,
        ontop   = false,
        type    = "desktop",
        bg      = "#00000000",
        x       = s.geometry.x + cava_pad_x,
        y       = s.geometry.y + s.geometry.height - cava_h - dpi(12),
        width   = s.geometry.width - cava_pad_x * 2,
        height  = cava_h,
    })
    cava_box:setup {
        cava_widget,
        layout = wibox.layout.flex.horizontal,
    }
    cava_box.below = true
end)

-- Start cava stream (restart cleanly on AwesomeWM reload)
awful.spawn.easy_async_with_shell(
    'pkill -f "cava -p.*config_desktop" 2>/dev/null || true',
    function()
        awful.spawn.with_line_callback(
            'cava -p "' .. home .. '/.config/cava/config_desktop"',
            {
                stdout = function(line)
                    local i = 1
                    for num in line:gmatch("(%d+)") do
                        if i <= cava_bar_count then
                            cava_bars[i] = tonumber(num) or 0
                        end
                        i = i + 1
                    end
                    cava_widget:emit_signal("widget::redraw_needed")
                end,
            }
        )
    end
)
