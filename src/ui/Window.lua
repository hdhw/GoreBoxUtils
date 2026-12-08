---
--- GoreBoxUtils.UI.Window
--- The settings window: one dark panel, a category rail, a search box and a
--- scrollable list of settings. Built from the documented immediate-mode GUI
--- API only (explicit rects, BeginScrollView) so behaviour is deterministic
--- from frame to frame.
---

local GBUS = GBUS
local Util = GBUS.Util
local Theme = GBUS.Theme
local Widgets = GBUS.Widgets
local Env = GBUS.Env

local Window = {}

Window.visible = false
Window.scroll = 0
Window.category = "Physics"
Window.query = ""
Window.showAdvanced = false
Window.statusLine = "Ready."

local CATEGORIES = { "Physics", "Objects", "GoreDolls", "Sandbox", "Ropes", "Replay", "Interface", "System" }
local MODULE_TO_CATEGORY = {
    physics = "Physics",
    objects = "Objects",
    goredolls = "GoreDolls",
    sandbox = "Sandbox",
    console = "Sandbox",
    ropes = "Ropes",
    replay = "Replay",
    core = "Interface",
}

--- Cached screen size; Input.GetScreenRect is only polled a few times a second.
local screenCache = { width = 1920, height = 1080, at = 0 }

local function refreshScreen()
    local now = GBUS.Time and GBUS.Time.realtime() or 0
    if (now - screenCache.at) < 1 then return end
    screenCache.at = now
    local ok, rect = GBUS.Env.invoke("Input", "GetScreenRect")
    if ok and rect ~= nil then
        screenCache.width = math.max(320, Util.num(Env.axis(rect, "x", 1920), 1920))
        screenCache.height = math.max(240, Util.num(Env.axis(rect, "y", 1080), 1080))
    end
end

---@param width number
---@param height number
---@return number x, number y
function Window.clampPosition(x, y, width, height)
    refreshScreen()
    local maxX = math.max(0, screenCache.width - width - 12)
    local maxY = math.max(0, screenCache.height - height - 40)
    return Util.clamp(Util.num(x, 80), 0, maxX), Util.clamp(Util.num(y, 80), 0, maxY)
end

--- Title bar; returns true when the close box was pressed.
local function titleBar(x, y, w)
    local m = Theme.metrics
    Widgets.label("GoreBoxUtils", x + 10, y + 7, 180, "title")
    local ok, version = GBUS.Env.invoke("File", "GetModVersion")
    if ok and Util.isText(version) then
        Widgets.label("v" .. version, x + 10, y + 24, 180, "dim")
    end
    Widgets.underline(x, y + m.headerHeight, w, "border")
    Widgets.label(
        (GBUS.Settings.get("ui.toggleKey") or "F8") .. " toggles",
        x + 190, y + 12, 130, "dim")
    if Widgets.button("x", x + w - 40, y + 7, 30, 18) then
        return true
    end
    return false
end

--- Reads a *method* result from a game singleton (File.GetModVersion, ...).
---@param moduleName string
---@param method string
---@return any|nil
local function apiValue(moduleName, method)
    local ok, value = GBUS.Env.invoke(moduleName, method)
    return ok and value or nil
end

local function sidebar(x, y, h)
    local m = Theme.metrics
    Widgets.label("Categories", x + 10, y + 6, m.sidebarWidth - 12, "accent")
    local top = y + 28
    local rowH = 24
    for i, category in ipairs(CATEGORIES) do
        local active = (category == Window.category)
        Widgets.button(category, x + 4, top + (i - 1) * rowH, m.sidebarWidth - 12, rowH)
        if active then
            Widgets.underline(x + 4, top + i * rowH - 4, m.sidebarWidth - 12, "accent")
        end
    end
    Widgets.underline(x + m.sidebarWidth - 6, y, 1, "border")
end

--- Height a row needs, given its definition. Kept next to the renderer so the
--- two can never drift apart.
---@param def table
---@return number
local function rowHeight(def)
    local body = 20
    if def.type == "number" or def.type == "integer"
        or def.type == "string" or def.type == "enum" then
        body = 44
    end
    local hasDesc = Util.isText(def.desc)
    local extra = hasDesc and 14 or 0
    return body + extra + 14
end

