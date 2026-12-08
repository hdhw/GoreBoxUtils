---
--- GoreBoxUtils.Config.Store
---
--- Persistent configuration.
---
--- Storage backends, tried in order:
---   1. `File.GetPlayerPrefsStr / SetPlayerPrefsStr`  (documented, no file writes)
---   2. `File.ExportFile / ImportFile` inside the mod folder (only if the
---      build exposes them and the mod folder is writable)
---
--- The JSON payload is chunked because Unity's PlayerPrefs backend is a
--- registry string on Windows and long values are rejected.
---

local GBUS = GBUS
local Util = GBUS.Util
local Json = GBUS.Json
local Log = GBUS.Log

local Store = {}

Store.chunkSize = 3000
Store.maxChunks = 8
Store.slotKey = "GoreBoxUtils.profile.1"
Store.fileName = "goreboxutils-config.json"

local backend = "none"
local backendReason = "not initialised"

---@return string "playerprefs" | "file"
function Store.backend()
    return backend
end

---@return string
function Store.backendReason()
    return backendReason
end

--- Chooses a backend by probing both APIs once.
---@return boolean ok
function Store.init()
    local file = GBUS.Env.file()
    if file ~= nil then
        local setter = GBUS.Env.field(file, "SetPlayerPrefsStr")
        local getter = GBUS.Env.field(file, "GetPlayerPrefsStr")
        if type(setter) == "function" and type(getter) == "function" then
            backend = "playerprefs"
            backendReason = "PlayerPrefs"
            return true
        end
        local exporter = GBUS.Env.field(file, "ExportFile")
        local importer = GBUS.Env.field(file, "ImportFile")
        if type(exporter) == "function" and type(importer) == "function" then
            local modRoot = GBUS.Env.call(file, "GetModRoot")
            if type(modRoot) == "string" and modRoot ~= "" then
                backend = "file"
                backendReason = "mod folder (" .. tostring(modRoot) .. ")"
                return true
            end
            backendReason = "File API present but GetModRoot returned nothing"
            return false
        end
        backendReason = "File API present but no persistence functions found"
        return false
    end
    backendReason = "File API unavailable in this build"
    return false
end

---@param prefix string
---@param value string
---@return boolean
local function writePref(prefix, value)
    local file = GBUS.Env.file()
    if file == nil then return false end
    local ok = pcall(function() file.SetPlayerPrefsStr(prefix, value) end)
    return ok
end

---@param prefix string
---@return string|nil
local function readPref(prefix)
    local file = GBUS.Env.file()
    if file == nil then return nil end
    local ok, value = pcall(function() return file.GetPlayerPrefsStr(prefix, "") end)
    if ok and type(value) == "string" then return value end
    return nil
end

---@param key string
---@param payload string
---@return boolean ok
function Store.write(key, payload)
    if type(payload) ~= "string" then return false end
    if backend == "playerprefs" then
        local count = math.ceil(#payload / Store.chunkSize)
        if count == 0 then count = 1 end
        if count > Store.maxChunks then
            Log.warn("config payload too large (%d bytes) - not persisted", #payload)
            return false
        end
        for i = 1, count do
            local part = payload:sub((i - 1) * Store.chunkSize + 1, i * Store.chunkSize)
            if not writePref(key .. "." .. i, part) then return false end
        end
        writePref(key .. ".count", tostring(count))
        return true
    end
    if backend == "file" then
        local file = GBUS.Env.file()
        local ok, root = pcall(function() return file.GetModRoot() end)
        if not ok or type(root) ~= "string" then return false end
        local path = root .. "/" .. Store.fileName
        pcall(function() file.ExportFile(path, payload) end)
        local readBack = Store.read(key)
        return readBack == payload
    end
    return false
end

---@param key string
---@return string|nil
function Store.read(key)
    if backend == "playerprefs" then
        local rawCount = readPref(key .. ".count")
        local count = tonumber(rawCount)
        if count == nil or count < 1 then
            -- Legacy / un-chunked value.
            local single = readPref(key)
            if type(single) == "string" and single ~= "" then return single end
            return nil
        end
        local parts = {}
        for i = 1, count do
            local part = readPref(key .. "." .. i)
            if part == nil then return nil end
            parts[i] = part
        end
        local joined = table.concat(parts)
        if joined == "" then return nil end
        return joined
    end
    if backend == "file" then
        local file = GBUS.Env.file()
        local ok, root = pcall(function() return file.GetModRoot() end)
        if not ok or type(root) ~= "string" then return nil end
        local path = root .. "/" .. Store.fileName
        local okRead, content = pcall(function() return file.ImportFile(path) end)
        if okRead and type(content) == "string" and content ~= "" then return content end
        return nil
    end
    return nil
end

--- Saves the settings table plus bookkeeping metadata.
---@param data table
---@return boolean ok
function Store.save(data)
    local envelope = {
        schema = 1,
        mod = "GoreBoxUtils",
        version = "1.0.0",
        saved = nil,
        settings = data or {},
    }
    local payload = Json.encode(envelope, false)
    return Store.write(Store.slotKey, payload)
end

---@return table|nil settings
---@return string|nil error
function Store.load()
    local payload = Store.read(Store.slotKey)
    if payload == nil then return nil, nil end
    local decoded, err = Json.decode(payload)
    if err ~= nil then
        Log.warn("stored config is corrupt (%s) - using defaults", err)
        return nil, err
    end
    if type(decoded) ~= "table" or type(decoded.settings) ~= "table" then
        return nil, "unexpected config shape"
    end
    return decoded.settings, nil
end

--- Export a config as a portable string (for the "copy config" button).
---@param data table
---@return string
function Store.export(data)
    return Json.encode({ schema = 1, mod = "GoreBoxUtils", settings = data }, true)
end

--- Import a config from a portable string.
---@param text string
---@return table|nil data
---@return string|nil error
function Store.import(text)
    local decoded, err = Json.decode(text)
    if err ~= nil then return nil, err end
    if type(decoded) ~= "table" then return nil, "not an object" end
    if type(decoded.settings) ~= "table" then
        if Util.isEmpty(decoded) then return nil, "no settings found" end
        return decoded, nil
    end
    return decoded.settings, nil
end

return Store