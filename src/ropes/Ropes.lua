---
--- GoreBoxUtils.Ropes.Ropes
--- The single most requested feature in the community, implemented honestly.
---
--- Requests this module answers (Steam General Discussions, verbatim):
---   * "Rope physics" — "they should add it so when you have a sharp melee and
---     hit or a gun and shoot a rope it brakes"  (cmetris12, 1 upvote)
---   * "I agree, i can't remove ropes when i attach some to a goredoll, meaning
---     i have to delete it to even remove them."  (Cup, upvoted reply)
---   * "How do i remove rope from npcs? And pls add handcuffs"  (Smith, 1 upvote)
---   * "how to remove a rope from gordoll"  (James Sunderland, x3 duplicates)
---
--- What this module can do with the documented API:
---   1. discover rope / wire / tether objects at runtime (name patterns and
---      joint components, both user-editable),
---   2. sever them: clear the link field when the build exposes one, otherwise
---      remove the object,
---   3. cut on weapon hit (the `OnWeaponHit` hook - so a gunshot, knife swing
---      or blast that lands on a rope severs it),
---   4. cut on a hotkey while the RCV2 / any tool is in hand,
---   5. cut everything within a radius, and cut only the ropes tied to a doll.
---
--- It cannot create ropes: there is no documented spawn path for them, so no
--- "spawn rope" button exists. The module reports what it discovered instead.
---

local GBUS = GBUS
local Util = GBUS.Util
local Log = GBUS.Log
local Env = GBUS.Env
local Target = GBUS.Target
local JointBridge = GBUS.JointBridge

local Ropes = {}

Ropes.requires = {
    cut = { "GameObject.Destroy" },
    joints = { "GameObject.FindAllByComponent", "Component.SetField" },
    ray = { "Physic.Raycast", "Transform.Forward" },
    key = { "Input.GetKeyDown" },
    dolls = { "GameObject.GetGoreDollMaster" },
}

-- Extra rope-ish component names beyond the joint candidates.
Ropes.componentCandidates = {
    "Rope", "RopeRenderer", "RopeController", "Tether", "Cable", "Wire",
    "WireController", "Chain", "LineRenderer",
}

Ropes.state = {
    discovered = {},      -- { go, name, source, component }
    lastScan = 0,
    cuts = 0,
    lastCutAt = 0,
    lastCutName = nil,
    hookFired = 0,        -- how many times OnWeaponHit actually fired
    nearMisses = 0,
    note = nil,
}

--- Splits the user's comma / semicolon separated pattern list.
---@return table
function Ropes.patterns()
    local out = {}
    local raw = GBUS.Settings.get("ropes.patterns") or "rope,wire,tether,cable,chain"
    for _, entry in ipairs(Util.split(raw, ",")) do
        local trimmed = Util.trim(entry)
        if trimmed ~= "" then out[#out + 1] = Util.upper(trimmed) end
    end
    return out
end

---@param name string
---@return boolean
function Ropes.matchesName(name)
    if not Util.isText(name) then return false end
    local upper = Util.upper(name)
    for _, pattern in ipairs(Ropes.patterns()) do
        if upper:find(pattern, 1, true) then return true end
    end
    return false
end

--- Every GameObject this build exposes that looks like a tether.
--- Combines name matching with component matching, and reports which method
--- found each object so the UI can explain itself.
---@param force boolean
---@return table array of { go, name, source, component }
function Ropes.scan(force)
    local now = GBUS.Time and GBUS.Time.realtime() or 0
    if not force and (now - Ropes.state.lastScan) < 2 then
        return Ropes.state.discovered
    end
    Ropes.state.lastScan = now

    local found = {}
    local seen = {}

    local function add(go, source, component)
        if go == nil or seen[go] then return end
        -- Objects the game has destroyed must not linger in the list.
        if not Target.isValid(go) then return end
        seen[go] = true
        found[#found + 1] = {
            go = go,
            name = Target.describe(go),
            source = source,
            component = component,
        }
    end

    -- 1) component-based discovery
    for _, name in ipairs(Ropes.componentCandidates) do
        local objects = Target.byComponent(name)
        for _, go in ipairs(objects) do
            add(go, "component:" .. name, name)
        end
    end
    for _, name in ipairs(JointBridge.candidates) do
        local objects = Target.byComponent(name)
        for _, go in ipairs(objects) do
            add(go, "joint:" .. name, name)
        end
    end

    -- 2) name-based discovery across everything the registry can list
    local objects = Target.spawnedObjects(function(go)
        return Ropes.matchesName(Env.field(go, "Name"))
            or Ropes.matchesName(Env.call(go, "GetSpawnPath"))
    end)
    for _, go in ipairs(objects) do
        add(go, "name", nil)
    end

    Ropes.state.discovered = found
    return found
