---
--- GoreBoxUtils.Config.Definitions
--- Every setting in the mod, declared once. The UI renders this table, the
--- search box indexes it, and Config.Settings persists it.
---

local GBUS = GBUS
local Settings = GBUS.Settings

local Definitions = {}

local function define(entry)
    Settings.define(entry)
end

--------------------------------------------------------------------------------
-- Target selection (shared by physics / objects / goredolls / replay)
--------------------------------------------------------------------------------
define({
    key = "target.strategy",
    type = "enum",
    label = "Target selection",
    desc = "How the mod picks which object a tool applies to.",
    module = "core",
    group = "Targeting",
    order = 1,
    default = "nearest",
    options = {
        { value = "nearest", label = "Nearest to player" },
        { value = "look", label = "Look direction ray" },
        { value = "name", label = "By name / tag" },
        { value = "all", label = "All spawned objects" },
    },
})

define({
    key = "target.range",
    type = "number",
    label = "Search radius",
    desc = "Maximum distance in world units used by nearest / ray targeting.",
    module = "core",
    group = "Targeting",
    order = 2,
    default = 40,
    min = 1,
    max = 500,
    step = 1,
})

define({
    key = "target.query",
    type = "string",
    label = "Name / tag filter",
    desc = "Used when target selection is set to 'By name / tag'. Substring match, case-insensitive.",
    module = "core",
    group = "Targeting",
    order = 3,
    default = "",
    maxLength = 64,
})

--------------------------------------------------------------------------------
-- Physics
--------------------------------------------------------------------------------
define({
    key = "physics.gravityScale",
    type = "number",
    label = "Gravity multiplier",
    desc = "Scales the game's gravity vector. 1 = stock behaviour; the original value is restored on unload.",
    module = "physics",
    group = "World physics",
    order = 1,
    default = 1,
    min = -2,
    max = 3,
    step = 0.05,
})

define({
    key = "physics.strength",
    type = "number",
    label = "Link strength multiplier",
    desc = "Multiplier applied to the break-force style fields found on the connections discovered in this session.",
    module = "physics",
    group = "Ropes & wires",
    order = 2,
    default = 1,
    min = 0,
    max = 20,
    step = 0.1,
})

define({
    key = "physics.autoScan",
    type = "boolean",
    label = "Keep scanning for connections",
    desc = "Re-probes the scene for rope / wire / joint components every few seconds. Off means a manual scan.",
    module = "physics",
    group = "Ropes & wires",
    order = 3,
    default = false,
})

define({
    key = "physics.rescan",
    type = "action",
    label = "Re-scan connections now",
    desc = "Forces an immediate discovery pass and re-arms the strength baseline.",
    module = "physics",
    group = "Ropes & wires",
    order = 4,
    default = false,
})

define({
    key = "physics.sever",
    type = "action",
    label = "Break connections",
    desc = "Clears the link on every discovered connection, or removes the component when the build has no writable link field.",
    module = "physics",
    group = "Ropes & wires",
    order = 5,
    default = false,
})

define({
    key = "physics.clearSpawned",
    type = "action",
    label = "Clear spawned objects",
    desc = "Calls GameObject.ClearObjects(), which the API documents as the wipe for objects created through Lua.",
    module = "physics",
    group = "Danger zone",
    order = 6,
    advanced = true,
    default = false,
})

--------------------------------------------------------------------------------
-- Objects
--------------------------------------------------------------------------------
define({
    key = "objects.collection",
    type = "string",
    label = "Collection name",
    desc = "Name of the saved object collection used by Save / Load.",
    module = "objects",
    group = "Saved collections",
    order = 1,
    default = "default",
    maxLength = 48,
})

define({
    key = "objects.save",
    type = "action",
    label = "Save target as collection",
    desc = "Captures spawn path + transform of the current target into the collection.",
    module = "objects",
    group = "Saved collections",
    order = 2,
    default = false,
})

