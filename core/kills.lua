-- KillCount: the all-kills ledger.
-- Reads the server's world-monitor kill log (server/log/kill_log.jsonl) from the
-- byte this character last read; each line is one monster a real party member was
-- credited for. Only this addon's current character is counted; counts persist in
-- the character store, the recent list is live only.

local K = {
    store = nil,
    log_path = nil,
    log_ok = false,
    log_err = nil,
    current_name = nil,
    last_poll = 0,
    last_save = 0,
    dirty = false,
    recent = {},
    recent_max = 40,
    session = { kills = 0, claimed = 0, nm = 0, zones = {} },
}

local function clock()
    return vana.time and vana.time.clock and vana.time.clock() or os.time()
end

local function blank_session()
    return { kills = 0, claimed = 0, nm = 0, zones = {} }
end

local function blank_totals()
    return { kills = 0, claimed = 0, nm = 0 }
end

local function blank_today()
    return { date = os.date('%Y-%m-%d'), kills = 0, claimed = 0, nm = 0, zones = {} }
end

function K.init(store, opts)
    K.store = store
    K.log_path = opts and opts.log_path or (vana.paths.install .. '\\..\\server\\log\\kill_log.jsonl')
end

function K.reset_session()
    K.session = blank_session()
    K.recent = {}
end

function K.on_character_changed()
    K.reset_session()
    K.current_name = nil
    K.last_poll = 0
end

function K.data()
    if not K.store or not K.store.stats then return nil end
    return K.store.stats.data
end

function K.today()
    local d = K.data()
    if not d then return blank_today() end
    local now_date = os.date('%Y-%m-%d')
    if type(d.today) ~= 'table' or d.today.date ~= now_date then
        d.today = { date = now_date, kills = 0, claimed = 0, nm = 0, zones = {} }
        K.dirty = true
    end
    return d.today
end

function K.current_zone()
    local ok, _, zone = pcall(vana.game.self)
    if ok and type(zone) == 'number' and zone > 0 then return zone end
    local okp, party = pcall(vana.game.party)
    if okp and party and party.members and party.members[1] then
        return party.members[1].zone or 0
    end
    return 0
end

function K.zone_name(zone)
    if zone == nil or zone == 0 then return '?' end
    local ok, gd = pcall(function() return vana.gamedata.zones[zone] end)
    if ok and gd and gd.name then return gd.name end
    return ('Zone ' .. tostring(zone))
end

function K.mob_name(name)
    return (tostring(name or '?'):gsub('_', ' '))
end

local function bump(tbl, key)
    tbl[key] = (tbl[key] or 0) + 1
end

local function add_record(d)
    local data = K.data()
    if not data then return end

    local ts = tonumber(d.t) or os.time()
    local zone = tonumber(d.zone) or 0
    local mob = tostring(d.mob or '?')
    local nm = tonumber(d.nm) == 1
    local claimed = tonumber(d.me) == 1
    local level = tonumber(d.l) or 0

    K.store.repair(K.store.stats)

    -- today's bucket (local date as os.date gives it)
    local date = os.date('%Y-%m-%d', ts)
    if type(data.today) ~= 'table' or data.today.date ~= date then
        data.today = { date = date, kills = 0, claimed = 0, nm = 0, zones = {} }
    end
    local today = data.today

    data.totals.kills = (data.totals.kills or 0) + 1
    if claimed then data.totals.claimed = (data.totals.claimed or 0) + 1 end
    if nm then data.totals.nm = (data.totals.nm or 0) + 1 end

    today.kills = (today.kills or 0) + 1
    if claimed then today.claimed = (today.claimed or 0) + 1 end
    if nm then today.nm = (today.nm or 0) + 1 end
    bump(today.zones, zone)

    local z = data.zones[zone]
    if not z then z = { kills = 0, claimed = 0, nm = 0 }; data.zones[zone] = z end
    z.kills = (z.kills or 0) + 1
    if claimed then z.claimed = (z.claimed or 0) + 1 end
    if nm then z.nm = (z.nm or 0) + 1 end

    local mkey = tostring(zone) .. '|' .. mob
    local m = data.mobs[mkey]
    if not m then m = { kills = 0, claimed = 0, nm = 0, lvl = level, last = ts }; data.mobs[mkey] = m end
    m.kills = (m.kills or 0) + 1
    if claimed then m.claimed = (m.claimed or 0) + 1 end
    if nm then m.nm = 1 end
    if level > 0 then m.lvl = level end
    m.last = ts

    data.last = {
        mob = mob, zone = zone, lvl = level, nm = nm, claimed = claimed,
        t = ts, job = d.j, pl = d.pl,
    }

    K.session.kills = K.session.kills + 1
    if claimed then K.session.claimed = K.session.claimed + 1 end
    if nm then K.session.nm = K.session.nm + 1 end
    bump(K.session.zones, zone)

    table.insert(K.recent, 1, data.last)
    while #K.recent > K.recent_max do table.remove(K.recent) end

    K.dirty = true
