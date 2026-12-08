---
--- GoreBoxUtils.Physics.JointBridge
---
--- Runtime discovery of rope / wire / constraint components.
---
--- The documented Lua API exposes no dedicated joint class, so this module
--- does not guess component names or field names. It *probes* the build:
---
---   1. candidate component names are tried through
---      `GameObject.FindAllByComponent(name)`;
---   2. for every component found, `Component.GetFields()` is read and cached;
---   3. only field names that actually exist are ever written.
---
--- If a build exposes none of the candidates, the physics panel reports
--- "no joint components found" instead of offering dead controls.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env

local JointBridge = {}

--- Unity joint component names commonly used by wire/rope tools. These are
--- *candidates*, never assumptions: each is verified at runtime.
JointBridge.candidates = {
    "SpringJoint", "ConfigurableJoint", "HingeJoint", "FixedJoint",
    "CharacterJoint", "DistanceJoint", "RopeJoint", "WireJoint",
}

--- Field names that, when present, control how strong a connection is.
JointBridge.strengthFields = { "breakForce", "breakTorque", "breakForceSetting" }

--- Field names that, when present, hold the linked body.
JointBridge.linkFields = { "connectedBody", "connectedArticulationBody", "connectedAnchor" }

--- Field names commonly found on rope-like components.
JointBridge.ropeFields = {
    "spring", "damper", "tolerance", "minDistance", "maxDistance",
    "length", "thickness", "segments", "enableCollision",
}

--- Cache of what this build actually exposes.
---  components = { [componentName] = true }
---  fields     = { [componentName] = { [fieldName] = true } }
---  samples    = { [componentName] = number }
JointBridge.scan = { components = {}, fields = {}, samples = {}, lastScan = 0 }

--- Number of GameObjects returned for a component name.
---@param componentName string
---@return integer
function JointBridge.count(componentName)
    local objects = Env.gameObject and GBUS.Env.field(GBUS.Env.gameObject(), "FindAllByComponent")
    if type(objects) ~= "function" then return 0 end
    local ok, result = pcall(objects, componentName)
    if not ok or type(result) ~= "table" then return 0 end
    return #result
end

--- Refreshes the discovery cache. Rate-limited by the caller.
---@param force boolean
---@return table cache
function JointBridge.scanBuild(force)
    local now = GBUS.Time and GBUS.Time.realtime() or 0
    if not force and (now - JointBridge.scan.lastScan) < 2 then
        return JointBridge.scan
    end
    JointBridge.scan.lastScan = now

    local components = {}
    local fields = {}
    local samples = {}

    for _, name in ipairs(JointBridge.candidates) do
        local ok, result = pcall(function()
            local go = GBUS.Env.gameObject()
            return go.FindAllByComponent(name)
        end)
        if ok and type(result) == "table" and #result > 0 then
            components[name] = true
            samples[name] = #result
            local discovered = {}
            for _, go in ipairs(result) do
                local okComp, component = pcall(function()
                    return go.GetComponent(name)
                end)
                if okComp and component ~= nil then
                    local fieldList = GBUS.Env.componentFields(component)
                    if type(fieldList) == "table" then
                        for _, field in ipairs(fieldList) do
                            discovered[field] = true
                        end
                    end
                end
            end
            fields[name] = discovered
        end
    end

    JointBridge.scan.components = components
    JointBridge.scan.fields = fields
    JointBridge.scan.samples = samples
    return JointBridge.scan
end

---@param componentName string
---@return boolean
function JointBridge.hasComponent(componentName)
    JointBridge.scanBuild(false)
    return JointBridge.scan.components[componentName] == true
end

