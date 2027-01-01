-- KillCount: VanaCore settings stores.
--   settings.json  (global)    window / HUD widget choices
--   <Character>/counts.json    this character's kill counts and kill-log read position

local Store = {}

Store.WIDGETS = {
    'session', 'today', 'total', 'zone', 'last', 'regime', 'roe', 'challenge', 'ws', 'magian', 'quests', 'endgame', 'custom', 'hunt', 'nm',
}

Store.DEFAULT_CONFIG = {
    main_open = true,
    hud = true,
    tab = 1,
    roe_kill_only = true,
    hud_align = 'right',
    hud_font_size = 15,
    hud_spacing = 12,
    hud_bg_alpha = 0,
    hud_color_title = '#A9C1FF',
    hud_color_body = '#E8EAF1',
    hud_color_muted = '#7B8095',
    hud_color_bar = '#4FD6FF',
    hud_color_bar_track = '#000000',
    hud_x = 0,
    hud_y = 0,
    hud_w = 0,
    hud_h = 0,
    roe_hidden = {},
    minimized = false,
    widget_order = {
        'challenge', 'roe', 'ws', 'magian', 'quests', 'endgame', 'custom',
        'regime', 'hunt', 'session', 'today', 'total', 'zone', 'last', 'nm',
    },
    widget = {
        session = true,
        today = true,
        total = false,
        zone = true,
        last = true,
        regime = true,
        roe = true,
        challenge = true,
        ws = true,
        magian = true,
        quests = false,
        endgame = false,
        custom = false,
        hunt = true,
        nm = false,
    },
}

Store.DEFAULT_COUNTS = {
    v = 1,
    log_off = 0,
    totals = { kills = 0, claimed = 0, nm = 0 },
    today = { date = '', kills = 0, claimed = 0, nm = 0, zones = {} },
    zones = {},
    mobs = {},
    last = nil,
}

local function copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

Store.copy = copy

Store.config = vana.settings.register({
    name = 'settings',
    scope = 'global',
    defaults = Store.DEFAULT_CONFIG,
})

Store.on_change = nil

Store.stats = vana.settings.register({
    name = 'counts',
    scope = 'character',
    defaults = Store.DEFAULT_COUNTS,
    changed = function()
        if Store.on_change then
            local ok, err = pcall(Store.on_change)
            if not ok then vana.log('KillCount: store change: ' .. tostring(err)) end
        end
    end,
})

-- Older or hand-edited files may be missing newly added keys; fill them in.
function Store.repair(store)
    local d = store.data
    local defaults = store.defaults
    if type(d) ~= 'table' then return end
    for k, v in pairs(defaults) do
        if d[k] == nil then d[k] = copy(v) end
    end
    if type(d.totals) == 'table' then
        for k, v in pairs(defaults.totals) do
            if d.totals[k] == nil then d.totals[k] = v end
        end
    end
    if type(d.today) == 'table' then
        for k, v in pairs(defaults.today) do
            if d.today[k] == nil then d.today[k] = copy(v) end
        end
    end
end

function Store.ensure_config()
    local cfg = Store.config
    Store.repair(cfg)
    if type(cfg.data.widget) ~= 'table' then cfg.data.widget = copy(Store.DEFAULT_CONFIG.widget) end
    for _, key in ipairs(Store.WIDGETS) do
        if cfg.data.widget[key] == nil then
            cfg.data.widget[key] = Store.DEFAULT_CONFIG.widget[key]
        end
    end
    -- Keep the drag-reorder list valid: drop unknown/duplicate keys, append newly added widgets.
    local valid, seen, order = {}, {}, {}
    for _, key in ipairs(Store.WIDGETS) do valid[key] = true end
    local saved = type(cfg.data.widget_order) == 'table' and cfg.data.widget_order or {}
    for _, key in ipairs(saved) do
        if valid[key] and not seen[key] then
            seen[key] = true
            order[#order + 1] = key
        end
    end
    for _, key in ipairs(Store.DEFAULT_CONFIG.widget_order) do
        if valid[key] and not seen[key] then
            seen[key] = true
            order[#order + 1] = key
        end
    end
    for _, key in ipairs(Store.WIDGETS) do
        if not seen[key] then
            seen[key] = true
            order[#order + 1] = key
        end
    end
    cfg.data.widget_order = order
    if cfg.data.main_open == nil then cfg.data.main_open = true end
    if cfg.data.hud == nil then cfg.data.hud = true end
    if cfg.data.roe_kill_only == nil then cfg.data.roe_kill_only = true end
    if cfg.data.hud_align == nil then cfg.data.hud_align = 'right' end
    if cfg.data.hud_font_size == nil then cfg.data.hud_font_size = 15 end
    if cfg.data.hud_spacing == nil then cfg.data.hud_spacing = 12 end
    if cfg.data.hud_bg_alpha == nil then cfg.data.hud_bg_alpha = 0 end
    if cfg.data.hud_color_title == nil then cfg.data.hud_color_title = '#A9C1FF' end
    if cfg.data.hud_color_body == nil then cfg.data.hud_color_body = '#E8EAF1' end
    if cfg.data.hud_color_muted == nil then cfg.data.hud_color_muted = '#7B8095' end
    if cfg.data.hud_color_bar == nil then cfg.data.hud_color_bar = '#4FD6FF' end
    if cfg.data.hud_color_bar_track == nil then cfg.data.hud_color_bar_track = '#000000' end
    if cfg.data.hud_x == nil then cfg.data.hud_x = 0 end
    if cfg.data.hud_y == nil then cfg.data.hud_y = 0 end
    if cfg.data.hud_w == nil then cfg.data.hud_w = 0 end
    if cfg.data.hud_h == nil then cfg.data.hud_h = 0 end
    if type(cfg.data.roe_hidden) ~= 'table' then cfg.data.roe_hidden = {} end
    if cfg.data.minimized == nil then cfg.data.minimized = false end
end

function Store.ensure_stats()
    local st = Store.stats
    Store.repair(st)
end

return Store
