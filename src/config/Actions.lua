---
--- GoreBoxUtils.Config.Actions
--- Maps the action buttons / setting changes declared in Definitions.lua to
--- real feature calls. Keeping this in one place makes it obvious which UI
--- control touches which API, and keeps a missing capability from producing a
--- dead button (the dispatcher reports back to the window status line).
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log

local Actions = {}

Actions.lastResult = ""

---@param text string
local function report(text)
    Actions.lastResult = text
    if GBUS.Window then GBUS.Window.setStatus(text) end
end

--------------------------------------------------------------------------------
-- Physics
--------------------------------------------------------------------------------
Actions.handlers = {
    ["physics.rescan"] = function()
        GBUS.JointBridge.scanBuild(true)
        GBUS.JointBridge.captureBaseline()
        local summary = GBUS.JointBridge.summary()
        if summary.supported then
            report("found " .. summary.total .. " connection type(s): " .. table.concat(summary.components, ", "))
        else
            report("no rope/wire/joint components found in this build")
        end
    end,

    ["physics.sever"] = function()
        local affected = GBUS.Physics.severLinks("link")
        report(("severed %d connection(s)"):format(affected))
    end,

    ["physics.clearSpawned"] = function()
        if GBUS.Physics.clearSpawned() then
            report("spawned objects cleared")
        else
            report("GameObject.ClearObjects unavailable")
        end
    end,

    ----------------------------------------------------------------------------
    -- Objects
    ----------------------------------------------------------------------------
    ["objects.save"] = function()
        local targets = GBUS.Objects.currentTargets()
        if #targets == 0 then
            report("no target selected")
            return
        end
        local name = GBUS.Settings.get("objects.collection") or "default"
        local saved = 0
        for _, go in ipairs(targets) do
            local entry = GBUS.Objects.capture(go)
            if entry then
                GBUS.Collections.append(name, entry)
                saved = saved + 1
            end
        end
        report(("saved %d object(s) to '%s'"):format(saved, name))
    end,

    ["objects.load"] = function()
        local name = GBUS.Settings.get("objects.collection") or "default"
        local collection = GBUS.Collections.get(name)
        if collection == nil then
            report("collection '" .. tostring(name) .. "' is empty")
            return
        end
        local spawned = 0
        for _, entry in ipairs(collection.items) do
            if GBUS.Objects.spawnEntry(entry) then spawned = spawned + 1 end
        end
        report(("loaded %d/%d item(s)"):format(spawned, #collection.items))
    end,

    ["objects.duplicate"] = function()
        local targets = GBUS.Objects.currentTargets()
        if #targets == 0 then
            report("no target selected")
            return
        end
        local ok, note = GBUS.Objects.duplicate(targets[1])
        report(note or "duplicate failed")
    end,

    ["objects.freeze"] = function()
        local targets = GBUS.Objects.currentTargets()
        if #targets == 0 then
            report("no target selected")
            return
        end
        local frozen = GBUS.Objects.state.frozen[targets[1]] == true
        local ok, note = GBUS.Objects.setFrozen(targets[1], not frozen)
        report(note or "freeze failed")
    end,

    ["objects.reset"] = function()
        local targets = GBUS.Objects.currentTargets()
        if #targets == 0 then
            report("no target selected")
            return
        end
        local ok, note = GBUS.Objects.resetTransform(targets[1])
        report(note or "reset failed")
    end,

    ["objects.export"] = function()
        local text = GBUS.Collections.encode()
        Log.info("collections export:\n%s", text)
        report(("collection file (%d bytes) written to the log"):format(#text))
    end,

    ----------------------------------------------------------------------------
    -- GoreDolls
    ----------------------------------------------------------------------------
    ["goredoll.capture"] = function()
        local go = GBUS.GoreDolls.selectCurrent()
        if go == nil then
            report("no doll selected")
            return
        end
        local pose = GBUS.GoreDolls.capturePose(go)
        if pose == nil then
            report("doll has no child transforms to capture")
            return
        end
        local name = GBUS.Settings.get("goredoll.poseName") or "pose1"
        GBUS.GoreDolls.storePose(name, pose)
        report(("captured %d bone(s) as '%s'"):format(#pose.bones, name))
    end,

    ["goredoll.apply"] = function()
        local go = GBUS.GoreDolls.selectCurrent()
        local name = GBUS.Settings.get("goredoll.poseName") or "pose1"
        local pose = GBUS.GoreDolls.state.poses[name]
        if go == nil then
            report("no doll selected")
            return
        end
        if pose == nil then
            report("no pose stored under '" .. name .. "'")
            return
        end
        local applied = GBUS.GoreDolls.applyPose(go, pose)
        report(("applied %d bone(s) from '%s'"):format(applied, name))
    end,

    ["goredoll.knockout"] = function()
        if GBUS.GoreDolls.invoke("Knockout") then
            report("Knockout() sent")
        else
            report("GoreDollMaster.Knockout unavailable")
        end
    end,

    ["goredoll.wake"] = function()
        if GBUS.GoreDolls.invoke("WakeUp") then
            report("WakeUp() sent")
        else
            report("GoreDollMaster.WakeUp unavailable")
        end
    end,

    ----------------------------------------------------------------------------
    -- Sandbox
    ----------------------------------------------------------------------------
    ["sandbox.applyEnv"] = function()
        local okTime = GBUS.Sandbox.setTimeOfDay(GBUS.Settings.get("sandbox.timeOfDay"))
        local okSpeed = GBUS.Env.write("EnvironmentMaster", "MinutesPerSecond",
            GBUS.Settings.get("sandbox.minutesPerSecond"))
        local okWeather = GBUS.Sandbox.setWeather(
            GBUS.Settings.get("sandbox.rain"),
            GBUS.Settings.get("sandbox.thunder"),
            GBUS.Settings.get("sandbox.snow"),
            true)
        report(("time=%s speed=%s weather=%s"):format(
            tostring(okTime), tostring(okSpeed), tostring(okWeather)))
    end,

    ["sandbox.loadScene"] = function()
        local name = GBUS.Settings.get("sandbox.sceneName")
        if GBUS.Sandbox.loadScene(name) then
            report("loading " .. tostring(name))
        else
            report("EnvironmentMaster.LoadScene unavailable")
        end
    end,

    ["sandbox.navmesh"] = function()
        if GBUS.Sandbox.regenerateNavMesh() then
            report("navmesh regenerated")
        else
            report("EnvironmentMaster.GenerateNavMesh unavailable")
        end
    end,

    ["sandbox.setSpawnable"] = function()
        local path = GBUS.Settings.get("sandbox.spawnable")
        if GBUS.Sandbox.setSpawnable(path) then
            report("RCV2 spawn set to " .. tostring(path))
        else
            report("PlayerMaster.SpawnablePath unavailable")
        end
    end,

    ["sandbox.applyPlayer"] = function()
        local results = GBUS.Sandbox.applyPlayerTweaks()
        local ok = 0
        local total = 0
        for _, value in pairs(results) do
            total = total + 1
            if value then ok = ok + 1 end
        end
        report(("player flags written: %d/%d"):format(ok, total))
    end,

    ["sandbox.markHere"] = function()
        GBUS.Sandbox.teleportMark()
        if GBUS.Sandbox.state.teleportMark then
            report("position marked")
        else
            report("no local character found")
        end
    end,

    ["sandbox.gotoMark"] = function()
        if GBUS.Sandbox.teleportToMark() then
            report("teleported to mark")
        else
            report("Player.Teleport unavailable")
        end
    end,

    ----------------------------------------------------------------------------
    -- Replay
    ----------------------------------------------------------------------------
    ["replay.record"] = function()
        if GBUS.Replay.state.recording then
            GBUS.Replay.stop()
            report(("stopped: %d frame(s)"):format(#GBUS.Replay.state.frames))
        elseif GBUS.Replay.start() then
            report("recording...")
        else
            report(GBUS.Replay.state.note or "could not start recording")
        end
    end,

    ["replay.play"] = function()
        if GBUS.Replay.state.playing then
            GBUS.Replay.pause()
            report("playback paused")
        elseif GBUS.Replay.play() then
            report("playing timeline")
        else
            report(GBUS.Replay.state.note or "nothing to play")
        end
    end,

    ["replay.clear"] = function()
        GBUS.Replay.clear()
        report("recording cleared")
    end,
}

---@param topic string
---@param value any
function Actions.dispatch(topic, value)
    local handler = Actions.handlers[topic]
    if not handler then
        report("no handler for " .. tostring(topic))
        return false
    end
    local ok, err = pcall(handler, value)
    if not ok then
        report("action failed: " .. tostring(err))
        Log.error("action %s failed: %s", tostring(topic), tostring(err))
        return false
    end
    return true
end

--- Wires every handler to the event bus.
function Actions.bind()
    for topic in pairs(Actions.handlers) do
        GBUS.Events.on("action:" .. topic, function()
            Actions.dispatch(topic)
        end)
    end
end

return Actions