---@param componentName string
---@return table array of discovered field names (sorted)
function JointBridge.fieldsOf(componentName)
    JointBridge.scanBuild(false)
    local discovered = JointBridge.scan.fields[componentName]
    local out = {}
    if type(discovered) == "table" then
        for name in pairs(discovered) do out[#out + 1] = name end
        table.sort(out)
    end
    return out
end

---@param componentName string
---@param fieldName string
---@return boolean
function JointBridge.hasField(componentName, fieldName)
    JointBridge.scanBuild(false)
    local discovered = JointBridge.scan.fields[componentName]
    return type(discovered) == "table" and discovered[fieldName] == true
end

--- Walks every discovered joint component of every supported type.
---@param fn fun(go:GameObject, componentName:string, component:any):boolean
---@return integer visited
function JointBridge.forEach(fn)
    JointBridge.scanBuild(false)
    local visited = 0
    for name in pairs(JointBridge.scan.components) do
        local ok, result = pcall(function()
            local go = GBUS.Env.gameObject()
            return go.FindAllByComponent(name)
        end)
        if ok and type(result) == "table" then
            for _, go in ipairs(result) do
                local okComp, component = pcall(function() return go.GetComponent(name) end)
                if okComp and component ~= nil then
                    visited = visited + 1
                    if fn(go, name, component) == true then
                        return visited
                    end
                end
            end
        end
    end
    return visited
end

--- Reads a field off a component, tolerating userdata that hides members.
---@param component any
---@param field string
---@return any|nil
function JointBridge.read(component, field)
    if component == nil then return nil end
    -- Documented bridge first: `Component.GetField(name)`.
    local getter = GBUS.Env.field(component, "GetField")
    if type(getter) == "function" then
        local ok, value = pcall(getter, field)
        if ok then return value end
    end
    return GBUS.Env.field(component, field)
end

--- Writes a field off a component.
---@param component any
---@param field string
---@param value any
---@return boolean
function JointBridge.write(component, field, value)
    if component == nil then return false end
    local setter = GBUS.Env.field(component, "SetField")
    if type(setter) == "function" then
        local ok = pcall(setter, field, value)
        if ok then return true end
    end
    return GBUS.Env.setField(component, field, value)
end

--- Severs every discovered link, either by clearing the link field or by
--- removing the joint component from its GameObject.
---@param mode string "link" | "destroy"
---@return integer affected
function JointBridge.severAll(mode)
    local affected = 0
    JointBridge.forEach(function(go, componentName, component)
        local done = false
        for _, field in ipairs(JointBridge.linkFields) do
            if JointBridge.hasField(componentName, field) then
                if JointBridge.write(component, field, nil) then
                    done = true
                end
            end
        end
        if (not done) or mode == "destroy" then
            local ok = pcall(function() go.Destroy() end)
            if ok then done = true end
        end
        if done then affected = affected + 1 end
        return false
    end)
    Log.debug("severed %d joint(s) via %s", affected, tostring(mode))
    return affected
end

--- Applies a strength multiplier to every discovered strength field.
--- Only fields the build actually reports are written.
---@param multiplier number
---@return integer affected
function JointBridge.applyStrength(multiplier)
    local affected = 0
    multiplier = Util.num(multiplier, 1)
    JointBridge.forEach(function(go, componentName, component)
        local objectKey = nil
        pcall(function()
            local getter = GBUS.Env.field(go, "GetInstanceID")
            if type(getter) == "function" then objectKey = tostring(getter()) end
        end)
        for _, field in ipairs(JointBridge.strengthFields) do
            if JointBridge.hasField(componentName, field) then
                local base
                if objectKey ~= nil and JointBridge.scan.baseline then
                    base = JointBridge.scan.baseline[objectKey .. ":" .. componentName .. ":" .. field]
                elseif JointBridge.scan.baseline then
                    base = JointBridge.scan.baseline[componentName .. ":" .. field]
                end
                if base == nil then base = Util.num(JointBridge.read(component, field), nil) end
                if base ~= nil then
                    if JointBridge.write(component, field, base * multiplier) then
                        affected = affected + 1
                    end
                end
            end
        end
        return false
    end)
    return affected
end

--- Records the current strength values so the multiplier is always relative
--- to the build's own defaults rather than compounding.
--- Keys are per-object (`GameObject.GetInstanceID()`), falling back to a
--- per-component key on builds that do not expose instance IDs.
function JointBridge.captureBaseline()
    JointBridge.scan.baseline = {}
    JointBridge.forEach(function(go, componentName, component)
        local objectKey = nil
        pcall(function()
            local getter = GBUS.Env.field(go, "GetInstanceID")
            if type(getter) == "function" then objectKey = tostring(getter()) end
        end)
        for _, field in ipairs(JointBridge.strengthFields) do
            if JointBridge.hasField(componentName, field) then
                local current = JointBridge.read(component, field)
                local key
                if objectKey ~= nil then
                    key = objectKey .. ":" .. componentName .. ":" .. field
                else
                    key = componentName .. ":" .. field
                end
                JointBridge.scan.baseline[key] = Util.num(current, nil)
            end
        end
        return false
    end)
end

---@return table summary for the UI
function JointBridge.summary()
    local scan = JointBridge.scanBuild(false)
    local names = {}
    for name in pairs(scan.components) do names[#names + 1] = name end
    table.sort(names)
    return {
        components = names,
        total = Util.count(scan.components),
        supported = Util.count(scan.components) > 0,
    }
end

return JointBridge