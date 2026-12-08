---
--- GoreBoxUtils.Objects.Collections
--- Named, ordered stores of object spawn descriptions.
---
--- A saved object is the portable part of a spawn:
---   spawnPath (from `GameObject.GetSpawnPath`) + position + rotation + scale.
--- That is exactly what `GameObject.Instantiate(path)` needs to rebuild it.
---

local GBUS = GBUS
local Util = GBUS.Util
local Json = GBUS.Json

local Collections = {}

--- name -> { name = string, items = { ... } }
Collections.data = {}

---@param name string
---@param items table
---@return boolean
function Collections.create(name, items)
    if not Util.isText(name) then return false end
    if type(items) ~= "table" then return false end
    Collections.data[name] = { name = name, items = items }
    return true
end

---@param name string
---@param item table
function Collections.append(name, item)
    local collection = Collections.data[name]
    if not collection then Collections.create(name, {}) end
    collection = Collections.data[name]
    if type(item) ~= "table" then return false end
    collection.items[#collection.items + 1] = item
    return true
end

---@param name string
---@return table|nil
function Collections.get(name)
    return Collections.data[name]
end

---@return table sorted names
function Collections.names()
    return Util.sortedKeys(Collections.data)
end

---@param name string
---@return integer item count
function Collections.size(name)
    local collection = Collections.data[name]
    return collection and #collection.items or 0
end

function Collections.clear()
    Collections.data = {}
end

--- Serialises every collection (used for save / export).
---@return string
function Collections.encode()
    return Json.encode({ schema = 1, collections = Collections.data }, true)
end

---@param text string
---@return boolean ok, string|nil error
function Collections.decode(text)
    local decoded, err = Json.decode(text)
    if err ~= nil then return false, err end
    if type(decoded) ~= "table" or type(decoded.collections) ~= "table" then
        return false, "not a GoreBoxUtils collection file"
    end
    Collections.data = {}
    for name, collection in pairs(decoded.collections) do
        if type(collection) == "table" and type(collection.items) == "table" then
            Collections.data[name] = { name = name, items = collection.items }
        end
    end
    return true, nil
end

return Collections