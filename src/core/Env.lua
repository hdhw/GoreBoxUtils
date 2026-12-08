---
--- GoreBoxUtils.Core.Env
---
--- Thin, defensive facade over every documented GoreBox Lua global.
---
--- Modules never touch `Physic`, `GameObject`, `GUI`, ... directly. They ask
--- Env for the object, get `nil` when the running build does not provide it,
--- and fall back. That is what keeps the mod from throwing on builds where a
--- subsystem (SceneManager, PlayerMaster, ...) is absent.
---

local GBUS = GBUS
local Util = GBUS.Util
local Capabilities = GBUS.Capabilities

local Env = {}

-- Runtime handles, resolved lazily and cached per scene.
local handles = {}
local resolvedScene = nil

--- Resolves (and memoises) a top-level singleton.
---@param name string e.g. "Physic"
---@return any|nil
local function handle(name)
    if handles[name] ~= nil then return handles[name] end
    local value = Capabilities.resolve(name)
    handles[name] = value
    return value
end

--- Drops memoised singletons. Called on scene changes so a rebuilt world does
--- not leave us holding stale userdata.
function Env.invalidate()
    handles = {}
    resolvedScene = nil
end

---@return any|nil the Physic singleton
function Env.physic() return handle("Physic") end

---@return any|nil the GameObject module
function Env.gameObject() return handle("GameObject") end

---@return any|nil the UI module
function Env.gui() return handle("GUI") end

---@return any|nil
function Env.transform() return handle("Transform") end

---@return any|nil Player singleton
function Env.player() return handle("Player") end

---@return any|nil PlayerMaster singleton
function Env.playerMaster() return handle("PlayerMaster") end

---@return any|nil EnvironmentMaster singleton
function Env.environment() return handle("EnvironmentMaster") end

---@return any|nil File module
function Env.file() return handle("File") end

---@return any|nil Debug singleton
function Env.debug() return handle("Debug") end

---@return any|nil Server singleton
function Env.server() return handle("Server") end

---@return any|nil SceneManager (optional, newer builds only)
function Env.sceneManager() return handle("SceneManager") end

---@return any|nil Input module
function Env.input() return handle("Input") end

---@return any|nil Time module
function Env.time() return handle("Time") end

---@return any|nil
function Env.vector3() return handle("Vector3") end

---@return any|nil
function Env.vector4() return handle("Vector4") end

---@return any|nil
function Env.vector2() return handle("Vector2") end

---@return any|nil
function Env.layerMask() return handle("LayerMask") end

---@return any|nil GUIStyle module
function Env.guiStyle() return handle("GUIStyle") end

---@return any|nil `Rect` helper (older builds); Vector4 is used as fallback.
function Env.rect() return handle("Rect") end

---@return any|nil the current mod host object (exposes Main.* helpers)
function Env.main() return handle("Main") end

-------------------------------- helpers --------------------------------

--- Reads a field from a singleton through pcall.
---@param moduleName string
---@param field string
---@return any|nil
function Env.read(moduleName, field)
    local obj = handle(moduleName)
    if obj == nil then return nil end
    local ok, value = pcall(function() return obj[field] end)
    if ok then return value end
    return nil
end

--- Writes a field on a singleton through pcall.
---@param moduleName string
---@param field string
---@param value any
---@return boolean
function Env.write(moduleName, field, value)
    local obj = handle(moduleName)
    if obj == nil then return false end
    local ok = pcall(function() obj[field] = value end)
    return ok
end

---@param moduleName string
---@param method string
---@param ... any
---@return boolean ok, any result
function Env.invoke(moduleName, method, ...)
    local ok, result = GBUS.Capabilities.invoke(moduleName .. "." .. method, ...)
    return ok, result
end

--- Portable vararg pack (table.pack does not exist in Lua 5.1).
---@return table
local function packArgs(...)
    return { n = select("#", ...), ... }
end

--- Calls a method on a singleton that was resolved as plain table/userdata.
--- Unlike `Env.invoke` this does not require the member to be readable, which
--- is what we need for userdata-backed modules such as `Input`.
---@param moduleName string
---@param method string
---@param ... any
---@return boolean ok, any result
function Env.callApi(moduleName, method, ...)
    local obj = handle(moduleName)
    if obj == nil then return false, nil end
    local args = packArgs(...)
    local fn = Env.field(obj, method)
    if type(fn) == "function" then
        local ok, res = pcall(fn, ...)
        if ok then GBUS.Capabilities.markVerified(moduleName .. "." .. method) end
        return ok, res
    end
    local ok, res = pcall(function()
        local call = obj[method]
        if type(call) ~= "function" then error("not callable", 0) end
        return call(obj, Util.unpack(args, 1, args.n))
    end)
    if ok then GBUS.Capabilities.markVerified(moduleName .. "." .. method) end
    return ok, res
end

