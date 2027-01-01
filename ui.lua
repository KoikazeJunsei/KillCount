-- KillCount: main window and the selectable on-screen widget.
-- Styled with VanaCore's own /vana palette and shapes (theme.lua loads vana\\draw.lua).

local UI = {
    open = { true },
    reset_armed = false,
}

local imgui = vana.imgui
local T = require('theme')
local P = T.P
local S = T.S
local kit = T.kit

local TITLE_H = 44
local drag_grab = nil
local resize_grab = nil
local pending_size = nil
local hud_drag = nil
local hud_resize = nil
local hud_scroll = 0

local function been_resized(flags)
    -- kit.WINDOW_FLAGS includes NoResize (2); remove only that bit so the panel can also be dragged bigger/smaller.
    if math.floor(flags / 2) % 2 == 1 then return flags - 2 end
    return flags
end

local function draw_resize_corner(dl, x, y, ww, wh)
    local g = S(18)
    local hovered, _, active = kit.hit('##kc_resize', x + ww - g, y + wh - g, g, g)
    if active then
        local mx, my = imgui.GetMousePos()
        resize_grab = resize_grab or { x + ww - mx, y + wh - my }
        pending_size = {
            math.floor(math.max(S(520), mx + resize_grab[1] - x) + 0.5),
            math.floor(math.max(S(420), my + resize_grab[2] - y) + 0.5),
        }
    else
        resize_grab = nil
    end
    if hovered or active then imgui.SetMouseCursor(6) end
    local right, bottom = x + ww - S(5), y + wh - S(5)
    local colour = kit.u32((hovered or active) and P.accent or P.dim)
    for _, k in ipairs({ 4, 8, 12 }) do
        dl:AddLine({ right - S(k), bottom }, { right, bottom - S(k) }, colour, math.max(1, S(1.25)))
    end
end

local WIDGET_DEFS = {
    { key = 'session', label = 'Session kills' },
    { key = 'today',   label = "Today's kills" },
    { key = 'total',   label = 'All-time total' },
    { key = 'zone',    label = 'Current zone' },
    { key = 'last',    label = 'Last kill' },
    { key = 'nm',      label = 'NM kills' },
    { key = 'regime',  label = 'FoV / GoV regime' },
    { key = 'roe',     label = 'RoE progress' },
    { key = 'challenge', label = 'RoE Challenge' }, 
    { key = 'ws',      label = 'WS Quests' },
    { key = 'magian',  label = 'Magian trials' },
    { key = 'quests',  label = 'Quests (coming soon)' },
    { key = 'endgame', label = 'Endgame (coming soon)' },
    { key = 'custom',  label = 'Custom counters (coming soon)' },
    { key = 'hunt',    label = 'Hunt Registry' },
}

local WIDGET_ORDER_DEFAULT = {
    'challenge', 'roe', 'ws', 'magian', 'quests', 'endgame', 'custom',
    'regime', 'hunt', 'session', 'today', 'total', 'zone', 'last', 'nm',
}

local WIDGET_BY_KEY = {}
for _, def in ipairs(WIDGET_DEFS) do WIDGET_BY_KEY[def.key] = def end

local save_config

local function cfg_of(ctx) return ctx.config.data end

local function widget_order(cfg)
    local order = cfg.widget_order
    if type(order) ~= 'table' or #order == 0 then
        order = {}
        for i, key in ipairs(WIDGET_ORDER_DEFAULT) do order[i] = key end
        cfg.widget_order = order
    end
    return order
end

local function move_widget_order(ctx, key, delta)
    local cfg = cfg_of(ctx)
    local order = widget_order(cfg)
    local from = nil
    for i, k in ipairs(order) do
        if k == key then from = i break end
    end
    if not from then return end
    local to = from + delta
    if to < 1 or to > #order then return end
    table.remove(order, from)
    table.insert(order, to, key)
    save_config(ctx)
end

save_config = function(ctx)
    pcall(function() ctx.config:save() end)
end

local function hex_to_rgb(hex)
    local s = tostring(hex or ''):match('^#?(%x%x%x%x%x%x)')
    if not s then return { 1, 1, 1 } end
    return {
        tonumber(s:sub(1, 2), 16) / 255,
        tonumber(s:sub(3, 4), 16) / 255,
        tonumber(s:sub(5, 6), 16) / 255,
    }
end

local function rgb_to_hex(rgb)
    local function c(v)
        return math.floor(math.max(0, math.min(1, tonumber(v) or 0)) * 255 + 0.5)
    end
    return string.format('#%02X%02X%02X', c(rgb[1]), c(rgb[2]), c(rgb[3]))
end

local function color_picker(ctx, key, label, default)
    local cfg = cfg_of(ctx)
    local rgb = hex_to_rgb(cfg[key] or default)
    if imgui.ColorEdit3(label .. '##kc_' .. key, rgb) then
        cfg[key] = rgb_to_hex(rgb)
        save_config(ctx)
    end
end

local function checkbox_widget(ctx, key, label)
    local cfg = cfg_of(ctx)
    local v = { cfg.widget[key] == true }
    if imgui.Checkbox(label .. '##kc_w_' .. key, v) then
        cfg.widget[key] = v[1] == true
        save_config(ctx)
    end
end

local function tab_button(ctx, idx, label)
    local cfg = cfg_of(ctx)
    local active = (tonumber(cfg.tab) or 1) == idx
    local fonts = T.fonts or kit.fonts or {}
    local tf = fonts.text or imgui.GetFont()
    local tw = (kit.measure and kit.measure(label, tf, S(kit.BODY or 16))) or S(90)
    local bw = math.max(S(72), tw + S(28))
    imgui.PushStyleColor(21, T.rgba(active and P.accent_bg or P.well))
    imgui.PushStyleColor(22, T.rgba(P.hover))
    imgui.PushStyleColor(23, T.rgba(P.accent_lo))
    imgui.PushStyleColor(0, T.rgba(active and P.accent2 or P.text2))
    imgui.PushStyleVar(kit.VAR.FrameRounding, S(14))
    local clicked = imgui.Button(label .. '##kc_tab_' .. idx, { bw, S(30) })
    imgui.PopStyleVar(1)
    imgui.PopStyleColor(4)
    if clicked then
        cfg.tab = idx
        UI.reset_armed = false
        save_config(ctx)
    end
    imgui.SameLine(0, S(6))
end

