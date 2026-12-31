-- KillCount: main window and the selectable on-screen widget.

local UI = {
    open = { true },
    reset_armed = false,
}

local imgui = vana.imgui

local WIDGET_DEFS = {
    { key = 'session', label = 'Session kills' },
    { key = 'today',   label = "Today's kills" },
    { key = 'total',   label = 'All-time total' },
    { key = 'zone',    label = 'Current zone' },
    { key = 'last',    label = 'Last kill' },
    { key = 'nm',      label = 'NM kills' },
    { key = 'regime',  label = 'FoV / GoV regime' },
    { key = 'roe',     label = 'RoE progress' },
    { key = 'hunt',    label = 'Hunt Registry' },
}

local function cfg_of(ctx) return ctx.config.data end

local function save_config(ctx)
    pcall(function() ctx.config:save() end)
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
    local text = (cfg.tab == idx and '> ' or '') .. label .. '##kc_tab_' .. idx
    if imgui.Button(text) then
        cfg.tab = idx
        UI.reset_armed = false
        save_config(ctx)
    end
    imgui.SameLine()
end

local function draw_widget_chooser(ctx)
    local cfg = cfg_of(ctx)
    imgui.Separator()
    imgui.Text('On-screen widget')
    local hv = { cfg.hud == true }
    if imgui.Checkbox('Show on-screen widget##kc_hud_on', hv) then
        cfg.hud = hv[1] == true
        save_config(ctx)
    end
    imgui.Text('Display:')
    for i, def in ipairs(WIDGET_DEFS) do
        checkbox_widget(ctx, def.key, def.label)
        if i % 3 ~= 0 and i ~= #WIDGET_DEFS then imgui.SameLine(180) end
    end
    imgui.Separator()
end

