---
--- GoreBoxUtils.Objects.Objects
--- Object utilities: duplicate, freeze, reset, save / load collections.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target
local Collections = GBUS.Collections

local Objects = {}

Objects.requires = {
    duplicate = { "GameObject.Copy" },
    spawn = { "GameObject.Instantiate", "GameObject.GetSpawnPath" },
    spawnLocal = { "GameObject.InstantiateLocal" },
    freeze = { "GameObject.GetComponent", "Component.SetField" },
    move = { "Transform.Position", "Transform.LocalPosition" },
    create = { "GameObject.Create" },
    delete = { "GameObject.Destroy" },
}

Objects.state = {
    lastAction = "ready",
    lastActionAt = 0,
    frozen = {},      -- [go] = true for objects frozen by this mod
    baselines = {},   -- [go] = { position, rotation, scale }
}

---@param opts table
---@return GameObject[] targets, table meta
function Objects.currentTargets(opts)
    opts = opts or {}
    return Target.resolve({
        strategy = opts.strategy or GBUS.Settings.get("target.strategy"),
        range = opts.range or GBUS.Settings.get("target.range"),
        query = opts.query or GBUS.Settings.get("target.query"),
    })
end

--- Remembers the spawn transform so "reset position" has something to restore.
---@param go GameObject
function Objects.remember(go)
    if Objects.state.baselines[go] then return end
    local transform = Env.field(go, "Transform")
    if transform == nil then return end
    local entry = {
        position = Env.field(transform, "Position"),
        rotation = Env.field(transform, "Rotation"),
        localPosition = Env.field(transform, "LocalPosition"),
        scale = Env.field(transform, "LocalScale"),
    }
    Objects.state.baselines[go] = entry
    -- Capping keeps long sessions from growing the table without bound.
    local count = 0
    for _ in pairs(Objects.state.baselines) do count = count + 1 end
    if count > 500 then
        for key in pairs(Objects.state.baselines) do
            Objects.state.baselines[key] = nil
            break
        end
    end
end

---@param go GameObject
---@return boolean ok, string note
function Objects.duplicate(go)
    if go == nil then return false, "no target" end
    if not GBUS.Capabilities.has("GameObject.Copy") then
        return false, "GameObject.Copy unavailable"
    end
    local copy = nil
    pcall(function() copy = go.Copy(go) end)
    if copy == nil then
        pcall(function() copy = GBUS.Env.gameObject().Copy(go) end)
    end
    if copy == nil then return false, "copy call returned nothing" end
    Objects.remember(copy)
    Objects.state.lastAction = "duplicated " .. Target.describe(go)
    return true, Objects.state.lastAction
end

--- Freeze = making the object kinematic. That needs a Rigidbody component on
--- the object; whether the build attaches one is probed per object.
---@param go GameObject
---@param value boolean
---@return boolean ok, string note
function Objects.setFrozen(go, value)
    if go == nil then return false, "no target" end
    local rigidbody = nil
    pcall(function() rigidbody = go.GetComponent("Rigidbody") end)
    if rigidbody == nil then
        pcall(function() rigidbody = go.GetComponentInChildren("Rigidbody") end)
    end
    if rigidbody == nil then
        return false, "no Rigidbody component on target"
    end
    local field = GBUS.Env.field(rigidbody, "isKinematic")
    if field == nil then
        local setter = GBUS.Env.field(rigidbody, "SetField")
        if type(setter) ~= "function" then
            return false, "Rigidbody has no isKinematic field"
        end
        local ok = pcall(setter, "isKinematic", value == true)
        if not ok then return false, "could not set isKinematic" end
    else
        local ok = GBUS.Env.setField(rigidbody, "isKinematic", value == true)
        if not ok then return false, "could not set isKinematic" end
    end
    if value then
        Objects.state.frozen[go] = true
        Objects.pruneReferences()
    else
        Objects.state.frozen[go] = nil
    end
    Objects.state.lastAction = (value and "froze " or "unfroze ") .. Target.describe(go)
    return true, Objects.state.lastAction
end

--- Restores the remembered transform.
---@param go GameObject
---@return boolean ok, string note
function Objects.resetTransform(go)
    if go == nil then return false, "no target" end
    local baseline = Objects.state.baselines[go]
    if baseline == nil then
        Objects.remember(go)
        baseline = Objects.state.baselines[go]
    end
    local transform = Env.field(go, "Transform")
    if transform == nil or baseline == nil then return false, "no transform" end

    local applied = 0
    if baseline.position ~= nil and GBUS.Capabilities.has("Transform.Position") then
        if GBUS.Env.setField(transform, "Position", baseline.position) then applied = applied + 1 end
    end
    if baseline.rotation ~= nil and GBUS.Capabilities.has("Transform.Rotation") then
        if GBUS.Env.setField(transform, "Rotation", baseline.rotation) then applied = applied + 1 end
    end
    if baseline.scale ~= nil and GBUS.Capabilities.has("Transform.LocalScale") then
        if GBUS.Env.setField(transform, "LocalScale", baseline.scale) then applied = applied + 1 end
    end
    Objects.state.lastAction = "reset " .. Target.describe(go) .. " (" .. applied .. " field(s))"
    if applied == 0 then return false, "no writable transform fields" end
    return true, Objects.state.lastAction
end

