---
--- GoreBoxUtils.Core.Util
--- Small, dependency-free helpers shared by every module.
--- Written for Lua 5.1 - 5.4 (MoonSharp-compatible):
---   * no `goto`, no `//`, no integer-division operators
---   * `table.unpack or unpack` for vararg expansion
---

local Util = {}

-- Portable `unpack` (removed as a global in Lua 5.4).
Util.unpack = table.unpack or unpack

--- Portable `type` that also survives odd sandbox overrides.
---@return string
function Util.type(v)
    return type(v)
end

function Util.isTable(v) return type(v) == "table" end
function Util.isString(v) return type(v) == "string" end
function Util.isNumber(v) return type(v) == "number" end
function Util.isBoolean(v) return type(v) == "boolean" end
function Util.isFunction(v) return type(v) == "function" end
function Util.isNil(v) return v == nil end

--- True for a usable non-empty string.
---@return boolean
function Util.isText(v)
    return type(v) == "string" and v ~= ""
end

---@param value any
---@return number default if value is not a number
function Util.num(value, default)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local n = tonumber(value)
        if n then return n end
    end
    return default
end

function Util.bool(value, default)
    if type(value) == "boolean" then return value end
    return default
end

---@return number
function Util.clamp(value, low, high)
    value = Util.num(value, low)
    if value < low then return low end
    if value > high then return high end
    return value
end

---@return number
function Util.lerp(a, b, t)
    return a + (b - a) * t
end

--- Rounds to `decimals` places, keeping a plain number (never a string).
---@return number
function Util.round(value, decimals)
    decimals = decimals or 0
    value = Util.num(value, 0)
    local mult = 10 ^ decimals
    return math.floor(value * mult + 0.5) / mult
end

---@return string
function Util.trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Util.startsWith(s, prefix)
    if type(s) ~= "string" or type(prefix) ~= "string" then return false end
    return s:sub(1, #prefix) == prefix
end

function Util.endsWith(s, suffix)
    if type(s) ~= "string" or type(suffix) ~= "string" then return false end
    if #s < #suffix then return false end
    return s:sub(-#suffix) == suffix
end

function Util.contains(s, needle)
    if type(s) ~= "string" or type(needle) ~= "string" then return false end
    return s:find(needle, 1, true) ~= nil
end

--- Splits on a plain-text separator.
---@return table
function Util.split(s, sep)
    local out = {}
    if type(s) ~= "string" then return out end
    local pattern = sep
    if type(pattern) ~= "string" or pattern == "" then
        for i = 1, #s do out[i] = s:sub(i, i) end
        return out
    end
    local start = 1
    while true do
        local i = s:find(pattern, start, true)
        if not i then
            out[#out + 1] = s:sub(start)
            break
        end
        out[#out + 1] = s:sub(start, i - 1)
        start = i + #pattern
    end
    return out
end

--- Escapes Lua pattern magic characters so a string can be used in patterns.
---@return string
function Util.escapePattern(s)
    return (s:gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%1"))
end

---@return string
function Util.upper(s)
    if type(s) ~= "string" then return "" end
    return s:upper()
end

--- @return string lowercased copy of s
function Util.upperName(s)
    return Util.upper(Util.trim(s))
end

--- Case-insensitive substring search, used by the settings search box.
---@return boolean
function Util.matches(text, query)
    if not Util.isText(query) then return true end
    if type(text) ~= "string" then return false end
    return Util.upper(text):find(Util.escapePattern(Util.upper(query)), 1, true) ~= nil
end

---@param t table
---@return table shallow copy
function Util.shallowCopy(t)
    local out = {}
    if type(t) ~= "table" then return out end
    for k, v in pairs(t) do out[k] = v end
    return out
end

---@param t table
---@return table recursive copy, dropping cycles
function Util.deepCopy(t, seen)
    if type(t) ~= "table" then return t end
    seen = seen or {}
    if seen[t] then return seen[t] end
    local out = {}
    seen[t] = out
    for k, v in pairs(t) do
        out[Util.deepCopy(k, seen)] = Util.deepCopy(v, seen)
    end
    return out
end

---@param t table
---@return number number of keys (hash or array part)
function Util.count(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do n = n + 1 end
    end
    return n
end

---@param t table
---@return boolean true when the table has no entries
function Util.isEmpty(t)
    return next(t) == nil
end

--- Deterministic key ordering so UI lists do not jitter between frames.
---@param t table
---@return table array of keys
function Util.sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

---@param t table
---@param value any
---@return boolean
function Util.indexOf(t, value)
    for i, v in ipairs(t) do
        if v == value then return i end
    end
    return nil
end

---@param t table
---@param index number
---@return any removed value
function Util.removeAt(t, index)
    if not t or index < 1 or index > #t then return nil end
    return table.remove(t, index)
end

--- Proxy table that returns a harmless default instead of erroring on
--- unknown keys. Used for defensive reads over game objects.
---@param base any
---@param default any
---@return table
function Util.readProxy(base, default)
    return setmetatable({}, {
        __index = function(_, key)
            local ok, v = pcall(function() return base[key] end)
            if ok and v ~= nil then return v end
            return default
        end,
        __newindex = function(_, key, value)
            pcall(function() base[key] = value end)
        end,
    })
end

--- Calls `fn` and swallows any runtime error (game APIs throw on bad input).
---@return boolean ok, any result
function Util.try(fn, ...)
    if type(fn) ~= "function" then return false, nil end
    local ok, res = pcall(fn, ...)
    if not ok then return false, nil end
    return true, res
end

--- Catches errors from a game call and re-runs it with pcall semantics.
---@return boolean ok, any result
function Util.call(fn, ...)
    if type(fn) ~= "function" then return false, nil end
    return pcall(fn, ...)
end

--- Formats with `string.format` but never raises on bad arguments.
---@return string
function Util.format(fmt, ...)
    local ok, s = pcall(string.format, fmt, ...)
    if ok and type(s) == "string" then return s end
    return tostring(fmt)
end

--- Keypress debounce helper (used for the UI hotkey).
function Util.KeyLatch()
    local down = false
    return {
        pressed = function(active)
            if active and not down then
                down = true
                return true
            elseif not active then
                down = false
            end
            return false
        end,
    }
end

---@param t table
---@param id any
---@return boolean
function Util.registerKey(t, id)
    t[id] = true
    return true
end

--- Stable 32-bit hash (FNV-1a) for short identifiers.
---@return integer
function Util.hash(s)
    local h = 2166136261
    for i = 1, #s do
        h = (h * 16777619 + s:byte(i)) % 4294967296
    end
    return h
end

return Util