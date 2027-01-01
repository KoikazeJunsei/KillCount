-- KillCount: live Records of Eminence objectives.
-- 0x111 Eminence Update: 30 slots of RoE id (low 12 bits) + progress (upper 20).
-- 0x112 RoE Quest Log: 128-byte completion bitfield + order page.
-- Names/goals come from data/roe.lua (generated from the game's data files,
-- the same table ChadcoreMenu uses). Live only: no history is kept.

local Roe = {
    active = {},
    done_bits = nil,
    done_order = 0,
    data = nil,
    data_ok = false,
    kill_set = nil,
    challenge_set = nil,
    updated_at = 0,
}

local function u32(data, off)
    local a, b, c, d = data:byte(off + 1, off + 4)
    if not a or not d then return 0 end
    return a + b * 256 + c * 65536 + d * 16777216
end

function Roe.load()
    if Roe.data ~= nil or Roe.data_ok then return Roe.data end
    local path = addon.path .. '/data/roe.lua'
    local ok, result = pcall(dofile, path)
    if ok and type(result) == 'table' then
        Roe.data = result
        Roe.data_ok = true
    else
        Roe.data = false
        Roe.data_ok = false
        vana.log('KillCount: roe data not read: ' .. tostring(result))
    end
    return Roe.data
end

-- Objective ids whose server trigger is DEFEAT_MOB or USE_WEAPONSKILL. The RoE update packet carries every active
-- objective, including Spoils/synthesis/travel records, so the HUD filters against this set instead of showing all
-- of them as if they were kill counters.
function Roe.load_kill()
    if Roe.kill_set ~= nil then return Roe.kill_set end
    local path = addon.path .. '/data/roe_kill.lua'
    local ok, ids = pcall(dofile, path)
    local set = {}
    if ok and type(ids) == 'table' then
        for _, id in ipairs(ids) do
            local n = tonumber(id)
            if n then set[n] = true end
        end
    else
        vana.log('KillCount: roe kill data not read: ' .. tostring(ids))
    end
    Roe.kill_set = set
    return set
end

function Roe.is_kill(id)
    local n = tonumber(id)
    if not n then return false end
    return Roe.load_kill()[n] == true
end

