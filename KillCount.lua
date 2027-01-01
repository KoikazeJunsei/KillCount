--[[
KillCount: keeps the kill counts that matter in one place.
  * everything the server's party kill log records for this character
  * the live Fields of Valor / Grounds of Valor training regime
  * live Records of Eminence objective progress
  * live Hunt Registry status

The main window (/kc or /killcount) has tick boxes for the small on-screen widget:
choose which lines it shows, or turn it off. Counts are per character; regimes,
RoE and hunts are live only (no past runs are kept).

Settings: settings\addons\KillCount\settings.json
Counts:   settings\addons\KillCount\<Character>\counts.json
]]

addon.name    = 'killcount'
addon.author  = 'XI: Forever Offline'
addon.version = '1.0.0'
addon.desc    = 'Records your kill counts: all monsters, FoV/GoV, RoE, Hunt Registry, NMs.'

local Store = require('core.store')
local Kills = require('core.kills')
local Regime = require('core.regime')
local Roe = require('core.roe')
local Magian = require('core.magian')
local Hunt = require('core.hunt')
local UI = require('ui')

if vana.imgui == nil then
    print('KillCount needs a newer VanaCore.Core.dll (vana.imgui)')
    return
end

Store.ensure_config()
Store.ensure_stats()
Kills.init(Store)
Hunt.init(Kills)

local ctx = {
    config = Store.config,
    stats = Store.stats,
    kills = Kills,
    regime = Regime,
    roe = Roe,
    magian = Magian,
    hunt = Hunt,
}
UI.ctx = ctx

local last_roe_poll = 0
local async_started_at = 0
local async_done = false

local function sync_roe_blocking(cb)
    local ok, synced, detail = pcall(Roe.sync_from_db)
    last_roe_poll = os.time()
    async_started_at = 0
    async_done = true
    if ok and synced then
        if cb then pcall(cb, true, detail) end
        return true, detail
    end
    local err = ok and detail or synced
    if err ~= 'not logged in' then
        vana.log('KillCount: RoE sync: ' .. tostring(err))
    end
    if cb then pcall(cb, false, err) end
    return false, err
end

local function sync_magian(cb)
    local ok, started, why = pcall(Magian.sync_from_db_async, function(done, detail)
        if not done and detail ~= 'not logged in' then
            vana.log('KillCount: Magian sync: ' .. tostring(detail))
        end
        if cb then pcall(cb, done, detail) end
    end)
    if not ok then
        vana.log('KillCount: Magian sync error: ' .. tostring(started))
        return false, started
    end
    if not started and why ~= 'not logged in' then
        vana.log('KillCount: Magian sync: ' .. tostring(why))
    end
    return started, why
end

local function sync_roe(cb)
    if Roe.live then
        return false, 'live packet active'
    end
    async_started_at = os.time()                                                              
    async_done = false
    local ok, started, why = pcall(Roe.sync_from_db_async, function(done, detail)
        async_done = true
        if not done and detail ~= 'not logged in' then
            vana.log('KillCount: RoE sync: ' .. tostring(detail))
        end
        if cb then pcall(cb, done, detail) end
    end)
    last_roe_poll = os.time()
    if not ok then
        async_started_at = 0
        async_done = true
        vana.log('KillCount: RoE sync error: ' .. tostring(started))
        return false, started
    end
    if not started and why ~= 'not logged in' then
        -- Older/64-bit runtimes may not have the 32-bit hidden-spawn helper; fall back to the
        -- blocking helper so refresh/sync still works.
        if why == 'ffi unavailable' or why == 'not a 32-bit process' then
            return sync_roe_blocking(cb)
        end
        vana.log('KillCount: RoE sync: ' .. tostring(why))
    end
    return started, why
end

