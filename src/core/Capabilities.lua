---
--- GoreBoxUtils.Core.Capabilities
---
--- Runtime API probing.
---
--- Nothing in this mod assumes a game API exists. Every feature declares the
--- dotted symbol paths it needs (`Physic.Gravity`, `GameObject.Copy`, ...) and
--- those paths are resolved against the live Lua environment.
---
--- Each path ends up in exactly one of three states:
---
---   present  - the symbol resolved to a function, table or userdata member
---   assumed  - the container exists but is userdata whose members cannot be
---              read through an index (MoonSharp hides them). The call is
---              attempted anyway; on success the path is promoted to verified.
---   missing  - the container itself is absent.
---
--- A feature is only ever reported as working after a call through it has
--- actually succeeded (`markVerified`).
---

local Capabilities = {}

-- Portable `unpack` (removed as a global in Lua 5.2+).
local Util_unpack = table.unpack or unpack

local cache = {}       -- path -> { value, state, verified }
local misses = {}     -- path -> true (missing only)

local STATE = { present = "present", assumed = "assumed", missing = "missing" }

---@param path string
---@param state string
---@param value any
local function remember(path, state, value)
    cache[path] = { value = value, state = state, verified = false }
    if state == STATE.missing then
        misses[path] = true
    else
        misses[path] = nil
    end
end

---@return table|nil the environment table used for lookups
local function globals()
    local ok, g = pcall(function() return _G end)
    if ok and type(g) == "table" then return g end
    if type(getfenv) == "function" then
        local okEnv, env = pcall(getfenv, 2)
        if okEnv and type(env) == "table" then return env end
    end
    return nil
end

---@param path string dotted path such as "GameObject.Copy"
---@return any|nil value
---@return string state
function Capabilities.resolve(path)
    if type(path) ~= "string" or path == "" then return nil, STATE.missing end
    if cache[path] then
        local entry = cache[path]
        return entry.value, entry.state
    end

    local g = globals()
    if not g then
        remember(path, STATE.missing, nil)
        return nil, STATE.missing
    end

    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end

    local cursor = g
    local broken = false
    for i = 1, #parts do
        local key = parts[i]
        local ok, value = pcall(function() return cursor[key] end)
        if ok and value == nil then
            broken = true
            break
        end
        if not ok then
            -- The container is userdata whose members cannot be indexed.
            -- Everything below this point is unverifiable from Lua.
            if i > 1 then
                remember(path, STATE.assumed, nil)
                return nil, STATE.assumed
            end
            broken = true
            break
        end
        cursor = value
    end

    if broken or cursor == nil or cursor == g then
        remember(path, STATE.missing, nil)
        return nil, STATE.missing
    end

    local state = (type(cursor) == "userdata") and STATE.assumed or STATE.present
    remember(path, state, cursor)
    return cursor, state
end

---@param path string
---@return string "present" | "assumed" | "missing"
function Capabilities.state(path)
    local _, state = Capabilities.resolve(path)
    return state
end

--- True when the path is either present or assumable. `missing` only means the
--- *container* is gone.
---@param path string
---@return boolean
function Capabilities.has(path)
    return Capabilities.state(path) ~= STATE.missing
end

--- True when a call through this path has actually succeeded.
---@param path string
---@return boolean
function Capabilities.verified(path)
    local entry = cache[path]
    return entry ~= nil and entry.state ~= STATE.missing and entry.verified == true
end

---@param path string
function Capabilities.markVerified(path)
    local entry = cache[path]
    if not entry then remember(path, STATE.assumed, nil) end
    cache[path] = cache[path] or { value = nil, state = STATE.assumed }
    cache[path].verified = true
    cache[path].state = STATE.present
    misses[path] = nil
end

--- Portable vararg pack (table.pack does not exist in Lua 5.1).
---@return table
local function pack(...)
    return { n = select("#", ...), ... }
end

--- Calls a probed path. Handles both plain functions and userdata singletons
--- (where the method is invoked as `Singleton.Method(...)`).
---@param path string
---@param ... any
---@return boolean ok, any result
function Capabilities.invoke(path, ...)
    local value, state = Capabilities.resolve(path)
    if state == STATE.missing then return false, nil end
    local args = pack(...)

    if type(value) == "function" then
        local ok, res = pcall(value, ...)
        if ok then Capabilities.markVerified(path) end
        return ok, res
    end

    -- userdata: split "Container.member" and call member directly.
    local separator = path:match("^.*%.")
    local method = path:match("[^%.]+$")
    local containerPath = separator and separator:sub(1, #separator - 1) or nil
    if containerPath then
        local container = Capabilities.resolve(containerPath)
        local fn = nil
        pcall(function() fn = container[method] end)
        if type(fn) == "function" then
            local ok, res = pcall(fn, ...)
            if ok then Capabilities.markVerified(path) end
            return ok, res
        end
        -- Last resort: try the `obj:method(...)` form. The closure cannot use
        -- `...` directly, so the packed args are spliced back in.
        local ok, res = pcall(function()
            local call = container[method]
            if type(call) ~= "function" then error("not callable", 0) end
            return call(container, Util_unpack(args, 1, args.n))
        end)
        if ok then Capabilities.markVerified(path) end
        return ok, res
    end
    return false, nil
end

---@param path string
---@return boolean true when the path should be callable
function Capabilities.callable(path)
    local value, state = Capabilities.resolve(path)
    if state == STATE.missing or value == nil then return false end
    if type(value) == "function" then return true end
    if state == STATE.assumed then return true end
    if type(value) == "table" then return rawget(value, "__call") ~= nil end
    return false
end

function Capabilities.refresh()
    cache = {}
    misses = {}
end

---@return table map of missing path -> true
function Capabilities.misses()
    return misses
end

---@return table { entries, present, assumed, missing, probed }
function Capabilities.report()
    local paths = {}
    for path in pairs(cache) do paths[#paths + 1] = path end
    table.sort(paths)
    local entries = {}
    local counts = { present = 0, assumed = 0, missing = 0 }
    for _, path in ipairs(paths) do
        local entry = cache[path]
        entries[#entries + 1] = {
            path = path,
            state = entry.state,
            verified = entry.verified == true,
        }
        if entry.state ~= STATE.missing then
            counts[entry.state] = counts[entry.state] + 1
        else
            counts.missing = counts.missing + 1
        end
    end
    return {
        entries = entries,
        present = counts.present,
        assumed = counts.assumed,
        missing = counts.missing,
        probed = #paths,
    }
end

--- Probes a list of paths eagerly. Used at boot so the compatibility report in
--- the UI is populated before the user opens any feature panel.
---@param paths table array of dotted symbol paths
---@return integer number probed
function Capabilities.probeList(paths)
    if type(paths) ~= "table" then return 0 end
    local probed = 0
    for _, path in ipairs(paths) do
        if type(path) == "string" then
            Capabilities.resolve(path)
            probed = probed + 1
        end
    end
    return probed
end

--- Declarative feature gate.
---@param paths table array of dotted symbol paths
---@return boolean ok, string[] missing
function Capabilities.gate(paths)
    if type(paths) ~= "table" then return true, {} end
    local missing = {}
    for _, path in ipairs(paths) do
        if not Capabilities.has(path) then missing[#missing + 1] = path end
    end
    return #missing == 0, missing
end

return Capabilities