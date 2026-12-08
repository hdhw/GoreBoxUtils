---
--- GoreBoxUtils test harness - mock of the documented GoreBox Lua API.
---
--- Run with:  python tests/run_tests.py
---
--- The mock reproduces the *documented* surface only (see docs/api-research.md):
--- singletons reachable as `Module.Method(args)` (MoonSharp userdata style),
--- Vector/Transform/GameObject objects as tables, and event hooks driven by the
--- harness. Singletons that are meant to look like userdata hide their members
--- behind an __index that raises, which exercises the capability probe's
--- "assumed" branch.
---

local Mock = {}
Mock.root = ""          -- set by the harness to the repository root
-- Exposed so the Python harness can walk the live object list.
MockSpawnedList = Mock.spawned
Mock.log = {}
Mock.loadErrors = {}
Mock.consoleCommands = {}
Mock.consoleCommandsEnabled = true
Mock.calls = {}         -- "Module.Method" -> call count
Mock.spawned = {}       -- list of mock GameObjects
Mock.windowOpen = false

--- Records a call so tests can assert which APIs were touched.
local function record(name)
    Mock.calls[name] = (Mock.calls[name] or 0) + 1
end

--- Builds a table that raises on unknown member access, like MoonSharp userdata.
local function opaque(name, members)
    local store = {}
    for key, value in pairs(members or {}) do store[key] = value end
    return setmetatable({}, {
        __index = function(_, key)
            local value = store[key]
            if value ~= nil then return value end
            error("userdata member not exposed: " .. name .. "." .. tostring(key), 0)
        end,
        __newindex = function(_, key, value) store[key] = value end,
        __tostring = function() return name end,
    })
end

--------------------------------------------------------------------------------
-- Vectors
--------------------------------------------------------------------------------