function Roe.kill_active()
    local out = {}
    for _, o in ipairs(Roe.active) do
        if Roe.is_kill(o.id) then out[#out + 1] = o end
    end
    return out
end

function Roe.challenge_active()
    local out = {}
    for _, o in ipairs(Roe.active) do
        if Roe.is_challenge(o.id) then out[#out + 1] = o end
    end
    return out
end

function Roe.load_ws()
    if Roe.ws_set ~= nil then return Roe.ws_set end
    local path = addon.path .. '/data/roe_ws.lua'
    local ok, ids = pcall(dofile, path)
    local set = {}
    if ok and type(ids) == 'table' then
        for _, id in ipairs(ids) do
            local n = tonumber(id)
            if n then set[n] = true end
        end
    else
        vana.log('KillCount: roe WS data not read: ' .. tostring(ids))
    end
    Roe.ws_set = set
    return set
end

function Roe.is_ws(id)
    local n = tonumber(id)
    if not n then return false end
    return Roe.load_ws()[n] == true
end

function Roe.ws_active()
    local out = {}
    for _, o in ipairs(Roe.active) do
        if Roe.is_ws(o.id) then out[#out + 1] = o end
    end
    return out
end

-- Timed RoE challenges (server flags include "timed": Magic/Physical Damage Kills, Vanquish Arcana, etc.). These
-- rotate, so the widget always keeps active ones even when the regular RoE list is filtered to kill objectives.
function Roe.load_challenges()
    if Roe.challenge_set ~= nil then return Roe.challenge_set end
    local path = addon.path .. '/data/roe_challenge.lua'
    local ok, ids = pcall(dofile, path)
    local set = {}
    if ok and type(ids) == 'table' then
        for _, id in ipairs(ids) do
            local n = tonumber(id)
            if n then set[n] = true end
        end
    else
        vana.log('KillCount: roe challenge data not read: ' .. tostring(ids))
    end
    Roe.challenge_set = set
    return set
end

function Roe.is_challenge(id)
    local n = tonumber(id)
    if not n then return false end
    return Roe.load_challenges()[n] == true
end

-- Entries the HUD should show. With kill_only, include every active timed challenge first (they rotate), then
-- kill/WS-use objectives; with kill_only off, show every active RoE record, still with challenges first.
function Roe.hud_active(kill_only)
    local challenges, others = {}, {}
    for _, o in ipairs(Roe.active) do
        if Roe.is_challenge(o.id) then
            challenges[#challenges + 1] = o
        elseif (not kill_only) or Roe.is_kill(o.id) then
            others[#others + 1] = o
        end
    end
    for _, o in ipairs(others) do challenges[#challenges + 1] = o end
    return challenges
end

function Roe.reset()
    Roe.active = {}
    Roe.done_bits = nil
    Roe.done_order = 0
    Roe.updated_at = 0
    Roe.live = false
    Roe.live_at = 0
end

-- The live 0x111 packet is only sent when an objective changes, and it is not replayed on addon
-- reload. Read the server's own RoE slot table once at login/reload (and via /kc refresh) so
-- timed challenges such as Magic Damage Kills are visible even if the packet was missed.
local function read_all(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local s = f:read('*a')
    f:close()
    return s
end

local function net_field(src, key)
    local v = src:match(key .. "%s*=%s*'([^']*)'")
        or src:match(key .. '%s*=%s*"([^"]*)"')
        or src:match(key .. '%s*=%s*([^%s,;]+)')
    return v
end

local function parse_snapshot_hex(hex)
    hex = tostring(hex or ''):gsub('%s+', '')
    if #hex < 184 or hex:find('[^0-9A-Fa-f]') then return nil end
    local bytes = hex:gsub('..', function(h) return string.char(tonumber(h, 16)) end)
    if #bytes < 184 then return nil end
    local list = {}
    for i = 0, 29 do
        local ioff = 4 + i * 2
        local id = bytes:byte(ioff + 1) + bytes:byte(ioff + 2) * 256
        local poff = 64 + i * 4
        local p = bytes:byte(poff + 1) + bytes:byte(poff + 2) * 256
            + bytes:byte(poff + 3) * 65536 + bytes:byte(poff + 4) * 16777216
        if id and id ~= 0 then list[#list + 1] = { id = id, p = p } end
    end
    return list
end

Roe._parse_snapshot_hex = parse_snapshot_hex

local DB = require('core.db')

function Roe.tick()
    if DB and DB.tick then DB.tick() end
end

function Roe.shutdown()
    if DB and DB.shutdown then pcall(DB.shutdown) end
end

-- Asynchronous version used in game: starts the hidden mysql.exe helper and returns immediately;
-- DB.tick() in the present handler calls cb(ok, detail) when the snapshot arrives.
function Roe.sync_from_db_async(cb)
    -- The database is the last-saved character snapshot, not live progress. Once a 0x111
    -- packet has arrived, it is authoritative and the snapshot must never overwrite it.
    if Roe.live then
        if cb then pcall(cb, true, #Roe.active) end
        return false, 'live packet active'
    end
    local okc, name, charid = pcall(vana.game.character)
    if not okc or not charid then
        if cb then pcall(cb, false, 'not logged in') end
        return false, 'not logged in'
    end
    if not DB or not DB.available() then
        if cb then pcall(cb, false, 'local database not available') end
        return false, 'local database not available'
    end
    local sql = 'SELECT HEX(eminence) FROM chars WHERE charid=' .. tonumber(charid)
    local started, why = DB.query(sql, function(rows)
        if Roe.live then
            if cb then pcall(cb, true, #Roe.active) end
            return
        end
        local hex = rows and rows[1] and rows[1][1]
        local list = parse_snapshot_hex(hex)
        if list then
            Roe.active = list
            Roe.updated_at = os.time()
            if cb then pcall(cb, true, #list) end
        elseif cb then
            pcall(cb, false, 'no RoE snapshot returned')
        end
    end)
    if not started and cb then pcall(cb, false, tostring(why or 'query failed')) end
    return started, why
end

function Roe.sync_from_db(force)
    if Roe.live and not force then return false, 'live packet active' end
    local okc, name, charid = pcall(vana.game.character)
    if not okc or not charid then return false, 'not logged in' end
    local vc = tostring((vana.paths and vana.paths.install) or ''):gsub('\\', '/'):gsub('/+$', '')
    if vc == '' then return false, 'no install path' end
    local root = vc:match('^(.*)/[^/]+$') or vc
    local home = root .. '/'
    local net = read_all(home .. 'server/settings/network.lua')
    if not net then return false, 'network.lua missing' end
    local host = net_field(net, 'SQL_HOST') or '127.0.0.1'
    local port = net_field(net, 'SQL_PORT') or '3306'
    local user = net_field(net, 'SQL_LOGIN') or 'root'
    local pass = net_field(net, 'SQL_PASSWORD') or ''
    local db = net_field(net, 'SQL_DATABASE') or 'xiforever'
    if host ~= '127.0.0.1' and host ~= 'localhost' and host ~= '::1' then
        return false, 'database is not local'
    end
    local exe = home .. 'mariadb/bin/mysql.exe'
    local exe_check = io.open(exe, 'rb')
    if not exe_check then return false, 'mysql.exe missing' end
    exe_check:close()
    local cnf = tostring(addon.path or ''):gsub('\\', '/'):gsub('/+$', '')
        .. '/kc-db-' .. tostring(os.time()) .. '.cnf'
    local f = io.open(cnf, 'wb')
    if not f then return false, 'cannot write db defaults' end
    f:write('[client]\nuser=' .. user .. '\npassword=' .. pass .. '\nhost=' .. host .. '\nport=' .. port .. '\n')
    f:close()
    local sql = 'SELECT HEX(eminence) FROM chars WHERE charid=' .. tonumber(charid)
    -- Extra quotes survive io.popen's cmd /c layer when the install path has spaces.
    local cmd = 'cmd /c ""' .. exe .. '" --defaults-extra-file="' .. cnf .. '" -D ' .. db
        .. ' --batch --skip-column-names -e "' .. sql .. '"" 2>nul'
    local p = io.popen(cmd, 'r')
    local out = p and p:read('*a') or ''
    if p then p:close() end
    os.remove(cnf)
    local list = parse_snapshot_hex(out)
    if not list then return false, 'no RoE snapshot returned' end
    Roe.active = list
    Roe.updated_at = os.time()
    return true, #list
end

function Roe.on_packet(id, data)
    if type(data) ~= 'string' then return end
    if id == 0x111 and #data >= 0x7c then
        Roe.load()
        local list = {}
        for i = 0, 29 do
            local v = u32(data, 0x04 + i * 4)
            local qid = v % 4096
            if qid ~= 0 then
                list[#list + 1] = { id = qid, p = math.floor(v / 4096) }
            end
        end
        Roe.active = list
        Roe.live = true
        Roe.live_at = os.time()
        Roe.updated_at = os.time()
    elseif id == 0x112 and #data >= 0x88 then
        Roe.done_bits = data:sub(5, 132)
        Roe.done_order = u32(data, 0x84)
        Roe.updated_at = os.time()
    end
end

function Roe.is_done(id)
    if not Roe.done_bits or id == nil then return false end
    local index = tonumber(id) - (tonumber(Roe.done_order) or 0) * 1024
    if index == nil or index < 0 or index > 1023 then return false end
    local byte = Roe.done_bits:byte(math.floor(index / 8) + 1)
    if not byte then return false end
    return math.floor(byte / (2 ^ (index % 8))) % 2 == 1
end

function Roe.info(id)
    local data = Roe.load()
    local q = data and data.q and data.q[id]
    if q then return q[1] or ('RoE #' .. tostring(id)), tonumber(q[2]) or 0 end
    return 'RoE #' .. tostring(id), 0
end

function Roe.count()
    return #Roe.active
end

return Roe
