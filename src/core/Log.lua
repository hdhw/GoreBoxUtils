---
--- GoreBoxUtils.Core.Log
--- Tiny levelled logger. Routes to the game's Debug.Log when available and
--- keeps a bounded ring buffer for the in-game log viewer in the UI.
---

local Log = {}

Log.levels = { trace = 1, debug = 2, info = 3, warn = 4, error = 5 }
Log.order = { "trace", "debug", "info", "warn", "error" }
Log.minLevel = Log.levels.debug
Log.maxEntries = 300
Log.buffer = {}
Log.count = 0
Log.dropped = 0

-- Prefix used for every line so the mod is easy to grep in the game console.
Log.prefix = "[GoreBoxUtils]"

--- `string.format` with a fallback so a bad format string can never crash a hook.
---@param fmt string
---@param ... any
---@return string
local function concatArgs(fmt, ...)
    if select("#", ...) == 0 then return tostring(fmt) end
    local ok, s = pcall(string.format, fmt, ...)
    if ok and type(s) == "string" then return s end
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    return tostring(fmt) .. " " .. table.concat(parts, " ")
end

---@param levelName string
---@param text string
function Log.write(levelName, text)
    local level = Log.levels[levelName] or Log.levels.info
    if level < Log.minLevel then return end

    Log.count = Log.count + 1
    local entry = {
        index = Log.count,
        level = levelName,
        text = tostring(text),
        realtime = nil,
    }
    Log.buffer[#Log.buffer + 1] = entry
    if #Log.buffer > Log.maxEntries then
        table.remove(Log.buffer, 1)
        Log.dropped = Log.dropped + 1
    end

    -- Respect a higher floor when running inside the test harness.
    local ok = pcall(function()
        if Debug and Debug.Log then
            Debug.Log(Log.prefix .. " " .. entry.text)
        end
    end)
    if not ok or not (Debug and Debug.Log) then
        print(Log.prefix .. " " .. entry.text)
    end
end

function Log.trace(fmt, ...) Log.write("trace", concatArgs(fmt, ...)) end
function Log.debug(fmt, ...) Log.write("debug", concatArgs(fmt, ...)) end
function Log.info(fmt, ...) Log.write("info", concatArgs(fmt, ...)) end
function Log.warn(fmt, ...) Log.write("warn", concatArgs(fmt, ...)) end

function Log.error(fmt, ...)
    Log.write("error", concatArgs(fmt, ...))
end

---@param n integer number of entries to return (default: all)
---@return table
function Log.tail(n)
    local out = {}
    local from = math.max(1, #Log.buffer - (n or Log.maxEntries) + 1)
    for i = from, #Log.buffer do out[#out + 1] = Log.buffer[i] end
    return out
end

function Log.clear()
    Log.buffer = {}
end

return Log