end

local function process_line(line)
    if line == nil or line == '' then return end
    local ok, d = pcall(vana.json.decode, line)
    if not ok or type(d) ~= 'table' or d.e ~= 'kill' then return end
    if K.current_name == nil or d.n ~= K.current_name then return end
    add_record(d)
end

local function read_log()
    local path = K.log_path
    if not path then return end
    if not K.store.stats.ready then return end

    local f = io.open(path, 'rb')
    if not f then
        K.log_ok = false
        K.log_err = 'cannot open ' .. path
        return
    end
    local size = f:seek('end') or 0
    f:close()

    local data = K.store.stats.data
    local off = tonumber(data.log_off) or 0
    if size < off then
        -- The server renamed the log (.1) and started a fresh one.
        off = 0
        data.log_off = 0
        K.dirty = true
    end

    if size <= off then
        K.log_ok = true
        K.log_err = nil
        return
    end

    local fh = io.open(path, 'rb')
    if not fh then
        K.log_ok = false
        K.log_err = 'cannot open ' .. path
        return
    end
    fh:seek('set', off)
    local chunk = fh:read('*a') or ''
    fh:close()

    local pos, consumed = 1, 0
    while true do
        local nl = chunk:find('\n', pos, true)
        if not nl then break end
        local line = chunk:sub(pos, nl - 1):gsub('\r$', '')
        process_line(line)
        consumed = nl
        pos = nl + 1
    end

    if consumed > 0 then
        data.log_off = off + consumed
        K.dirty = true
    end
    K.log_ok = true
    K.log_err = nil
end

function K.poll(force)
    local now = clock()
    if not force and (now - K.last_poll) < 1.0 then
        K.save_if_needed(now)
        return
    end
    K.last_poll = now

    local ok, name = pcall(vana.game.character)
    if not ok then name = nil end
    if name ~= K.current_name then
        K.current_name = name
        K.reset_session()
        K.last_poll = now - 10
    end
    if name == nil then
        K.save_if_needed(now)
        return
    end

    local okst, ready = pcall(function() return K.store.stats.ready end)
    if not okst or not ready then return end

    K.store.ensure_stats()
    read_log()
    K.today() -- rolls the date even without a kill
    K.save_if_needed(now)
end

function K.save_if_needed(now)
    if not K.dirty or not K.store or not K.store.stats.ready then return end
    now = now or clock()
    if (now - K.last_save) >= 5.0 then
        K.flush()
    end
end

function K.flush()
    if not K.store or not K.store.stats.ready then return end
    if not K.dirty then return end
    local ok, err = pcall(function() K.store.stats:save() end)
    if ok then
        K.dirty = false
        K.last_save = clock()
    else
        vana.log('KillCount: save failed: ' .. tostring(err))
    end
end

function K.reset()
    local data = K.data()
    if not data then return false end
    data.totals = blank_totals()
    data.today = blank_today()
    data.zones = {}
    data.mobs = {}
    data.last = nil
    -- Don't re-read the kills already in the log since they were just cleared.
    local f = io.open(K.log_path, 'rb')
    if f then
        data.log_off = f:seek('end') or 0
        f:close()
    else
        data.log_off = 0
    end
    K.reset_session()
    K.dirty = true
    K.flush()
    return true
end

function K.last()
    local d = K.data()
    return d and d.last or nil
end

function K.zone_today(zone)
    local t = K.today()
    return (t.zones and t.zones[zone]) or 0
end

function K.zone_total(zone)
    local d = K.data()
    local z = d and d.zones and d.zones[zone]
    return z and z.kills or 0
end

function K.top_mobs(limit)
    local d = K.data()
    local rows = {}
    if d and type(d.mobs) == 'table' then
        for key, row in pairs(d.mobs) do
            local zone, name = tostring(key):match('^(%d+)|(.+)$')
            rows[#rows + 1] = {
                key = key, zone = tonumber(zone) or 0, name = name or tostring(key),
                kills = row.kills or 0, claimed = row.claimed or 0, nm = row.nm or 0,
                lvl = row.lvl or 0, last = row.last or 0,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.name < b.name
    end)
    if limit and #rows > limit then
        for i = #rows, limit + 1, -1 do rows[i] = nil end
    end
    return rows
end

function K.top_zones(limit)
    local d = K.data()
    local rows = {}
    if d and type(d.zones) == 'table' then
        for zone, row in pairs(d.zones) do
            rows[#rows + 1] = {
                zone = tonumber(zone) or 0, kills = row.kills or 0,
                claimed = row.claimed or 0, nm = row.nm or 0,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.zone < b.zone
    end)
    if limit and #rows > limit then
        for i = #rows, limit + 1, -1 do rows[i] = nil end
    end
    return rows
end

return K
