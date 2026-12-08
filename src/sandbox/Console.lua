---
--- GoreBoxUtils.Sandbox.Console
---
--- Bridge to the game's built-in console commands via `Debug.SendConsoleCommand`.
---
--- This turns several community requests into one-line features, because the
--- commands already exist in the game and are simply not discoverable:
---
---   /rs [degrees]   rotation snap for RCV2 placement  -> "Fixed Angles"
---   /ps [units]     position snap grid              -> grid building
---   /rstart         begin native motion recording   -> replay requests
---   /rstop          finalise the recording
---   /replay         play the Native recording back
---   /freecam        detached camera, right-drag to orbit -> cinematics
---   /divine         flight + invincibility
---   /navgenerate    rebuild the navmesh
---   /give Toolgun   respawn the RCV2
---   /heal           /setSkin /setColor /setPlayerScale /setdxt /setend /setspd /setsta
---
--- Every entry is capability-gated on `Debug.SendConsoleCommand`; if a build
--- does not expose it (or a command does not exist in that build), the System
--- page reports it and the buttons disable themselves. The command text is
--- shown next to each button, so what runs is never a mystery.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log

local Console = {}

Console.requires = { cmd = { "Debug.SendConsoleCommand" } }

Console.state = {
    sent = {},          -- command -> count
    lastCommand = nil,
    error = nil,
}

---@param command string console command, e.g. "/rs 15"
---@return boolean ok
function Console.send(command)
    if not Util.isText(command) then return false end
    if not GBUS.Capabilities.has("Debug.SendConsoleCommand") then
        Console.state.error = "Debug.SendConsoleCommand unavailable"
        return false
    end
    local ok = GBUS.Capabilities.invoke("Debug.SendConsoleCommand", command)
    if not ok then
        local debug = GBUS.Env.debug()
        if debug ~= nil then
            local direct = GBUS.Env.field(debug, "SendConsoleCommand")
            if type(direct) == "function" then
                local okDirect = pcall(direct, command)
                if okDirect then
                    ok = true
                end
            end
        end
    end
    if ok then
        Console.state.sent[command] = (Console.state.sent[command] or 0) + 1
        Console.state.lastCommand = command
        Console.state.error = nil
        Log.debug("console: %s", command)
    else
        Console.state.error = command .. " was rejected by the game"
        Log.warn("console: %s was rejected", command)
    end
    return ok
end

--- Fixed commands exposed as one-click actions.
Console.presets = {
    { id = "snapRotation", command = "/rs 15", label = "Snap rotation to 15 deg" },
    { id = "snapRotation45", command = "/rs 45", label = "Snap rotation to 45 deg" },
    { id = "snapPosition", command = "/ps 1", label = "Snap position to 1 unit grid" },
    { id = "snapPositionHalf", command = "/ps 0.5", label = "Snap position to 0.5 unit grid" },
    { id = "unsnapRotation", command = "/rs 0", label = "Disable rotation snap" },
    { id = "unsnapPosition", command = "/ps 0", label = "Disable position snap" },
    { id = "recordStart", command = "/rstart", label = "Start native recording" },
    { id = "recordStop", command = "/rstop", label = "Stop native recording" },
    { id = "recordReplay", command = "/replay", label = "Replay the native recording" },
    { id = "freecam", command = "/freecam", label = "Toggle free camera" },
    { id = "toolgun", command = "/give Toolgun", label = "Respawn the Reality Crusher" },
    { id = "divine", command = "/divine", label = "Divine mode (flight, invincibility)" },
    { id = "heal", command = "/heal", label = "Heal fully" },
    { id = "navmesh", command = "/navgenerate", label = "Regenerate navmesh" },
    { id = "console", command = "/openConsole", label = "Open the developer console" },
}

--- @param command string
function Console.run(command)
    return Console.send(command)
end

--- Parameterised commands.
Console.valueCommands = {
    { id = "playerScale", command = "/setPlayerScale", label = "Player scale",
      setting = "console.playerScale", min = 0.2, max = 4, step = 0.05, default = 1 },
    { id = "setSpd", command = "/setspd", label = "Speed stat",
      setting = "console.speedStat", min = 0, max = 999, step = 1, default = 0 },
    { id = "setEnd", command = "/setend", label = "Endurance stat",
      setting = "console.enduranceStat", min = 0, max = 999, step = 1, default = 0 },
    { id = "setDxt", command = "/setdxt", label = "Dexterity stat",
      setting = "console.dexterityStat", min = 0, max = 999, step = 1, default = 0 },
    { id = "setSta", command = "/setsta", label = "Stamina stat",
      setting = "console.staminaStat", min = 0, max = 999, step = 1, default = 0 },
}

function Console.tick() end

function Console.dispose()
    Console.state.sent = {}
end

return Console