--- Renders one setting and returns the height it consumed.
---@param key string
---@param x number
---@param y number
---@param w number
---@return number
local function settingRow(key, x, y, w)
    local def = GBUS.Settings.definition(key)
    if def == nil then return 0 end
    local value = GBUS.Settings.get(key)

    Widgets.label(def.label, x, y, w - 108, "label")

    if def.type == "boolean" then
        local current = value == true
        local result = Widgets.toggle(current and "on" or "off", x + w - 66, y, 62, 20, current)
        if result ~= current then
            GBUS.Settings.set(key, result)
            GBUS.Events.fire("setting:" .. key, result)
        end
    elseif def.type == "number" or def.type == "integer" then
        local decimals = (def.type == "integer") and 0 or 2
        local readout = Env.formatNumber(value, decimals)
        local result = Widgets.slider("", x, y + 20, w, value, def.min or 0, def.max or 1, readout)
        if result ~= value then
            GBUS.Settings.set(key, result)
            GBUS.Events.fire("setting:" .. key, result)
        end
    elseif def.type == "string" then
        local result = Widgets.textField("", x, y + 20, w, tostring(value or ""))
        if result ~= value then
            GBUS.Settings.set(key, result)
            GBUS.Events.fire("setting:" .. key, result)
        end
    elseif def.type == "enum" then
        local options = {}
        for i, option in ipairs(def.options or {}) do
            options[i] = { value = option.value, label = option.label }
        end
        local result = Widgets.cycle("", options, value, x, y + 20, w)
        if result ~= value then
            GBUS.Settings.set(key, result)
            GBUS.Events.fire("setting:" .. key, result)
        end
    elseif def.type == "action" then
        if Widgets.button("Run", x + w - 66, y, 62, 20) then
            GBUS.Events.fire("action:" .. key)
            Window.setStatus("ran " .. def.label)
        end
    end

    if Util.isText(def.desc) then
        Widgets.wrapped(def.desc, x, y + 44, w, 22)
    end
    return rowHeight(def)
end

