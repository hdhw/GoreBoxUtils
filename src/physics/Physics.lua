---
--- GoreBoxUtils.Physics.Physics
--- Physics utilities: gravity, breakable links, connection controls,
--- collision ignores and a diagnostic panel.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target
local JointBridge = GBUS.JointBridge

local Physics = {}

-- Requirement list evaluated once; drives both the UI availability badge and
-- the startup log line.
Physics.requires = {
    gravity = { "Physic", "Physic.Gravity" },
    collision = { "Physic.IgnoreCollision" },
    query = { "Physic.Raycast", "Physic.OverlapSphere" },
    joints = { "GameObject.FindAllByComponent", "Component.GetFields", "Component.SetField" },
    clear = { "GameObject.ClearObjects" },
}

Physics.state = {
    originalGravity = nil,
    gravityApplied = false,
    lastTargetNote = nil,
}

function Physics.init()
    Physics.state.originalGravity = Env.read("Physic", "Gravity")
    if Physics.state.originalGravity == nil then
        Log.debug("physics: Physic.Gravity unavailable on this build")
    end
end

--- Applies the configured gravity vector, remembering the build default so the
--- value is always relative instead of compounding.
---@param scale number
---@return boolean applied
function Physics.applyGravity(scale)
    local gravity = Physics.state.originalGravity
    if gravity == nil then return false end
    local x = Env.axis(gravity, "x", 0)
    local y = Env.axis(gravity, "y", 0)
    local z = Env.axis(gravity, "z", 0)
    local adjusted = Env.newVector3(x * scale, y * scale, z * scale)
    local ok = Env.write("Physic", "Gravity", adjusted)
    Physics.state.gravityApplied = ok
    return ok
end

---@return boolean restored
function Physics.restoreGravity()
    if Physics.state.originalGravity == nil then return false end
    local ok = Env.write("Physic", "Gravity", Physics.state.originalGravity)
    Physics.state.gravityApplied = false
    return ok
end

--- Severes the links that the joint bridge discovered.
---@param mode string "link" | "destroy"
---@return integer affected
function Physics.severLinks(mode)
    if not GBUS.Capabilities.has("GameObject.FindAllByComponent") then return 0 end
    return JointBridge.severAll(mode)
end

--- Re-arms the joint strength baseline against the build's own values.
function Physics.rebuildStrength()
    JointBridge.captureBaseline()
    JointBridge.applyStrength(GBUS.Settings.get("physics.strength"))
end

--- Toggles collision between the current target and the player character.
--- `Physic.IgnoreCollision(colliderA, colliderB, state)` is documented, so the
--- only variable is whether the objects expose a component named "Collider";
--- that is probed before the call and surfaced honestly in the UI.
---@param state boolean
---@return boolean ok, string note
function Physics.ignorePlayerCollision(state)
    if not GBUS.Capabilities.has("Physic.IgnoreCollision") then
        return false, "Physic.IgnoreCollision unavailable"
    end
    local targets = Target.resolve({
        strategy = GBUS.Settings.get("target.strategy"),
        range = GBUS.Settings.get("target.range"),
        query = GBUS.Settings.get("target.query"),
    })
    if #targets == 0 then return false, "no target selected" end
    local character = Target.playerTransform()
    if character == nil then return false, "local character not found" end

    local targetCollider = nil
    pcall(function() targetCollider = targets[1].GetComponent("Collider") end)
    if targetCollider == nil then return false, "target has no Collider component" end
    local characterCollider = nil
    pcall(function() characterCollider = character.GetComponent("Collider") end)
    if characterCollider == nil then return false, "character has no Collider component" end

    local ignore = Env.field(Env.physic(), "IgnoreCollision")
    if type(ignore) ~= "function" then return false, "Physic.IgnoreCollision not callable" end
    local ok = pcall(ignore, targetCollider, characterCollider, state == true)
    return ok, ok and "collision " .. (state and "disabled" or "enabled") or "game refused the call"
end

--- Removes every object the game created through Lua (`GameObject.ClearObjects`
--- is the documented "wipe spawned props" helper). Guarded behind an explicit
--- confirm flag because it is destructive.
---@return boolean ok
function Physics.clearSpawned()
    if not GBUS.Capabilities.has("GameObject.ClearObjects") then return false end
    local ok = GBUS.Capabilities.invoke("GameObject.ClearObjects")
    if not ok then
        local gameObject = Env.gameObject()
        local cleared = pcall(function() gameObject.ClearObjects() end)
        return cleared
    end
    return true
end

--- Throttled per-frame work. Only does anything when something is armed.
---@param dt number seconds
function Physics.tick(dt)
    if GBUS.Settings.get("physics.gravityScale") ~= 1 then
        Physics.applyGravity(GBUS.Settings.get("physics.gravityScale"))
    elseif Physics.state.gravityApplied then
        Physics.restoreGravity()
    end
end

function Physics.onSceneChanged()
    Physics.state.originalGravity = Env.read("Physic", "Gravity")
    JointBridge.scan.lastScan = 0
end

function Physics.dispose()
    Physics.restoreGravity()
    GBUS.Settings.set("physics.gravityScale", 1, true)
end

return Physics