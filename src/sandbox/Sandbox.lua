---
--- GoreBoxUtils.Sandbox.Sandbox
--- Environment, spawn and scene conveniences.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target

local Sandbox = {}

Sandbox.requires = {
    time = { "EnvironmentMaster.Time", "EnvironmentMaster.MinutesPerSecond" },
    weather = { "EnvironmentMaster.SetWeather" },
    scene = { "EnvironmentMaster.GetCurrentScene", "EnvironmentMaster.LoadScene" },
    nav = { "EnvironmentMaster.GenerateNavMesh" },
    spawn = { "PlayerMaster.SpawnablePath", "PlayerMaster.RCV2Mode" },
    cheats = { "PlayerMaster.CreatorMode", "PlayerMaster.Speed", "PlayerMaster.Ragdoll" },
    camera = { "PlayerMaster.Do3rdPerson", "PlayerMaster.TrirdPersonCameraUp" },
    rules = { "Server.SendRules" },
    character = { "Player.GetLocal", "Player.Teleport", "Transform.Position" },
}

Sandbox.state = {
    scene = nil,
    teleportMark = nil,
    originalSpeed = nil,
    originalScale = nil,
    cameraRestore = nil,
}

--- Reads the current EnvironmentMaster time of day.
---@return number|nil
function Sandbox.timeOfDay()
    return Env.read("EnvironmentMaster", "Time")
end

---@param hour number 0..24
---@return boolean ok
function Sandbox.setTimeOfDay(hour)
    hour = Util.clamp(Util.num(hour, 12), 0, 24)
    if not GBUS.Capabilities.has("EnvironmentMaster.Time") then return false end
    return Env.write("EnvironmentMaster", "Time", hour)
end

--- Weather presets are a documented `SetWeather(time, dayNightCycle, enq,
--- Rain, HasThunder, Snow)` call. The `enq` argument is an index chosen by the
--- build, so the slider ranges over the documented parameter without claiming a
--- specific enum layout.
---@param rain boolean
---@param thunder boolean
---@param snow boolean
---@param cycle boolean
---@return boolean ok
function Sandbox.setWeather(rain, thunder, snow, cycle)
    if not GBUS.Capabilities.has("EnvironmentMaster.SetWeather") then return false end
    local time = Sandbox.timeOfDay() or 12
    local ok = GBUS.Env.invoke("EnvironmentMaster", "SetWeather", time,
        cycle == true, 0, rain == true, thunder == true, snow == true)
    return ok
end

---@return string|nil
function Sandbox.currentScene()
    local ok, scene = GBUS.Env.invoke("EnvironmentMaster", "GetCurrentScene")
    if ok and Util.isText(scene) then return scene end
    return nil
end

---@param scene string
---@return boolean ok
function Sandbox.loadScene(scene)
    if not Util.isText(scene) then return false end
    return GBUS.Env.invoke("EnvironmentMaster", "LoadScene", scene)
end

---@return boolean ok
function Sandbox.regenerateNavMesh()
    return GBUS.Env.invoke("EnvironmentMaster", "GenerateNavMesh")
end

--- Sets which prop RCV2 will spawn (documented PlayerMaster field).
---@param path string
---@return boolean ok
function Sandbox.setSpawnable(path)
    if not GBUS.Capabilities.has("PlayerMaster.SpawnablePath") then return false end
    return Env.write("PlayerMaster", "SpawnablePath", path)
end

---@return string|nil
function Sandbox.spawnable()
    return Env.read("PlayerMaster", "SpawnablePath")
end

---@param mode integer
---@return boolean ok
function Sandbox.setToolMode(mode)
    if not GBUS.Capabilities.has("PlayerMaster.RCV2Mode") then return false end
    return Env.write("PlayerMaster", "RCV2Mode", math.floor(Util.clamp(Util.num(mode, 0), 0, 15)))
end