end

---@return number how many tether-like objects were found
function Ropes.count()
    return #Ropes.scan(false)
end

---@return table distinct component names actually present
function Ropes.components()
    local set = {}
    for _, entry in ipairs(Ropes.state.discovered) do
        if entry.component then set[entry.component] = true end
    end
    local out = {}
    for name in pairs(set) do out[#out + 1] = name end
    table.sort(out)
    return out
end

--- Severs a tether. Tries the link field first (keeps the object, drops the
--- connection) and falls back to destroying the object.
---@param entry table from Ropes.scan
---@param mode string "link" | "destroy" | "both"
---@return boolean ok, string how
function Ropes.sever(entry, mode)
    if entry == nil or entry.go == nil then return false, "nothing to cut" end
    mode = mode or GBUS.Settings.get("ropes.cutMode") or "both"
    local go = entry.go
    local done, how = false, nil

    local function tryLink()
        local componentName = entry.component
        if not Util.isText(componentName) then return false end
        local ok, component = pcall(function() return go.GetComponent(componentName) end)
        if not ok or component == nil then return false end
        for _, field in ipairs(JointBridge.linkFields) do
            local setter = Env.field(component, "SetField")
            if type(setter) == "function" then
                local okWrite = pcall(setter, field, nil)
                if okWrite then return true end
            else
                local okField = GBUS.Env.setField(component, field, nil)
                if okField then return true end
            end
        end
        return false
    end

    if mode ~= "destroy" then
        local ok = tryLink()
        if ok then done, how = true, "link cleared" end
    end
    if not done or mode == "both" or mode == "destroy" then
        pcall(function() go.Destroy() end)
        if mode == "destroy" or mode == "both" then
            done, how = true, how or "object destroyed"
            if mode == "both" then how = "link cleared + object destroyed" end
        end
    end

    if done then
        Ropes.state.cuts = Ropes.state.cuts + 1
        Ropes.state.lastCutName = entry.name
        Ropes.state.lastCutAt = GBUS.Time and GBUS.Time.realtime() or 0
    end
    return done, how or "cut failed"
end

--- Distance from a point to the ray (used for crosshair-aimed cuts).
---@param origin Vector3
---@param forward Vector3
---@param point Vector3
---@return number distance, number along
local function pointRayDistance(origin, forward, point)
    local ox = Env.axis(origin, "x", 0)
    local oy = Env.axis(origin, "y", 0)
    local oz = Env.axis(origin, "z", 0)
    local fx = Env.axis(forward, "x", 0)
    local fy = Env.axis(forward, "y", 0)
    local fz = Env.axis(forward, "z", 0)
    local length = math.sqrt(fx * fx + fy * fy + fz * fz)
    if length <= 0 then return math.huge, 0 end
    fx, fy, fz = fx / length, fy / length, fz / length
    local px = Env.axis(point, "x", 0) - ox
    local py = Env.axis(point, "y", 0) - oy
    local pz = Env.axis(point, "z", 0) - oz
    local along = px * fx + py * fy + pz * fz
    if along <= 0 then return math.huge, along end
    local dx = px - fx * along
    local dy = py - fy * along
    local dz = pz - fz * along
    return math.sqrt(dx * dx + dy * dy + dz * dz), along
end

---@return number|nil, number|nil player position and look direction
function Ropes.aim()
    local character = Target.playerTransform()
    if character == nil then return nil, nil end
    return Env.field(character, "Position"), Env.field(character, "Forward")
end

--- Cuts the tether closest to the player's crosshair.
---@return integer cut count
function Ropes.cutAtCrosshair()
    local origin, forward = Ropes.aim()
    if origin == nil or forward == nil then return 0 end
    local maxDistance = GBUS.Settings.get("ropes.cutRange")
    local best, bestScore = nil, nil
    for _, entry in ipairs(Ropes.scan(false)) do
        local transform = Env.field(entry.go, "Transform")
        local position = transform and Env.field(transform, "Position")
        if position ~= nil then
            local distance, along = pointRayDistance(origin, forward, position)
            if along >= 0 and (bestScore == nil or distance < bestScore)
                and (maxDistance == nil or along <= maxDistance) then
                best, bestScore = entry, distance
            end
        end
    end
    if best == nil then return 0 end
    local ok = Ropes.sever(best)
    return ok and 1 or 0
end

--- Cuts every tether within `radius` of a point.
---@param point Vector3
---@param radius number
---@return integer cut count
function Ropes.cutNear(point, radius)
    if point == nil then return 0 end
    radius = Util.num(radius, GBUS.Settings.get("ropes.cutRadius"))
    local cut = 0
    for _, entry in ipairs(Ropes.scan(false)) do
        local transform = Env.field(entry.go, "Transform")
        local position = transform and Env.field(transform, "Position")
        if position ~= nil then
            local dx = Env.axis(position, "x", 0) - Env.axis(point, "x", 0)
            local dy = Env.axis(position, "y", 0) - Env.axis(point, "y", 0)
            local dz = Env.axis(position, "z", 0) - Env.axis(point, "z", 0)
            if math.sqrt(dx * dx + dy * dy + dz * dz) <= radius then
                if Ropes.sever(entry) then cut = cut + 1 end
            end
        end
    end
    return cut
end

--- Cuts every tether tied to the given GoreDoll.
---@param go GameObject
---@return integer cut count
function Ropes.cutOnDoll(go)
    if go == nil then return 0 end
    local master = nil
    pcall(function() master = go.GetGoreDollMaster() end)
    if master == nil then return 0 end
    local transform = Env.field(go, "Transform")
    local anchor = transform and Env.field(transform, "Position")
    if anchor == nil then return 0 end
    return Ropes.cutNear(anchor, GBUS.Settings.get("ropes.dollRadius"))
end

--- Handler for the documented `OnWeaponHit(hitPos, target)` hook.
---@param hitPos Vector3
---@param target any
---@return integer cut count
function Ropes.onWeaponHit(hitPos, target)
    Ropes.state.hookFired = Ropes.state.hookFired + 1
    if not GBUS.Settings.get("ropes.gunCut") then return 0 end

    local now = GBUS.Time and GBUS.Time.realtime() or 0
    if (now - Ropes.state.lastCutAt) < 0.05 then return 0 end -- rate limit

    -- Direct hit on the tether itself.
    if target ~= nil and Target.isValid(target) then
        if Ropes.matchesName(Env.field(target, "Name")) then
            local entry = nil
            for _, candidate in ipairs(Ropes.scan(false)) do
                if candidate.go == target then entry = candidate break end
            end
            if entry == nil then
                entry = { go = target, name = Target.describe(target), source = "weapon hit" }
            end
            local ok = Ropes.sever(entry)
            if ok then return 1 end
        end
    end

    -- Near miss: the shot passed close enough to slice through.
    if hitPos ~= nil then
        local proximity = GBUS.Settings.get("ropes.proximity")
        if proximity > 0 then
            local cut = Ropes.cutNear(hitPos, proximity)
            if cut > 0 then return cut end
            Ropes.state.nearMisses = Ropes.state.nearMisses + 1
        end
    end
    return 0
end

--- Called from the module tick for the hotkey.
function Ropes.handleInput()
    if not GBUS.Capabilities.has("Input.GetKeyDown") then return end
    local key = GBUS.Settings.get("ropes.cutKey") or "C"
    local ok, pressed = GBUS.Env.callApi("Input", "GetKeyDown", key)
    if ok and pressed == true then
        local cut = Ropes.cutAtCrosshair()
        if cut > 0 then
            Log.debug("cut %d tether(s)", cut)
        end
    end
end

function Ropes.init()
    Ropes.scan(true)
    GBUS.Events.on("hook:weaponHit", function(hitPos, target)
        Ropes.onWeaponHit(hitPos, target)
    end)
    GBUS.Events.on("hook:rc2Spawn", function(objTransform)
        -- A spawn by the RCV2 invalidates the discovery cache: the tether set
        -- may have just changed under us.
        Ropes.state.lastScan = Ropes.state.lastScan - 10
    end)
    Log.debug("ropes: initial scan found %d candidate object(s)", #Ropes.state.discovered)
end

function Ropes.onSceneChanged()
    Ropes.state.discovered = {}
    Ropes.state.lastScan = 0
    Ropes.scan(true)
end

function Ropes.tick()
    Ropes.handleInput()
    if GBUS.Settings.get("ropes.track") then
        Ropes.scan(false)
    end
end

function Ropes.dispose()
    Ropes.state.discovered = {}
end

return Ropes