---
--- GoreBoxUtils - entry point.
---
--- Loads the core modules first, then the feature modules, registers them with
--- the Registry and installs the game hooks. Everything below is defensive: a
--- failure at load time produces a log line and a tiny status panel instead of
--- a stack trace in the middle of the player's screen.
---

-- The global table every module reads its dependencies from.
GBUS = {}

--------------------------------------------------------------------------------
-- Module loading
--------------------------------------------------------------------------------

--- Fallback file loader used when `File.DoFile` is unavailable.
local function fallbackLoad(path)
    if type(dofile) == "function" then return dofile(path) end
    if type(loadfile) == "function" then
        local chunk, err = loadfile(path)
        if chunk then return chunk() end
        error(tostring(err))
    end
    error("no file loading api available")
end

---@return string mod root, or "" when the File API cannot report it
local function modRoot()
    local ok, root = pcall(function() return File.GetModRoot() end)
    if ok and type(root) == "string" and root ~= "" then return root end
    return ""
end

--- Loads one Lua file. `File.DoFile` is the documented entry point; the path is
--- tried relative to the mod root first and bare second because builds differ.
---@param relativePath string
---@param note string description used in the failure message
---@return table|nil module, string|nil note
local function loadModuleFile(relativePath, note)
    local root = modRoot()
    local attempts = {}
    if root ~= "" then attempts[#attempts + 1] = root .. "/" .. relativePath end
    attempts[#attempts + 1] = relativePath

    for _, path in ipairs(attempts) do
        local ok, result = pcall(function()
            if File ~= nil and File.DoFile ~= nil then return File.DoFile(path) end
            return fallbackLoad(path)
        end)
        if ok and type(result) == "table" then return result end
    end
    return nil, note
end

local CORE = {
    { path = "src/core/Capabilities.lua", into = "Capabilities", note = "capability probing" },
    { path = "src/core/Util.lua", into = "Util", note = "utility helpers" },
    { path = "src/core/Log.lua", into = "Log", note = "logger" },
    { path = "src/core/Json.lua", into = "Json", note = "json codec" },
    { path = "src/core/Time.lua", into = "Time", note = "clock" },
    { path = "src/core/Env.lua", into = "Env", note = "environment facade" },
    { path = "src/core/Events.lua", into = "Events", note = "event bus" },
    { path = "src/core/Target.lua", into = "Target", note = "target resolver" },
    { path = "src/core/Registry.lua", into = "Registry", note = "module registry" },
    { path = "src/config/Settings.lua", into = "Settings", note = "settings model" },
    { path = "src/config/Store.lua", into = "Store", note = "configuration storage" },
    { path = "src/ui/Theme.lua", into = "Theme", note = "ui theme" },
    { path = "src/ui/Widgets.lua", into = "Widgets", note = "ui widgets" },
    { path = "src/ui/Window.lua", into = "Window", note = "ui window" },
}

local FEATURE = {
    { path = "src/physics/JointBridge.lua", into = "JointBridge", note = "connection discovery" },
    { path = "src/physics/Physics.lua", into = "Physics", note = "physics module" },
    { path = "src/objects/Collections.lua", into = "Collections", note = "object collections" },
    { path = "src/objects/Objects.lua", into = "Objects", note = "objects module" },
    { path = "src/goredolls/GoreDolls.lua", into = "GoreDolls", note = "goredoll module" },
    { path = "src/sandbox/Sandbox.lua", into = "Sandbox", note = "sandbox module" },
    { path = "src/sandbox/Console.lua", into = "Console", note = "console bridge" },
    { path = "src/ropes/Ropes.lua", into = "Ropes", note = "rope cutting" },
    { path = "src/replay/Replay.lua", into = "Replay", note = "replay module" },
    { path = "src/config/Definitions.lua", into = "Definitions", note = "setting definitions" },
    { path = "src/config/Actions.lua", into = "Actions", note = "action dispatcher" },
}

---@param list table
---@return boolean ok, string|nil failedNote
local function loadBatch(list)
    for _, entry in ipairs(list) do
        local module, note = loadModuleFile(entry.path, entry.note)
        if module == nil then
            return false, note or entry.path
        end
        GBUS[entry.into] = module
    end
    return true, nil
end

--- Registers a feature module, or a stub with the same id when the file could
--- not be loaded. Stubs keep the UI honest: the entry is listed, marked
--- unavailable, and nothing throws when it is clicked.
---@param into string GBUS field holding the module
---@param id string
---@param name string
---@param description string
local function registerFeature(into, id, name, description)
    local module = GBUS[into]
    if module == nil then
        GBUS.Registry.register({
            id = id, name = name, category = "Core",
            description = "unavailable on this build (" .. tostring(description) .. ")",
            enabledByDefault = false,
        })
        return
    end
    GBUS.Registry.register({
        id = id,
        name = name,
        category = "Core",
        description = description,
        requires = module.requires,
        init = module.init and function(ctx) module.init(ctx) end or nil,
        tick = module.tick and function(ctx, dt) module.tick(ctx, dt) end or nil,
        gui = module.gui and function(ctx) module.gui(ctx) end or nil,
        onSceneChanged = module.onSceneChanged
            and function(ctx, oldScene, newScene) module.onSceneChanged(ctx, oldScene, newScene) end
            or nil,
        dispose = module.dispose and function(ctx) module.dispose(ctx) end or nil,
    })
end

local booted = false
local bootError = nil

--- Records the boot failure on GBUS too, so the in-game console and the
--- diagnostics entry point can report *which* file was missing.
---@param message string
local function failBoot(message)
    bootError = message
    GBUS.bootError = message
    return false, message
end

---@return boolean
local function boot()
    local ok, failed = loadBatch(CORE)
    if not ok then
        return failBoot("missing component: " .. tostring(failed))
    end

    GBUS.ctx = { registry = GBUS.Registry, settings = GBUS.Settings, env = GBUS.Env }

    ok, failed = loadBatch(FEATURE)
    if not ok then
        return failBoot("missing component: " .. tostring(failed))
    end

    GBUS.Store.init()
    GBUS.Time.init()
    local stored, loadError = GBUS.Store.load()
    if stored ~= nil then
        local applied = GBUS.Settings.restore(stored)
        GBUS.Settings.flush()
        GBUS.Log.debug("restored %d setting(s) from %s", applied, GBUS.Store.backend())
    elseif loadError ~= nil then
        GBUS.Log.warn("config load: %s", loadError)
    end

    registerFeature("Physics", "physics", "Physics utilities",
        "Gravity scaling, connection severing and collision helpers.")
    registerFeature("Objects", "objects", "Object utilities",
        "Duplicate, freeze, reset and save/load collections.")
    registerFeature("GoreDolls", "goredolls", "GoreDoll utilities",
        "Pose capture, doll listing and behaviour writes.")
    registerFeature("Sandbox", "sandbox", "Sandbox utilities",
        "Environment, scene, spawn and player conveniences.")
    registerFeature("Console", "console", "Console commands",
        "One-click access to the game's own /rs, /ps, /rstart, /replay and /freecam commands.")
    registerFeature("Ropes", "ropes", "Rope & wire cutting",
        "Discover and sever tethers: on weapon hit, on hotkey, in a radius, or per doll.")
    registerFeature("Replay", "replay", "Replay utilities",
        "Transform timeline recording and playback.")

    GBUS.Actions.bind()

    -- Probe every declared dependency once so the System page can show a real
    -- compatibility picture instead of an empty list.
    local probe = {}
    for _, module in ipairs(GBUS.Registry.list()) do
        if type(module.requires) == "table" then
            for _, path in ipairs(module.requires) do probe[#probe + 1] = path end
        end
    end
    probe[#probe + 1] = "Physic"
    probe[#probe + 1] = "Physic.Gravity"
    probe[#probe + 1] = "GameObject"
    probe[#probe + 1] = "GUI"
    probe[#probe + 1] = "GUI.ButtonRect"
    probe[#probe + 1] = "GUI.BeginScrollView"
    probe[#probe + 1] = "Transform"
    probe[#probe + 1] = "Transform.Position"
    probe[#probe + 1] = "Vector3"
    probe[#probe + 1] = "Vector4"
    probe[#probe + 1] = "Vector2"
    probe[#probe + 1] = "File"
    probe[#probe + 1] = "File.GetModRoot"
    probe[#probe + 1] = "Player"
    probe[#probe + 1] = "PlayerMaster"
    probe[#probe + 1] = "EnvironmentMaster"
    probe[#probe + 1] = "Debug"
    probe[#probe + 1] = "Input"
    probe[#probe + 1] = "Time"
    probe[#probe + 1] = "SceneManager"
    probe[#probe + 1] = "Server"
    probe[#probe + 1] = "GoreDollMaster"
    probe[#probe + 1] = "DamageSystem"
    probe[#probe + 1] = "Event"
    probe[#probe + 1] = "LayerMask"
    probe[#probe + 1] = "Main"
    GBUS.Capabilities.probeList(probe)

    GBUS.Registry.initAll()
    GBUS.started = true
    return true
end

--- Persists the configuration. Called by the UI, by scene changes and on unload.
---@return boolean ok
function GBUS.save()
    if not GBUS.Store or not GBUS.Settings then return false end
    if GBUS.Store.backend() == "none" then return false end
    local ok = GBUS.Store.save(GBUS.Settings.snapshot())
    if ok then GBUS.Log.debug("configuration saved via %s", GBUS.Store.backend()) end
    return ok
end

--- Diagnostic entry point. Prints a capability + module report; run it from the
--- game console with /runscript or the in-game console to verify a build.
---@return table report
function GoreBoxUtilsDiagnostics()
    if not booted then return { error = bootError or "not started" } end
    local report = GBUS.Capabilities.report()
    GBUS.Log.info("diagnostics: %d present, %d assumed, %d missing, %d verified",
        report.present, report.assumed, report.missing, report.probed)
    for _, module in ipairs(GBUS.Registry.summary()) do
        GBUS.Log.info("  module %s enabled=%s errors=%d", module.name,
            tostring(module.enabled), module.errors)
    end
    return report
end

--------------------------------------------------------------------------------
-- Game hooks
--------------------------------------------------------------------------------

function Awake()
    booted, bootError = boot()
    if not booted then
        print("[GoreBoxUtils] failed to start: " .. tostring(bootError))
    end
end

function Start()
    if not booted then
        booted, bootError = boot()
    end
    if booted then
        local ok, platform = GBUS.Env.invoke("File", "GetCurrentPlatform")
        GBUS.Log.info("started on %s (config backend: %s)",
            ok and platform or "unknown platform", GBUS.Store.backend())
    end
end

-- Fixed 30 Hz module tick. Modules needing finer control throttle internally,
-- so the mod never runs a hot loop when nothing is armed.
local tickAccumulator = 0
local tickInterval = 1 / 30

function Update()
    if not booted then return end
    local hotkey = GBUS.Settings.get("ui.toggleKey") or "F8"
    local ok, pressed = GBUS.Env.callApi("Input", "GetKeyDown", hotkey)
    if ok and pressed == true then
        GBUS.Window.toggle()
    end
end

function FixedUpdate(dt)
    if not booted then return end
    tickAccumulator = tickAccumulator + (dt or tickInterval)
    local steps = 0
    while tickAccumulator >= tickInterval and steps < 3 do
        GBUS.Registry.tickAll(tickInterval)
        tickAccumulator = tickAccumulator - tickInterval
        steps = steps + 1
    end
    if steps >= 3 then tickAccumulator = 0 end
end

function OnWeaponHit(hitPos, target)
    if not booted then return end
    GBUS.Events.fire("hook:weaponHit", hitPos, target)
end

function OnWeaponFire()
    if not booted then return end
    GBUS.Events.fire("hook:weaponFire")
end

function OnRC2Spawn(objTransform)
    if not booted then return end
    GBUS.Events.fire("hook:rc2Spawn", objTransform)
end

function OnGUI()
    if not booted then return end
    GBUS.Window.draw()
end

function OnActiveSceneChanged(oldScene, newScene)
    if not booted then return end
    GBUS.Registry.sceneChangedAll(oldScene, newScene)
    GBUS.Theme.invalidate()
    GBUS.save()
end

function OnUnload()
    if not booted then return end
    GBUS.save()
    GBUS.Registry.disposeAll()
    GBUS.Events.clearAll()
    booted = false
end

function OnDestroy()
    if booted then OnUnload() end
end