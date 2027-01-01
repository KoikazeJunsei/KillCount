-- KillCount: active Magian trials.
-- The server stores each active trial in char_vars '[trial]<slot>' as
--   (trialId << 16) | progress,  slots 1..10.
-- Trial names and required counts come from data/magian.lua (generated from magian_data.lua).

local DB = require('core.db')

local Magian = {
    active = {},
    data = nil,
    data_ok = false,
    updated_at = 0,
}

function Magian.load()
    if Magian.data ~= nil or Magian.data_ok then return Magian.data end
    local path = addon.path .. '/data/magian.lua'
    local ok, result = pcall(dofile, path)
    if ok and type(result) == 'table' then
        Magian.data = result
        Magian.data_ok = true
    else
        Magian.data = false
        Magian.data_ok = false
        vana.log('KillCount: magian data not read: ' .. tostring(result))
    end
    return Magian.data
end

function Magian.reset()
    Magian.active = {}
    Magian.updated_at = 0
end

function Magian.info(id)
    local data = Magian.load()
    local row = data and data[tonumber(id) or -1]
    if row then
        return tostring(row[1] or ('Magian #' .. tostring(id))), tonumber(row[2]) or 0
    end
    return 'Magian #' .. tostring(id), 0
end

function Magian.count()
    return #Magian.active
end

-- Read the active trial slots from the local server database through the hidden helper.
function Magian.sync_from_db_async(cb)
    local okc, name, charid = pcall(vana.game.character)
    if not okc or not charid then
        if cb then pcall(cb, false, 'not logged in') end
        return false, 'not logged in'
    end
    if not DB or not DB.available() then
        if cb then pcall(cb, false, 'local database not available') end
        return false, 'local database not available'
    end
    local sql = "SELECT varname, value FROM char_vars WHERE charid=" .. tonumber(charid)
        .. " AND varname LIKE '[trial]%'"
    local started, why = DB.query(sql, function(rows)
        if not rows then
            if cb then pcall(cb, false, 'no Magian snapshot returned') end
            return
        end
        local list = {}
        for _, r in ipairs(rows) do
            local slot = tonumber(tostring(r[1] or ''):match('%[trial%](%d+)'))
            local v = tonumber(r[2]) or 0
            if slot and v > 0 then
                local id = math.floor(v / 65536)
                local progress = v % 65536
                if id > 0 then
                    list[#list + 1] = { id = id, p = progress, slot = slot }
                end
            end
        end
        table.sort(list, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
        Magian.active = list
        Magian.updated_at = os.time()
        if cb then pcall(cb, true, #list) end
    end)
    if not started and cb then pcall(cb, false, tostring(why or 'query failed')) end
    return started, why
end

return Magian
