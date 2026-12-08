---
--- GoreBoxUtils.GoreDolls.GoreDolls
--- GoreDoll utilities: pose capture / restore, behaviour panel, doll listing.
---
--- Pose storage is transform-based: every descendant Transform of the doll is
--- captured as (path, localPosition, localRotation, localScale) and restored
--- through `Transform.Find(path)` + the Local* fields. That relies only on
--- documented APIs, so it works regardless of any internal pose system.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target

local GoreDolls = {}

GoreDolls.requires = {
    list = { "GameObject.FindAllByComponent" },
    master = { "GameObject.GetGoreDollMaster" },
    walk = { "Transform.GetChild", "Transform.Find" },
    write = { "Transform.LocalPosition", "Transform.LocalRotation", "Transform.LocalScale" },
    damage = { "GameObject.GetDamageSystem", "DamageSystem.TakeDamage" },
}

GoreDolls.state = {
    selected = nil,
    notes = {},
    poses = {},        -- name -> { bones = { ... } }
    originalCamera = nil,
}

local MAX_BONES = 2048

--- Every GameObject that exposes a GoreDollMaster.
---@return GameObject[]
function GoreDolls.all()
    return Target.byComponent("GoreDollMaster")
end

---@param go GameObject
---@return any|nil GoreDollMaster
function GoreDolls.masterOf(go)
    if go == nil then return nil end
    local ok, master = pcall(function() return go.GetGoreDollMaster() end)
    if ok then return master end
    return nil
end

---@param go GameObject
---@return string
function GoreDolls.team(go)
    local master = GoreDolls.masterOf(go)
    local team = master and Env.field(master, "Team")
    return Util.isText(team) and team or "unknown"
end

