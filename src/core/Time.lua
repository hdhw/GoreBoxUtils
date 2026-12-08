---
--- GoreBoxUtils.Core.Time
--- One source of truth for "now".
---
--- Features need a clock that keeps running (cut cooldowns, scan throttles,
--- status timers). The game exposes `Time.GetRealTimeMs()`; when that is
--- unavailable we fall back to `os.clock()`, which MoonSharp also provides.
--- Without this module every relative timestamp would be zero and every
--- cooldown in the mod would fire forever.
---

local GBUS = GBUS

local Time = {}

local source = "uninitialised"
local supported = false

---@return number milliseconds, monotonically non-decreasing
function Time.realtime()
    if not supported then return os.clock() * 1000 end
    local ok, value = pcall(function() return Time_GetValue end)
    if ok and type(value) == "number" then return value end
    return os.clock() * 1000
end

-- The handle is captured once; `Time` is a userdata singleton whose members
-- may not be indexable, so both spellings are tried at init.
local Time_GetValue = nil

function Time.init()
    local api = rawget(_G, "Time")
    if api ~= nil then
        local direct = nil
        pcall(function() direct = api.GetRealTimeMs end)
        if type(direct) == "function" then
            Time_GetValue = direct
            source = "Time.GetRealTimeMs"
            supported = true
            return
        end
        -- userdata: call through the object, as MoonSharp requires.
        local ok, value = pcall(function() return api.GetRealTimeMs(api) end)
        if ok and type(value) == "number" then
            Time_GetValue = function() return api.GetRealTimeMs(api) end
            source = "Time.GetRealTimeMs (instance call)"
            supported = true
            return
        end
    end
    source = "os.clock"
    supported = false
end

---@return string which clock is in use
function Time.source()
    return source
end

---@return boolean
function Time.supported()
    return supported
end

return Time