---
--- GoreBoxUtils.UI.Theme
--- Dark theme built from the documented GUIStyle / color API.
---
--- Colours are chosen to sit inside GoreBox's own menu palette (near-black
--- panels, muted grey labels, one cool accent) rather than the flat
--- primary-colour look of an ImGui panel.
---

local GBUS = GBUS
local Util = GBUS.Util
local Env = GBUS.Env

local Theme = {}

Theme.colors = {
    background = { 0.078, 0.078, 0.086, 0.94 },
    panel = { 0.113, 0.113, 0.125, 0.96 },
    panelAlt = { 0.145, 0.145, 0.157, 0.96 },
    border = { 0.235, 0.235, 0.255, 0.9 },
    text = { 0.905, 0.905, 0.925, 1 },
    textDim = { 0.59, 0.59, 0.63, 1 },
    textFaint = { 0.40, 0.41, 0.45, 1 },
    accent = { 0.29, 0.62, 0.98, 1 },
    accentDim = { 0.19, 0.35, 0.55, 0.55 },
    good = { 0.36, 0.75, 0.47, 1 },
    warn = { 0.94, 0.70, 0.27, 1 },
    bad = { 0.90, 0.35, 0.35, 1 },
}

Theme.metrics = {
    width = 460,
    height = 560,
    rowHeight = 26,
    rowGap = 6,
    sidebarWidth = 130,
    headerHeight = 30,
    footerHeight = 26,
    padding = 10,
}

-- Lazily created GUIStyle handles.
local styles = {}

---@param role string
---@return any|nil
function Theme.style(role)
    if styles[role] then return styles[role] end
    local gui = Env.gui()
    if gui == nil then return nil end
    local color = Theme.colors[role] or Theme.colors.text
    local ok, style = pcall(function() return gui.NewStyle() end)
    if not ok or style == nil then return nil end

    local base = Theme.colors
    if role == "title" then
        pcall(function() style.normalTextColor = Env.newVector4(base.text[1], base.text[2], base.text[3], base.text[4]) end)
        pcall(function() style.alignment = "UpperLeft" end)
    elseif role == "label" then
        pcall(function() style.normalTextColor = Env.newVector4(base.text[1], base.text[2], base.text[3], base.text[4]) end)
    elseif role == "desc" then
        pcall(function() style.normalTextColor = Env.newVector4(base.textFaint[1], base.textFaint[2], base.textFaint[3], base.textFaint[4]) end)
        pcall(function() style.wordWrap = true end)
    elseif role == "dim" then
        pcall(function() style.normalTextColor = Env.newVector4(base.textDim[1], base.textDim[2], base.textDim[3], base.textDim[4]) end)
    elseif role == "accent" then
        pcall(function() style.normalTextColor = Env.newVector4(base.accent[1], base.accent[2], base.accent[3], base.accent[4]) end)
    elseif role == "warn" then
        pcall(function() style.normalTextColor = Env.newVector4(base.warn[1], base.warn[2], base.warn[3], base.warn[4]) end)
    elseif role == "bad" then
        pcall(function() style.normalTextColor = Env.newVector4(base.bad[1], base.bad[2], base.bad[3], base.bad[4]) end)
    elseif role == "good" then
        pcall(function() style.normalTextColor = Env.newVector4(base.good[1], base.good[2], base.good[3], base.good[4]) end)
    end
    pcall(function() style.stretchWidth = true end)
    styles[role] = style
    return style
end

---@param key string palette key
---@return any Vector4
function Theme.color(key)
    local c = Theme.colors[key] or Theme.colors.text
    return Env.newVector4(c[1], c[2], c[3], c[4])
end

--- Applies a colour to the next batch of GUI calls.
---@param key string palette key
function Theme.pushColor(key)
    local gui = Env.gui()
    if gui == nil then return end
    pcall(function() gui.SetColor(Theme.color(key)) end)
end

---@param key string palette key
function Theme.pushBackground(key)
    local gui = Env.gui()
    if gui == nil then return end
    pcall(function() gui.SetBackgroundColor(Theme.color(key)) end)
end

---@param key string palette key
function Theme.pushContent(key)
    local gui = Env.gui()
    if gui == nil then return end
    pcall(function() gui.SetContentColor(Theme.color(key)) end)
end

function Theme.resetColors()
    local gui = Env.gui()
    if gui == nil then return end
    pcall(function() gui.ResetColors() end)
end

--- Invalidates the style cache (GUI objects are rebuilt between scenes on some
--- builds, so cached userdata must not be reused blindly).
function Theme.invalidate()
    styles = {}
end

---@param x number
---@param y number
---@param w number
---@param h number
---@return any Vector4 rect
function Theme.rect(x, y, w, h)
    return Env.newVector4(x, y, w, h)
end

---@param key string palette key
---@return number[] raw { r, g, b, a }
function Theme.raw(key)
    return Theme.colors[key] or Theme.colors.text
end

return Theme