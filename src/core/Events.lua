---
--- GoreBoxUtils.Core.Events
--- Tiny synchronous pub/sub used for action buttons and setting changes.
--- Listeners are stored weakly-ish (plain table) and pruned on dispose.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log

local Events = {}

Events.listeners = {}

---@param topic string
---@param fn function
---@return boolean ok
function Events.on(topic, fn)
    if not Util.isText(topic) or type(fn) ~= "function" then return false end
    Events.listeners[topic] = Events.listeners[topic] or {}
    Events.listeners[topic][#Events.listeners[topic] + 1] = fn
    return true
end

---@param topic string
---@param ... any
---@return integer delivered
function Events.fire(topic, ...)
    local subs = Events.listeners[topic]
    if not subs then return 0 end
    local delivered = 0
    for _, fn in ipairs(subs) do
        local ok, err = pcall(fn, ...)
        if ok then
            delivered = delivered + 1
        else
            Log.error("handler for '%s' failed: %s", tostring(topic), tostring(err))
        end
    end
    return delivered
end

---@param topic string
function Events.clear(topic)
    Events.listeners[topic] = nil
end

function Events.clearAll()
    Events.listeners = {}
end

return Events