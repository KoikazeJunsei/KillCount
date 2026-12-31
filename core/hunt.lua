-- KillCount: live Hunt Registry status.
-- Accept/record/cancel lines come through the chat log; the server's
-- "defeated a hunt target" message (messageBasic FOV_DEFEATED_TARGET + 20 = 578)
-- marks the current target ready for turn-in. Live only; no history file.

local Hunt = {
    active = false,
    target_ready = false,
    target = nil,
    last_target = nil,
    recorded = 0,
    kills = nil,
}

local function lower(s)
    return tostring(s or ''):lower()
end

function Hunt.init(kills)
    Hunt.kills = kills
end

function Hunt.reset()
    Hunt.active = false
    Hunt.target_ready = false
    Hunt.target = nil
    Hunt.last_target = nil
    Hunt.recorded = 0
end

function Hunt.on_text(text)
    local lc = lower(text)
    if lc == '' or not lc:find('hunt', 1, true) then return end
    if lc:find('accept', 1, true) then
        Hunt.active = true
        Hunt.target_ready = false
        Hunt.target = nil
    elseif lc:find('record', 1, true) or lc:find('complet', 1, true) then
        Hunt.active = false
        Hunt.target_ready = false
        Hunt.recorded = Hunt.recorded + 1
        Hunt.last_target = Hunt.target
        Hunt.target = nil
    elseif lc:find('cancel', 1, true) then
        Hunt.active = false
        Hunt.target_ready = false
        Hunt.target = nil
    end
end

local function u16(data, off)
    local a, b = data:byte(off + 1, off + 2)
    if not a or not b then return 0 end
    return a + b * 256
end

function Hunt.on_packet(data)
    if type(data) ~= 'string' or #data < 0x1b then return end
    local mid = u16(data, 0x18) % 32768
    if mid == 578 then -- FOV_DEFEATED_TARGET + 20: a hunt target was defeated
        Hunt.target_ready = true
        if Hunt.kills then
            local last = Hunt.kills.last()
            if last and last.mob then
                Hunt.target = last.mob
            end
        end
    end
end

return Hunt
