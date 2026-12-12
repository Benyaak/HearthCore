local ADDON_NAME = ...

local function GetAddonVersion()
    local version
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
    elseif GetAddOnMetadata then
        version = GetAddOnMetadata(ADDON_NAME, "Version")
    end
    if not version or version == "" or string.sub(version, 1, 1) == "@" then
        return "0.1.0-dev"
    end
    return version
end

HearthCore = {
    name = ADDON_NAME or "HearthCore",
    version = GetAddonVersion(),
    prefix = "|cffE87A30HearthCore|r",
    debugMode = false,
}

function HearthCore:Print(...)
    local count = select("#", ...)
    local parts = {}
    for i = 1, count do
        parts[i] = tostring(select(i, ...))
    end
    local msg = table.concat(parts, " ")
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(self.prefix .. ": " .. msg)
    else
        print(self.prefix .. ":", msg)
    end
end

function HearthCore:Debug(...)
    if not self.debugMode then
        return
    end
    local count = select("#", ...)
    local parts = {}
    for i = 1, count do
        parts[i] = tostring(select(i, ...))
    end
    self:Print("|cff999999[Debug]|r " .. table.concat(parts, " "))
end

function HearthCore:DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in pairs(value) do
        copy[self:DeepCopy(k)] = self:DeepCopy(v)
    end
    return copy
end

function HearthCore:ApplyDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    if type(defaults) ~= "table" then
        return target
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            self:ApplyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

function HearthCore:SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return false, "not a function"
    end
    local ok, result = pcall(fn, ...)
    if not ok then
        self:Print("|cffff4444Error:|r", tostring(result))
    end
    return ok, result
end

function HearthCore:SplitList(str)
    local items = {}
    if type(str) ~= "string" or str == "" then
        return items
    end
    for token in string.gmatch(str, "[^,\r\n]+") do
        local trimmed = strtrim(token)
        if trimmed ~= "" then
            tinsert(items, trimmed)
        end
    end
    return items
end

function HearthCore:IsAccessibleValue(value)
    if canaccessvalue and not canaccessvalue(value) then
        return false
    end
    if issecretvalue and issecretvalue(value) then
        return false
    end
    return true
end

function HearthCore:IsAccessibleString(value)
    return self:IsAccessibleValue(value) and type(value) == "string"
end

function HearthCore:AddMessageEventFilter(event, filter)
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        return ChatFrameUtil.AddMessageEventFilter(event, filter)
    end
    if ChatFrame_AddMessageEventFilter then
        return ChatFrame_AddMessageEventFilter(event, filter)
    end
end

function HearthCore:RemoveMessageEventFilter(event, filter)
    if ChatFrameUtil and ChatFrameUtil.RemoveMessageEventFilter then
        return ChatFrameUtil.RemoveMessageEventFilter(event, filter)
    end
    if ChatFrame_RemoveMessageEventFilter then
        return ChatFrame_RemoveMessageEventFilter(event, filter)
    end
end
