---
--- GoreBoxUtils.Replay.Replay
---
--- Transform-level recorder and player.
---
--- Scope, stated plainly: this records and replays *transforms* (position,
--- rotation, scale, active flag) of tracked objects plus camera parameters.
--- It is not a video encoder and does not wrap the game's own motion commands.
--- Recording a captured set of objects as a reusable timeline is the part the
--- public API actually supports.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target

local Replay = {}

Replay.requires = {
    capture = { "Transform.Position", "Transform.Rotation" },
    apply = { "Transform.Position", "Transform.Rotation", "Transform.LocalScale" },
    camera = { "PlayerMaster.TrirdPersonCameraUp", "PlayerMaster.TrirdPersonCameraFollowDistance" },
    scene = { "EnvironmentMaster.GetCurrentScene" },
}

---@return number milliseconds, monotonically non-decreasing
local function now()
    return GBUS.Time.realtime()
end

--- @return number seconds
local function nowSeconds()
    return now() / 1000
end

Replay.state = {
    recording = false,
    playing = false,
    frames = {},          -- ring buffer: { t = number, objects = { [id] = entry } }
    frameCount = 0,
    dropped = 0,
    elapsed = 0,
    playhead = 0,
    lastSample = nil,
    lastCamera = nil,
    cameraRestore = nil,
    note = nil,
}

local RING = 600

---@return number seconds, uses Time.GetRealTimeMs when available
local function now()
    if GBUS.Time then
        return GBUS.Time.realtime() or 0
    end
    return 0
end

---@return table current camera parameters
function Replay.sampleCamera()
    return {
        up = Env.read("PlayerMaster", "TrirdPersonCameraUp"),
        distance = Env.read("PlayerMaster", "TrirdPersonCameraFollowDistance"),
    }
end