define({
    key = "objects.load",
    type = "action",
    label = "Load collection",
    desc = "Re-spawns every stored item through GameObject.Instantiate and restores its transform.",
    module = "objects",
    group = "Saved collections",
    order = 3,
    default = false,
})

define({
    key = "objects.duplicate",
    type = "action",
    label = "Duplicate target",
    desc = "Uses GameObject.Copy() to clone the current target in place.",
    module = "objects",
    group = "Object tools",
    order = 4,
    default = false,
})

define({
    key = "objects.freeze",
    type = "action",
    label = "Freeze / unfreeze target",
    desc = "Toggles isKinematic on the target's Rigidbody. Only works on objects that expose one.",
    module = "objects",
    group = "Object tools",
    order = 5,
    default = false,
})

define({
    key = "objects.reset",
    type = "action",
    label = "Reset target transform",
    desc = "Restores the position / rotation / scale the target had when the mod first saw it.",
    module = "objects",
    group = "Object tools",
    order = 6,
    default = false,
})

define({
    key = "objects.export",
    type = "action",
    label = "Export collections to clipboard",
    desc = "Prints the collection file as JSON in the log so it can be pasted back with Import.",
    module = "objects",
    group = "Saved collections",
    order = 7,
    default = false,
})

--------------------------------------------------------------------------------
-- GoreDolls
--------------------------------------------------------------------------------
define({
    key = "goredoll.query",
    type = "string",
    label = "Doll name / team filter",
    desc = "Narrows the doll list and pose operations to matching dolls.",
    module = "goredolls",
    group = "Dolls",
    order = 1,
    default = "",
    maxLength = 64,
})

define({
    key = "goredoll.poseName",
    type = "string",
    label = "Pose slot name",
    desc = "Name used when storing the captured pose.",
    module = "goredolls",
    group = "Poses",
    order = 2,
    default = "pose1",
    maxLength = 48,
})

define({
    key = "goredoll.capture",
    type = "action",
    label = "Capture pose",
    desc = "Records every child transform of the selected doll into the named pose slot.",
    module = "goredolls",
    group = "Poses",
    order = 3,
    default = false,
})

define({
    key = "goredoll.apply",
    type = "action",
    label = "Apply stored pose",
    desc = "Writes the stored pose back onto the selected doll.",
    module = "goredolls",
    group = "Poses",
    order = 4,
    default = false,
})

define({
    key = "goredoll.paralyzed",
    type = "boolean",
    label = "Paralyzed",
    desc = "GoreDollMaster.Paralyzed. Written when the doll is targeted.",
    module = "goredolls",
    group = "Behaviour",
    order = 5,
    default = false,
})

define({
    key = "goredoll.mute",
    type = "boolean",
    label = "Mute",
    desc = "GoreDollMaster.Mute.",
    module = "goredolls",
    group = "Behaviour",
    order = 6,
    default = false,
})

define({
    key = "goredoll.infected",
    type = "boolean",
    label = "Infected",
    desc = "GoreDollMaster.Infected.",
    module = "goredolls",
    group = "Behaviour",
    order = 7,
    default = false,
})

define({
    key = "goredoll.condition",
    type = "number",
    label = "Condition",
    desc = "GoreDollMaster.Condition (0-1 health-equivalent for the ragdoll).",
    module = "goredolls",
    group = "Behaviour",
    order = 8,
    default = 1,
    min = 0,
    max = 1,
    step = 0.05,
})

define({
    key = "goredoll.blood",
    type = "integer",
    label = "Blood",
    desc = "GoreDollMaster.Blood.",
    module = "goredolls",
    group = "Behaviour",
    order = 9,
    default = 100,
    min = 0,
    max = 100,
    step = 1,
})

define({
    key = "goredoll.knockout",
    type = "action",
    label = "Knockout selected doll",
    desc = "Calls GoreDollMaster.Knockout().",
    module = "goredolls",
    group = "Actions",
    order = 10,
    default = false,
})

