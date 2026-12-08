---
--- GoreBoxUtils.Config.Settings
---
--- Declarative settings model shared by every feature module.
---
--- A module declares its settings once (key, type, label, description, range)
--- and gets the renderer, validation, search indexing and persistence for
--- free. Types:
---
---   boolean  -> toggle switch            (GUI.Toggle)
---   number   -> slider + numeric readout (GUI.SliderRect)
---   integer  -> slider, integral steps
---   string   -> text field               (GUI.TextField)
---   enum     -> cycling button list     (fixed option set)
---   action   -> button that runs a callback
---   info     -> read-only status row
---

local GBUS = GBUS
local Util = GBUS.Util

local Settings = {}

Settings.types = {
    boolean = true, number = true, integer = true,
    string = true, enum = true, action = true, info = true,
}

local defaults = {}      -- key -> default value
local definitions = {}   -- key -> definition table (ordered by `order`)
local values = {}        -- key -> current value
local listeners = {}     -- key -> { fn, ... }

---@param definition table
---   { key, type, label, desc, module, group, order, default, min, max,
---     step, options = { {value, label} }, advanced = bool, action = fn }
function Settings.define(definition)
    if type(definition) ~= "table" then return false end
    local key = definition.key
    if type(key) ~= "string" or key == "" then return false end
    local t = definition.type or "boolean"
    if not Settings.types[t] then
        t = "boolean"
        definition.type = t
    end
    if not Util.isString(definition.label) then definition.label = key end
    if not Util.isString(definition.desc) then definition.desc = "" end
    if not Util.isString(definition.module) then definition.module = "core" end
    if not Util.isString(definition.group) then definition.group = "General" end
    if type(definition.order) ~= "number" then definition.order = 100 end
    if type(definition.advanced) ~= "boolean" then definition.advanced = false end

    local def = Util.shallowCopy(definition)
    if def.default == nil then
        if t == "boolean" then def.default = false
        elseif t == "number" or t == "integer" then def.default = def.min or 0
        elseif t == "string" then def.default = ""
        elseif t == "enum" then
            def.default = (def.options and def.options[1] and def.options[1].value) or ""
        end
    end
    definitions[key] = def
    defaults[key] = def.default
    if values[key] == nil then values[key] = def.default end
    return true
end

---@param key string
---@return any current value (or the default when never set)
function Settings.get(key)
    if values[key] ~= nil then return values[key] end
    return defaults[key]
end

---@param key string
---@param value any
---@param silent boolean skip persistence + listeners
---@return boolean changed
function Settings.set(key, value, silent)
    local def = definitions[key]
    if not def then return false end
    local coerced = Settings.coerce(def, value)
    if coerced == nil then return false end
    if values[key] == coerced then return false end
    values[key] = coerced
    if not silent then
        local subs = listeners[key]
        if subs then
            for _, entry in ipairs(subs) do
                pcall(entry.fn, coerced, entry)
            end
        end
    end
    return true
end

--- Clamps / converts an incoming value to the declared type.
---@return any|nil
function Settings.coerce(def, value)
    local t = def.type
    if t == "boolean" then
        if type(value) == "boolean" then return value end
        if value == "true" then return true end
        if value == "false" then return false end
        return nil
    end
    if t == "number" then
        local n = Util.num(value, nil)
        if n == nil then return nil end
        if def.min ~= nil and n < def.min then n = def.min end
        if def.max ~= nil and n > def.max then n = def.max end
        return n
    end
    if t == "integer" then
        local n = Util.num(value, nil)
        if n == nil then return nil end
        n = math.floor(n + 0.5)
        if def.min ~= nil and n < def.min then n = def.min end
        if def.max ~= nil and n > def.max then n = def.max end
        return n
    end
    if t == "string" then
        if type(value) ~= "string" then value = tostring(value) end
        if def.maxLength and #value > def.maxLength then
            value = value:sub(1, def.maxLength)
        end
        return value
    end
    if t == "enum" then
        if type(def.options) ~= "table" or #def.options == 0 then return nil end
        for _, option in ipairs(def.options) do
            if option.value == value then return value end
        end
        return nil
    end
    if t == "info" then return value end
    if t == "action" then return value end
    return value
end

---@param key string
---@param fn function
---@return boolean registered
function Settings.onChange(key, fn)
    if type(fn) ~= "function" then return false end
    listeners[key] = listeners[key] or {}
    listeners[key][#listeners[key] + 1] = { fn = fn }
    return true
end

---@return table map of key -> value for every setting that has a value
function Settings.snapshot()
    local out = {}
    for key in pairs(defaults) do
        local v = Settings.get(key)
        if v ~= nil then out[key] = v end
    end
    return out
end

---@param data table
---@return integer number of keys applied
function Settings.restore(data)
    if type(data) ~= "table" then return 0 end
    local applied = 0
    for k, v in pairs(data) do
        if definitions[k] ~= nil then
            local ok = Settings.set(k, v, true)
            if ok then applied = applied + 1 end
        end
    end
    return applied
end

---@param key string
function Settings.reset(key)
    local def = definitions[key]
    if not def then return end
    values[key] = def.default
end

function Settings.resetAll()
    for key in pairs(defaults) do Settings.reset(key) end
end

---@return table definitions ordered by module, group then order
function Settings.all()
    local keys = {}
    for key in pairs(definitions) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local da, db = definitions[a], definitions[b]
        if da.module ~= db.module then return tostring(da.module) < tostring(db.module) end
        if da.group ~= db.group then return tostring(da.group) < tostring(db.group) end
        if da.order ~= db.order then return da.order < db.order end
        return a < b
    end)
    return keys, definitions
end

---@param key string
---@return table|nil definition
function Settings.definition(key)
    return definitions[key]
end

--- Search index entry for a key.
---@param key string
---@return string haystack used by the settings search box
function Settings.searchText(key)
    local def = definitions[key]
    if not def then return "" end
    local parts = { tostring(def.label), tostring(def.desc), tostring(def.module), tostring(def.group), key }
    return table.concat(parts, " ")
end

--- Re-arms listeners after a config load without persisting again.
function Settings.flush()
    for key, subs in pairs(listeners) do
        local value = Settings.get(key)
        if value ~= nil then
            for _, entry in ipairs(subs) do pcall(entry.fn, value, entry) end
        end
    end
end

return Settings