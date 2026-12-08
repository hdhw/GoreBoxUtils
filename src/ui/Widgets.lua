---
--- GoreBoxUtils.UI.Widgets
--- Reusable immediate-mode widgets built on GUI.BeginArea / ButtonRect /
--- ToggleRect / SliderRect / TextField / BeginScrollView.
---

local GBUS = GBUS
local Util = GBUS.Util
local Env = GBUS.Env
local Theme = GBUS.Theme

local Widgets = {}

--- Guarded wrapper: returns false when the GUI API is unavailable so the
--- window can bail out early instead of throwing mid-frame.
---@return boolean
function Widgets.available()
    return Env.gui() ~= nil
        and GBUS.Capabilities.has("GUI.ButtonRect")
        and GBUS.Capabilities.has("GUI.BeginArea")
        and GBUS.Capabilities.has("GUI.EndArea")
end

---@param x number
---@param y number
---@param w number
---@param h number
---@param key string palette key
local function panel(x, y, w, h, key)
    local gui = Env.gui()
    if gui == nil then return end
    Theme.pushBackground(key or "panel")
    pcall(function() gui.Box(Theme.rect(x, y, w, h), "", Theme.style("dim")) end)
    Theme.resetColors()
end

--- @param x,y,w,h numbers
--- @param key string palette key
function Widgets.panel(x, y, w, h, key)
    pcall(panel, x, y, w, h, key)
end

--- A clickable row. Returns true on click.
---@param label string
---@param x number
---@param y number
---@param w number
---@param h number
---@param key string palette key for the label
---@return boolean clicked
function Widgets.button(label, x, y, w, h, key)
    local gui = Env.gui()
    if gui == nil then return false end
    local clicked = false
    Theme.pushBackground(key == "primary" and "accentDim" or "panelAlt")
    Theme.pushContent("text")
    pcall(function()
        clicked = gui.ButtonRect(Theme.rect(x, y, w, h), label, Theme.style("label"))
    end)
    Theme.resetColors()
    if key == "primary" then
        Widgets.underline(x, y, w, "accent")
    end
    return clicked == true
end

---@param x,y,w numbers
---@param key string palette key
function Widgets.underline(x, y, w, key)
    local gui = Env.gui()
    if gui == nil then return end
    if not GBUS.Capabilities.has("GUI.DrawLine") then return end
    Theme.pushColor(key)
    pcall(function()
        gui.DrawLine(Env.newVector2(x, y), Env.newVector2(x + w, y), Theme.color(key), 1)
    end)
    Theme.resetColors()
end

---@param text string
---@param x number
---@param y number
---@param w number
---@param key string palette key
function Widgets.label(text, x, y, w, key)
    local gui = Env.gui()
    if gui == nil then return end
    Theme.pushContent(key or "text")
    pcall(function() gui.LabelRect(Theme.rect(x, y, w, 20), text, Theme.style(key or "label")) end)
    Theme.resetColors()
end

--- Wrapped text block (used for setting descriptions).
---@param text string
---@param x number
---@param y number
---@param w number
---@param height number
function Widgets.wrapped(text, x, y, w, height)
    local gui = Env.gui()
    if gui == nil then return end
    Theme.pushContent("textFaint")
    pcall(function()
        gui.LabelRect(Theme.rect(x, y, w, height or 26), text, Theme.style("desc"))
    end)
    Theme.resetColors()
end

--- Toggle switch. `value` is the current state.
---@param label string
---@param x number
---@param y number
---@param w number
---@param h number
---@param value boolean
---@return boolean newValue
function Widgets.toggle(label, x, y, w, h, value)
    local gui = Env.gui()
    if gui == nil then return value end
    local result = value
    pcall(function() result = gui.ToggleRect(Theme.rect(x, y, w, h), value == true, label, Theme.style("label")) end)
    if result == nil then result = value end
    return result == true
end

--- Slider with a numeric readout.
---@param label string
---@param x number
---@param y number
---@param w number
---@param value number
---@param min number
---@param max number
---@param readout string
---@return number newValue
function Widgets.slider(label, x, y, w, value, min, max, readout)
    local gui = Env.gui()
    if gui == nil then return value end
    Widgets.label(label, x, y, w * 0.55, "label")
    Widgets.label(readout, x + w * 0.58, y, w * 0.42, "accent")
    local result = value
    pcall(function()
        result = gui.SliderRect(Theme.rect(x, y + 18, w, 20), value, min, max)
    end)
    if result == nil then result = value end
    return Util.num(result, value)
end

--- Single-line text input with a caption.
---@param caption string
---@param x number
---@param y number
---@param w number
---@param value string
---@return string newValue
function Widgets.textField(caption, x, y, w, value)
    local gui = Env.gui()
    if gui == nil then return value end
    Widgets.label(caption, x, y, w, "label")
    local result = value
    pcall(function()
        result = gui.TextField(value, 64, w, 20, Theme.style("dim"))
    end)
    if type(result) ~= "string" then return value end
    return result
end

--- Cycling option picker (used for enums and collections).
---@param label string
---@param options table array of { value, label }
---@param current any
---@param x number
---@param y number
---@param w number
---@return any newValue
function Widgets.cycle(label, options, current, x, y, w)
    if type(options) ~= "table" or #options == 0 then return current end
    local index = 1
    for i, option in ipairs(options) do
        if option.value == current then
            index = i
            break
        end
    end
    local nextIndex = index + 1
    if nextIndex > #options then nextIndex = 1 end
    local display = options[index].label or tostring(options[index].value)
    if Widgets.button(label .. ": " .. tostring(display), x, y, w, 22) then
        return options[nextIndex].value
    end
    return current
end

--- Thin separator line.
---@param x number
---@param y number
---@param w number
function Widgets.separator(x, y, w)
    Widgets.underline(x, y, w, "border")
end

--- Section header.
---@param text string
---@param x number
---@param y number
---@param w number
function Widgets.header(text, x, y, w)
    Widgets.label(text, x, y, w, "accent")
    Widgets.underline(x, y + 18, w, "border")
end

return Widgets