define({
    key = "goredoll.wake",
    type = "action",
    label = "Wake up selected doll",
    desc = "Calls GoreDollMaster.WakeUp().",
    module = "goredolls",
    group = "Actions",
    order = 11,
    default = false,
})

--------------------------------------------------------------------------------
-- Sandbox
--------------------------------------------------------------------------------
define({
    key = "sandbox.timeOfDay",
    type = "number",
    label = "Time of day",
    desc = "EnvironmentMaster.Time in hours (0-24).",
    module = "sandbox",
    group = "Environment",
    order = 1,
    default = 12,
    min = 0,
    max = 24,
    step = 0.25,
})

define({
    key = "sandbox.minutesPerSecond",
    type = "number",
    label = "Minutes per second",
    desc = "EnvironmentMaster.MinutesPerSecond - how fast the day cycle runs.",
    module = "sandbox",
    group = "Environment",
    order = 2,
    default = 1,
    min = 0,
    max = 60,
    step = 0.5,
})

define({
    key = "sandbox.rain",
    type = "boolean",
    label = "Rain",
    desc = "Applies the weather when 'Apply environment' is pressed.",
    module = "sandbox",
    group = "Weather",
    order = 3,
    default = false,
})

define({
    key = "sandbox.thunder",
    type = "boolean",
    label = "Thunder",
    desc = "Applies the weather when 'Apply environment' is pressed.",
    module = "sandbox",
    group = "Weather",
    order = 4,
    default = false,
})

define({
    key = "sandbox.snow",
    type = "boolean",
    label = "Snow",
    desc = "Applies the weather when 'Apply environment' is pressed.",
    module = "sandbox",
    group = "Weather",
    order = 5,
    default = false,
})

define({
    key = "sandbox.applyEnv",
    type = "action",
    label = "Apply environment",
    desc = "Writes time of day, day speed and weather to EnvironmentMaster.",
    module = "sandbox",
    group = "Environment",
    order = 6,
    default = false,
})

define({
    key = "sandbox.sceneName",
    type = "string",
    label = "Scene name",
    desc = "Passed to EnvironmentMaster.LoadScene(). Reloads the level.",
    module = "sandbox",
    group = "Scenes",
    order = 7,
    default = "map_legacy",
    maxLength = 64,
})

define({
    key = "sandbox.loadScene",
    type = "action",
    label = "Load scene",
    desc = "EnvironmentMaster.LoadScene(name). Disables the other tools while it takes effect.",
    module = "sandbox",
    group = "Scenes",
    order = 8,
    default = false,
})

define({
    key = "sandbox.navmesh",
    type = "action",
    label = "Regenerate navmesh",
    desc = "EnvironmentMaster.GenerateNavMesh() - call after moving spawns so NPCs path correctly.",
    module = "sandbox",
    group = "Scenes",
    order = 9,
    default = false,
})

define({
    key = "sandbox.spawnable",
    type = "string",
    label = "RCV2 spawn path",
    desc = "PlayerMaster.SpawnablePath - what the Reality Crusher spawns. This also shows the current value.",
    module = "sandbox",
    group = "Spawning",
    order = 10,
    default = "",
    maxLength = 128,
})

define({
    key = "sandbox.setSpawnable",
    type = "action",
    label = "Set RCV2 spawn",
    desc = "Writes the path above into PlayerMaster.SpawnablePath.",
    module = "sandbox",
    group = "Spawning",
    order = 11,
    default = false,
})

define({
    key = "sandbox.toolMode",
    type = "integer",
    label = "Tool mode index",
    desc = "PlayerMaster.RCV2Mode. The index layout is defined by the game build, so this is exposed as a raw index.",
    module = "sandbox",
    group = "Spawning",
    order = 12,
    default = 0,
    min = 0,
    max = 15,
    step = 1,
})