local function list_tab_button(ctx, idx, label)
    local cfg = cfg_of(ctx)
    local active = (tonumber(cfg.list_tab) or 1) == idx
    local fonts = T.fonts or kit.fonts or {}
    local tf = fonts.text or imgui.GetFont()
    local tw = (kit.measure and kit.measure(label, tf, S(15))) or S(80)
    local bw = math.max(S(64), tw + S(22))
    imgui.PushStyleColor(21, T.rgba(active and P.accent_bg or P.well))
    imgui.PushStyleColor(22, T.rgba(P.hover))
    imgui.PushStyleColor(23, T.rgba(P.accent_lo))
    imgui.PushStyleColor(0, T.rgba(active and P.accent2 or P.text2))
    imgui.PushStyleVar(kit.VAR.FrameRounding, S(12))
    if imgui.Button(label .. '##kc_list_tab_' .. idx, { bw, S(26) }) then
        cfg.list_tab = idx
        save_config(ctx)
    end
    imgui.PopStyleVar(1)
    imgui.PopStyleColor(4)
    imgui.SameLine(0, S(6))
end

local function widget_arrow_button(ctx, key, dir, enabled)
    local fa = T.kit.fa or T.fa
    local icon = (fa and fa(dir == 'up' and 'up' or 'down')) or (dir == 'up' and '^' or 'v')
    local font = (T.fonts and T.fonts.icons) or imgui.GetFont()
    imgui.BeginDisabled(not enabled)
    imgui.PushFont(font, S(11))
    local clicked = imgui.Button(icon .. '##kc_w' .. dir .. '_' .. key, { S(20), S(20) })
    imgui.PopFont()
    imgui.EndDisabled()
    if clicked then
        move_widget_order(ctx, key, dir == 'up' and -1 or 1)
    end
end