-- VanaCore can deliver one chat block with several lines separated by \r, \n or the
-- game's 0x01 line break. Split them first (the FoV/GoV page text uses this), then strip
-- colour codes and other control bytes so the line parsers see plain text.
local function text_parts(raw)
    local s = raw or ''
    if vana.encoding and vana.encoding.from_shift_jis then
        local ok, out = pcall(vana.encoding.from_shift_jis, s)
        if ok and out then s = out end
    end
    -- Byte loop: safe under LuaJIT for control/NUL bytes and the 0x1E/0x1F colour codes.
    local parts, cur = {}, {}
    local skip = false
    for i = 1, #s do
        local b = s:byte(i)
        if skip then
            skip = false
        elseif b == 30 or b == 31 then
            skip = true -- colour code: control byte + one colour byte
        elseif b == 0 or b == 1 or b == 10 or b == 13 then
            if #cur > 0 then
                local part = table.concat(cur):gsub('^%s+', ''):gsub('%s+$', '')
                if part ~= '' then parts[#parts + 1] = part end
                cur = {}
            end
        elseif (b >= 32 and b ~= 127) or b >= 128 then
            cur[#cur + 1] = string.char(b)
        end
    end
    if #cur > 0 then
        local part = table.concat(cur):gsub('^%s+', ''):gsub('%s+$', '')
        if part ~= '' then parts[#parts + 1] = part end
    end
    return parts
end

Store.on_change = function()
    -- counts.json is rewritten after kills; resetting live RoE/regime/hunt state here made
    -- the widget's objectives vanish and reappear whenever combat started. Character changes
    -- are handled by Kills.poll (session reset) and the login/logout handlers.
end

vana.on('load', function()
    Store.ensure_config()
    Store.ensure_stats()
    UI.open[1] = Store.config.data.main_open == true
    sync_roe_blocking()
    sync_magian()
end)

vana.on('login', function()
    Store.ensure_config()
    Store.ensure_stats()
    Kills.on_character_changed()
    Regime.reset()
    Roe.reset()
    Magian.reset()
    sync_roe_blocking()
    sync_magian()
    Hunt.reset()
    Kills.poll(true)
end)

vana.on('logout', function()
    Kills.flush()
    Kills.reset_session()
    Regime.reset()
    Roe.reset()
    Magian.reset()
    Hunt.reset()
end)

vana.on('zone_change', function()
    Kills.poll(true)
end)

vana.on('unload', function()
    Kills.flush()
    if Roe.shutdown then pcall(Roe.shutdown) end
    pcall(function() Store.config:save() end)
end)

vana.on('packet_in', function(e)
    local id = e.id
    if id == 0x029 then
        if type(e.data) == 'string' and #e.data >= 0x1b then
            Regime.on_packet(e.data)
            Hunt.on_packet(e.data)
        end
    elseif id == 0x111 or id == 0x112 then
        Roe.on_packet(id, e.data)
    end
end)

vana.on('text_in', function(e)
    for _, text in ipairs(text_parts(e.message)) do
        Regime.on_text(text)
        Hunt.on_text(text)
    end
end)

vana.on('present', function()
    Kills.poll()
    -- Finish any hidden server query started earlier.
    if Roe.tick then pcall(Roe.tick) end
    -- Challenges rotate without necessarily generating an 0x111 packet; keep the
    -- live list refreshed from the server as a fallback (the packet still updates instantly).
    local now = os.time()
    if async_started_at > 0 and not async_done and now - async_started_at >= 3 then
        -- The hidden query did not report back; use the blocking path rather than leave
        -- the RoE list stale (normally only reached if the async helper is unavailable).
        sync_roe_blocking()
    end
    if not Roe.live and now - last_roe_poll >= 30 then
        sync_roe()
        sync_magian()
    end
    UI.draw_main(ctx)
    UI.draw_hud(ctx)
end)

local HELP = {
    '/kc                 show or hide the KillCount window',
    '/kc on | off        same',
    '/kc hud             turn the on-screen widget on or off',
    '/kc stats           print your counts in chat',
    '/kc refresh        re-read RoE objectives from the server',
    '/kc reset           clear this character\'s counts',
    '/kc widget <name>   toggle a widget line',
    '/kc show <tracker>  show a tracker (challenge, roe, regime, hunt, ...)',
    '/kc hide <tracker>  hide a tracker',
    '/kc show all|none   show or hide every tracker',
    '/kc trackers        list trackers and whether they are on',
    '/killcount          same as /kc',
}

local function toggle_widget(name, force)
    name = tostring(name or ''):lower()
    local cfg = Store.config.data
    if cfg.widget == nil or cfg.widget[name] == nil then
        print('KillCount: unknown tracker "' .. name .. '"')
        return false
    end
    if force == true or force == false then
        cfg.widget[name] = force
    else
        cfg.widget[name] = not cfg.widget[name]
    end
    pcall(function() Store.config:save() end)
    print(('KillCount: tracker %s %s'):format(name, cfg.widget[name] and 'on' or 'off'))
    return true
end

vana.on('command', function(e)
    local args = {}
    for word in tostring(e.command or ''):gmatch('%S+') do args[#args + 1] = word end
    local cmd = (args[1] or ''):lower()
    if cmd ~= '/kc' and cmd ~= '/killcount' then return end
    local sub = (args[2] or ''):lower()

    if sub == '' then
        UI.toggle_main()
    elseif sub == 'on' or sub == 'show' then
        UI.set_visible(true)
    elseif sub == 'off' or sub == 'hide' then
        UI.set_visible(false)
    elseif sub == 'hud' then
        if args[3] ~= nil then
            local on = tostring(args[3]):lower()
            if on == 'on' or on == 'off' then
                Store.config.data.hud = (on == 'on')
                pcall(function() Store.config:save() end)
                print('KillCount: on-screen widget ' .. on)
            else
                print('KillCount: usage /kc hud [on|off]')
            end
        else
            UI.toggle_hud()
            print('KillCount: on-screen widget ' .. (Store.config.data.hud and 'on' or 'off'))
        end
    elseif sub == 'stats' then
        local d = Kills.data()
        local t = Kills.today()
        local totals = d and d.totals or {}
        print(('KillCount: today %d, session %d, all time %d (NMs today %d, all time %d)'):format(
            t.kills or 0, Kills.session.kills or 0, totals.kills or 0, t.nm or 0, totals.nm or 0))
        if Regime.is_active() then
            local parts = {}
            for _, en in ipairs(Regime.enemies) do
                parts[#parts + 1] = ('%s %d/%d'):format(en.name, en.killed or 0, en.total or 0)
            end
            if #parts == 0 and Regime.last_progress then
                parts[1] = ('targets %d/%d'):format(Regime.last_progress.current or 0, Regime.last_progress.total or 0)
            end
            print(('KillCount: FoV/GoV %s%s: %s'):format(Regime.area or 'active', Regime.complete and ' (complete)' or '', table.concat(parts, ', ')))
        end
        if #Roe.active > 0 then
            local parts = {}
            for i, o in ipairs(Roe.active) do
                if i > 6 then break end
                local name, target = Roe.info(o.id)
                parts[#parts + 1] = ('%s %s'):format(name, target > 0 and (('%d/%d'):format(o.p or 0, target)) or tostring(o.p or 0))
            end
            print('KillCount: RoE ' .. table.concat(parts, '; '))
        end
        print(('KillCount: hunt %s'):format(Hunt.active and (Hunt.target_ready and 'turn in' or 'active') or 'none'))
    elseif sub == 'refresh' then
        local ok, detail = sync_roe_blocking()
        if ok then
            print(('KillCount: RoE refreshed from server (%d active)'):format(#Roe.active))
        else
            if detail == 'live packet active' then
                print('KillCount: RoE is receiving live 0x111 updates; keeping live values')
            else
                print('KillCount: RoE refresh failed: ' .. tostring(detail))
            end
        end
        sync_magian(function(mdone, mdetail)
            if mdone then
                print(('KillCount: Magian refreshed (%d active)'):format(#Magian.active))
            elseif mdetail ~= 'not logged in' then
                print('KillCount: Magian refresh failed: ' .. tostring(mdetail))
            end
        end)
    elseif sub == 'reset' then
        Kills.reset()
        print('KillCount: counts cleared for ' .. tostring(Kills.current_name or 'this character'))
    elseif sub == 'show' or sub == 'hide' then
        local name = tostring(args[3] or ''):lower()
        local on = sub == 'show'
        if name == '' then
            print(('KillCount: usage /kc %s <tracker|all|none>'):format(sub))
        elseif name == 'all' or name == 'none' then
            for _, key in ipairs(Store.WIDGETS) do
                Store.config.data.widget[key] = (name == 'all')
            end
            pcall(function() Store.config:save() end)
            print('KillCount: all trackers ' .. (name == 'all' and 'on' or 'off'))
        else
            toggle_widget(name, on)
        end
    elseif sub == 'trackers' then
        local parts = {}
        local cfg = Store.config.data
        for _, key in ipairs(Store.WIDGETS) do
            parts[#parts + 1] = key .. '=' .. (cfg.widget[key] and 'on' or 'off')
        end
        print('KillCount trackers: ' .. table.concat(parts, ', '))
    elseif sub == 'widget' then
        toggle_widget(args[3])
    elseif sub == 'help' then
        for _, line in ipairs(HELP) do print(line) end
    else
        for _, line in ipairs(HELP) do print(line) end
    end
    return true
end)
