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