define({
    key = "sandbox.creatorMode",
    type = "boolean",
    label = "Creator mode",
    desc = "PlayerMaster.CreatorMode.",
    module = "sandbox",
    group = "Player",
    order = 13,
    default = false,
})

define({
    key = "sandbox.invisible",
    type = "boolean",
    label = "Invisible",
    desc = "PlayerMaster.Invisible.",
    module = "sandbox",
    group = "Player",
    order = 14,
    default = false,
})

define({
    key = "sandbox.infiniteAmmo",
    type = "boolean",
    label = "Infinite ammo",
    desc = "PlayerMaster.InfiniteAmmo.",
    module = "sandbox",
    group = "Player",
    order = 15,
    default = false,
})

define({
    key = "sandbox.infiniteStamina",
    type = "boolean",
    label = "Infinite stamina",
    desc = "PlayerMaster.InfiniteStamina.",
    module = "sandbox",
    group = "Player",
    order = 16,
    default = false,
})

define({
    key = "sandbox.noclip",
    type = "boolean",
    label = "Noclip permission",
    desc = "PlayerMaster.NoclipPerms - grants the player the noclip permission flag.",
    module = "sandbox",
    group = "Player",
    order = 17,
    default = false,
})

define({
    key = "sandbox.ignoredByAI",
    type = "boolean",
    label = "Ignored by AI",
    desc = "PlayerMaster.IgnoredByAI.",
    module = "sandbox",
    group = "Player",
    order = 18,
    default = false,
})

define({
    key = "sandbox.hideUI",
    type = "boolean",
    label = "Hide game HUD",
    desc = "PlayerMaster.HideUI. Useful for screenshots; remember to turn it back off.",
    module = "sandbox",
    group = "Player",
    order = 19,
    default = false,
})

define({
    key = "sandbox.speed",
    type = "number",
    label = "Movement speed",
    desc = "PlayerMaster.Speed. The value captured at load is restored when the mod unloads.",
    module = "sandbox",
    group = "Player",
    order = 20,
    default = 4,
    min = 0.2,
    max = 30,
    step = 0.1,
})

define({
    key = "sandbox.applyOnChange",
    type = "boolean",
    label = "Apply player flags live",
    desc = "Rewrites the PlayerMaster toggles every tick while the panel is open. Off = only whenApply is pressed.",
    module = "sandbox",
    group = "Player",
    order = 21,
    default = false,
})

define({
    key = "sandbox.applyPlayer",
    type = "action",
    label = "Apply player flags",
    desc = "Writes every PlayerMaster flag above to the game.",
    module = "sandbox",
    group = "Player",
    order = 22,
    default = false,
})

define({
    key = "sandbox.markHere",
    type = "action",
    label = "Mark position",
    desc = "Stores the local character position so 'Return to mark' can teleport there.",
    module = "sandbox",
    group = "Teleport",
    order = 23,
    default = false,
})

define({
    key = "sandbox.gotoMark",
    type = "action",
    label = "Return to mark",
    desc = "Player.Teleport(position) to the stored mark.",
    module = "sandbox",
    group = "Teleport",
    order = 24,
    default = false,
})

--------------------------------------------------------------------------------
-- Replay
--------------------------------------------------------------------------------
define({
    key = "replay.sampleRate",
    type = "integer",
    label = "Sample rate",
    desc = "Frames captured per second. 20 is a good balance between smoothness and memory.",
    module = "replay",
    group = "Capture",
    order = 1,
    default = 20,
    min = 1,
    max = 60,
    step = 1,
})

define({
    key = "replay.loop",
    type = "boolean",
    label = "Loop playback",
    desc = "Restarts the timeline when the last frame is reached.",
    module = "replay",
    group = "Playback",
    order = 2,
    default = false,
})

define({
    key = "replay.record",
    type = "action",
    label = "Start / stop recording",
    desc = "Captures transforms of the current target every sample interval.",
    module = "replay",
    group = "Capture",
    order = 3,
    default = false,
})

