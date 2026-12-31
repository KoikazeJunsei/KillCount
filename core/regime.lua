-- KillCount: live Fields of Valor / Grounds of Valor training-regime tracker.
-- Reads the regime page text (the same lines AMANTracker parses) and the
-- server's action messages: 558 progress, 559 complete, 643 begin anew.
-- Keeps only the currently active/just-completed regime; no history.

local family = require('data.family')

local R = {
    active = false,
    complete = false,
    area = nil,
    level_range = nil,
    enemies = {},
    pending = {},
    last_progress = nil,
    parsing = false,
    parse_until = 0,
}

local function now()
    return os.time()
end

local function lower(s)
    return tostring(s or ''):lower()
end

local function clock()
    return vana.time and vana.time.clock and vana.time.clock() or os.time()
end

local function clean_name(s)
    s = tostring(s or '')
    if vana.encoding and vana.encoding.from_shift_jis then
        local ok, out = pcall(vana.encoding.from_shift_jis, s)
        if ok and out then s = out end
    end
    s = s:gsub('[%z\1-\31\127]', ''):gsub('_', ' ')
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

function R.reset()
    R.active = false
    R.complete = false
    R.area = nil
    R.level_range = nil
    R.enemies = {}
    R.pending = {}
    R.last_progress = nil
    R.parsing = false
    R.parse_until = 0
end

function R.is_active()
    return R.active
end

local function start_page()
    R.active = true
    R.complete = false
    R.area = nil
    R.level_range = nil
    R.enemies = {}
    R.pending = {}
    R.last_progress = nil
    R.parsing = true
    R.parse_until = now() + 6
end

local function add_enemy(total, name)
    if not total or not name or name == '' then return end
    local lname = lower(name)
    if lname:find('target level', 1, true) or lname:find('training area', 1, true) then return end
    if lname:find('time remaining', 1, true) or lname:find('reward', 1, true) then return end
    for _, e in ipairs(R.enemies) do
        if lower(e.name) == lname then return end
    end
    local match_type, fam = 'exact', nil
    if family.is_family_pattern(name) then
        match_type = 'family'
        fam = family.extract_family_type(name)
    end
    table.insert(R.enemies, {
        total = tonumber(total) or 0, killed = 0, name = name,
        match_type = match_type, family = fam,
    })
end

local function parse_enemy_line(line)
    local before = #R.enemies
    local rest = line
    while true do
        local count, name = rest:match('(%d+)%s+([^%.?]+)%.')
        if not count or not name then break end
        add_enemy(tonumber(count), clean_name(name))
        local esc = name:gsub('([%^%$%(%)%%%.%[%]%*%+%-%?])', '%%%1')
        local pat = count .. '%s+' .. esc .. '%.'
        local new = rest:gsub(pat, '', 1)
        if new == rest then break end
        rest = new
    end
    if #R.enemies == before then
        -- a single enemy line without its full stop
        local count, name = line:match('^%s*(%d+)%s+(.-)%s*%.?%s*$')
        if count and name and name ~= '' then
            add_enemy(tonumber(count), clean_name(name))
        end
    end
end

local function find_enemy(name)
    if not name then return nil end
    local lname = lower(clean_name(name))
    for _, e in ipairs(R.enemies) do
        if e.match_type == 'family' and e.family then
            if family.is_family_member(lname, e.family) then return e end
        else
            local ename = lower(e.name)
            if ename == lname or ename == lname .. 's' or lname == ename .. 's' then return e end
        end
    end
    return nil
end

local function first_unfinished()
    for _, e in ipairs(R.enemies) do
        if e.killed < e.total then return e end
    end
    return R.enemies[1]
end

local function apply_progress(current, total, name)
    if not R.active then return end
    local enemy = find_enemy(name) or first_unfinished()
    if enemy then
        enemy.killed = tonumber(current) or enemy.killed
        if tonumber(total) and tonumber(total) > 0 then enemy.total = tonumber(total) end
        if enemy.killed > enemy.total and enemy.total > 0 then enemy.killed = enemy.total end
    end
    R.last_progress = { current = tonumber(current) or 0, total = tonumber(total) or 0, name = name }
end

