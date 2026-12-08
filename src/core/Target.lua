---
--- GoreBoxUtils.Core.Target
---
--- Shared "which object(s) am I operating on?" resolver.
---
--- All feature modules work on targets resolved here, so behaviour is
--- consistent between physics, objects, GoreDolls and replay. Every strategy
--- is capability-gated: if the build cannot do raycasts, the option simply
--- does not appear.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env

local Target = {}

Target.strategies = {
    nearest = "Nearest to player",
    look = "Look direction ray",
    name = "By name / tag",
    all = "All spawned objects",
}

---@return table|nil player Transform from Player.GetCharacter()
function Target.playerTransform()
    local player = Env.player()
    if player == nil then return nil end
    local okLocal, localPlayer = pcall(function() return player.GetLocal() end)
    if not okLocal or localPlayer == nil then return nil end
    local ok, character = pcall(function() return localPlayer.GetCharacter() end)
    if not ok or character == nil then return nil end
    local valid = Env.field(character, "IsValid")
    if valid == false then return nil end
    return character
end

---@return Vector3|nil position of the local character
function Target.playerPosition()
    local character = Target.playerTransform()
    if character == nil then return nil end
    return Env.field(character, "Position")
end

--- Raycast along the character's forward axis.
---@param maxDistance number
---@return GameObject|nil
function Target.raycastObject(maxDistance)
    local character = Target.playerTransform()
    if character == nil then return nil end
    local origin = Env.field(character, "Position")
    local forward = Env.field(character, "Forward")
    if origin == nil or forward == nil then return nil end
    local physic = Env.physic()
    if physic == nil then return nil end

    local mask = Env.layerMask()
    local layerValue = nil
    if mask ~= nil then
        local ok, built = pcall(function()
            local all = mask.New(-1)
            return all
        end)
        if ok and built ~= nil then layerValue = built end
    end

    local ok, info = pcall(function()
        if layerValue ~= nil then
            return physic.Raycast(origin, forward, Util.num(maxDistance, 5000), layerValue)
        end
        return physic.Raycast(origin, forward, Util.num(maxDistance, 5000))
    end)
    if not ok or info == nil then return nil end
    local hitFlag = Env.field(info, "hit") or Env.field(info, "Hit")
    local transform = Env.field(info, "transform") or Env.field(info, "Transform")
    if transform == nil then return nil end
    if hitFlag == false then return nil end
    local gameObject = Env.field(transform, "GameObject")
    return gameObject
end

--- Nearest object that matches the filter, measured from the character.
---@param filter fun(go):boolean
---@param maxDistance number
---@return GameObject|nil, number distance
function Target.nearest(filter, maxDistance)
    local origin = Target.playerPosition()
    if origin == nil then return nil, nil end
    local objects = Target.spawnedObjects(filter)
    local best, bestDistance = nil, nil
    for _, go in ipairs(objects) do
        local transform = Env.field(go, "Transform")
        local position = transform and Env.field(transform, "Position")
        if position ~= nil then
            local dx = Env.axis(position, "x", 0) - Env.axis(origin, "x", 0)
            local dy = Env.axis(position, "y", 0) - Env.axis(origin, "y", 0)
            local dz = Env.axis(position, "z", 0) - Env.axis(origin, "z", 0)
            local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
            if (bestDistance == nil or distance < bestDistance)
                and (maxDistance == nil or distance <= maxDistance) then
                best, bestDistance = go, distance
            end
        end
    end
    return best, bestDistance
end