local function draw_kills_tab(ctx)
    local kills = ctx.kills
    local d = kills.data()
    if not d then
        imgui.Text('Waiting for a character...')
        return
    end
    local t = kills.today()
    local totals = d.totals or {}
    local sess = kills.session
    imgui.Text(('Character: %s'):format(kills.current_name or '?'))
    imgui.Text(('Kills   today %d   session %d   all time %d'):format(t.kills or 0, sess.kills or 0, totals.kills or 0))
    imgui.Text(('Claimed today %d   session %d   all time %d'):format(t.claimed or 0, sess.claimed or 0, totals.claimed or 0))
    imgui.Text(('NMs     today %d   session %d   all time %d'):format(t.nm or 0, sess.nm or 0, totals.nm or 0))
    if kills.log_err then
        imgui.Text('Log: ' .. tostring(kills.log_err))
    elseif kills.log_ok then
        imgui.Text('Log: reading server/log/kill_log.jsonl')
    else
        imgui.Text('Log: waiting...')
    end

    imgui.Separator()
    imgui.Text('Top zones')
    local zones = kills.top_zones(6)
    if #zones == 0 then imgui.Text('  (no kills yet)') end
    for _, row in ipairs(zones) do
        imgui.Text(('  %-22s %d  (%d NM)'):format(kills.zone_name(row.zone), row.kills, row.nm or 0))
    end

    imgui.Separator()
    imgui.Text('Top monsters')
    local mobs = kills.top_mobs(8)
    if #mobs == 0 then imgui.Text('  (no kills yet)') end
    for _, row in ipairs(mobs) do
        imgui.Text(('  %-24s %d  %s'):format(kills.mob_name(row.name), row.kills, kills.zone_name(row.zone)))
    end

    imgui.Separator()
    imgui.Text('Recent kills (this session)')
    if #kills.recent == 0 then imgui.Text('  (none)') end
    local shown = math.min(#kills.recent, 10)
    for i = 1, shown do
        local r = kills.recent[i]
        local ts = r.t and os.date('%H:%M', r.t) or '--:--'
        imgui.Text(('  %s  %-24s %s%s'):format(ts, kills.mob_name(r.mob), kills.zone_name(r.zone), r.nm and '  NM' or ''))
    end

    imgui.Separator()
    if UI.reset_armed then
        if imgui.Button('Click again to reset ALL counts') then
            kills.reset()
            UI.reset_armed = false
        end
    else
        if imgui.Button('Reset counts') then UI.reset_armed = true end
    end
    imgui.SameLine()
    if imgui.Button('Cancel##kc_reset_cancel') then UI.reset_armed = false end
end

local function draw_regime_tab(ctx)
    local r = ctx.regime
    if not r.is_active() then
        imgui.Text('No active FoV / GoV training regime.')
        imgui.Text('Read a Field Manual or Grounds Tome page to start tracking.')
        return
    end
    if r.complete then imgui.Text('Training regime COMPLETE!') end
    if r.area then imgui.Text('Area: ' .. tostring(r.area)) end
    if r.level_range then imgui.Text('Level range: ' .. tostring(r.level_range)) end
    imgui.Separator()
    if #r.enemies == 0 then
        if r.last_progress then
            imgui.Text(('Defeated targets: %d / %d'):format(r.last_progress.current or 0, r.last_progress.total or 0))
            imgui.ProgressBar(r.last_progress.total > 0 and math.min(1, r.last_progress.current / r.last_progress.total) or 0, { -1, 8 }, '')
        else
            imgui.Text('Waiting for the page\'s enemy list...')
        end
        return
    end
    for _, e in ipairs(r.enemies) do
        local frac = (e.total and e.total > 0) and math.min(1, (e.killed or 0) / e.total) or 0
        imgui.Text(('%s   %d / %d'):format(e.name, e.killed or 0, e.total or 0))
        imgui.ProgressBar(frac, { -1, 8 }, '')
    end
end

local function draw_roe_tab(ctx)
    local roe = ctx.roe
    if #roe.active == 0 then
        imgui.Text('No active Records of Eminence objectives.')
        imgui.Text('Waiting for the Eminence Update packet (0x111).')
        return
    end
    imgui.Text(('Active objectives: %d'):format(#roe.active))
    imgui.Separator()
    for _, o in ipairs(roe.active) do
        local name, target = roe.info(o.id)
        local done = roe.is_done(o.id)
        local p = o.p or 0
        local suffix = target > 0 and (' / ' .. target) or ''
        imgui.Text(('%s%s   %d%s'):format(name, done and ' [done]' or '', p, suffix))
        if target > 0 then
            imgui.ProgressBar(math.min(1, p / target), { -1, 6 }, '')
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
    imgui.Text('Status: ' .. status)
    if h.target then
        imgui.Text('Target: ' .. ctx.kills.mob_name(h.target))
    elseif h.last_target then
        imgui.Text('Last target: ' .. ctx.kills.mob_name(h.last_target))
    end
    imgui.Text(('Hunts recorded this session: %d'):format(h.recorded or 0))
    imgui.Separator()
    imgui.Text('Hunt acceptance and completion are read from the chat log;')
    imgui.Text('the target is matched from the kill ledger when the target falls.')
end

function UI.toggle_main()
    if UI.ctx then
        local c = UI.ctx.config.data
        c.main_open = not c.main_open
        UI.open[1] = c.main_open
        save_config(UI.ctx)
    end
end

function UI.set_visible(show)
    if UI.ctx then
        UI.ctx.config.data.main_open = show and true or false
        UI.open[1] = UI.ctx.config.data.main_open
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
    local cfg = ctx.config.data
    UI.open[1] = cfg.main_open == true
    if UI.open[1] then
        imgui.SetNextWindowSize({ 580, 470 }, 4)
        if imgui.Begin('KillCount###killcount', UI.open) then
            draw_widget_chooser(ctx)
            tab_button(ctx, 1, 'Kills')
            tab_button(ctx, 2, 'FoV / GoV')
            tab_button(ctx, 3, 'RoE')
            tab_button(ctx, 4, 'Hunt')
            imgui.NewLine()
            local tab = tonumber(cfg.tab) or 1
            if tab == 2 then draw_regime_tab(ctx)
            elseif tab == 3 then draw_roe_tab(ctx)
            elseif tab == 4 then draw_hunt_tab(ctx)
            else draw_kills_tab(ctx) end
        end
        imgui.End()
    end
    local now_open = UI.open[1] == true
    if now_open ~= (cfg.main_open == true) then
        cfg.main_open = now_open
        save_config(ctx)
    end
end

function UI.draw_hud(ctx)
    if not imgui then return end
    local cfg = ctx.config.data
    if not cfg.hud then return end
    local w = cfg.widget or {}
    local any = false
    for _, def in ipairs(WIDGET_DEFS) do
        if w[def.key] then any = true; break end
    end
    if not any then return end

    local keep = { true }
    imgui.SetNextWindowPos({ 24, 120 }, 4)
    if imgui.Begin('KillCount Widget###killcount_hud', keep, 1 + 2 + 64) then
        local kills = ctx.kills
        local t = kills.today()
        local d = kills.data()
        local totals = d and d.totals or {}
        local sess = kills.session

        if w.session then
            imgui.Text(('Session: %d kills%s'):format(sess.kills or 0, (sess.nm or 0) > 0 and ('  (%d NM)'):format(sess.nm) or ''))
        end
        if w.today then
            imgui.Text(('Today: %d kills%s'):format(t.kills or 0, (t.nm or 0) > 0 and ('  (%d NM)'):format(t.nm) or ''))
        end
        if w.total then
            imgui.Text(('Total: %d kills'):format(totals.kills or 0))
        end
        if w.zone then
            local zone = kills.current_zone()
            imgui.Text(('Zone: %s  today %d, total %d'):format(kills.zone_name(zone), kills.zone_today(zone), kills.zone_total(zone)))
        end
        if w.last then
            local last = kills.last()
            if last then
                imgui.Text(('Last: %s%s'):format(kills.mob_name(last.mob), last.nm and '  [NM]' or ''))
            end
        end
        if w.nm then
            imgui.Text(('NMs today: %d   session: %d'):format(t.nm or 0, sess.nm or 0))
        end
        if w.regime then
            local r = ctx.regime
            if r.is_active() then
                imgui.Text(('FoV/GoV: %s%s'):format(r.area or 'active', r.complete and '  COMPLETE' or ''))
                if #r.enemies == 0 and r.last_progress then
                    imgui.Text(('  targets %d/%d'):format(r.last_progress.current or 0, r.last_progress.total or 0))
                end
                for i, e in ipairs(r.enemies) do
                    if i > 4 then break end
                    imgui.Text(('  %s %d/%d'):format(e.name, e.killed or 0, e.total or 0))
                end
            else
                imgui.Text('FoV/GoV: none')
            end
        end
        if w.roe then
            local roe = ctx.roe
            if #roe.active == 0 then
                imgui.Text('RoE: none')
            else
                imgui.Text(('RoE: %d active'):format(#roe.active))
                for i, o in ipairs(roe.active) do
                    if i > 3 then break end
                    local name, target = roe.info(o.id)
                    imgui.Text(('  %s %d%s'):format(name, o.p or 0, target > 0 and ('/' .. target) or ''))
                end
            end
        end
        if w.hunt then
            local h = ctx.hunt
            if h.active and h.target_ready then
                imgui.Text(('Hunt: turn in%s'):format(h.target and (' - ' .. kills.mob_name(h.target)) or ''))
            elseif h.active then
                imgui.Text('Hunt: active')
            else
                imgui.Text('Hunt: none')
            end
        end
    end
    imgui.End()
end

return UI