-- Incoming chat line (already UTF-8, control bytes removed by caller).
function R.on_text(text)
    text = tostring(text or '')
    if text:find('[\r\n\1]') then
        for part in text:gmatch('[^\r\n\1]+') do R.on_text(part) end
        return
    end
    local lc = lower(text)
    if lc == '' then return end

    if lc:find('instructs you to defeat', 1, true)
        or lc:find('instructs you to slay', 1, true)
        or lc:find('page instructs you', 1, true)
        or lc:find('defeat the following', 1, true) then
        start_page()
        return
    end

    if lc:find('target level range', 1, true) then
        local a, b = text:match('(%d+)%D*(%d+)')
        if a and b then
            R.level_range = a .. '~' .. b
            if not R.active then start_page() end
            R.parsing = true
            R.parse_until = now() + 6
        end
        return
    end

    if lc:find('training area:', 1, true) then
        local area = text:match('[Tt]raining [Aa]rea:%s*(.-)%.')
        if area then R.area = clean_name(area) end
        return
    end

    if lc:find('new training regime registered', 1, true)
        or lc:find('training regime confirmed', 1, true) then
        R.active = true
        R.complete = false
        R.parsing = false
        return
    end

    if lc:find('training regime canceled', 1, true)
        or lc:find('training regime cancelled', 1, true) then
        R.reset()
        return
    end

    if lc:find('successfully completed the training regime', 1, true) then
        R.active = true
        R.complete = true
        R.parsing = false
        return
    end

    if lc:find('training regime will begin anew', 1, true) then
        R.active = true
        R.complete = false
        for _, e in ipairs(R.enemies) do e.killed = 0 end
        R.pending = {}
        return
    end

    if R.parsing and now() <= R.parse_until then
        parse_enemy_line(text)
        if #R.enemies > 0 then R.parse_until = now() + 6 end
    end
end

local function u16(data, off)
    local a, b = data:byte(off + 1, off + 2)
    if not a or not b then return 0 end
    return a + b * 256
end

local function u32(data, off)
    local a, b, c, d = data:byte(off + 1, off + 4)
    if not a or not d then return 0 end
    return a + b * 256 + c * 65536 + d * 16777216
end

local DEATH_IDS = { [6] = true, [20] = true, [97] = true, [113] = true, [406] = true, [605] = true, [646] = true }

local function mob_name_from(am)
    local idx = tonumber(am.target_index) or 0
    if idx > 0 then
        local ok, e = pcall(vana.game.entity, idx)
        if ok and e and e.name then return clean_name(e.name) end
    end
    local id = tonumber(am.target_id) or 0
    if id > 0 then
        local ok, e = pcall(vana.game.entity_by_id, id)
        if ok and e and e.name then return clean_name(e.name) end
    end
    return nil
end

-- Parse an incoming 0x029 action-message packet (e.data, 0-based string).
function R.on_packet(data)
    if #data < 0x1b then return end
    local am = {
        actor_id = u32(data, 0x04),
        target_id = u32(data, 0x08),
        param1 = u32(data, 0x0c),
        param2 = u16(data, 0x10) % 512,
        actor_index = u16(data, 0x14),
        target_index = u16(data, 0x16),
        message_id = u16(data, 0x18) % 32768,
    }
    local mid = am.message_id

    if DEATH_IDS[mid] then
        if R.active and not R.complete then
            local name = mob_name_from(am)
            if name then
                table.insert(R.pending, { name = name, at = clock() })
                while #R.pending > 12 do table.remove(R.pending, 1) end
            end
        end
        return
    end

    if mid == 558 then
        if not R.active then return end
        local current, total = am.param1, am.param2
        local name = nil
        local t = clock()
        while #R.pending > 0 and (t - R.pending[1].at) > 5.0 do table.remove(R.pending, 1) end
        if #R.pending > 0 then
            local d = table.remove(R.pending, 1)
            name = d.name
        end
        apply_progress(current, total, name)
    elseif mid == 559 then
        if R.active then
            R.complete = true
            R.parsing = false
        end
    elseif mid == 643 then
        if R.active then
            R.complete = false
            for _, e in ipairs(R.enemies) do e.killed = 0 end
            R.pending = {}
        end
    end
end

return R