--- Records one frame of every tracked object.
local function sampleFrame()
    local frame = { t = Replay.state.elapsed, objects = {} }
    local opts = {
        strategy = GBUS.Settings.get("target.strategy"),
        range = GBUS.Settings.get("target.range"),
        query = GBUS.Settings.get("target.query"),
    }
    local targets = Target.resolve(opts)
    for _, go in ipairs(targets) do
        local transform = Env.field(go, "Transform")
        if transform ~= nil then
            frame.objects[tostring(Target.describe(go))] = {
                position = Env.toArray(Env.field(transform, "Position")),
                rotation = Env.toArray(Env.field(transform, "Rotation")),
                scale = Env.toArray(Env.field(transform, "LocalScale")),
                active = Env.field(go, "Active"),
            }
        end
    end
    frame.count = Util.count(frame.objects)

    if #Replay.state.frames >= RING then
        table.remove(Replay.state.frames, 1)
        Replay.state.dropped = Replay.state.dropped + 1
    end
    Replay.state.frames[#Replay.state.frames + 1] = frame
end

---@return boolean ok
function Replay.start()
    if Replay.state.recording then return false end
    if not GBUS.Capabilities.has("Transform.Position") then
        Replay.state.note = "Transform.Position unavailable - cannot record"
        return false
    end
    Replay.state.frames = {}
    Replay.state.dropped = 0
    Replay.state.elapsed = 0
    Replay.state.lastSample = nil
    Replay.state.clock = 0
    Replay.state.recording = true
    Replay.state.note = nil
    Replay.state.cameraRestore = Replay.sampleCamera()
    Log.debug("recording started")
    return true
end

function Replay.stop()
    Replay.state.recording = false
    Replay.state.playhead = #Replay.state.frames
    Log.debug("recording stopped (%d frames)", #Replay.state.frames)
end

---@return boolean ok
function Replay.play()
    if #Replay.state.frames < 2 then
        Replay.state.note = "need at least 2 recorded frames"
        return false
    end
    Replay.state.playing = true
    Replay.state.playhead = 1
    if Replay.state.cameraRestore == nil then
        Replay.state.cameraRestore = Replay.sampleCamera()
    end
    return true
end

function Replay.pause()
    Replay.state.playing = false
end

function Replay.clear()
    Replay.state.frames = {}
    Replay.state.dropped = 0
    Replay.state.playing = false
    Replay.state.playhead = 0
    Replay.state.clock = 0
end

--- Restores the camera captured before playback started.
function Replay.restoreCamera()
    local restore = Replay.state.cameraRestore
    if restore == nil then return false end
    return GBUS.Sandbox.setCamera(restore.up, restore.distance)
end

--- Applies a single recorded frame to the live world.
---@param frame table
---@return integer applied
local function applyFrame(frame)
    local applied = 0
    if type(frame) ~= "table" or type(frame.objects) ~= "table" then return 0 end
    local opts = {
        strategy = GBUS.Settings.get("target.strategy"),
        range = GBUS.Settings.get("target.range"),
        query = GBUS.Settings.get("target.query"),
    }
    local targets = Target.resolve(opts)
    local live = {}
    for _, go in ipairs(targets) do
        live[tostring(Target.describe(go))] = go
    end
    for name, entry in pairs(frame.objects) do
        local go = live[name]
        if go ~= nil then
            local transform = Env.field(go, "Transform")
            if transform ~= nil then
                if entry.position and #entry.position == 3 then
                    if GBUS.Env.setField(transform, "Position",
                        Env.newVector3(entry.position[1], entry.position[2], entry.position[3])) then
                        applied = applied + 1
                    end
                end
                if entry.rotation and #entry.rotation == 3 then
                    if GBUS.Env.setField(transform, "Rotation",
                        Env.newVector3(entry.rotation[1], entry.rotation[2], entry.rotation[3])) then
                        applied = applied + 1
                    end
                end
                if entry.scale and #entry.scale == 3 then
                    if GBUS.Env.setField(transform, "LocalScale",
                        Env.newVector3(entry.scale[1], entry.scale[2], entry.scale[3])) then
                        applied = applied + 1
                    end
                end
            end
        end
    end
    return applied
end

--- Advances playback, applying frames whose timestamp has been reached.
---@param dt number seconds
function Replay.tick(dt)
    if Replay.state.recording then
        local rate = Util.clamp(Util.num(GBUS.Settings.get("replay.sampleRate"), 20), 1, 60)
        local interval = 1 / rate
        Replay.state.elapsed = Replay.state.elapsed + dt
        if Replay.state.lastSample == nil
            or (Replay.state.elapsed - Replay.state.lastSample) >= interval then
            Replay.state.lastSample = Replay.state.elapsed
            sampleFrame()
        end
        return
    end

    if not Replay.state.playing then return end
    local frames = Replay.state.frames
    if #frames < 2 then
        Replay.state.playing = false
        return
    end

    Replay.state.clock = (Replay.state.clock or 0) + dt
    local playhead = Replay.state.playhead

    -- Hard cap on catch-up so a stall cannot fire dozens of frames at once.
    local budget = 4
    while budget > 0 do
        local nextIndex = playhead + 1
        local nextTime = frames[nextIndex] and frames[nextIndex].t or nil
        if nextTime == nil or Replay.state.clock < nextTime then break end
        playhead = nextIndex
        applyFrame(frames[playhead])
        Replay.state.playhead = playhead
        budget = budget - 1
        if playhead >= #frames then
            if GBUS.Settings.get("replay.loop") then
                Replay.state.clock = 0
                Replay.state.playhead = 0
                return
            end
            Replay.state.playing = false
            return
        end
    end
end

---@return table summary for the UI
function Replay.summary()
    local frames = Replay.state.frames
    local duration = 0
    if #frames > 1 then duration = frames[#frames].t - frames[1].t end
    return {
        frames = #frames,
        duration = duration,
        dropped = Replay.state.dropped,
        recording = Replay.state.recording,
        playing = Replay.state.playing,
        playhead = Replay.state.playhead,
        maxFrames = RING,
        note = Replay.state.note,
    }
end

--- Serialises the recording so it survives a restart.
---@return string
function Replay.encode()
    return GBUS.Json.encode({
        schema = 1,
        frames = Replay.state.frames,
    }, false)
end

---@param text string
---@return boolean ok, string|nil error
function Replay.decode(text)
    local decoded, err = GBUS.Json.decode(text)
    if err ~= nil then return false, err end
    if type(decoded) ~= "table" or type(decoded.frames) ~= "table" then
        return false, "not a GoreBoxUtils replay"
    end
    Replay.state.frames = decoded.frames
    Replay.state.dropped = 0
    Replay.state.playhead = #decoded.frames
    return true, nil
end

function Replay.onSceneChanged()
    Replay.state.recording = false
    Replay.state.playing = false
    Replay.state.frames = {}
end

function Replay.dispose()
    Replay.state.recording = false
    Replay.state.playing = false
    Replay.state.frames = {}
    Replay.restoreCamera()
end

return Replay