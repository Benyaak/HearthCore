local _, ns = ...

local Codec = {}
ns.Codec = Codec

local ARRAY_MT = { __hearthcore_array = true }
local MAX_DEPTH = 32

local ESCAPE_MAP = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_TABLE = {}
for i = 1, #B64_CHARS do
    B64_TABLE[i - 1] = string.sub(B64_CHARS, i, i)
end

function Codec.Array(tbl)
    return setmetatable(tbl or {}, ARRAY_MT)
end

local function EscapeString(str)
    local escaped = string.gsub(str, '[%z\1-\31\\"]', function(ch)
        return ESCAPE_MAP[ch] or string.format("\\u%04x", string.byte(ch))
    end)
    return '"' .. escaped .. '"'
end

local function IsArray(tbl)
    if getmetatable(tbl) == ARRAY_MT then
        return true
    end
    local count = 0
    local maxIdx = 0
    for k in pairs(tbl) do
        if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
            return false
        end
        count = count + 1
        if k > maxIdx then
            maxIdx = k
        end
    end
    return count > 0 and count == maxIdx
end

local function EncodeValue(value, buf, depth)
    local valueType = type(value)
    if value == nil then
        tinsert(buf, "null")
    elseif valueType == "boolean" then
        tinsert(buf, value and "true" or "false")
    elseif valueType == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            tinsert(buf, "null")
        elseif math.floor(value) == value and math.abs(value) < 1e14 then
            tinsert(buf, string.format("%.0f", value))
        else
            tinsert(buf, string.format("%.14g", value))
        end
    elseif valueType == "string" then
        tinsert(buf, EscapeString(value))
    elseif valueType == "table" then
        if depth >= MAX_DEPTH then
            tinsert(buf, "null")
            return
        end
        if IsArray(value) then
            tinsert(buf, "[")
            local len = #value
            for i = 1, len do
                if i > 1 then
                    tinsert(buf, ",")
                end
                EncodeValue(value[i], buf, depth + 1)
            end
            tinsert(buf, "]")
        else
            local keys = {}
            for k, v in pairs(value) do
                if v ~= nil and (type(k) == "string" or type(k) == "number") then
                    tinsert(keys, k)
                end
            end
            table.sort(keys, function(a, b)
                return tostring(a) < tostring(b)
            end)
            tinsert(buf, "{")
            for i = 1, #keys do
                if i > 1 then
                    tinsert(buf, ",")
                end
                local k = keys[i]
                tinsert(buf, EscapeString(tostring(k)))
                tinsert(buf, ":")
                EncodeValue(value[k], buf, depth + 1)
            end
            tinsert(buf, "}")
        end
    else
        tinsert(buf, "null")
    end
end

function Codec:EncodeJSON(value)
    local buf = {}
    EncodeValue(value, buf, 0)
    return table.concat(buf)
end

function Codec:EncodeBase64(data)
    if type(data) ~= "string" or data == "" then
        return ""
    end
    local len = #data
    local out, blocks = {}, {}
    local idx = 1
    while idx <= len do
        local b1, b2, b3 = string.byte(data, idx, idx + 2)
        local n = b1 * 65536 + (b2 or 0) * 256 + (b3 or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64

        tinsert(out, B64_TABLE[c1])
        tinsert(out, B64_TABLE[c2])
        if b2 then
            tinsert(out, B64_TABLE[c3])
        else
            tinsert(out, "=")
        end
        if b3 then
            tinsert(out, B64_TABLE[c4])
        else
            tinsert(out, "=")
        end
        if #out == 4096 then
            blocks[#blocks + 1] = table.concat(out)
            wipe(out)
        end
        idx = idx + 3
    end
    blocks[#blocks + 1] = table.concat(out)
    return table.concat(blocks)
end

function Codec:BuildExportString(payload, rawJson)
    local json = self:EncodeJSON(payload)
    if rawJson then
        return json, #json
    end
    local encoded = "HC1:" .. self:EncodeBase64(json)
    return encoded, #encoded
end
