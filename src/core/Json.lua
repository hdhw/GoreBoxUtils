---
--- GoreBoxUtils.Core.Json
--- Pure-Lua JSON encoder + decoder.
---
--- Why not use the game's `json` module?
---   The documented surface (`json.parse`, `json.serialize`) is version
---   dependent, and a missing module must never take the config system down.
---   This implementation is self-contained, allocation-light and fully covered
---   by the unit tests in tests/.
---

local Json = {}

local indentWidth = 2

---@return string
local function escapeString(s)
    local out = { '"' }
    for i = 1, #s do
        local c = s:sub(i, i)
        local b = s:byte(i)
        if c == '"' then out[#out + 1] = '\\"'
        elseif c == "\\" then out[#out + 1] = "\\\\"
        elseif c == "\b" then out[#out + 1] = "\\b"
        elseif c == "\f" then out[#out + 1] = "\\f"
        elseif c == "\n" then out[#out + 1] = "\\n"
        elseif c == "\r" then out[#out + 1] = "\\r"
        elseif c == "\t" then out[#out + 1] = "\\t"
        elseif b < 32 then
            out[#out + 1] = string.format("\\u%04x", b)
        else
            out[#out + 1] = c
        end
    end
    out[#out + 1] = '"'
    return table.concat(out)
end

--- Encodes NaN/Inf as `null` because JSON has no representation for them.
local function encodeNumber(n)
    if n ~= n then return "null" end
    if n == math.huge or n == -math.huge then return "null" end
    if math.floor(n) == n and math.abs(n) < 1e15 then
        return string.format("%d", n)
    end
    return string.format("%.10g", n)
end

---@param value any
---@param depth integer
---@param pretty boolean
---@return string
local function encodeValue(value, depth, pretty)
    local t = type(value)
    if value == nil then return "null" end
    if t == "boolean" then return value and "true" or "false" end
    if t == "number" then return encodeNumber(value) end
    if t == "string" then return escapeString(value) end
    if t ~= "table" then return "null" end

    local isArray = true
    local count = 0
    for k in pairs(value) do
        count = count + 1
        if type(k) ~= "number" or k < 1 or k > 1000000 or math.floor(k) ~= k then
            isArray = false
            break
        end
    end
    if isArray and count ~= #value then isArray = false end

    local parts = {}
    if isArray then
        if #value == 0 then return "[]" end
        for i = 1, #value do
            parts[i] = encodeValue(value[i], depth + 1, pretty)
        end
    else
        local keys = {}
        for k in pairs(value) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        if #keys == 0 then return "{}" end
        for i = 1, #keys do
            local k = keys[i]
            parts[i] = escapeString(k) .. ":" .. encodeValue(value[k], depth + 1, pretty)
        end
    end

    if not pretty then
        if isArray then
            return "[" .. table.concat(parts, ",") .. "]"
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    local pad = string.rep(" ", (depth + 1) * indentWidth)
    local closePad = string.rep(" ", depth * indentWidth)
    if isArray then
        return "[\n" .. pad .. table.concat(parts, ",\n" .. pad) .. "\n" .. closePad .. "]"
    end
    return "{\n" .. pad .. table.concat(parts, ",\n" .. pad) .. "\n" .. closePad .. "}"
end

---@param data table
---@param pretty boolean
---@return string
function Json.encode(data, pretty)
    return encodeValue(data, 0, pretty == true)
end

------------------------------- decoder -------------------------------

local Decoder = {}
Decoder.__index = Decoder

function Decoder.new(s)
    return setmetatable({ s = s, i = 1, n = #s }, Decoder)
end

function Decoder:error(msg)
    error(msg .. " at byte " .. tostring(self.i), 0)
end

function Decoder:skipWhitespace()
    while self.i <= self.n do
        local c = self.s:sub(self.i, self.i)
        if c == " " or c == "\t" or c == "\n" or c == "\r" then
            self.i = self.i + 1
        else
            break
        end
    end
end

function Decoder:peek()
    if self.i > self.n then return nil end
    return self.s:sub(self.i, self.i)
end

function Decoder:expect(c)
    if self:peek() ~= c then self:error("expected '" .. c .. "'") end
    self.i = self.i + 1
end

function Decoder:parseValue()
    self:skipWhitespace()
    local c = self:peek()
    if c == nil then self:error("unexpected end of input") end
    if c == "{" then return self:parseObject() end
    if c == "[" then return self:parseArray() end
    if c == '"' then return self:parseString() end
    if c == "t" then
        self:literal("true")
        return true
    end
    if c == "f" then
        self:literal("false")
        return false
    end
    if c == "n" then
        self:literal("null")
        return nil
    end
    return self:parseNumber()
end

function Decoder:literal(word)
    if self.s:sub(self.i, self.i + #word - 1) ~= word then
        self:error("invalid literal")
    end
    self.i = self.i + #word
end

function Decoder:parseString()
    self:expect('"')
    local out = {}
    while true do
        local c = self:peek()
        if c == nil then self:error("unterminated string") end
        if c == '"' then
            self.i = self.i + 1
            break
        elseif c == "\\" then
            self.i = self.i + 1
            local e = self:peek()
            if e == nil then self:error("unterminated escape") end
            if e == '"' then out[#out + 1] = '"'
            elseif e == "\\" then out[#out + 1] = "\\"
            elseif e == "/" then out[#out + 1] = "/"
            elseif e == "b" then out[#out + 1] = "\b"
            elseif e == "f" then out[#out + 1] = "\f"
            elseif e == "n" then out[#out + 1] = "\n"
            elseif e == "r" then out[#out + 1] = "\r"
            elseif e == "t" then out[#out + 1] = "\t"
            elseif e == "u" then
                -- Config data produced by this mod is ASCII; non-ASCII escapes
                -- are accepted but normalised to '?'. Never fatal.
                local hex = self.s:sub(self.i + 1, self.i + 4)
                local code = tonumber(hex, 16)
                if not code then self:error("invalid \\u escape") end
                self.i = self.i + 5
                if code >= 0xD800 and code <= 0xDBFF then
                    if self.s:sub(self.i, self.i + 1) == "\\u" then
                        self.i = self.i + 6
                    end
                    out[#out + 1] = "?"
                elseif code < 128 then
                    out[#out + 1] = string.char(code)
                else
                    out[#out + 1] = "?"
                end
            else
                self:error("invalid escape \\" .. tostring(e))
            end
            self.i = self.i + 1
        else
            out[#out + 1] = c
            self.i = self.i + 1
        end
    end
    return table.concat(out)
end

function Decoder:parseNumber()
    local start = self.i
    if self:peek() == "-" then self.i = self.i + 1 end
    while self.i <= self.n do
        local c = self.s:sub(self.i, self.i)
        if c:match("[%d%.eE%+%-]") then
            self.i = self.i + 1
        else
            break
        end
    end
    local lit = self.s:sub(start, self.i - 1)
    local n = tonumber(lit)
    if not n then self:error("invalid number '" .. lit .. "'") end
    return n
end

function Decoder:parseArray()
    self:expect("[")
    local out = {}
    self:skipWhitespace()
    if self:peek() == "]" then
        self.i = self.i + 1
        return out
    end
    while true do
        out[#out + 1] = self:parseValue()
        self:skipWhitespace()
        local c = self:peek()
        if c == "," then
            self.i = self.i + 1
        elseif c == "]" then
            self.i = self.i + 1
            break
        else
            self:error("expected ',' or ']'")
        end
    end
    return out
end

function Decoder:parseObject()
    self:expect("{")
    local out = {}
    self:skipWhitespace()
    if self:peek() == "}" then
        self.i = self.i + 1
        return out
    end
    while true do
        self:skipWhitespace()
        if self:peek() ~= '"' then self:error("expected object key") end
        local key = self:parseString()
        self:skipWhitespace()
        self:expect(":")
        out[key] = self:parseValue()
        self:skipWhitespace()
        local c = self:peek()
        if c == "," then
            self.i = self.i + 1
        elseif c == "}" then
            self.i = self.i + 1
            break
        else
            self:error("expected ',' or '}'")
        end
    end
    return out
end

---@param s string
---@return table|nil decoded value, or nil on failure
---@return string|nil error message
function Json.decode(s)
    if type(s) ~= "string" then return nil, "input is not a string" end
    local ok, result = pcall(function()
        local d = Decoder.new(s)
        local v = d:parseValue()
        d:skipWhitespace()
        if d.i <= d.n then d:error("trailing data") end
        return v
    end)
    if ok then return result, nil end
    return nil, tostring(result)
end

---@param s string
---@return boolean
function Json.isValid(s)
    local v, err = Json.decode(s)
    if err then return false end
    return v ~= nil
end

return Json