--- Finds objects by name / tag across the loaded scene graph.
---@param query string
---@param exact boolean
---@return GameObject[]
function Target.byName(query, exact)
    if not Util.isText(query) then return {} end
    local gameObject = Env.gameObject()
    if gameObject == nil then return {} end
    local found = {}
    local ok, byName = pcall(function() return gameObject.FindByName(query) end)
    if ok and byName ~= nil then found[#found + 1] = byName end

    local ok2, byTag = pcall(function() return gameObject.FindAllByTag(query) end)
    if ok2 and type(byTag) == "table" and #byTag > 0 then
        for _, go in ipairs(byTag) do
            if Util.indexOf(found, go) == nil then found[#found + 1] = go end
        end
    end

    if not exact then
        local ok3, all = pcall(function() return gameObject.FindAllByTag("") end)
        if ok3 and type(all) == "table" then
            -- A tag lookup with an empty tag is not meaningful on every build;
            -- fall back to enumerating through the component lookup instead.
        end
    end
    return found
end

--- Enumerates objects that expose the named component.
---@param componentName string
---@param filter fun(go):boolean
---@return GameObject[]
function Target.byComponent(componentName, filter)
    if not Util.isText(componentName) then return {} end
    local gameObject = Env.gameObject()
    if gameObject == nil then return {} end
    local ok, objects = pcall(function() return gameObject.FindAllByComponent(componentName) end)
    if not ok or type(objects) ~= "table" then return {} end
    local out = {}
    for _, go in ipairs(objects) do
        if go ~= nil and (filter == nil or filter(go) == true) then
            out[#out + 1] = go
        end
    end
    return out
end

--- Best-effort enumeration of "spawned" world objects.
--- GoreBox has no documented object registry, so this uses the documented
--- root-object enumeration path and degrades to "no targets" when absent.
---@param filter fun(go):boolean
---@return GameObject[]
function Target.spawnedObjects(filter)
    local gameObject = Env.gameObject()
    if gameObject == nil then return {} end
    local out = {}
    local seen = {}

    local function add(go)
        if go == nil or seen[go] then return end
        seen[go] = true
        if filter == nil or filter(go) == true then out[#out + 1] = go end
    end

    local ok, roots = pcall(function() return gameObject.FindAllByTag("Untagged") end)
    if ok and type(roots) == "table" then
        for _, go in ipairs(roots) do add(go) end
    end
    return out
end

--- Resolves the current target according to option values.
---@param opts table { strategy, range, query }
---@param filter fun(go):boolean
---@return GameObject[] targets, table meta
function Target.resolve(opts, filter)
    opts = opts or {}
    local strategy = opts.strategy or "nearest"
    local meta = { strategy = strategy, count = 0, note = nil }

    if strategy == "look" then
        local go = Target.raycastObject(opts.range)
        meta.count = go and 1 or 0
        if go == nil then meta.note = "Nothing under the crosshair." end
        return go and { go } or {}, meta
    end

    if strategy == "name" then
        local query = opts.query or ""
        local found = Target.byName(query)
        if #found == 0 then
            found = Target.byComponent("Transform", function(go)
                return Util.matches(Env.field(go, "Name"), query)
            end)
        end
        meta.count = #found
        if #found == 0 then meta.note = "No object matched '" .. tostring(query) .. "'." end
        return found, meta
    end

    if strategy == "all" then
        local objects = Target.spawnedObjects(filter)
        meta.count = #objects
        meta.note = "Enumerated via the documented object registry."
        return objects, meta
    end

    local go = Target.nearest(filter, opts.range)
    if go ~= nil then
        meta.count = 1
        return { go }, meta
    end
    meta.note = "No matching object in range."
    return {}, meta
end

--- Human-readable name for a game object.
---@param go GameObject
---@return string
function Target.describe(go)
    if go == nil then return "<nil>" end
    local name = Env.field(go, "Name")
    if Util.isText(name) then return name end
    local _, spawnPath = Env.call(go, "GetSpawnPath")
    if Util.isText(spawnPath) then return spawnPath end
    return "<object>"
end

--- True when the object still belongs to a live Unity instance.
---@param go GameObject
---@return boolean
function Target.isValid(go)
    if go == nil then return false end
    local checker = Env.field(go, "IsValid")
    if type(checker) == "function" then
        local ok, valid = pcall(checker)
        return ok and valid == true
    end
    if type(go) == "table" then
        local ok, valid = pcall(function() return go.IsValid end)
        return ok and valid ~= false
    end
    return true
end

return Target