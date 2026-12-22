-- =====================================================================
-- Larp Linux — AwesomeWM 4.3 Monochrome Hyprland-Noir Music Widget
-- Hover over the bar pill to open album art + title + prev/play/next popup
-- =====================================================================

local awful     = require("awful")
local gears     = require("gears")
local wibox     = require("wibox")
local beautiful = require("beautiful")
local dpi       = beautiful.xresources.apply_dpi

local M = {}

local function escape_pango(str)
    if not str then return "" end
    return str
        :gsub("&", "&amp;")
        :gsub("<", "&lt;")
        :gsub(">", "&gt;")
end

local function parse_lines(str)
    local out = {}
    for line in (str .. "\n"):gmatch("(.-)\n") do
        table.insert(out, line)
    end
    return out
end

local function truncate(str, max_len)
    if not str then return "" end
    if utf8 and utf8.len then
        local len = utf8.len(str)
        if len and len > max_len then
            local byte_end = utf8.offset(str, max_len)
            if byte_end then
                return str:sub(1, byte_end - 1) .. "…"
            end
        end
    elseif #str > max_len then
        return str:sub(1, max_len - 1) .. "…"
    end
    return str
end

function M.create()
    local script = gears.filesystem.get_configuration_dir() .. "mpris.py"

    -- State
    local state = {
        status = "None",
        title  = "",
        artist = "",
        art    = "",
        player = "",
    }

    -- -----------------------------------------------------------------
    -- Bar pill widget (compact monochrome)
    -- -----------------------------------------------------------------
    local bar_icon = wibox.widget {
        markup = '<span foreground="#7E7E88">󰎊</span>',
        font   = beautiful.font_icon,
        align  = "center",
        valign = "center",
        widget = wibox.widget.textbox,
    }

    local bar_text = wibox.widget {
        markup = "",
        font   = beautiful.font,
        align  = "center",
        valign = "center",
        widget = wibox.widget.textbox,
    }

    local bar_inner = wibox.widget {
        bar_icon,
        bar_text,
        spacing = dpi(7),
        layout  = wibox.layout.fixed.horizontal,
    }

    local bar_pill = wibox.widget {
        {
            bar_inner,
            left   = dpi(12),
            right  = dpi(12),
            top    = dpi(4),
            bottom = dpi(4),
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

    -- -----------------------------------------------------------------
    -- Popup elements (Album Art + Title/Artist + Prev / Play-Pause / Next)
    -- -----------------------------------------------------------------
    local art_image = wibox.widget {
        resize        = true,
        forced_width  = dpi(116),
        forced_height = dpi(116),
        clip_shape    = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(8)) end,
        visible       = false,
        widget        = wibox.widget.imagebox,
    }

    local art_fallback = wibox.widget {
        {
            markup = '<span foreground="#FFFFFF" font="JetBrainsMono Nerd Font 28">󰎈</span>',
            align  = "center",
            valign = "center",
            widget = wibox.widget.textbox,
        },
        bg                 = "#16161A",
        forced_width       = dpi(116),
        forced_height      = dpi(116),
        shape              = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(8)) end,
        shape_border_width = dpi(1),
        shape_border_color = "#2C2C32",
        widget             = wibox.container.background,
    }

    local art_stack = wibox.widget {
        {
            art_fallback,
            art_image,
            layout = wibox.layout.stack,
        },
        strategy = "exact",
        width    = dpi(116),
        height   = dpi(116),
        widget   = wibox.container.constraint,
    }

    local popup_title = wibox.widget {
        markup        = '<span foreground="#FFFFFF"><b>Ничего не играет</b></span>',
        font          = beautiful.font_bold,
        forced_width  = dpi(188),
        ellipsize     = "end",
        widget        = wibox.widget.textbox,
    }

    local popup_artist = wibox.widget {
        markup        = '<span foreground="#7E7E88">Включи музыку в плеере</span>',
        font          = beautiful.font,
        forced_width  = dpi(188),
        ellipsize     = "end",
        widget        = wibox.widget.textbox,
    }

    local popup_player = wibox.widget {
        markup = '<span foreground="#55555F" font="JetBrainsMono Nerd Font 8">MPRIS</span>',
        widget = wibox.widget.textbox,
    }

    -- Forward declaration of refresh
    local refresh_status

    local function make_ctrl_btn(glyph, is_primary, on_click)
        local txt = wibox.widget {
            markup = '<span foreground="' .. (is_primary and "#0A0A0C" or "#FFFFFF") .. '">' .. glyph .. '</span>',
            font   = "JetBrainsMono Nerd Font 13",
            align  = "center",
            valign = "center",
            widget = wibox.widget.textbox,
        }
        local btn = wibox.widget {
            {
                txt,
                left   = dpi(11),
                right  = dpi(11),
                top    = dpi(5),
                bottom = dpi(5),
                widget = wibox.container.margin,
            },
            bg                 = is_primary and "#FFFFFF" or "#16161A",
            shape              = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(8)) end,
            shape_border_width = dpi(1),
            shape_border_color = is_primary and "#FFFFFF" or "#2E2E34",
            widget             = wibox.container.background,
        }

        btn:connect_signal("mouse::enter", function()
            btn.bg = is_primary and "#D8D8E0" or "#26262E"
            local w = mouse.current_wibox
            if w then w.cursor = "hand1" end
        end)
        btn:connect_signal("mouse::leave", function()
            btn.bg = is_primary and "#FFFFFF" or "#16161A"
            local w = mouse.current_wibox
            if w then w.cursor = "left_ptr" end
        end)
        btn:buttons(gears.table.join(
            awful.button({}, 1, function()
                on_click()
                gears.timer.start_new(0.2, function()
                    refresh_status()
                    return false
                end)
            end)
        ))
        return btn, txt
    end

    local prev_btn = make_ctrl_btn("󰒮", false, function()
        awful.spawn({ "python3", script, "prev" }, false)
    end)
    local play_btn, play_txt = make_ctrl_btn("󰐊", true, function()
        awful.spawn({ "python3", script, "toggle" }, false)
    end)
    local next_btn = make_ctrl_btn("󰒭", false, function()
        awful.spawn({ "python3", script, "next" }, false)
    end)

    local controls_row = wibox.widget {
        prev_btn,
        play_btn,
        next_btn,
        spacing = dpi(8),
        layout  = wibox.layout.fixed.horizontal,
    }

    local popup = awful.popup {
        visible      = false,
        ontop        = true,
        bg           = "#0D0D0F",
        border_width = dpi(1),
        border_color = "#FFFFFF",
        shape        = function(cr, w, h) gears.shape.rounded_rect(cr, w, h, dpi(12)) end,
        offset       = { y = dpi(8) },
        widget       = {
            {
                art_stack,
                {
                    {
                        {
                            popup_player,
                            popup_title,
                            popup_artist,
                            spacing = dpi(3),
                            layout  = wibox.layout.fixed.vertical,
                        },
                        nil,
                        controls_row,
                        layout = wibox.layout.align.vertical,
                    },
                    strategy = "exact",
                    height   = dpi(116),
                    widget   = wibox.container.constraint,
                },
                spacing = dpi(12),
                layout  = wibox.layout.fixed.horizontal,
            },
            margins = dpi(10),
            widget  = wibox.container.margin,
        },
    }

    -- -----------------------------------------------------------------
    -- Smooth hover open / close (stays open while cursor is on pill OR popup)
    -- -----------------------------------------------------------------
    local over_pill  = false
    local over_popup = false
    local hide_timer = gears.timer {
        timeout     = 0.35,
        single_shot = true,
        callback    = function()
            if not over_pill and not over_popup then
                popup.visible = false
            end
        end,
    }

    local function show_popup(widget_geom)
        hide_timer:stop()
        if not popup.visible then
            if widget_geom then
                popup:move_next_to(widget_geom)
                -- Clamp inside right screen edge with 12px margin
                local scr = awful.screen.focused().geometry
                local max_x = scr.x + scr.width - popup.width - dpi(12)
                if popup.x > max_x then
                    popup.x = max_x
                end
            else
                awful.placement.top_right(popup, { margins = { top = dpi(48), right = dpi(12) }, parent = awful.screen.focused() })
            end
            popup.visible = true
        end
    end

    bar_pill:connect_signal("mouse::enter", function(_, geo)
        over_pill = true
        bar_pill.shape_border_color = "#FFFFFF"
        show_popup(geo)
    end)
    bar_pill:connect_signal("mouse::leave", function()
        over_pill = false
        bar_pill.shape_border_color = beautiful.pill_border
        hide_timer:again()
    end)

    popup:connect_signal("mouse::enter", function()
        over_popup = true
        hide_timer:stop()
    end)
    popup:connect_signal("mouse::leave", function()
        over_popup = false
        hide_timer:again()
    end)

    -- Click pill = Play/Pause, Scroll = Next/Prev
    bar_pill:buttons(gears.table.join(
        awful.button({}, 1, function()
            awful.spawn({ "python3", script, "toggle" }, false)
            gears.timer.start_new(0.2, function() refresh_status(); return false end)
        end),
        awful.button({}, 4, function()
            awful.spawn({ "python3", script, "next" }, false)
            gears.timer.start_new(0.25, function() refresh_status(); return false end)
        end),
        awful.button({}, 5, function()
            awful.spawn({ "python3", script, "prev" }, false)
            gears.timer.start_new(0.25, function() refresh_status(); return false end)
        end)
    ))

    -- -----------------------------------------------------------------
    -- Live MPRIS status updater
    -- -----------------------------------------------------------------
    local last_art = ""

    refresh_status = function()
        awful.spawn.easy_async({ "python3", script, "status" }, function(stdout)
            if not stdout or stdout == "" then return end
            local lines  = parse_lines(stdout)
            state.status = lines[1] or "None"
            state.title  = lines[2] or ""
            state.artist = lines[3] or ""
            state.art    = lines[4] or ""
            state.player = lines[5] or ""

            if state.status == "Playing" then
                bar_icon.markup = '<span foreground="#FFFFFF">󰎈</span>'
                play_txt.markup = '<span foreground="#0A0A0C">󰏤</span>'
            elseif state.status == "Paused" then
                bar_icon.markup = '<span foreground="#9E9EA8">󰏤</span>'
                play_txt.markup = '<span foreground="#0A0A0C">󰐊</span>'
            else
                bar_icon.markup = '<span foreground="#666670">󰎊</span>'
                play_txt.markup = '<span foreground="#0A0A0C">󰐊</span>'
            end

            if state.title ~= "" then
                local short_bar = truncate(state.title, 26)
                bar_text.markup = '<span foreground="#E8E8EC">' .. escape_pango(short_bar) .. '</span>'
                bar_text.visible = true

                popup_title.markup = '<span foreground="#FFFFFF"><b>' .. escape_pango(truncate(state.title, 26)) .. '</b></span>'
                local clean_artist = state.artist:gsub("%s*%-%s*Topic$", "")
                local artist_disp = clean_artist ~= "" and truncate(clean_artist, 26) or "Неизвестный исполнитель"
                popup_artist.markup = '<span foreground="#9E9EA8">' .. escape_pango(artist_disp) .. '</span>'
                local p_lbl = (state.player ~= "" and state.player:upper() or "MEDIA") .. "  •  " .. state.status
                popup_player.markup = '<span foreground="#666672" font="JetBrainsMono Nerd Font 8">' .. escape_pango(p_lbl) .. '</span>'
            else
                bar_text.markup = ""
                bar_text.visible = false
                popup_title.markup  = '<span foreground="#FFFFFF"><b>Ничего не играет</b></span>'
                popup_artist.markup = '<span foreground="#7E7E88">Включи музыку в плеере</span>'
                popup_player.markup = '<span foreground="#55555F" font="JetBrainsMono Nerd Font 8">MPRIS</span>'
            end

            if state.art ~= last_art then
                last_art = state.art
                if state.art ~= "" and gears.filesystem.file_readable(state.art) then
                    local ok, surf = pcall(gears.surface.load_uncached, state.art)
                    if ok and surf then
                        art_image.image = surf
                        art_image.visible = true
                        art_fallback.visible = false
                    else
                        art_image.visible = false
                        art_fallback.visible = true
                    end
                else
                    art_image.visible = false
                    art_fallback.visible = true
                end
            end
        end)
    end

    refresh_status()
    gears.timer {
        timeout   = 2,
        autostart = true,
        callback  = refresh_status,
    }

    return bar_pill
end

return M