--- Reads a field from any game object (Transform, Component, ...).
---@param obj any
---@param field string
---@return any|nil
function Env.field(obj, field)
    if obj == nil or type(obj) ~= "table" and type(obj) ~= "userdata" then return nil end
    local ok, value = pcall(function() return obj[field] end)
    if ok then return value end
    return nil
end

--- Writes a field on a game object.
---@param obj any
---@param field string
---@param value any
---@return boolean
function Env.setField(obj, field, value)
    if obj == nil then return false end
    local t = type(obj)
    if t ~= "table" and t ~= "userdata" then return false end
    local ok = pcall(function() obj[field] = value end)
    return ok
end

--- Generic method call on a Component-like game object.
--- Prefers the documented `CallMethod(name, args)` bridge and falls back to a
--- direct field call, because Component userdata does not always expose its
--- members through a plain table index.
---@param obj any
---@param method string
---@param args table|nil array of arguments (defaults to {})
---@return boolean ok, any result
function Env.callComponent(obj, method, args)
    if obj == nil or type(method) ~= "string" then return false, nil end
    args = args or {}
    local bridged = Env.field(obj, "CallMethod")
    if type(bridged) == "function" then
        local ok, res = pcall(bridged, method, args)
        if ok then return true, res end
    end
    local fn = Env.field(obj, method)
    if type(fn) == "function" then
        local ok, res = pcall(fn, Util.unpack(args, 1, #args))
        if ok then return true, res end
    end
    local ok, res = pcall(function() return obj[method](obj, Util.unpack(args, 1, #args)) end)
    return ok, res
end

--- Enumerates the public fields of a Component-like object.
---@param obj any
---@return table|nil array of field names
function Env.componentFields(obj)
    if obj == nil then return nil end
    local fn = Env.field(obj, "GetFields")
    if type(fn) ~= "function" then return nil end
    local ok, res = pcall(fn)
    if not ok or type(res) ~= "table" then return nil end
    return res
end

---@param obj any
---@param method string
---@param ... any
---@return boolean ok, any result
function Env.call(obj, method, ...)
    if obj == nil then return false, nil end
    local fn = Env.field(obj, method)
    if type(fn) ~= "function" then return false, nil end
    local ok, res = pcall(fn, ...)
    if not ok then return false, nil end
    return true, res
end

--- Vector3/Vector4/Vector2 constructors, with a plain-table fallback so the
--- rest of the mod keeps working when the vector globals are unavailable.
---@param x number
---@param y number
---@param z number
---@return table
function Env.newVector3(x, y, z)
    local v = Env.vector3()
    if v ~= nil then
        local ok, out = pcall(function() return v.New(x, y, z) end)
        if ok and out ~= nil then return out end
    end
    return { x = Util.num(x, 0), y = Util.num(y, 0), z = Util.num(z, 0), _fallback = true }
end

---@param x number
---@param y number
---@param z number
---@param w number
---@return table
function Env.newVector4(x, y, z, w)
    local v = Env.vector4()
    if v ~= nil then
        local ok, out = pcall(function() return v.New(x, y, z, w) end)
        if ok and out ~= nil then return out end
    end
    return { x = Util.num(x, 0), y = Util.num(y, 0), z = Util.num(z, 0), w = Util.num(w, 0), _fallback = true }
end

---@param x number
---@param y number
---@return table
function Env.newVector2(x, y)
    local v = Env.vector2()
    if v ~= nil then
        local ok, out = pcall(function() return v.New(x, y) end)
        if ok and out ~= nil then return out end
    end
    return { x = Util.num(x, 0), y = Util.num(y, 0), _fallback = true }
end

--- Reads x/y/z off either a real Vector3 or a fallback table.
---@param v any
---@param axis string
---@param default number
---@return number
function Env.axis(v, axis, default)
    if v == nil then return default end
    local ok, value = pcall(function() return v[axis] end)
    if ok and type(value) == "number" then return value end
    return default
end

--- Converts a Vector-like object into a plain, JSON-safe array of numbers.
--- Returns nil when the object carries no usable components.
---@param v any
---@return number[]|nil
function Env.toArray(v)
    if v == nil then return nil end
    local x = Env.axis(v, "x", nil)
    local y = Env.axis(v, "y", nil)
    local z = Env.axis(v, "z", nil)
    if x == nil and y == nil and z == nil then return nil end
    return { Util.num(x, 0), Util.num(y, 0), Util.num(z, 0) }
end

--- Number formatting helper used by the UI readouts.
---@param value number
---@param decimals integer
---@return string
function Env.formatNumber(value, decimals)
    decimals = decimals or 2
    if type(value) ~= "number" then return "n/a" end
    if value ~= value then return "NaN" end
    if math.abs(value) >= 1e9 then
        return string.format("%.2e", value)
    end
    return string.format("%." .. decimals .. "f", value)
end

return Env