define({
    key = "replay.play",
    type = "action",
    label = "Play / pause",
    desc = "Rewrites transforms of live objects from the recorded timeline.",
    module = "replay",
    group = "Playback",
    order = 4,
    default = false,
})

define({
    key = "replay.clear",
    type = "action",
    label = "Clear recording",
    desc = "Drops every recorded frame.",
    module = "replay",
    group = "Capture",
    order = 5,
    default = false,
})

--------------------------------------------------------------------------------
-- UI / global
--------------------------------------------------------------------------------
define({
    key = "ui.toggleKey",
    type = "string",
    label = "Toggle hotkey",
    desc = "Unity key name passed to Input.GetKeyDown. Examples: F8, F9, Insert, BackQuote.",
    module = "core",
    group = "Interface",
    order = 4,
    default = "F8",
    maxLength = 24,
})

define({
    key = "ui.rememberPosition",
    type = "boolean",
    label = "Remember window position",
    desc = "Stores the panel position in the config and restores it on load.",
    module = "core",
    group = "Interface",
    order = 5,
    default = true,
})

define({
    key = "ui.showLog",
    type = "boolean",
    label = "Show log footer",
    desc = "Prints the last few mod messages at the bottom of the window.",
    module = "core",
    group = "Interface",
    order = 6,
    default = true,
})

define({
    key = "ui.showUnsupported",
    type = "boolean",
    label = "Dim unavailable settings",
    desc = "Shows settings whose API dependency is missing, greyed out with the reason.",
    module = "core",
    group = "Interface",
    order = 7,
    default = true,
})

define({
    key = "ui.posX",
    type = "integer",
    label = "Window X",
    desc = "Panel position on screen.",
    module = "core",
    group = "Interface",
    order = 8,
    default = 80,
    min = 0,
    max = 4000,
    step = 1,
})

define({
    key = "ui.posY",
    type = "integer",
    label = "Window Y",
    desc = "Panel position on screen.",
    module = "core",
    group = "Interface",
    order = 9,
    default = 80,
    min = 0,
    max = 4000,
    step = 1,
})

--------------------------------------------------------------------------------
-- Ropes & wires  (the most requested community feature)
--------------------------------------------------------------------------------
define({
    key = "ropes.patterns",
    type = "string",
    label = "Object name patterns",
    desc = "Comma-separated substrings used to recognise tethers. Extend this if your build names ropes differently - the System page shows what was actually found.",
    module = "ropes",
    group = "Discovery",
    order = 1,
    default = "rope,wire,tether,cable,chain,line,leash",
    maxLength = 200,
})

define({
    key = "ropes.track",
    type = "boolean",
    label = "Keep the tether list current",
    desc = "Re-scan for tethers in the background every two seconds. Off means the list is only refreshed on scene change and on RCV2 spawns.",
    module = "ropes",
    group = "Discovery",
    order = 2,
    default = false,
})

define({
    key = "ropes.rescan",
    type = "action",
    label = "Re-scan now",
    desc = "Forces an immediate discovery pass and reports how many tether objects were found and by which component.",
    module = "ropes",
    group = "Discovery",
    order = 3,
    default = false,
})

define({
    key = "ropes.cutKey",
    type = "string",
    label = "Cut hotkey",
    desc = "Unity key name passed to Input.GetKeyDown. Cuts the tether nearest to your crosshair - works with the RCV2, a gun, or a knife in hand.",
    module = "ropes",
    group = "Cutting",
    order = 4,
    default = "C",
    maxLength = 24,
})

define({
    key = "ropes.cutMode",
    type = "enum",
    label = "How to sever",
    desc = "'Link' clears the connection and leaves the object; 'Destroy' removes it; 'Both' tries the link first and then removes the object.",
    module = "ropes",
    group = "Cutting",
    order = 5,
    default = "both",
    options = {
        { value = "link", label = "Clear link only" },
        { value = "destroy", label = "Destroy object" },
        { value = "both", label = "Link then destroy" },
    },
})

