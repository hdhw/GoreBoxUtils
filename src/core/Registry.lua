---
--- GoreBoxUtils.Core.Registry
---
--- Module lifecycle host. Every feature module is registered here and gets:
---   * isolated error handling (a throwing module never breaks the game),
---   * its own tick budget (nothing runs every frame unless it needs to),
---   * ordered initialisation and deterministic shutdown.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log

local Registry = {}

Registry.modules = {}     -- id -> module record
Registry.order = {}       -- initialisation order
Registry.initialised = false

---@param module table
---   { id, name, category, description, enabledByDefault,
---     init = fn(ctx), tick = fn(ctx, dt), gui = fn(ctx), dispose = fn(ctx) }
---@return boolean ok
function Registry.register(module)
    if type(module) ~= "table" then return false end
    if not Util.isText(module.id) then return false end
    if Registry.modules[module.id] then
        Log.warn("duplicate module id '%s' ignored", module.id)
        return false
    end
    module.name = module.name or module.id
    module.category = module.category or "Core"
    module.description = module.description or ""
    module.enabledByDefault = module.enabledByDefault ~= false
    module.errors = 0
    module.lastError = nil
    module.enabled = false

    Registry.modules[module.id] = module
    Registry.order[#Registry.order + 1] = module.id
    return true
end

---@param id string
---@return table|nil
function Registry.get(id)
    return Registry.modules[id]
end

---@return table array of module records in init order
function Registry.list()
    local out = {}
    for _, id in ipairs(Registry.order) do
        out[#out + 1] = Registry.modules[id]
    end
    return out
end

---@return table modules grouped by category
function Registry.byCategory()
    local groups = {}
    for _, module in ipairs(Registry.list()) do
        groups[module.category] = groups[module.category] or {}
        groups[module.category][#groups[module.category] + 1] = module
    end
    return groups
end

--- Runs `fn` under pcall and logs a failure instead of propagating it.
---@param moduleId string
---@param phase string
---@param fn function
---@return boolean ok
local function guard(moduleId, phase, fn)
    if type(fn) ~= "function" then return true end
    local ok, err = pcall(fn)
    if ok then return true end
    local module = Registry.modules[moduleId]
    if module then
        module.errors = module.errors + 1
        module.lastError = tostring(err)
        -- Repeated failure disables the module to protect frame time.
        if module.errors >= 25 then
            module.enabled = false
            Log.error("module '%s' disabled after 25 errors: %s", moduleId, tostring(err))
        end
    end
    Log.error("%s.%s failed: %s", tostring(moduleId), tostring(phase), tostring(err))
    return false
end

---@param id string
---@return boolean enabled
function Registry.isEnabled(id)
    local module = Registry.modules[id]
    return module ~= nil and module.enabled
end

---@param id string
---@param value boolean
function Registry.setEnabled(id, value)
    local module = Registry.modules[id]
    if not module then return false end
    value = value == true
    if module.enabled == value then return true end
    if value then
        module.enabled = true
        if Registry.initialised then
            guard(id, "init", function()
                if module.init then module.init(GBUS.ctx) end
            end)
        end
        Log.debug("module '%s' enabled", id)
    else
        guard(id, "dispose", function()
            if module.dispose then module.dispose(GBUS.ctx) end
        end)
        module.enabled = false
        Log.debug("module '%s' disabled", id)
    end
    return true
end

---@return table summary for the UI
function Registry.summary()
    local out = {}
    for _, module in ipairs(Registry.list()) do
        out[#out + 1] = {
            id = module.id,
            name = module.name,
            category = module.category,
            enabled = module.enabled,
            errors = module.errors,
            lastError = module.lastError,
            description = module.description,
        }
    end
    return out
end

--- Initialises every registered module in order.
---@return integer number of modules that initialised cleanly
function Registry.initAll()
    local ok = 0
    for _, id in ipairs(Registry.order) do
        local module = Registry.modules[id]
        if module.enabledByDefault then
            module.enabled = true
            if guard(id, "init", function()
                if module.init then module.init(GBUS.ctx) end
            end) then
                ok = ok + 1
            end
        end
    end
    Registry.initialised = true
    Log.info("%d/%d modules initialised", ok, #Registry.order)
    return ok
end

--- Fan-out tick. Only enabled modules with a `tick` are invoked.
---@param dt number seconds since the previous tick
function Registry.tickAll(dt)
    for _, id in ipairs(Registry.order) do
        local module = Registry.modules[id]
        if module.enabled and type(module.tick) == "function" then
            guard(id, "tick", function()
                module.tick(GBUS.ctx, dt)
            end)
        end
    end
end

--- Fan-out GUI draw.
function Registry.guiAll()
    for _, id in ipairs(Registry.order) do
        local module = Registry.modules[id]
        if module.enabled and type(module.gui) == "function" then
            guard(id, "gui", function() module.gui(GBUS.ctx) end)
        end
    end
end

--- Fan-out scene change.
---@param oldScene string|nil
---@param newScene string|nil
function Registry.sceneChangedAll(oldScene, newScene)
    GBUS.Env.invalidate()
    GBUS.Capabilities.refresh()
    for _, id in ipairs(Registry.order) do
        local module = Registry.modules[id]
        if module.enabled and type(module.onSceneChanged) == "function" then
            guard(id, "onSceneChanged", function() module.onSceneChanged(GBUS.ctx, oldScene, newScene) end)
        end
    end
end

--- Ordered shutdown: everything a module started is undone here.
function Registry.disposeAll()
    for i = #Registry.order, 1, -1 do
        local id = Registry.order[i]
        local module = Registry.modules[id]
        if module.enabled then
            guard(id, "dispose", function()
                if module.dispose then module.dispose(GBUS.ctx) end
            end)
            module.enabled = false
        end
    end
    Registry.initialised = false
    Log.info("all modules disposed")
end

---@return table { id, name, enabled, errors, lastError }[]
function Registry.health()
    return Registry.summary()
end

return Registry