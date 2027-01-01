-- KillCount theming.
--
-- Loads VanaCore's own drawing layer (vana\\draw.lua, the /vana window's palette and shapes) into a table of this
-- addon's, as freecam, keybinds and apiexplorer do. The main window is a frameless /vana-style panel; standard ImGui
-- controls inside it are tinted with the same palette so buttons, checkboxes and scrollbars match.

local imgui = vana.imgui
local T = {}

local kit = { st = { anim = {}, dt = 0, last = 0 } }
do
    local path = vana.paths.addons .. '\\vanacore\\vana\\draw.lua'
    local chunk, err = loadfile(path)
    if chunk ~= nil then
        local ok, why = pcall(chunk, kit)
        if not ok then err = why end
    end
    if err ~= nil then
        vana.log('KillCount: vana\\draw.lua: ' .. tostring(err))
    end
end

T.kit = kit
-- Font Awesome thumbtack (F08D), not location-dot (F3C5), for the widget's unpin buttons.
if T.kit.FA ~= nil then T.kit.FA.pin = 0xF08D end
T.NO_NAV = kit.NO_NAV or 65536
T.kit.VAR = kit.VAR or {
    WindowPadding = 2, WindowRounding = 3, WindowBorderSize = 4, ChildRounding = 7, PopupRounding = 9,
    FramePadding = 11, FrameRounding = 12, ItemSpacing = 14, ScrollbarSize = 18, ScrollbarRounding = 19,
}
T.P = kit.P or {
    bg = '#161822', side = '#10121A', border = '#2A2E3E', line = '#242838', well = '#0E1017',
    hover = '#1F2334', text = '#E8EAF1', text2 = '#BDC1D0', dim = '#7B8095', faint = '#4E536A',
    accent = '#7AA2F7', accent2 = '#A9C1FF', accent_lo = '#3E5CB3', accent_bg = '#1B2340',
    teal = '#5FD3B3', cyan = '#4FD6FF', amber = '#E8B45C', rose = '#EE6F78', green = '#9ECE6A',
}
local P = T.P
local S = T.kit.S
T.S = S
T.rgba = T.kit.rgba or function(hex, alpha)
    return {
        tonumber(hex:sub(2, 3), 16) / 255,
        tonumber(hex:sub(4, 5), 16) / 255,
        tonumber(hex:sub(6, 7), 16) / 255,
        alpha or 1,
    }
end
T.fill = T.kit.fill
T.outline = T.kit.outline
T.hline = T.kit.hline
T.text = T.kit.text
T.text_mid = T.kit.text_mid
T.text_centred = T.kit.text_centred
T.icon_centred = T.kit.icon_centred
T.icon_button = T.kit.icon_button
T.measure = T.kit.measure
T.CORNERS = T.kit.CORNERS or { all = 0, top = 48, bottom = 192, left = 80, right = 160, none = 256 }
T.fa = T.kit.fa

-- Optional fonts: VanaCore's default window face (Segoe UI) plus its icon font. If anything is missing, fall back to
-- ImGui's own font so the window still draws.
local fonts_attempted = false
local load_frame = nil
function T.ensure()
    local screen_w, screen_h = 1920, 1080
    local ok, sw, sh = pcall(vana.ui.screen)
    if ok then
        if sw and sw > 0 then screen_w = sw end
        if sh and sh > 0 then screen_h = sh end
    end
    local now = (vana.time and vana.time.clock and vana.time.clock()) or os.clock()
    local percent = tonumber(vana.config.get('vana', 'scale')) or 100
    if T.kit.compute_scale ~= nil then pcall(T.kit.compute_scale, now, screen_h, percent) end

    if not fonts_attempted then
        fonts_attempted = true
        load_frame = imgui.GetFrameCount and imgui.GetFrameCount() or 0
        if T.kit.load_fonts ~= nil then pcall(T.kit.load_fonts) end
        local fonts = T.kit.fonts or {}
        local fallback = imgui.GetFont()
        for _, name in ipairs({ 'text', 'semi', 'bold', 'bold_italic', 'semi_italic', 'italic', 'icons' }) do
            if fonts[name] == nil then fonts[name] = fallback end
        end
        T.kit.fonts = fonts
        T.fonts = fonts
    end
    -- fonts are added now; use them from the next frame, as the other /vana-look addons do
    if load_frame ~= nil and imgui.GetFrameCount and imgui.GetFrameCount() <= load_frame then
        return false
    end
    return true
end

-- Style stack. `padding` is the ImGui window padding; `window_bg` lets the HUD use the darker side panel colour.
local stack = {}
local function colors_for(window_bg)
    return {
        { 0, P.text }, { 1, P.dim }, { 2, window_bg or P.bg }, { 3, window_bg or P.bg },
        { 4, '#0F1118' }, { 5, P.border }, { 7, P.well }, { 8, P.hover }, { 9, P.seg or P.hover },
        { 10, P.side }, { 11, P.side }, { 14, P.side }, { 15, '#3A4158' }, { 16, '#4A5270' },
        { 17, P.accent_lo }, { 18, P.accent }, { 19, P.accent }, { 20, P.accent2 },
        { 21, P.well }, { 22, P.hover }, { 23, P.accent_bg }, { 24, P.accent_bg },
        { 25, P.hover }, { 26, P.accent_lo }, { 27, P.line }, { 30, P.bg }, { 31, P.accent_lo },
        { 32, P.accent }, { 33, P.accent2 }, { 53, P.accent }, { 56, '#00000000' },
    }
end

function T.push(padding, window_bg)
    local cols = colors_for(window_bg)
    for _, c in ipairs(cols) do imgui.PushStyleColor(c[1], T.rgba(c[2])) end
    local pad = padding or { S(12), S(10) }
    imgui.PushStyleVar(T.kit.VAR.WindowPadding, pad)
    imgui.PushStyleVar(T.kit.VAR.WindowRounding, S(6))
    imgui.PushStyleVar(T.kit.VAR.WindowBorderSize, 1)
    imgui.PushStyleVar(T.kit.VAR.ChildRounding, S(6))
    imgui.PushStyleVar(T.kit.VAR.FramePadding, { S(10), S(7) })
    imgui.PushStyleVar(T.kit.VAR.FrameRounding, S(4))
    imgui.PushStyleVar(T.kit.VAR.ItemSpacing, { S(8), S(6) })
    imgui.PushStyleVar(T.kit.VAR.ScrollbarSize, S(10))
    imgui.PushStyleVar(T.kit.VAR.ScrollbarRounding, S(5))
    stack[#stack + 1] = { n = #cols, v = 9 }
end

function T.pop()
    local top = stack[#stack]
    if top == nil then return end
    stack[#stack] = nil
    imgui.PopStyleVar(top.v)
    imgui.PopStyleColor(top.n)
end

-- Rounded bar, drawn on the current draw list; `fraction` 0..1. Matches /vana's meter shapes.
function T.bar(fraction, height)
    local h = height or S(8)
    local w = imgui.GetContentRegionAvail()
    local x, y = imgui.GetCursorScreenPos()
    imgui.Dummy({ w, h })
    local dl = imgui.GetWindowDrawList()
    local r = h / 2
    local p = math.max(0, math.min(1, tonumber(fraction) or 0))
    T.fill(dl, x, y, w, h, P.well, r)
    if p > 0 then T.fill(dl, x, y, math.max(h, w * p), h, P.accent, r) end
    T.outline(dl, x, y, w, h, P.border, r, 0, 1, 0.65)
end

return T