define({
    key = "ropes.gunCut",
    type = "boolean",
    label = "Cut on weapon hit",
    desc = "Uses the OnWeaponHit hook so bullets, knife swings and melee that land on a tether sever it. The System page counts how many times the hook has fired.",
    module = "ropes",
    group = "Cutting",
    order = 6,
    default = true,
})

define({
    key = "ropes.proximity",
    type = "number",
    label = "Near-miss radius",
    desc = "How close a hit must land to a tether to slice it. 0 disables near-miss cutting and only direct hits count.",
    module = "ropes",
    group = "Cutting",
    order = 7,
    default = 1.5,
    min = 0,
    max = 10,
    step = 0.25,
})

define({
    key = "ropes.cutRange",
    type = "number",
    label = "Hotkey reach",
    desc = "Maximum distance along your look direction for the hotkey cut.",
    module = "ropes",
    group = "Cutting",
    order = 8,
    default = 60,
    min = 1,
    max = 500,
    step = 5,
})

define({
    key = "ropes.cutRadius",
    type = "number",
    label = "Blast cut radius",
    desc = "Radius used by 'Cut in radius' and by near-miss cuts.",
    module = "ropes",
    group = "Cutting",
    order = 9,
    default = 4,
    min = 0.5,
    max = 30,
    step = 0.5,
})

define({
    key = "ropes.dollRadius",
    type = "number",
    label = "Doll cut radius",
    desc = "How far around a GoreDoll to look for tethers when cutting ropes off a doll.",
    module = "ropes",
    group = "Cutting",
    order = 10,
    default = 6,
    min = 0.5,
    max = 30,
    step = 0.5,
})

define({
    key = "ropes.cutAll",
    type = "action",
    label = "Cut every tether",
    desc = "Severs all discovered tethers in the scene.",
    module = "ropes",
    group = "Cutting",
    order = 11,
    default = false,
})

define({
    key = "ropes.cutHere",
    type = "action",
    label = "Cut within radius of me",
    desc = "Severs every tether near the local character.",
    module = "ropes",
    group = "Cutting",
    order = 12,
    default = false,
})

define({
    key = "ropes.cutDoll",
    type = "action",
    label = "Cut ropes off the selected doll",
    desc = "Severs tether-like objects around the doll selected in the GoreDoll panel.",
    module = "ropes",
    group = "Cutting",
    order = 13,
    default = false,
})

define({
    key = "ropes.explain",
    type = "action",
    label = "Explain what was found",
    desc = "Logs every discovered tether with the method that found it, so a build with different naming can be added to the pattern list.",
    module = "ropes",
    group = "Discovery",
    order = 14,
    default = false,
})

--------------------------------------------------------------------------------
-- Console commands (native /rs, /ps, /rstart, /replay, /freecam, ...)
--------------------------------------------------------------------------------
define({
    key = "console.playerScale",
    type = "number",
    label = "Player scale",
    desc = "Passed to /setPlayerScale.",
    module = "console",
    group = "Commands",
    order = 1,
    default = 1,
    min = 0.2,
    max = 4,
    step = 0.05,
})

define({
    key = "console.speedStat",
    type = "integer",
    label = "Speed stat",
    desc = "Passed to /setspd. 0 = leave at the value the game already has.",
    module = "console",
    group = "Commands",
    order = 2,
    default = 0,
    min = 0,
    max = 999,
    step = 1,
})

define({
    key = "console.enduranceStat",
    type = "integer",
    label = "Endurance stat",
    desc = "Passed to /setend. 0 = leave unchanged.",
    module = "console",
    group = "Commands",
    order = 3,
    default = 0,
    min = 0,
    max = 999,
    step = 1,
})

define({
    key = "console.dexterityStat",
    type = "integer",
    label = "Dexterity stat",
    desc = "Passed to /setdxt. 0 = leave unchanged.",
    module = "console",
    group = "Commands",
    order = 4,
    default = 0,
    min = 0,
    max = 999,
    step = 1,
})