---@param query string
---@return GameObject[] filtered list
function GoreDolls.filter(query)
    local dolls = GoreDolls.all()
    if not Util.isText(query) then return dolls end
    local out = {}
    for _, go in ipairs(dolls) do
        local name = Env.field(go, "Name") or ""
        local team = GoreDolls.team(go)
        if Util.matches(name, query) or Util.matches(team, query) then
            out[#out + 1] = go
        end
    end
    return out
end

--- Recursively collects the transform hierarchy of a doll.
---@param root Transform
---@param depth integer
---@param out table
local function walk(root, depth, out)
    if root == nil or depth > 12 or #out >= MAX_BONES then return end
    local childCount = Env.field(root, "ChildCount")
    local count = Util.num(childCount, 0)
    for i = 1, count do
        local ok, child = pcall(function() return root.GetChild(i - 1) end)
        if not ok or child == nil then break end
        local name = Env.field(child, "Name")
        out[#out + 1] = {
            index = #out + 1,
            name = Util.isText(name) and name or ("child" .. i),
            path = Env.field(child, "Path"),
            localPosition = Env.toArray(Env.field(child, "LocalPosition")),
            localRotation = Env.toArray(Env.field(child, "LocalRotation")),
            localScale = Env.toArray(Env.field(child, "LocalScale")),
        }
        walk(child, depth + 1, out)
    end
end

---@param go GameObject
---@return table|nil { bones = { ... }, name = string }
function GoreDolls.capturePose(go)
    local transform = Env.field(go, "Transform")
    if transform == nil then return nil end
    local bones = {}
    walk(transform, 0, bones)
    if #bones == 0 then return nil end
    return {
        name = Target.describe(go),
        bones = bones,
        capturedAt = GBUS.Time and GBUS.Time.realtime() or 0,
    }
end

--- Restores a captured pose onto a (possibly different) doll.
---@param go GameObject
---@param pose table
---@return integer applied
function GoreDolls.applyPose(go, pose)
    if go == nil or type(pose) ~= "table" or type(pose.bones) ~= "table" then return 0 end
    local root = Env.field(go, "Transform")
    if root == nil then return 0 end
    local applied = 0
    for _, bone in ipairs(pose.bones) do
        local target = nil
        local ok, found = pcall(function() return root.Find(bone.name) end)
        if ok then target = found end
        if target == nil then
            local okChild, child = pcall(function() return root.GetChild((bone.index or 1) - 1) end)
            if okChild then target = child end
        end
        if target ~= nil then
            if bone.localPosition ~= nil then
                local v = Env.newVector3(bone.localPosition[1], bone.localPosition[2], bone.localPosition[3])
                if GBUS.Env.setField(target, "LocalPosition", v) then applied = applied + 1 end
            end
            if bone.localRotation ~= nil then
                local v = Env.newVector3(bone.localRotation[1], bone.localRotation[2], bone.localRotation[3])
                if GBUS.Env.setField(target, "LocalRotation", v) then applied = applied + 1 end
            end
            if bone.localScale ~= nil then
                local v = Env.newVector3(bone.localScale[1], bone.localScale[2], bone.localScale[3])
                if GBUS.Env.setField(target, "LocalScale", v) then applied = applied + 1 end
            end
        end
    end
    return applied
end

---@param name string
---@param pose table
function GoreDolls.storePose(name, pose)
    if not Util.isText(name) or type(pose) ~= "table" then return false end
    GoreDolls.state.poses[name] = pose
    return true
end

---@return table sorted pose names
function GoreDolls.poseNames()
    return Util.sortedKeys(GoreDolls.state.poses)
end

--- Behaviour write-back. Every value maps to a documented GoreDollMaster
--- member; unknown members are skipped silently.
local behaviourWriters = {
    { key = "goredoll.paralyzed", field = "Paralyzed" },
    { key = "goredoll.mute", field = "Mute" },
    { key = "goredoll.infected", field = "Infected" },
    { key = "goredoll.dizzyness", field = "Dizzyness" },
    { key = "goredoll.resistance", field = "Resistance" },
    { key = "goredoll.condition", field = "Condition" },
    { key = "goredoll.blood", field = "Blood" },
}

---@param go GameObject
---@return integer fields written
function GoreDolls.applyBehaviour(go)
    local master = GoreDolls.masterOf(go)
    if master == nil then return 0 end
    local written = 0
    for _, writer in ipairs(behaviourWriters) do
        local value = GBUS.Settings.get(writer.key)
        if value ~= nil then
            if GBUS.Env.setField(master, writer.field, value) then written = written + 1 end
        end
    end
    return written
end

---@param go GameObject
---@param method string
---@return boolean ok
function GoreDolls.invoke(method)
    local go = GoreDolls.state.selected
    if go == nil then return false end
    local master = GoreDolls.masterOf(go)
    if master == nil then return false end
    return GBUS.Env.call(master, method)
end

---@param method string
---@param args table
---@return boolean ok
function GoreDolls.invokeWith(method, args)
    local go = GoreDolls.state.selected
    if go == nil then return false end
    local master = GoreDolls.masterOf(go)
    if master == nil then return false end
    if GBUS.Env.callComponent(master, method, args) then return true end
    return GBUS.Env.call(master, method, Util.unpack(args or {}, 1, #(args or {})))
end

--- Damage uses the documented DamageSystem bridge.
---@param go GameObject
---@param damage number
---@param bleed number
---@param dismember boolean
---@return boolean ok
function GoreDolls.damage(go, damage, bleed, dismember)
    local ok, system = pcall(function() return go.GetDamageSystem() end)
    if not ok or system == nil then
        pcall(function() go.AddDamageSystem() end)
        ok, system = pcall(function() return go.GetDamageSystem() end)
        if not ok or system == nil then return false end
    end
    return GBUS.Env.callComponent(system, "TakeDamage", { damage, bleed, dismember })
end

--- Picks the doll every command acts on: the stored selection if it is still
--- alive, otherwise the nearest doll matching the name / team filter.
---@return GameObject|nil
function GoreDolls.selectCurrent()
    local stored = GoreDolls.state.selected
    if stored ~= nil and Target.isValid(stored) then return stored end

    local query = GBUS.Settings.get("goredoll.query")
    local dolls = GoreDolls.filter(query)
    local best, bestDistance = nil, nil
    local origin = Target.playerPosition()
    for _, go in ipairs(dolls) do
        local transform = Env.field(go, "Transform")
        local position = transform and Env.field(transform, "Position")
        if position ~= nil then
            local distance = 0
            if origin ~= nil then
                local dx = Env.axis(position, "x", 0) - Env.axis(origin, "x", 0)
                local dy = Env.axis(position, "y", 0) - Env.axis(origin, "y", 0)
                local dz = Env.axis(position, "z", 0) - Env.axis(origin, "z", 0)
                distance = math.sqrt(dx * dx + dy * dy + dz * dz)
            end
            if bestDistance == nil or distance < bestDistance then
                best, bestDistance = go, distance
            end
        end
    end
    GoreDolls.state.selected = best
    return best
end

---@return number count of dolls found in the scene
function GoreDolls.total()
    return #GoreDolls.all()
end

function GoreDolls.tick(dt) end

function GoreDolls.onSceneChanged()
    GoreDolls.state.selected = nil
end

function GoreDolls.dispose()
    GoreDolls.state.selected = nil
    GoreDolls.state.poses = {}
end

--- Applies one GoreDollMaster field to every doll within the action radius.
--- Used by "paralyse / mute / clean blood" bulk actions - the practical way to
--- switch a crowd's AI off, which is what the 'so, no goredolls' thread asks
--- for (the API exposes GoreDollMaster.Paralyzed, not a separate AI toggle).
---@param field string GoreDollMaster member name
---@param value any value to write; nil flips the current value
---@return integer dolls changed
function GoreDolls.bulkField(field, value)
    if not Util.isText(field) then return 0 end
    local dolls = GoreDolls.all()
    local origin = Target.playerPosition()
    local radius = GBUS.Settings.get("goredoll.dollRadius")
    local changed = 0
    for _, go in ipairs(dolls) do
        local transform = Env.field(go, "Transform")
        local position = transform and Env.field(transform, "Position")
        local inRange = true
        if position ~= nil and origin ~= nil then
            local dx = Env.axis(position, "x", 0) - Env.axis(origin, "x", 0)
            local dy = Env.axis(position, "y", 0) - Env.axis(origin, "y", 0)
            local dz = Env.axis(position, "z", 0) - Env.axis(origin, "z", 0)
            inRange = math.sqrt(dx * dx + dy * dy + dz * dz) <= radius
        end
        if inRange then
            local master = GoreDolls.masterOf(go)
            if master ~= nil then
                local next = value
                if next == nil then
                    next = not (GBUS.Env.field(master, field) == true)
                end
                if GBUS.Env.setField(master, field, next) then changed = changed + 1 end
            end
        end
    end
    return changed
end

return GoreDolls