local function vector3(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end

Vector3 = opaque("Vector3", { New = vector3 })
Vector4 = opaque("Vector4", {
    New = function(x, y, z, w) return { x = x or 0, y = y or 0, z = z or 0, w = w or 0 } end,
})
Vector2 = opaque("Vector2", {
    New = function(x, y) return { x = x or 0, y = y or 0 } end,
})
LayerMask = opaque("LayerMask", { New = function(v) return v end })
Time = opaque("Time", {
    GetRealTimeMs = function() return os.clock() * 1000 end,
})

--------------------------------------------------------------------------------
-- File API (also the module loader used by main.lua)
--------------------------------------------------------------------------------

File = opaque("File", {
    GetModRoot = function() return Mock.root end,
    GetModsRoot = function() return Mock.root .. "/../" end,
    GetModName = function() return "GoreBoxUtils" end,
    GetModVersion = function() return "1.0.0" end,
    GetCurrentPlatform = function() return "StandaloneWindows64" end,
    GetModDescription = function() return "mock" end,
    GetModSize = function() return "mock" end,
    FolderExist = function(path) return true end,
    FileExist = function(path) return true end,
    CreateFolder = function() end,
    GetAllFiles = function() return {} end,
    GetAllFolders = function() return {} end,
    ExportFile = function(path, content) Mock.exports[path] = content end,
    ImportFile = function(path) return Mock.exports[path] end,
    ExportFileBytes = function() end,
    ImportFileBytes = function() return {} end,
    DoString = function(code)
        local loader = loadstring or load
        return loader(code)()
    end,
    DoFile = function(path)
        record("File.DoFile")
        local relative = path
        if Mock.root ~= "" and path:sub(1, #Mock.root) == Mock.root then
            relative = path:sub(#Mock.root + 2)
        end
        local chunk, err = loadfile(Mock.root .. "/" .. relative)
        if chunk == nil then
            chunk, err = loadfile(path)
        end
        if chunk == nil then
            Mock.loadErrors[#Mock.loadErrors + 1] = tostring(path) .. " -> " .. tostring(err)
            error("mock cannot load " .. path .. ": " .. tostring(err), 0)
        end
        local ok, result = pcall(chunk)
        if not ok then
            Mock.loadErrors[#Mock.loadErrors + 1] = tostring(path) .. " -> " .. tostring(result)
            error(result, 0)
        end
        return result
    end,
    SetPlayerPrefsStr = function(key, value) Mock.prefs[key] = value end,
    GetPlayerPrefsStr = function(key, default)
        local value = Mock.prefs[key]
        if value == nil then return default end
        return value
    end,
    SetPlayerPrefsVal = function(key, value) Mock.prefs[tostring(key)] = tostring(value) end,
    GetPlayerPrefsVal = function(key, default)
        local value = tonumber(Mock.prefs[tostring(key)])
        if value == nil then return default end
        return value
    end,
})

Mock.exports = {}
Mock.prefs = {}

Debug = opaque("Debug", {
    Log = function(msg)
        record("Debug.Log")
        Mock.log[#Mock.log + 1] = tostring(msg)
    end,
    LogError = function(msg) record("Debug.LogError") end,
    SendChatMessageError = function(msg) end,
    SetConsoleVisible = function(visible) Mock.consoleVisible = visible end,
    SendConsoleCommand = function(cmd)
        record("Debug.SendConsoleCommand")
        if Mock.consoleCommandsEnabled ~= false then
            Mock.consoleCommands[#Mock.consoleCommands + 1] = cmd
            Mock.lastCommand = cmd
        else
            error("SendConsoleCommand not available in this build", 0)
        end
    end,
})

Main = opaque("Main", {
    Log = function(msg) table.insert(Mock.log, tostring(msg)) end,
    SendChatMessageLocal = function(msg) end,
    SendChatMessage = function(msg) end,
})

--------------------------------------------------------------------------------
-- World objects
--------------------------------------------------------------------------------

local function newTransform(gameObject)
    -- Declared first so the method closures below capture the local, not a
    -- global (the classic Lua `local x = { f = function() x end }` trap).
    local transform
    transform = {
        GameObject = gameObject,
        Position = vector3(0, 0, 0),
        LocalPosition = vector3(0, 0, 0),
        LocalScale = vector3(1, 1, 1),
        Rotation = vector3(0, 0, 0),
        LocalRotation = vector3(0, 0, 0),
        Forward = vector3(0, 0, 1),
        Right = vector3(1, 0, 0),
        Up = vector3(0, 1, 0),
        ChildCount = 0,
        Parent = nil,
        children = {},
        IsValid = function() return true end,
        GetChild = function(index)
            record("Transform.GetChild")
            return transform.children[index + 1]
        end,
        Find = function(name)
            record("Transform.Find")
            for _, child in ipairs(transform.children) do
                if child.Name == name then return child end
            end
            return nil
        end,
        SetParent = function(parent) transform.Parent = parent end,
        DetachChildren = function() end,
        GetRoots = function() return {} end,
        LookAt = function() end,
    }
    return transform
end

--- Mock GameObject with the documented surface.
local function newGameObject(name, options)
    options = options or {}
    local go = {
        Name = name,
        Tag = options.tag or "Untagged",
        Layer = 0,
        Active = true,
        Material = nil,
        transform = newTransform(),
        components = {},
        goreDollMaster = nil,
        damageSystem = nil,
        instanceID = #Mock.spawned + 1,
        spawnPath = options.spawnPath,
        id = #Mock.spawned + 1,
    }
    go.Transform = go.transform
    go.transform.GameObject = go

    function go.IsValid() return go.Active ~= false end
    function go.GetInstanceID() return go.instanceID end
    function go.GetSpawnPath() record("GameObject.GetSpawnPath") return go.spawnPath end
    function go.GetComponent(name)
        record("GameObject.GetComponent")
        return go.components[name]
    end
    function go.GetComponentInChildren(name) return go.components[name] end
    function go.GetComponentInParent(name) return go.components[name] end
    function go.GetComponents() return go.components end
    function go.GetComponentsInChildren(name) return { go.components[name] } end
    function go.GetComponentsInParent(name) return { go.components[name] } end
    function go.GetGoreDollMaster()
        record("GameObject.GetGoreDollMaster")
        return go.goreDollMaster
    end
    function go.GetDamageSystem() return go.damageSystem end
    function go.AddDamageSystem() go.damageSystem = Mock.newDamageSystem() end
    function go.AddComponent(name)
        record("GameObject.AddComponent")
        if name == "Rigidbody" then
            go.components.Rigidbody = Mock.newRigidbody()
            return go.components.Rigidbody
        end
        if name == "Collider" then
            go.components.Collider = Mock.newCollider()
            return go.components.Collider
        end
        return nil
    end
    function go.Owner() return nil end
    function go.TransferOwnership() end
    function go.AddEventListener() return nil end
    function go.RemoveEventListener() end
    function go.HaveEventListener() return false end
    function go.RPC() end
    function go.Destroy() record("GameObject.Destroy") go.Active = false end
    function go.DestroyLocal() record("GameObject.DestroyLocal") end
    function go.Copy(original)
        record("GameObject.Copy")
        local copy = newGameObject((original.Name or "object") .. " (copy)", {})
        copy.Transform.Position = vector3(
            original.Transform.Position.x, original.Transform.Position.y, original.Transform.Position.z)
        Mock.spawned[#Mock.spawned + 1] = copy
        return copy
    end

    Mock.spawned[#Mock.spawned + 1] = go
    return go
end

Mock.newGameObject = newGameObject
Mock.newTransform = newTransform
Mock.vector3 = vector3

function Mock.newRigidbody()
    local fields = { isKinematic = false, mass = 1, drag = 0 }
    return {
        Name = "Rigidbody",
        GetFields = function() return { "isKinematic", "mass", "drag" } end,
        GetField = function(name) return fields[name] end,
        SetField = function(name, value)
            record("Component.SetField")
            fields[name] = value
        end,
        CallMethod = function() end,
        exported = function() return fields end,
    }
end

function Mock.newCollider()
    return {
        Name = "Collider",
        GetFields = function() return {} end,
        GetField = function() end,
        SetField = function() end,
    }
end

function Mock.newJoint(componentName, breakForce)
    local fields = {
        connectedBody = { name = "linked" },
        breakForce = breakForce or 100,
        breakTorque = breakForce or 100,
        spring = 10,
        damper = 0.5,
    }
    return {
        Name = componentName,
        GetFields = function()
            return { "connectedBody", "breakForce", "breakTorque", "spring", "damper" }
        end,
        GetField = function(name) return fields[name] end,
        SetField = function(name, value)
            record("Component.SetField")
            fields[name] = value
        end,
        CallMethod = function() end,
        exported = function() return fields end,
    }
end

function Mock.newGoreDollMaster()
    local fields = {
        Condition = 1, Dizzyness = 0, Resistance = 1, Paralyzed = false,
        Mute = false, Infected = false, Blood = 100, Team = "citizen",
    }
    return {
        Name = "GoreDollMaster",
        Team = "citizen",
        GetFields = function() return {} end,
        GetField = function() end,
        SetField = function() end,
        Knockout = function() record("GoreDollMaster.Knockout") end,
        WakeUp = function() record("GoreDollMaster.WakeUp") end,
        KnockoutTimed = function() end,
        Choke = function() end,
        DropWeapon = function() end,
        TakeBrainDamage = function() end,
        StopHeartFunctions = function() end,
        SetRandomScale = function() end,
        AssignRandomSkin = function() end,
        TakeDamage = function(limb, damage, bleed, dismember)
            record("GoreDollMaster.TakeDamage")
        end,
        exported = function() return fields end,
    }
end

function Mock.newDamageSystem()
    local health = 100
    return {
        Health = 100,
        MaxHealth = 100,
        CollisionMagnitude = 0,
        TakeDamage = function(damage, bleed, dismember)
            record("DamageSystem.TakeDamage")
            health = health - (damage or 0)
        end,
        CallMethod = function(name, args)
            record("DamageSystem.CallMethod")
            if name == "TakeDamage" then health = health - (args[1] or 0) end
        end,
        readHealth = function() return health end,
    }
end

--------------------------------------------------------------------------------
-- Singletons
--------------------------------------------------------------------------------

Transform = {
    Position = vector3(0, 0, 0),
    LocalPosition = vector3(0, 0, 0),
    LocalScale = vector3(1, 1, 1),
    Rotation = vector3(0, 0, 0),
    LocalRotation = vector3(0, 0, 0),
    Forward = vector3(0, 0, 1),
    Right = vector3(1, 0, 0),
    Up = vector3(0, 1, 0),
    ChildCount = 0,
    New = function() return Mock.newTransform() end,
    GetFromUnity = function(target) return target end,
    GetChild = function(index) return nil end,
    Find = function(name) return nil end,
    SetParent = function() end,
    DetachChildren = function() end,
    GetRoots = function() return {} end,
    IsValid = function() return true end,
}
GameObject = opaque("GameObject", {
    FindByName = function(name)
        record("GameObject.FindByName")
        for _, go in ipairs(Mock.spawned) do
            if go.Name == name then return go end
        end
        return nil
    end,
    FindAllByTag = function(tag)
        record("GameObject.FindAllByTag")
        local out = {}
        for _, go in ipairs(Mock.spawned) do
            if go.Tag == tag then out[#out + 1] = go end
        end
        return out
    end,
    FindAllByComponent = function(componentName)
        record("GameObject.FindAllByComponent")
        local out = {}
        for _, go in ipairs(Mock.spawned) do
            if go.components[componentName] ~= nil then out[#out + 1] = go end
        end
        return out
    end,
    Instantiate = function(path)
        record("GameObject.Instantiate")
        local go = newGameObject(path or "spawned")
        go.spawnPath = path
        return go
    end,
    InstantiateLocal = function(path)
        record("GameObject.InstantiateLocal")
        return newGameObject(path or "spawned-local")
    end,
    InstantiatePermanent = function(path) return newGameObject(path or "spawned-perm") end,
    Create = function(name)
        record("GameObject.Create")
        return newGameObject(name or "created")
    end,
    Copy = function(original)
        record("GameObject.Copy")
        return original.Copy(original)
    end,
    ClearObjects = function()
        record("GameObject.ClearObjects")
        Mock.spawned = {}
    end,
    GetPrefab = function(path) return newGameObject(path) end,
    RegisterModPrefab = function() end,
})

Physic = opaque("Physic", {
    Gravity = vector3(0, -9.81, 0),
    IgnoreCollision = function(coll1, coll2, state)
        record("Physic.IgnoreCollision")
        Mock.lastIgnore = { coll1, coll2, state }
    end,
    Raycast = function(origin, direction, maxDistance, layerMask)
        record("Physic.Raycast")
        return { hit = true, transform = Mock.spawned[1] and Mock.spawned[1].Transform, distance = 5 }
    end,
    RaycastAll = function() return {} end,
    Linecast = function() return { hit = false } end,
    OverlapSphere = function(center, radius, layerMask)
        record("Physic.OverlapSphere")
        return Mock.spawned
    end,
    CheckSphere = function() return false end,
})

EnvironmentMaster = opaque("EnvironmentMaster", {
    Time = 12,
    MinutesPerSecond = 1,
    SetWeather = function(time, cycle, enq, rain, thunder, snow)
        record("EnvironmentMaster.SetWeather")
        Mock.weather = { time = time, cycle = cycle, rain = rain, thunder = thunder, snow = snow }
    end,
    GenerateNavMesh = function() record("EnvironmentMaster.GenerateNavMesh") end,
    GetCurrentScene = function() return "map_legacy" end,
    LoadScene = function(name)
        record("EnvironmentMaster.LoadScene")
        Mock.loadedScene = name
    end,
})

PlayerMaster = opaque("PlayerMaster", {
    Speed = 4,
    Endurance = 100,
    Dexterity = 1,
    Stamina = 100,
    Currency = 0,
    CreatorMode = false,
    Invisible = false,
    InfiniteAmmo = false,
    InfiniteStamina = false,
    NoclipPerms = false,
    IgnoredByAI = false,
    HideUI = false,
    ActionCam = false,
    RenderHands = true,
    RenderLegs = true,
    NoReloading = false,
    SpawnablePath = "",
    RCV2Mode = 0,
    TrirdPersonCameraUp = 2,
    TrirdPersonCameraFollowDistance = 4,
    GetInThirdPerson = function() return true end,
    Ragdoll = function(self, ignoreCooldown) record("PlayerMaster.Ragdoll") end,
    GetUp = function(self) record("PlayerMaster.GetUp") end,
    HealFully = function(self) end,
    Knockdown = function(self, cooldown, velocity) end,
    GetLimbs = function() return {} end,
    Damage = function(self, damage, bleed, limb) end,
    Heal = function(self, amount, limb) end,
    Kill = function(self, thirdPerson) end,
    Emote = function(self, name) record("PlayerMaster.Emote") end,
    EndEmote = function(self) end,
    GiveWeapon = function() end,
    RemoveWeapon = function() end,
    DropWeapon = function() end,
    ClearWeapons = function() end,
    SetScale = function() end,
    Do3rdPerson = function(self, target, emoteSwitch) record("PlayerMaster.Do3rdPerson") end,
    GetUp = function() end,
    IsValid = function() return true end,
})

Player = opaque("Player", {
    GetLocal = function()
        local character = newGameObject("PlayerRoot")
        Mock.playerCharacter = character
        return {
            GetName = function() return "Tester" end,
            GetID = function() return "1" end,
            GetCharacter = function() return character.Transform end,
            IsHost = function() return true end,
            Teleport = function(self, position)
                record("Player.Teleport")
                Mock.teleportTarget = position
                Mock.playerCharacter.Transform.Position = position
            end,
            SendChatMessage = function(self, msg, delay) end,
            ShowSubtitles = function() end,
            GiveWeapon = function() end,
            GiveCash = function() end,
            RemoveCash = function() end,
            IsValid = function() return true end,
        }
    end,
    GetAllPlayers = function() return { Player.GetLocal() } end,
})

Server = opaque("Server", {
    SendChatMessage = function() end,
    SendServerEvent = function() end,
    InMultiplayer = function() return false end,
    SetObjective = function() end,
    SetTimer = function() end,
    SetTitle = function() end,
    SendAnnouncement = function() end,
    AllocateViewID = function() end,
    SendRules = function() record("Server.SendRules") end,
})

Input = opaque("Input", {
    GetKeyDown = function(key)
        record("Input.GetKeyDown")
        Mock.pressedKey = key
        return Mock.currentKey == key
    end,
    GetKeyUp = function(key) return false end,
    GetKey = function(key) return Mock.currentKey == key end,
    GetMouseDown = function() return false end,
    GetMouseUp = function() return false end,
    GetMouse = function() return false end,
    GetScreenRect = function() return Vector2.New(1600, 900) end,
    GetMousePosition = function() return Vector2.New(0, 0) end,
    LockedMouse = function() return false end,
    GetTouchCount = function() return 0 end,
})

GUI = opaque("GUI", {
    NewStyle = function()
        return {
            normalTextColor = Vector4.New(1, 1, 1, 1),
            background = nil,
            alignment = "UpperLeft",
            wordWrap = false,
            fixedWidth = 0,
            fixedHeight = 0,
            stretchWidth = false,
            stretchHeight = false,
            padding = Vector4.New(0, 0, 0, 0),
            margin = Vector4.New(0, 0, 0, 0),
        }
    end,
    SetColor = function(c) Mock.lastColor = c end,
    GetColor = function() return Vector4.New(1, 1, 1, 1) end,
    SetBackgroundColor = function(c) Mock.lastBackground = c end,
    GetBackgroundColor = function() return Vector4.New(0, 0, 0, 1) end,
    SetContentColor = function(c) end,
    GetContentColor = function() return Vector4.New(1, 1, 1, 1) end,
    ResetColors = function() end,
    ButtonRect = function(rect, label, style)
        record("GUI.ButtonRect")
        Mock.lastButton = label
        return false
    end,
    ButtonRectTexture = function() return false end,
    RepeatButtonRect = function() return false end,
    Button = function(label, width, height, style)
        record("GUI.Button")
        Mock.lastButton = label
        return false
    end,
    Box = function(...) Mock.lastBox = (select(1, ...)) end,
    LabelRect = function(rect, text, style)
        record("GUI.LabelRect")
        Mock.lastLabel = text
    end,
    Label = function(text, width, height, style)
        record("GUI.Label")
        Mock.lastLabel = text
    end,
    ToggleRect = function(rect, value, label, style)
        record("GUI.ToggleRect")
        return value
    end,
    Toggle = function(value, label, width, height, style) return value end,
    TextField = function(text, maxLength, width, height, style)
        record("GUI.TextField")
        return text
    end,
    PasswordField = function(text) return text end,
    TextArea = function(text) return text end,
    HorizontalSlider = function(value, left, right, w, h) return value end,
    VerticalSlider = function(value, top, bottom, w, h) return value end,
    SliderRect = function(rect, value, left, right)
        record("GUI.SliderRect")
        return value
    end,
    GetLastRect = function() return Vector4.New(0, 0, 0, 0) end,
    BeginArea = function(rect) record("GUI.BeginArea") end,
    EndArea = function() record("GUI.EndArea") end,
    BeginHorizontal = function() end,
    EndHorizontal = function() end,
    BeginVertical = function() end,
    EndVertical = function() end,
    BeginScrollView = function(scroll, width, height)
        record("GUI.BeginScrollView")
        Mock.lastScroll = { scroll = scroll, width = width, height = height }
        return Vector2.New(0, scroll.y or 0)
    end,
    EndScrollView = function() record("GUI.EndScrollView") end,
    Space = function(pixels) end,
    FlexibleSpace = function() end,
    Separator = function() end,
    DrawTexture = function() end,
    DrawLine = function(startx, endx, color, width)
        record("GUI.DrawLine")
        Mock.lastLine = { startx, endx, color, width }
    end,
})

--------------------------------------------------------------------------------
-- Harness helpers
--------------------------------------------------------------------------------

--- Spawns a prop with a Rigidbody and an optional joint component.
function Mock.spawnProp(name, options)
    options = options or {}
    local go = newGameObject(name, { spawnPath = options.spawnPath or ("assets/" .. name) })
    go.AddComponent("Rigidbody")
    if options.joint then
        local joint = Mock.newJoint(options.joint, options.breakForce)
        go.components[options.joint] = joint
        joint.GameObject = go
    end
    if options.goreDoll then
        go.goreDollMaster = Mock.newGoreDollMaster()
        go.components.GoreDollMaster = go.goreDollMaster
        local child = newGameObject(name .. ".Bone")
        go.Transform.children[#go.Transform.children + 1] = child.Transform
        go.Transform.ChildCount = #go.Transform.children
    end
    if options.damage then go.damageSystem = Mock.newDamageSystem() end
    return go
end

--- @return table the recorded call log
function Mock.callLog() return Mock.calls end

--- Spawns a tether-looking object so rope discovery can be exercised.
function Mock.spawnRope(name, options)
    options = options or {}
    local go = newGameObject(name, { spawnPath = options.spawnPath })
    if options.component then
        go.components[options.component] = {
            Name = options.component,
            GetFields = function() return { "connectedBody", "breakForce" } end,
            GetField = function(n) return nil end,
            SetField = function(n, v)
                record("Component.SetField")
                go.lastSetField = { name = n, value = v }
            end,
        }
    else
        go.components.SpringJoint = Mock.newJoint("SpringJoint", 50)
    end
    go.Transform.Position = options.position or Mock.vector3(0, 3, 0)
    return go
end

function Mock.ClearObjects()
    record("GameObject.ClearObjects")
    Mock.spawned = {}
end

--- @param key string Unity key name
function Mock.pressKey(key)
    Mock.currentKey = key
end

function Mock.releaseKey()
    Mock.currentKey = nil
end

return Mock