local function draw_widgets_tab(ctx)
    local cfg = cfg_of(ctx)
    imgui.TextColored(P.accent2, 'ON-SCREEN WIDGET')
    local hv = { cfg.hud == true }
    if imgui.Checkbox('Show on-screen widget##kc_hud_on', hv) then
        cfg.hud = hv[1] == true
        save_config(ctx)
    end
    imgui.TextColored(P.dim, 'Show trackers:')
    imgui.TextColored(P.dim, 'Drag the :: handle, or use the up/down arrows, to reorder the widget.')
    local order = widget_order(cfg)
    local row_centers = {}
    for idx, key in ipairs(order) do
        local def = WIDGET_BY_KEY[key]
        if def then
            local _, ry = imgui.GetCursorScreenPos()
            row_centers[key] = ry + S(11)
            imgui.Button('::##kc_wdrag_' .. key, { S(22), S(20) })
            if imgui.IsItemActive() then UI.widget_drag = key end
            imgui.SameLine(0, S(2))
            widget_arrow_button(ctx, key, 'up', idx > 1)
            imgui.SameLine(0, S(2))
            widget_arrow_button(ctx, key, 'down', idx < #order)
            imgui.SameLine(0, S(6))
            checkbox_widget(ctx, key, def.label)
        end
    end
    -- Drop the dragged row at the row nearest the mouse, then persist the new order.
    if UI.widget_drag and imgui.IsMouseDown and imgui.IsMouseDown(0) then
        local _, my = imgui.GetMousePos()
        local target, best = nil, 1e9
        for i, key in ipairs(order) do
            local c = row_centers[key]
            if c then
                local d = math.abs(my - c)
                if d < best then best, target = d, i end
            end
        end
        local from = nil
        for i, key in ipairs(order) do
            if key == UI.widget_drag then from = i break end
        end
        if from and target and target ~= from then
            table.remove(order, from)
            table.insert(order, target, UI.widget_drag)
            cfg.widget_order = order
            save_config(ctx)
        end
    elseif UI.widget_drag then
        UI.widget_drag = nil
    end
    local kv = { cfg.roe_kill_only ~= false }
    if imgui.Checkbox('RoE: kill / WS-use objectives only##kc_roe_kill_only', kv) then
        cfg.roe_kill_only = kv[1] == true
        save_config(ctx)
    end
    if cfg.roe_hidden and next(cfg.roe_hidden) ~= nil then
        if imgui.Button('Re-pin hidden RoE objectives') then
            cfg.roe_hidden = {}
            save_config(ctx)
        end
    end
end

local function draw_settings_tab(ctx)
    local cfg = cfg_of(ctx)
    imgui.TextColored(P.accent2, 'HUD SETTINGS')
    local rv = { cfg.hud_align ~= 'left' }
    if imgui.Checkbox('HUD right-aligned (uncheck for left)##kc_hud_right', rv) then
        cfg.hud_align = rv[1] and 'right' or 'left'
        cfg.hud_x = 0
        cfg.hud_y = 0
        save_config(ctx)
    end
    local fs = { tonumber(cfg.hud_font_size) or 15 }
    if imgui.SliderInt('HUD font size##kc_hud_font_size', fs, 10, 28) then
        cfg.hud_font_size = fs[1]
        save_config(ctx)
    end
    local vs = { tonumber(cfg.hud_spacing) or 12 }
    if imgui.SliderInt('HUD vertical spacing##kc_hud_spacing', vs, 0, 24) then
        cfg.hud_spacing = vs[1]
        save_config(ctx)
    end
    local bg = { tonumber(cfg.hud_bg_alpha) or 0 }
    if imgui.SliderInt('HUD background opacity (%)##kc_hud_bg_alpha', bg, 0, 100) then
        cfg.hud_bg_alpha = bg[1]
        save_config(ctx)
    end
    imgui.TextColored(P.dim, 'HUD colors')
    color_picker(ctx, 'hud_color_title', 'HUD title color', '#A9C1FF')
    color_picker(ctx, 'hud_color_body', 'HUD body color', '#E8EAF1')
    color_picker(ctx, 'hud_color_muted', 'HUD muted color', '#7B8095')
    color_picker(ctx, 'hud_color_bar', 'HUD bar color', '#4FD6FF')
    color_picker(ctx, 'hud_color_bar_track', 'HUD bar track color', '#000000')
    if imgui.Button('Reset HUD colors') then
        cfg.hud_color_title = '#A9C1FF'
        cfg.hud_color_body = '#E8EAF1'
        cfg.hud_color_muted = '#7B8095'
        cfg.hud_color_bar = '#4FD6FF'
        cfg.hud_color_bar_track = '#000000'
        save_config(ctx)
    end
    if imgui.Button('Reset HUD position and size') then
        cfg.hud_x, cfg.hud_y, cfg.hud_w, cfg.hud_h = 0, 0, 0, 0
        save_config(ctx)
    end
    imgui.TextColored(P.dim, 'Shift+drag HUD to move · drag bottom-right corner to resize')
    imgui.TextColored(P.dim, 'The list scrolls with the mouse wheel when it is taller than the widget.')
end

local function draw_kills_tab(ctx)
    local kills = ctx.kills
    local d = kills.data()
    if not d then
        imgui.TextColored(P.dim, 'Waiting for a character...')
        return
    end
    local t = kills.today()
    local totals = d.totals or {}
    local sess = kills.session
    imgui.TextColored(P.accent2, 'CHARACTER')
    imgui.SameLine()
    imgui.TextColored(P.text, kills.current_name or '?')
    imgui.TextColored(P.text2, ('Kills   today %d   session %d   all time %d'):format(t.kills or 0, sess.kills or 0, totals.kills or 0))
    imgui.TextColored(P.text2, ('Claimed today %d   session %d   all time %d'):format(t.claimed or 0, sess.claimed or 0, totals.claimed or 0))
    imgui.TextColored(P.text2, ('NMs     today %d   session %d   all time %d'):format(t.nm or 0, sess.nm or 0, totals.nm or 0))
    if kills.log_err then
        imgui.TextColored(P.rose, 'Log: ' .. tostring(kills.log_err))
    elseif kills.log_ok then
        imgui.TextColored(P.dim, 'Log: reading server/log/kill_log.jsonl')
    else
        imgui.TextColored(P.dim, 'Log: waiting...')
    end

    imgui.Separator()
    imgui.TextColored(P.accent2, 'TOP ZONES')
    local zones = kills.top_zones(6)
    if #zones == 0 then imgui.TextColored(P.dim, '  (no kills yet)') end
    for _, row in ipairs(zones) do
        imgui.Text(('  %-22s %d  (%d NM)'):format(kills.zone_name(row.zone), row.kills, row.nm or 0))
    end

    imgui.Separator()
    imgui.TextColored(P.accent2, 'TOP MONSTERS')
    local mobs = kills.top_mobs(8)
    if #mobs == 0 then imgui.TextColored(P.dim, '  (no kills yet)') end
    for _, row in ipairs(mobs) do
        imgui.Text(('  %-24s %d  %s'):format(kills.mob_name(row.name), row.kills, kills.zone_name(row.zone)))
    end

    imgui.Separator()
    imgui.TextColored(P.accent2, 'RECENT KILLS (THIS SESSION)')
    if #kills.recent == 0 then imgui.TextColored(P.dim, '  (none)') end
    local shown = math.min(#kills.recent, 10)
    for i = 1, shown do
        local r = kills.recent[i]
        local ts = r.t and os.date('%H:%M', r.t) or '--:--'
        imgui.Text(('  %s  %-24s %s%s'):format(ts, kills.mob_name(r.mob), kills.zone_name(r.zone), r.nm and '  NM' or ''))
    end

    imgui.Separator()
    if UI.reset_armed then
        imgui.PushStyleColor(21, T.rgba(P.rose, 0.22))
        imgui.PushStyleColor(22, T.rgba(P.rose, 0.34))
        imgui.PushStyleColor(23, T.rgba(P.rose, 0.45))
        imgui.PushStyleColor(0, T.rgba(P.rose))
        if imgui.Button('Click again to reset ALL counts') then
            kills.reset()
            UI.reset_armed = false
        end
        imgui.PopStyleColor(4)
    else
        if imgui.Button('Reset counts') then UI.reset_armed = true end
    end
    imgui.SameLine()
    if imgui.Button('Cancel##kc_reset_cancel') then UI.reset_armed = false end
end

local function draw_regime_tab(ctx)
    local r = ctx.regime
    imgui.TextColored(P.accent2, 'TRAINING REGIME')
    if not r.is_active() then
        imgui.TextColored(P.dim, 'No active FoV / GoV training regime.')
        imgui.TextColored(P.dim, 'Read a Field Manual or Grounds Tome page to start tracking.')
        return
    end
    if r.complete then imgui.TextColored(P.green, 'Training regime COMPLETE!') end
    if r.area then imgui.TextColored(P.text, 'Area: ' .. tostring(r.area)) end
    if r.level_range then imgui.TextColored(P.text2, 'Level range: ' .. tostring(r.level_range)) end
    imgui.Separator()
    if #r.enemies == 0 then
        if r.last_progress then
            imgui.TextColored(P.text, ('Defeated targets: %d / %d'):format(r.last_progress.current or 0, r.last_progress.total or 0))
            T.bar(r.last_progress.total > 0 and (r.last_progress.current / r.last_progress.total) or 0, S(8))
        else
            imgui.TextColored(P.dim, "Waiting for the page's enemy list...")
        end
        return
    end
    for _, e in ipairs(r.enemies) do
        local frac = (e.total and e.total > 0) and ((e.killed or 0) / e.total) or 0
        imgui.TextColored(P.text, ('%s   %d / %d'):format(e.name, e.killed or 0, e.total or 0))
        T.bar(frac, S(8))
    end
end

local function pin_button(id, pinned)
    local fa = T.kit.fa or T.fa
    local icon = (fa and fa('pin')) or (pinned and '@' or '+')
    local font = (T.fonts and T.fonts.icons) or imgui.GetFont()
    imgui.PushStyleColor(0, T.rgba(pinned and P.accent2 or P.dim))
    imgui.PushFont(font, S(12))
    local clicked = imgui.Button(icon .. '##kc_pin_' .. tostring(id), { S(24), S(22) })
    imgui.PopFont()
    imgui.PopStyleColor(1)
    return clicked
end

local function roe_pin_state(ctx, o)
    local cfg = cfg_of(ctx)
    local roe = ctx.roe
    if roe.is_challenge and roe.is_challenge(o.id) then
        return cfg.widget.challenge ~= false
    end
    if roe.is_ws and roe.is_ws(o.id) then
        return cfg.widget.ws ~= false
    end
    local hidden = cfg.roe_hidden or {}
    return not hidden[tostring(o.id)] and not hidden[o.id]
end

local function toggle_roe_pin(ctx, o)
    local cfg = cfg_of(ctx)
    local roe = ctx.roe
    if roe.is_challenge and roe.is_challenge(o.id) then
        cfg.widget.challenge = not (cfg.widget.challenge ~= false)
    elseif roe.is_ws and roe.is_ws(o.id) then
        cfg.widget.ws = not (cfg.widget.ws ~= false)
    else
        cfg.roe_hidden = cfg.roe_hidden or {}
        local k = tostring(o.id)
        local is_hidden = cfg.roe_hidden[k] or cfg.roe_hidden[o.id]
        cfg.roe_hidden[k] = nil
        cfg.roe_hidden[o.id] = nil
        if not is_hidden then cfg.roe_hidden[k] = true end
    end
    save_config(ctx)
end

local function draw_roe_tab(ctx)
    local roe = ctx.roe
    imgui.TextColored(P.accent2, 'RECORDS OF EMINENCE')
    if #roe.active == 0 then
        imgui.TextColored(P.dim, 'No active Records of Eminence objectives.')
        imgui.TextColored(P.dim, 'Waiting for the Eminence Update packet (0x111).')
        return
    end
    imgui.TextColored(P.text2, ('Active objectives: %d'):format(#roe.active))
    imgui.TextColored(P.dim, 'Pin an entry to show it in the on-screen widget; unpin to hide it.')
    imgui.Separator()
    for _, o in ipairs(roe.active) do
        local name, target = roe.info(o.id)
        local done = roe.is_done(o.id)
        local p = o.p or 0
        local suffix = target > 0 and (' / ' .. target) or ''
        local colour = done and P.green or P.text
        if pin_button('roe_' .. tostring(o.id), roe_pin_state(ctx, o)) then
            toggle_roe_pin(ctx, o)
        end
        imgui.SameLine(0, S(6))
        imgui.TextColored(colour, ('%s%s   %d%s'):format(name, done and ' [done]' or '', p, suffix))
        if target > 0 then
            T.bar(math.min(1, p / target), S(6))
        end
    end
end

local function draw_hunt_tab(ctx)
    local h = ctx.hunt
    local status
    if h.active and h.target_ready then
        status = 'target defeated - turn in at the Hunt Registry'
    elseif h.active then
        status = 'hunt accepted'
    else
        status = 'no hunt active'
    end
    imgui.TextColored(P.accent2, 'HUNT REGISTRY')
    imgui.TextColored(h.active and (h.target_ready and P.green or P.accent2) or P.dim, 'Status: ' .. status)
    if h.target then
        imgui.TextColored(P.text, 'Target: ' .. ctx.kills.mob_name(h.target))
    elseif h.last_target then
        imgui.TextColored(P.text2, 'Last target: ' .. ctx.kills.mob_name(h.last_target))
    end
    imgui.TextColored(P.text2, ('Hunts recorded this session: %d'):format(h.recorded or 0))
    imgui.Separator()
    imgui.TextColored(P.dim, 'Hunt acceptance and completion are read from the chat log;')
    imgui.TextColored(P.dim, 'the target is matched from the kill ledger when the target falls.')
end

-- The frameless /vana-style frame: shadow, page, dark side-coloured title line with the icon, name, subtitle and X,
-- a hairline, then a scrolling body child holding the ordinary controls in the same palette.
local function draw_frame(ctx)
    local x, y = imgui.GetWindowPos()
    local ww, wh = imgui.GetWindowWidth(), imgui.GetWindowHeight()
    local dl = imgui.GetWindowDrawList()
    local r = S(6)
    local fonts = T.fonts or kit.fonts or {}
    local text_font = fonts.text or imgui.GetFont()
    local title_font = fonts.bold_italic or fonts.semi or text_font

    T.fill(dl, x - 1, y, ww + 2, wh + 2, '#000000', r + 1, 0, 0.35)
    T.fill(dl, x, y, ww, wh, P.bg, r)
    T.fill(dl, x, y, ww, S(TITLE_H), P.side, r, T.CORNERS.top)
    T.fill(dl, x, y + S(TITLE_H) - 1, ww, 1, P.line)
    T.outline(dl, x, y, ww, wh, P.border, r)

    -- small geometric mark instead of a font icon, so the title works regardless of the icon font
    T.fill(dl, x + S(16), y + S(13), S(18), S(18), P.accent_bg, S(4))
    T.fill(dl, x + S(21), y + S(17), S(3), S(7), P.accent, S(1.5))
    T.fill(dl, x + S(26), y + S(19), S(3), S(5), P.accent2, S(1.5))

    local title_x = x + S(42)
    local title_size = S((kit.BODY or 15) + 3)
    kit.text_mid(dl, title_x, y + S(21), 'KILLCOUNT', P.text, title_font, title_size)

    -- the title line (left of the buttons) drags the window
    local _, _, drag_active = kit.hit('##kc_drag', x, y, math.max(1, ww - S(70)), S(TITLE_H))
    if drag_active then
        local mx, my = imgui.GetMousePos()
        drag_grab = drag_grab or { mx - x, my - y }
        imgui.SetWindowPos({ mx - drag_grab[1], my - drag_grab[2] }, 0)
    else
        drag_grab = nil
    end

    -- title-bar buttons, right to left: close and minimize-to-widget
    local title_y = y + S(11)
    local close_bx = x + ww - S(32)
    local min_bx = close_bx - S(26)
    local close_hovered, close_clicked = kit.hit('##kc_close', close_bx, title_y, S(22), S(22))
    if close_hovered then T.fill(dl, close_bx, title_y, S(22), S(22), P.hover, S(4)) end
    local cx, cy = close_bx + S(11), title_y + S(11)
    local xcol = close_hovered and P.rose or P.dim
    dl:AddLine({ cx - S(4), cy - S(4) }, { cx + S(4), cy + S(4) }, kit.u32(xcol), math.max(1, S(1.4)))
    dl:AddLine({ cx - S(4), cy + S(4) }, { cx + S(4), cy - S(4) }, kit.u32(xcol), math.max(1, S(1.4)))

    local min_hovered, min_clicked = kit.hit('##kc_min', min_bx, title_y, S(22), S(22))
    if min_hovered then T.fill(dl, min_bx, title_y, S(22), S(22), P.hover, S(4)) end
    local mcx, mcy = min_bx + S(11), title_y + S(11)
    local mcol = min_hovered and P.accent2 or P.dim
    dl:AddLine({ mcx - S(5), mcy }, { mcx + S(5), mcy }, kit.u32(mcol), math.max(1, S(1.6)))
    if min_clicked then
        UI.set_minimized(true)
        return
    end
    if close_clicked then
        UI.set_visible(false)
        return
    end

    local lx, ly = x + S(16), y + S(TITLE_H) + S(2)
    local bw, bh = ww - S(32), wh - S(TITLE_H) - S(16)
    imgui.SetCursorScreenPos({ lx, ly })
    if imgui.BeginChild('##kc_body', { bw, bh }, 0, T.NO_NAV) then
        imgui.PushFont(text_font, S(kit.BODY or 15))
        local cfg = cfg_of(ctx)
        tab_button(ctx, 1, 'Lists')
        tab_button(ctx, 2, 'Widgets')
        tab_button(ctx, 3, 'Settings')
        imgui.NewLine()
        local tab = tonumber(cfg.tab) or 1
        if tab < 1 or tab > 3 then tab = 1 end
        if tab == 2 then
            draw_widgets_tab(ctx)
        elseif tab == 3 then
            draw_settings_tab(ctx)
        else
            list_tab_button(ctx, 1, 'Kills')
            list_tab_button(ctx, 2, 'FoV / GoV')
            list_tab_button(ctx, 3, 'RoE')
            list_tab_button(ctx, 4, 'Hunt')
            imgui.NewLine()
            local list_tab = tonumber(cfg.list_tab) or 1
            if list_tab == 2 then draw_regime_tab(ctx)
            elseif list_tab == 3 then draw_roe_tab(ctx)
            elseif list_tab == 4 then draw_hunt_tab(ctx)
            else draw_kills_tab(ctx) end
        end
        imgui.PopFont()
    end
    imgui.EndChild()
    draw_resize_corner(dl, x, y, ww, wh)
end

function UI.toggle_main()
    if UI.ctx then
        local c = UI.ctx.config.data
        c.main_open = not c.main_open
        if c.main_open then c.minimized = false end
        UI.open[1] = c.main_open
        save_config(UI.ctx)
    end
end

function UI.set_visible(show)
    if UI.ctx then
        local c = UI.ctx.config.data
        c.main_open = show and true or false
        if c.main_open then c.minimized = false end
        UI.open[1] = c.main_open
        save_config(UI.ctx)
    end
end

function UI.set_minimized(min)
    if UI.ctx then
        local c = UI.ctx.config.data
        c.minimized = min and true or false
        if c.minimized then
            c.main_open = false
            c.hud = true -- the compact widget is the minimized form
        end
        UI.open[1] = c.main_open == true
        save_config(UI.ctx)
    end
end

function UI.open_main()
    if UI.ctx then
        local c = UI.ctx.config.data
        c.minimized = false
        c.main_open = true
        UI.open[1] = true
        save_config(UI.ctx)
    end
end

function UI.toggle_hud()
    if UI.ctx then
        local c = UI.ctx.config.data
        c.hud = not c.hud
        save_config(UI.ctx)
    end
end

function UI.draw_main(ctx)
    UI.ctx = ctx
    if not imgui then return end
    if not T.ensure() then return end
    local cfg = ctx.config.data
    UI.open[1] = cfg.main_open == true
    if UI.open[1] then
        local flags = been_resized(kit.WINDOW_FLAGS or (1 + 2 + 8 + 16 + 32 + 128 + T.NO_NAV))
        imgui.SetNextWindowSizeConstraints({ S(520), S(420) }, { S(1200), S(940) })
        if pending_size ~= nil then
            imgui.SetNextWindowSize(pending_size, 0)
            pending_size = nil
        else
            imgui.SetNextWindowSize({ S(680), S(620) }, 4)
        end
        T.push({ 0, 0 }, P.bg)
        if imgui.Begin('KillCount###killcount', UI.open, flags) then
            draw_frame(ctx)
        end
        imgui.End()
        T.pop()
    end
    local now_open = UI.open[1] == true
    if now_open ~= (cfg.main_open == true) then
        cfg.main_open = now_open
        save_config(ctx)
    end
end

local function hud_shadow_text(dl, x, y, str, color, font, size)
    local sh = math.max(1, S(1.5))
    kit.text(dl, x + sh, y + sh, str, '#000000', font, size, 0.88)
    kit.text(dl, x, y, str, color, font, size, 1)
end

local function hud_entries(ctx, cfg)
    local entries = {}
    local kills = ctx.kills
    local t = kills.today()
    local d = kills.data()
    local totals = d and d.totals or {}
    local sess = kills.session
    local w = cfg.widget or {}
    local title_color = cfg.hud_color_title or P.accent2
    local muted_color = cfg.hud_color_muted or P.dim
    local current_section = nil
    local kills_section = false
    local function section(key, title)
        if current_section == key then return end
        current_section = key
        entries[#entries + 1] = { header = true, title = title, group = key }
    end
    local function add(title, body, progress, unpin, roe_id, color)
        entries[#entries + 1] = { title = title, body = body, progress = progress,
            unpin = unpin, roe_id = roe_id, color = color }
    end
    local roe = ctx.roe

    local function do_widget(key)
        if key == 'challenge' then
            if not w.challenge then return end
            section('challenge', 'ROE CHALLENGE')
            local list = roe.challenge_active and roe.challenge_active() or {}
            if #list == 0 then
                add('NONE', 'none', nil, 'challenge', nil, muted_color)
            else
                for _, o in ipairs(list) do
                    local name, target = roe.info(o.id)
                    local progress = target > 0 and { p = o.p or 0, total = target } or nil
                    add(tostring(name):upper(), nil, progress, 'challenge', nil, title_color)
                end
            end
        elseif key == 'roe' then
            if not w.roe then return end
            section('roe', 'ROE')
            local kill_only = cfg.roe_kill_only ~= false
            local list = (roe.hud_active and roe.hud_active(kill_only))
                or (kill_only and (roe.kill_active and roe.kill_active() or {}) or roe.active)
            local hidden = cfg.roe_hidden or {}
            local shown = 0
            for _, o in ipairs(list) do
                local k = tostring(o.id)
                local is_challenge = roe.is_challenge and roe.is_challenge(o.id)
                local is_ws = roe.is_ws and roe.is_ws(o.id)
                if not is_challenge and not is_ws and not hidden[k] and not hidden[o.id] then
                    local name, target = roe.info(o.id)
                    local progress = target > 0 and { p = o.p or 0, total = target } or nil
                    add(tostring(name):upper(), nil, progress, 'roe', o.id, title_color)
                    shown = shown + 1
                end
            end
            if shown == 0 then
                add('NONE', kill_only and 'no matching objectives' or 'none', nil, 'roe', nil, muted_color)
            end
        elseif key == 'ws' then
            if not w.ws then return end
            section('ws', 'WS QUESTS')
            local list = roe.ws_active and roe.ws_active() or {}
            if #list == 0 then
                add('NONE', 'none', nil, 'ws', nil, muted_color)
            else
                for _, o in ipairs(list) do
                    local name, target = roe.info(o.id)
                    local progress = target > 0 and { p = o.p or 0, total = target } or nil
                    add(tostring(name):upper(), nil, progress, 'ws', nil, title_color)
                end
            end
        elseif key == 'magian' then
            if not w.magian then return end
            section('magian', 'MAGIAN')
            local m = ctx.magian
            local list = (m and m.active) or {}
            if #list == 0 then
                add('NONE', 'none', nil, 'magian', nil, muted_color)
            else
                for _, o in ipairs(list) do
                    local name, target = m.info(o.id)
                    local progress = target > 0 and { p = o.p or 0, total = target } or nil
                    add(tostring(name):upper(), nil, progress, 'magian', nil, title_color)
                end
            end
        elseif key == 'quests' then
            if not w.quests then return end
            section('quests', 'QUESTS')
            add('COMING SOON', 'not tracked yet', nil, 'quests', nil, muted_color)
        elseif key == 'endgame' then
            if not w.endgame then return end
            section('endgame', 'ENDGAME')
            add('COMING SOON', 'not tracked yet', nil, 'endgame', nil, muted_color)
        elseif key == 'custom' then
            if not w.custom then return end
            section('custom', 'CUSTOM')
            add('COMING SOON', 'not tracked yet', nil, 'custom', nil, muted_color)
        elseif key == 'regime' then
            if not w.regime then return end
            section('regime', 'FOV / GOV')
            local r = ctx.regime
            if r.is_active() then
                add('REGIME', ('%s%s'):format(r.area or 'active', r.complete and ' · COMPLETE' or ''), nil, 'regime')
                if #r.enemies == 0 and r.last_progress then
                    add('TARGETS', nil, { p = r.last_progress.current or 0, total = r.last_progress.total or 0 }, 'regime')
                else
                    for i, e in ipairs(r.enemies) do
                        if i > 4 then break end
                        add(tostring(e.name), nil, { p = e.killed or 0, total = e.total or 0 }, 'regime')
                    end
                end
            else
                add('NONE', 'none', nil, 'regime', nil, muted_color)
            end
        elseif key == 'hunt' then
            if not w.hunt then return end
            section('hunt', 'HUNT')
            local h = ctx.hunt
            if h.active and h.target_ready then
                add('TURN IN', kills.mob_name(h.target or ''), nil, 'hunt', nil, title_color)
            elseif h.active then
                add('ACTIVE', h.target and kills.mob_name(h.target) or 'accepted', nil, 'hunt')
            else
                add('NONE', 'none', nil, 'hunt', nil, muted_color)
            end
        elseif key == 'session' or key == 'today' or key == 'total' or key == 'zone'
            or key == 'last' or key == 'nm' then
            if not w[key] then return end
            local e = nil
            if key == 'session' then
                e = { title = 'SESSION', body = ('%d kills%s'):format(sess.kills or 0, (sess.nm or 0) > 0 and (' (%d NM)'):format(sess.nm) or ''), unpin = 'session' }
            elseif key == 'today' then
                e = { title = 'TODAY', body = ('%d kills%s'):format(t.kills or 0, (t.nm or 0) > 0 and (' (%d NM)'):format(t.nm) or ''), unpin = 'today' }
            elseif key == 'total' then
                e = { title = 'ALL TIME', body = ('%d kills'):format(totals.kills or 0), unpin = 'total' }
            elseif key == 'zone' then
                local zone = kills.current_zone()
                e = { title = 'ZONE', body = ('%s · today %d · total %d'):format(kills.zone_name(zone), kills.zone_today(zone), kills.zone_total(zone)), unpin = 'zone' }
            elseif key == 'last' then
                local last = kills.last()
                if last then
                    e = { title = 'LAST KILL', body = ('%s%s'):format(kills.mob_name(last.mob), last.nm and ' [NM]' or ''), unpin = 'last' }
                end
            elseif key == 'nm' then
                e = { title = 'NM KILLS', body = ('today %d · session %d'):format(t.nm or 0, sess.nm or 0), unpin = 'nm' }
            end
            if e then
                if not kills_section then
                    section('kills', 'KILLS')
                    kills_section = true
                end
                entries[#entries + 1] = e
            end
        end
    end

    local order = cfg.widget_order
    if type(order) ~= 'table' or #order == 0 then order = WIDGET_ORDER_DEFAULT end
    for _, key in ipairs(order) do do_widget(key) end
    return entries
end

function UI.draw_hud(ctx)
    if not imgui then return end
    if not T.ensure() then return end
    local cfg = ctx.config.data
    local io = imgui.GetIO and imgui.GetIO() or nil
    local minimized = cfg.minimized == true
    if not cfg.hud and not minimized then return end
    local entries = hud_entries(ctx, cfg)
    if #entries == 0 and not minimized then return end

    local fonts = T.fonts or kit.fonts or {}
    local f_title = fonts.semi or fonts.text or imgui.GetFont()
    local f_body = fonts.text or imgui.GetFont()
    local base_font = math.max(8, tonumber(cfg.hud_font_size) or 15)
    -- kit.text/measure apply VanaCore's scale themselves; pass unscaled point sizes.
    local title_size = base_font
    local body_size = math.max(8, base_font - 2)
    local head_size = math.max(8, base_font - 3)
    local title_color = cfg.hud_color_title or P.accent2
    local body_color = cfg.hud_color_body or P.text
    local muted_color = cfg.hud_color_muted or P.dim
    local bar_color = cfg.hud_color_bar or P.cyan
    local bar_track = cfg.hud_color_bar_track or '#000000'
    local bg_alpha = math.max(0, math.min(1, (tonumber(cfg.hud_bg_alpha) or 0) / 100))
    local v_gap = S(math.max(0, tonumber(cfg.hud_spacing) or 12))  
    local btn = S(18)
    local pad = S(8)
    local gap = S(8)

    local heading = 'KILLCOUNT --'
    local _, heading_h = kit.measure(heading, f_title, head_size)
    heading_h = math.max(S(math.max(14, base_font)), heading_h or S(math.max(14, base_font)))

    local rows = {}
    local content_w = S(220)
    for _, e in ipairs(entries) do
        if e.header then
            local hw, hh = kit.measure(e.title, f_title, head_size)
            local h = math.max(S(12), hh or head_size) + S(4)
            local w = (hw or 0) + S(8)
            rows[#rows + 1] = { e = e, header = true, tw = hw or 0, h = h, w = w }
            if w > content_w then content_w = w end
        else
            local tw, th = kit.measure(e.title, f_title, title_size)
            local bw, bh, pw, ph = 0, 0, 0, 0
            if e.body then bw, bh = kit.measure(e.body, f_body, body_size) end
            if e.progress then
                pw, ph = kit.measure(('%d / %d'):format(e.progress.p or 0, e.progress.total or 0), f_body, body_size)
            end
            local title_h = math.max(btn, th or title_size)
            local h = title_h
            if e.progress then h = h + S(2) + S(5) + S(2) + (ph or body_size) end
            if e.body then h = h + S(2) + (bh or body_size) end
            local w = math.max(tw or 0, bw or 0, pw or 0) + btn + gap
            rows[#rows + 1] = { e = e, tw = tw or 0, bw = bw or 0, pw = pw or 0, ph = ph or body_size,
                h = h, w = w, title_h = title_h }
            if w > content_w then content_w = w end
        end
    end
    local settings_text = 'Settings'
    local settings_w = (select(1, kit.measure(settings_text, f_body, body_size)) or S(60)) + S(20)
    if settings_w > content_w then content_w = settings_w end

    local auto_w = content_w + pad * 2 + S(40)
    local auto_h = pad + heading_h + v_gap
    for _, r in ipairs(rows) do
        auto_h = auto_h + r.h + v_gap
    end
    auto_h = auto_h + S(2) + S(22) + pad
    local win_w = math.max(auto_w, tonumber(cfg.hud_w) or 0)
    local stored_h = tonumber(cfg.hud_h) or 0
    local win_h = stored_h > 0 and math.max(S(120), stored_h) or math.min(auto_h, S(520))

    local sw = 1920
    local ok, screen_w = pcall(vana.ui.screen)
    if ok and screen_w and screen_w > 0 then sw = screen_w end
    local dw, dh, k = sw, 1080, 1
    if kit.display ~= nil then
        local okd, d_w, d_h, d_k = pcall(kit.display, sw, 1080)
        if okd then
            dw = (d_w and d_w > 0) and d_w or sw
            dh = (d_h and d_h > 0) and d_h or 1080
            k = (d_k and d_k > 0) and d_k or 1
        end
    end
    local align_right = cfg.hud_align ~= 'left'
    local pos_x = (tonumber(cfg.hud_x) or 0) > 0 and cfg.hud_x
        or (align_right and (dw - (win_w + S(16)) * k) or (S(24) * k))
    local pos_y = (tonumber(cfg.hud_y) or 0) > 0 and cfg.hud_y or (S(120) * k)
    local keep = { true }
    imgui.SetNextWindowPos({ pos_x, pos_y }, 1)
    imgui.SetNextWindowSize({ win_w, win_h }, 1)
    imgui.SetNextWindowBgAlpha(0)
    T.push({ 0, 0 }, P.bg)
    local flags = 1 + 2 + 4 + 8 + 16 + 32 + 128 + 256 + T.NO_NAV
    if imgui.Begin('KillCount Widget###killcount_hud', keep, flags) then
        local x, y = imgui.GetWindowPos()
        local dl = imgui.GetWindowDrawList()
        imgui.Dummy({ win_w, win_h }) -- reserve the window rect for the draw-list content
        if bg_alpha > 0 then
            T.fill(dl, x - 1, y, win_w + 2, win_h + 2, '#000000', S(7), 0, 0.25 * bg_alpha)
            T.fill(dl, x, y, win_w, win_h, P.bg, S(6), 0, bg_alpha)
            T.outline(dl, x, y, win_w, win_h, '#FFFFFF', S(6), 0, 1, math.min(1, bg_alpha * 0.45))
        end

        local left = x + pad
        local right_edge = x + win_w - pad
        local text_left = align_right and left or (left + btn + gap)
        local text_right = align_right and (right_edge - btn - gap) or right_edge
        local bar_w = math.max(S(40), text_right - text_left)

        local settings_h = S(22)
        local view_top = y + pad + heading_h + v_gap
        local view_bottom = y + win_h - pad - settings_h - S(6)
        local view_h = math.max(1, view_bottom - view_top)
        local rows_h = 0
        for i, r in ipairs(rows) do
            rows_h = rows_h + r.h
            if i < #rows then rows_h = rows_h + v_gap end
        end
        local max_scroll = math.max(0, rows_h - view_h)
        hud_scroll = math.max(0, math.min(max_scroll, hud_scroll))
        local wheel = io ~= nil and (io.MouseWheel or 0) or 0
        if max_scroll > 0 and wheel ~= 0 and kit.over(x, view_top, win_w, view_h) then
            hud_scroll = math.max(0, math.min(max_scroll, hud_scroll - wheel * S(36)))
        end

        local cy = y + pad
        local hw = kit.measure(heading, f_title, head_size) or S(90)
        local hx = align_right and (right_edge - hw) or left
        hud_shadow_text(dl, hx, cy, heading, muted_color, f_title, head_size)
        local any_button_hovered = false

        local clip = dl.PushClipRect ~= nil
        if clip then dl:PushClipRect({ x, view_top }, { x + win_w, view_bottom }, true) end
        cy = view_top - hud_scroll
        for ri, r in ipairs(rows) do
            local e = r.e
            if r.header then
                local hx = align_right and (text_right - r.tw) or text_left
                hud_shadow_text(dl, hx, cy, e.title, muted_color, f_title, head_size)
                T.fill(dl, text_left, cy + r.h - S(2), math.max(S(20), text_right - text_left), S(1), muted_color, S(0.5), 0, 0.35)
            else
            local bx = align_right and (right_edge - btn) or left
            local by = cy + math.floor((r.title_h - btn) / 2)
            local hovered, clicked = false, false
            if by >= view_top and by + btn <= view_bottom then
                hovered, clicked = kit.hit('##kc_unpin_' .. tostring(ri) .. '_' .. tostring(e.unpin), bx, by, btn, btn)
            end
            if hovered then any_button_hovered = true end
            T.fill(dl, bx, by, btn, btn, '#FFFFFF', S(3), 0, hovered and 0.14 or 0.06)
            T.outline(dl, bx, by, btn, btn, hovered and P.accent or '#FFFFFF', S(3), 0, 1, hovered and 0.9 or 0.18)
            kit.icon_centred(dl, bx + btn / 2, by + btn / 2, 'pin', hovered and P.accent2 or P.text, 10)
            if clicked then
                if e.unpin == 'roe' and e.roe_id ~= nil then
                    cfg.roe_hidden = cfg.roe_hidden or {}
                    cfg.roe_hidden[tostring(e.roe_id)] = true
                elseif e.unpin then
                    cfg.widget[e.unpin] = false
                end
                save_config(ctx)
            end

            local tx = align_right and (text_right - r.tw) or text_left
            hud_shadow_text(dl, tx, cy, e.title, e.color or title_color, f_title, title_size)

            local row_y = cy + r.title_h + S(2)
            if e.progress then
                local p = math.max(0, math.min(1, (e.progress.p or 0) / math.max(1, e.progress.total or 0)))
                T.fill(dl, text_left, row_y + S(1), bar_w, S(5), '#000000', S(3), 0, 0.55)
                T.fill(dl, text_left, row_y, bar_w, S(5), bar_track, S(3), 0, 0.75)
                if p > 0 then
                    T.fill(dl, text_left, row_y, math.max(S(5), bar_w * p), S(5), bar_color, S(3))
                end
                T.outline(dl, text_left, row_y, bar_w, S(5), '#FFFFFF', S(3), 0, 1, 0.15)
                local ptext = ('%d / %d'):format(e.progress.p or 0, e.progress.total or 0)
                local ptx = align_right and (text_right - r.pw) or text_left
                hud_shadow_text(dl, ptx, row_y + S(5) + S(2), ptext, muted_color, f_body, body_size)
                row_y = row_y + S(5) + S(2) + r.ph
            end
            if e.body then
                local btx = align_right and (text_right - r.bw) or text_left
                hud_shadow_text(dl, btx, row_y, e.body, body_color, f_body, body_size)
            end
            end
            cy = cy + r.h + v_gap
        end
        if clip then dl:PopClipRect() end
        if max_scroll > 0 then
            local track_x = align_right and (x + S(2)) or (x + win_w - S(5))
            local track_w = S(3)
            T.fill(dl, track_x, view_top, track_w, view_h, '#FFFFFF', S(2), 0, 0.10)
            local thumb_h = math.max(S(22), view_h * (view_h / math.max(1, rows_h)))
            local thumb_y = view_top + (view_h - thumb_h) * (hud_scroll / max_scroll)
            T.fill(dl, track_x, thumb_y, track_w, thumb_h, title_color, S(2), 0, 0.75)
        end

        local sx = left
        local sy = y + win_h - pad - S(22)
        local shov, sclick = kit.hit('##kc_hud_settings', sx, sy, settings_w, S(22))
        if shov then any_button_hovered = true end
        T.fill(dl, sx, sy, settings_w, S(22), '#FFFFFF', S(3), 0, shov and 0.12 or 0.05)
        T.outline(dl, sx, sy, settings_w, S(22), shov and P.accent or '#FFFFFF', S(3), 0, 1, shov and 0.9 or 0.15)
        local stw = select(1, kit.measure(settings_text, f_body, body_size)) or S(60)
        local stx = sx + (settings_w - stw) / 2
        hud_shadow_text(dl, stx, sy + S(4), settings_text, muted_color, f_body, body_size)
        if sclick then
            UI.open_main()
        end

        -- resize grip, bottom right
        local grip = S(16)
        local ghover, _, gactive = kit.hit('##kc_hud_resize', x + win_w - grip, y + win_h - grip, grip, grip)
        if ghover or gactive then imgui.SetMouseCursor(6) end
        local gcol = kit.u32((ghover or gactive) and P.accent or P.dim)
        local gr, gb = x + win_w - S(5), y + win_h - S(5)
        for _, k in ipairs({ 4, 8, 12 }) do
            dl:AddLine({ gr - S(k), gb }, { gr, gb - S(k) }, gcol, math.max(1, S(1.25)))
        end
        if gactive then
            local mx, my = imgui.GetMousePos()
            hud_resize = hud_resize or { grab = { mx - (x + win_w), my - (y + win_h) } }
            if (tonumber(cfg.hud_x) or 0) <= 0 then cfg.hud_x = math.floor(x) end
            if (tonumber(cfg.hud_y) or 0) <= 0 then cfg.hud_y = math.floor(y) end
            cfg.hud_w = math.max(auto_w, math.floor((mx - hud_resize.grab[1] - x) / k))
            cfg.hud_h = math.max(S(120), math.floor((my - hud_resize.grab[2] - y) / k))
        elseif hud_resize ~= nil then
            hud_resize = nil
            save_config(ctx)
        end
        if ghover or gactive then any_button_hovered = true end

        -- Shift-drag anywhere on the overlay to move it (buttons still win their clicks).
        local shift = io ~= nil and io.KeyShift == true
        if hud_drag == nil and shift and not any_button_hovered and not gactive
            and kit.over(x, y, win_w, win_h) and imgui.IsMouseClicked(0) then
            local mx, my = imgui.GetMousePos()
            hud_drag = { grab = { mx - x, my - y } }
        end
        if hud_drag ~= nil then
            local mx, my = imgui.GetMousePos()
            if mx ~= nil and imgui.IsMouseDown(0) then
                cfg.hud_x = math.floor(mx - hud_drag.grab[1])
                cfg.hud_y = math.floor(my - hud_drag.grab[2])
                imgui.SetWindowPos({ cfg.hud_x, cfg.hud_y }, 1)
            else
                hud_drag = nil
                save_config(ctx)
            end
        end
    end
    imgui.End()
    T.pop()
end

return UI