---@return string[] keys visible under the current category + query
local function visibleSettings()
    local keys = {}
    local allKeys = GBUS.Settings.all()
    for _, key in ipairs(allKeys) do
        local def = GBUS.Settings.definition(key)
        if def then
            local want = MODULE_TO_CATEGORY[def.module]
            if want == Window.category and Util.matches(GBUS.Settings.searchText(key), Window.query) then
                keys[#keys + 1] = key
            end
        end
    end
    return keys
end

local function systemPanel(x, y, w)
    local consumed = 0
    Widgets.header("Compatibility", x, y, w)
    consumed = 26

    local report = GBUS.Capabilities.report()
    Widgets.label(
        "Probed " .. tostring(report.probed) .. " API symbols - "
        .. tostring(report.present) .. " present, "
        .. tostring(report.assumed) .. " unverified, "
        .. tostring(report.missing) .. " missing",
        x, y + consumed, w, "dim")
    consumed = consumed + 18

    Widgets.label("Config storage: " .. tostring(GBUS.Store.backend())
        .. " (" .. tostring(GBUS.Store.backendReason()) .. ")", x, y + consumed, w, "dim")
    consumed = consumed + 18

    local platform = apiValue("File", "GetCurrentPlatform")
    if Util.isText(platform) then
        Widgets.label("Platform: " .. platform, x, y + consumed, w, "dim")
        consumed = consumed + 18
    end
    local scene = GBUS.Sandbox and GBUS.Sandbox.currentScene()
    if Util.isText(scene) then
        Widgets.label("Scene: " .. scene, x, y + consumed, w, "dim")
        consumed = consumed + 18
    end

    if GBUS.Settings.get("ui.showUnsupported") then
        for _, entry in ipairs(report.entries) do
            if entry.state == "missing" then
                Widgets.label("missing: " .. entry.path, x, y + consumed, w - 10, "bad")
                consumed = consumed + 15
            end
        end
    end
    consumed = consumed + 8

    Widgets.header("Modules", x, y + consumed, w)
    consumed = consumed + 26
    for _, module in ipairs(GBUS.Registry.summary()) do
        local errors = module.errors or 0
        local color = errors > 0 and "bad" or (module.enabled and "good" or "dim")
        Widgets.label(module.name .. " [" .. (module.enabled and "on" or "off") .. "]"
            .. (errors > 0 and (" " .. errors .. " err") or ""), x, y + consumed, w - 78, color)
        if Widgets.button(module.enabled and "off" or "on", x + w - 62, y + consumed - 2, 58, 16) then
            GBUS.Registry.setEnabled(module.id, not module.enabled)
            Window.setStatus(module.name .. (module.enabled and " enabled" or " disabled"))
        end
        consumed = consumed + 18
    end
    return consumed
end

function Window.draw()
    if not Window.visible then return end
    if not Widgets.available() then return end

    local m = Theme.metrics
    local x, y = Window.clampPosition(
        GBUS.Settings.get("ui.posX"), GBUS.Settings.get("ui.posY"), m.width, m.height)
    local w, h = m.width, m.height

    Widgets.panel(x, y, w, h, "background")
    Widgets.panel(x + 4, y + 4, w - 8, m.headerHeight, "panel")
    if titleBar(x, y, w) then
        Window.visible = false
        return
    end

    sidebar(x + 6, y + m.headerHeight + 6, h - m.footerHeight - m.headerHeight)

    local listX = x + m.sidebarWidth + 14
    local listY = y + m.headerHeight + 6
    local listW = w - m.sidebarWidth - 18
    local listH = h - m.footerHeight - m.headerHeight - 14

    Widgets.panel(listX, listY, listW, listH, "panelAlt")

    -- Search box
    local newQuery = Widgets.textField("Search", listX + 6, listY + 6, listW - 12, Window.query)
    if newQuery ~= Window.query then
        Window.query = newQuery
        Window.scroll = 0
    end
    if Widgets.button(Window.showAdvanced and "advanced" or "basic",
        listX + listW - 76, listY + 26, 70, 18) then
        Window.showAdvanced = not Window.showAdvanced
        Window.scroll = 0
    end

    local contentTop = listY + 52
    local contentHeight = listH - 62
    Widgets.panel(listX + 4, contentTop - 6, listW - 8, contentHeight + 4, "panel")

    if Window.category == "System" then
        local consumed = systemPanel(listX + 10, contentTop + 4, listW - 20)
        Widgets.label(
            ("Game %s | mod v%s"):format(
                tostring(apiValue("File", "GetCurrentPlatform") or "unknown"),
                tostring(apiValue("File", "GetModVersion") or "?")
            ), listX + 10, contentTop + consumed + 10, listW - 20, "dim")
        return
    end

    local gui = Env.gui()
    local scrolling = gui ~= nil and GBUS.Capabilities.has("GUI.BeginScrollView")
        and GBUS.Capabilities.has("GUI.EndScrollView")
    if scrolling then
        Theme.pushBackground("panel")
        local ok = pcall(function()
            local scroll = Env.newVector2(0, Window.scroll)
            local updated = gui.BeginScrollView(scroll, listW - 6, contentHeight)
            if updated ~= nil then
                Window.scroll = math.max(0, Util.num(Env.axis(updated, "y", Window.scroll), Window.scroll))
            end
        end)
        Theme.resetColors()
        if not ok then
            scrolling = false
            Window.scroll = 0
        end
    end

    local keys = visibleSettings()
    if #keys == 0 then
        Widgets.label(
            "Nothing in this category matches '" .. Window.query .. "'.",
            listX + 12, contentTop + 8, listW - 24, "dim")
    end

    local cursor = 6
    local currentGroup = nil
    for _, key in ipairs(keys) do
        local def = GBUS.Settings.definition(key)
        if not def then
            -- skip
        elseif def.advanced and not Window.showAdvanced then
            -- hidden until advanced mode is enabled
        else
            if def.group ~= currentGroup then
                currentGroup = def.group
                Widgets.header(tostring(currentGroup), listX + 12, contentTop + cursor, listW - 24)
                cursor = cursor + 24
            end
            cursor = cursor + settingRow(key, listX + 12, contentTop + cursor, listW - 24)
            cursor = cursor + 6
        end
    end

    if scrolling then
        pcall(function() gui.EndScrollView() end)
    end

    if GBUS.Settings.get("ui.showLog") then
        local logY = y + h - m.footerHeight
        Widgets.panel(x + 4, logY, w - 8, m.footerHeight, "panel")
        Widgets.underline(x + 4, logY, w - 8, "border")
        Widgets.label(Window.statusLine, x + 12, logY + 6, w - 24, "dim")
    end
end

function Window.toggle()
    Window.visible = not Window.visible
    if not Window.visible and GBUS.Settings.get("ui.rememberPosition") then
        GBUS.save()
    end
end

function Window.setStatus(text)
    if Util.isText(text) then
        Window.statusLine = text:sub(1, 96)
    end
end

return Window