---@return number|nil
function Sandbox.toolMode()
    return Env.read("PlayerMaster", "RCV2Mode")
end

--- Applies the "player conveniences" block. Each write is independent so one
--- unavailable field never stops the others.
---@return table { field = ok }
function Sandbox.applyPlayerTweaks()
    local results = {}
    local writes = {
        { key = "sandbox.creatorMode", field = "CreatorMode" },
        { key = "sandbox.invisible", field = "Invisible" },
        { key = "sandbox.infiniteAmmo", field = "InfiniteAmmo" },
        { key = "sandbox.infiniteStamina", field = "InfiniteStamina" },
        { key = "sandbox.noclip", field = "NoclipPerms" },
        { key = "sandbox.ignoredByAI", field = "IgnoredByAI" },
        { key = "sandbox.hideUI", field = "HideUI" },
    }
    for _, write in ipairs(writes) do
        results[write.field] = Env.write("PlayerMaster", write.field, GBUS.Settings.get(write.key) == true)
    end
    if Sandbox.state.originalSpeed == nil then
        Sandbox.state.originalSpeed = Util.num(Env.read("PlayerMaster", "Speed"), 4)
    end
    results.Speed = Env.write("PlayerMaster", "Speed", GBUS.Settings.get("sandbox.speed"))
    return results
end

---@param go any|nil Transform or GameObject; defaults to the local character
function Sandbox.teleportMark(go)
    go = go or Sandbox.resolvePlayerObject()
    if go == nil then return end
    local position = Env.field(go, "Position")
    if position == nil then
        local transform = Env.field(go, "Transform")
        position = transform and Env.field(transform, "Position")
    end
    Sandbox.state.teleportMark = position
end

---@return boolean ok
function Sandbox.teleportToMark()
    local mark = Sandbox.state.teleportMark
    if mark == nil then return false end
    local player = Sandbox.localPlayer()
    if player == nil then return false end
    return GBUS.Env.call(player, "Teleport", mark)
end

---@return any|nil the local Player object (not the Player singleton)
function Sandbox.localPlayer()
    local ok, player = GBUS.Env.invoke("Player", "GetLocal")
    return player
end

function Sandbox.resolvePlayerObject()
    local player = Sandbox.localPlayer()
    if player == nil then return nil end
    local ok, character = GBUS.Env.call(player, "GetCharacter")
    if ok and character ~= nil then return character end
    return nil
end

--- Third-person camera control (documented PlayerMaster fields) - used by the
--- replay module for cinematic moves.
---@param up number
---@param distance number
---@return boolean ok
function Sandbox.setCamera(up, distance)
    local okUp = false
    if up ~= nil and GBUS.Capabilities.has("PlayerMaster.TrirdPersonCameraUp") then
        okUp = Env.write("PlayerMaster", "TrirdPersonCameraUp", up)
    end
    local okDistance = false
    if distance ~= nil and GBUS.Capabilities.has("PlayerMaster.TrirdPersonCameraFollowDistance") then
        okDistance = Env.write("PlayerMaster", "TrirdPersonCameraFollowDistance", distance)
    end
    return okUp or okDistance
end

---@return table|nil { up, distance }
function Sandbox.camera()
    return {
        up = Env.read("PlayerMaster", "TrirdPersonCameraUp"),
        distance = Env.read("PlayerMaster", "TrirdPersonCameraFollowDistance"),
    }
end

function Sandbox.onSceneChanged()
    Sandbox.state.scene = Sandbox.currentScene()
    Sandbox.state.teleportMark = nil
end

function Sandbox.tick(dt)
    if GBUS.Settings.get("sandbox.applyOnChange") then
        Sandbox.applyPlayerTweaks()
    end
end

function Sandbox.dispose()
    if Sandbox.state.originalSpeed ~= nil then
        Env.write("PlayerMaster", "Speed", Sandbox.state.originalSpeed)
    end
end

return Sandbox