--- Portable description of a live object.
---@param go GameObject
---@return table|nil
function Objects.capture(go)
    local transform = Env.field(go, "Transform")
    if transform == nil then return nil end
    local spawnPath = nil
    pcall(function() spawnPath = go.GetSpawnPath() end)
    local entry = {
        spawnPath = Util.isText(spawnPath) and spawnPath or nil,
        name = Target.describe(go),
        position = Env.toArray(Env.field(transform, "Position")),
        rotation = Env.toArray(Env.field(transform, "Rotation")),
        scale = Env.toArray(Env.field(transform, "LocalScale")),
        active = Env.field(go, "Active"),
    }
    return entry
end

--- Rebuilds a captured object in the world.
---@param entry table
---@return GameObject|nil
function Objects.spawnEntry(entry)
    if type(entry) ~= "table" then return nil end
    local created = nil
    if Util.isText(entry.spawnPath) and GBUS.Capabilities.has("GameObject.Instantiate") then
        pcall(function() created = GBUS.Env.gameObject().Instantiate(entry.spawnPath) end)
    end
    if created == nil and GBUS.Capabilities.has("GameObject.Create") then
        pcall(function() created = GBUS.Env.gameObject().Create(entry.name or "GoreBoxUtilsObject") end)
    end
    if created == nil then return nil end
    Objects.applyEntry(created, entry)
    Objects.remember(created)
    return created
end

---@param go GameObject
---@param entry table
---@return boolean ok
function Objects.applyEntry(go, entry)
    local transform = Env.field(go, "Transform")
    if transform == nil then return false end
    if entry.position ~= nil then
        local v = Env.newVector3(entry.position[1], entry.position[2], entry.position[3])
        GBUS.Env.setField(transform, "Position", v)
    end
    if entry.rotation ~= nil then
        local v = Env.newVector3(entry.rotation[1], entry.rotation[2], entry.rotation[3])
        GBUS.Env.setField(transform, "Rotation", v)
    end
    if entry.scale ~= nil then
        local v = Env.newVector3(entry.scale[1], entry.scale[2], entry.scale[3])
        GBUS.Env.setField(transform, "LocalScale", v)
    end
    return true
end

--- Lives in a hot loop, so keep it allocation-friendly.
---@param dt number
function Objects.tick(dt) end

--- Drops references to objects the game has destroyed. GameObjects are userdata
--- with no weak-reference support in the sandbox, so the tables are trimmed
--- instead of grown without bound.
local MAX_TRACKED = 400

function Objects.pruneReferences()
    local function trim(tableName)
        local table = Objects.state[tableName]
        local count = 0
        for _ in pairs(table) do count = count + 1 end
        if count <= MAX_TRACKED then return end
        for key in pairs(table) do
            table[key] = nil
            count = count - 1
            if count <= MAX_TRACKED then break end
        end
    end
    -- Frozen objects must unfreeze before they are forgotten.
    for go, frozen in pairs(Objects.state.frozen) do
        if frozen and not Target.isValid(go) then Objects.state.frozen[go] = nil end
    end
    trim("baselines")
    trim("frozen")
end

function Objects.dispose()
    -- Unfreeze anything this mod froze, then drop the module's references so
    -- destroyed GameObjects can be collected.
    for go, frozen in pairs(Objects.state.frozen) do
        if frozen then Objects.setFrozen(go, false) end
    end
    Objects.state.frozen = {}
    Objects.state.baselines = {}
end

--- Rounds each euler axis of the target's rotation to the nearest multiple of
--- `degrees`. The Transform API reports rotation as euler degrees, so this is a
--- plain modulo - it never invents an axis order or a quaternion.
---@param targets table array of GameObjects
---@param degrees number
---@return integer objects snapped
function Objects.snapRotation(targets, degrees)
    degrees = Util.num(degrees, 0)
    if degrees <= 0 then return 0 end
    if not GBUS.Capabilities.has("Transform.Rotation") then return 0 end
    local snapped = 0
    for _, go in ipairs(targets or {}) do
        local transform = Env.field(go, "Transform")
        if transform == nil then
            -- fall through to the next target
        else
            local rotation = Env.field(transform, "Rotation")
            if rotation ~= nil then
                local x = Util.round(Env.axis(rotation, "x", 0) / degrees) * degrees
                local y = Util.round(Env.axis(rotation, "y", 0) / degrees) * degrees
                local z = Util.round(Env.axis(rotation, "z", 0) / degrees) * degrees
                if GBUS.Env.setField(transform, "Rotation", Env.newVector3(x, y, z)) then
                    Objects.remember(go)
                    snapped = snapped + 1
                end
            end
        end
    end
    return snapped
end

--- Drops a duplicate next to the original - the "Stacker" request.
---@param go GameObject
---@param axis string "x" | "y" | "z"
---@param spacing number
---@return GameObject|nil the clone
function Objects.stack(go, axis, spacing)
    if go == nil then return nil end
    if not GBUS.Capabilities.has("GameObject.Copy") then return nil end
    local copy = nil
    pcall(function() copy = go.Copy(go) end)
    if copy == nil then
        pcall(function() copy = GBUS.Env.gameObject().Copy(go) end)
    end
    if copy == nil then return nil end
    local transform = Env.field(copy, "Transform")
    local position = transform and Env.field(transform, "Position")
    if position ~= nil then
        local shifted = Env.newVector3(
            Env.axis(position, "x", 0) + (axis == "x" and spacing or 0),
            Env.axis(position, "y", 0) + (axis == "y" and spacing or 0),
            Env.axis(position, "z", 0) + (axis == "z" and spacing or 0))
        GBUS.Env.setField(transform, "Position", shifted)
    end
    Objects.remember(copy)
    Objects.state.lastAction = "stacked " .. Target.describe(go)
    return copy
end

return Objects