define({
    key = "console.staminaStat",
    type = "integer",
    label = "Stamina stat",
    desc = "Passed to /setsta. 0 = leave unchanged.",
    module = "console",
    group = "Commands",
    order = 5,
    default = 0,
    min = 0,
    max = 999,
    step = 1,
})

--------------------------------------------------------------------------------
-- Building helpers (Stacker / snap)
--------------------------------------------------------------------------------
define({
    key = "objects.stackOffset",
    type = "number",
    label = "Stacker spacing (units)",
    desc = "Distance between the original and the duplicate when 'Duplicate next to original' is used.",
    module = "objects",
    group = "Building",
    order = 20,
    default = 2,
    min = 0.1,
    max = 20,
    step = 0.1,
})

define({
    key = "objects.stackAxis",
    type = "enum",
    label = "Stacker axis",
    desc = "Direction the duplicate is offset in.",
    module = "objects",
    group = "Building",
    order = 21,
    default = "y",
    options = {
        { value = "x", label = "Right" },
        { value = "y", label = "Up" },
        { value = "z", label = "Forward" },
    },
})

define({
    key = "objects.stackAll",
    type = "boolean",
    label = "Stack every target",
    desc = "Off duplicates a single object; on duplicates the whole current target set.",
    module = "objects",
    group = "Building",
    order = 22,
    default = false,
})

define({
    key = "objects.stack",
    type = "action",
    label = "Duplicate next to original",
    desc = "Duplicates the target and drops the copy next to it at the configured spacing - the GMod Stacker workflow the community asked for.",
    module = "objects",
    group = "Building",
    order = 23,
    default = false,
})

define({
    key = "objects.snapAngle",
    type = "enum",
    label = "Snap rotation to",
    desc = "Rounds the target's rotation to the nearest multiple of this angle. Modulo is applied per axis on the euler values the API reports.",
    module = "objects",
    group = "Building",
    order = 24,
    default = 15,
    options = {
        { value = 0, label = "Off" },
        { value = 5, label = "5 degrees" },
        { value = 15, label = "15 degrees" },
        { value = 45, label = "45 degrees" },
        { value = 90, label = "90 degrees" },
    },
})

define({
    key = "objects.snap",
    type = "action",
    label = "Snap target rotation",
    desc = "Applies the rotation snap to the current target. The game's own /rs command does the same thing through the console bridge.",
    module = "objects",
    group = "Building",
    order = 25,
    default = false,
})

--------------------------------------------------------------------------------
-- GoreDoll crowd helpers
--------------------------------------------------------------------------------
define({
    key = "goredoll.dollRadius",
    type = "number",
    label = "Doll action radius",
    desc = "How close a doll must be for the bulk actions to reach it.",
    module = "goredolls",
    group = "Crowd",
    order = 20,
    default = 40,
    min = 1,
    max = 400,
    step = 5,
})

define({
    key = "goredoll.freezeAll",
    type = "action",
    label = "Paralyse / release every doll in radius",
    desc = "Sets GoreDollMaster.Paralyzed on all dolls nearby. This is the modding API equivalent of turning their AI off - the request behind 'so, no goredolls'.",
    module = "goredolls",
    group = "Crowd",
    order = 21,
    default = false,
})

define({
    key = "goredoll.muteAll",
    type = "action",
    label = "Mute / unmute every doll in radius",
    desc = "Sets GoreDollMaster.Mute on all dolls nearby.",
    module = "goredolls",
    group = "Crowd",
    order = 22,
    default = false,
})

define({
    key = "goredoll.clearBlood",
    type = "action",
    label = "Clean blood on dolls in radius",
    desc = "Sets GoreDollMaster.Blood to 0 on all dolls nearby.",
    module = "goredolls",
    group = "Crowd",
    order = 23,
    default = false,
})

return Definitions