local _, ns = ...

local Links = {}
ns.Links = Links

local filterActive = false
local itemRefHooked = false

local CHAT_EVENTS = {
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_SAY",
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_YELL",
}

local function FormatUrlToken(prefix, url)
    -- Strip common trailing sentence punctuation that is rarely part of the URL
    local body, trailing = string.match(url, "^(.-)([%.,%?!;:]+)$")
    if body and body ~= "" then
        url = body
        trailing = trailing or ""
    else
        trailing = ""
    end
    return string.format("%s|cff4da6ff|Haddon:HearthCoreURL:%s|h[%s]|h|r%s", prefix, url, url, trailing)
end

local function UrlMessageFilter(_, _, msg, ...)
    local mod = ns.module
    if not mod or not mod.enabled or not mod.db or not mod.db.clickableUrls then
        return false
    end
    if not HearthCore:IsAccessibleString(msg) then
        return false
    end
    if not string.find(msg, "http", 1, true) and not string.find(msg, "www.", 1, true) then
        return false
    end

    -- Preserve existing WoW hyperlinks so we never corrupt item/spell/achievement links
    local savedLinks = {}
    local masked = string.gsub(msg, "(|H.-|h.-|h)", function(link)
        tinsert(savedLinks, link)
        return "\001HC" .. tostring(#savedLinks) .. "\002"
    end)

    local urlChars = "[%w%%%-%._~:/%?#@!%$&'%(%)%*%+,;=]+"
    -- Prepend a space so Lua patterns can uniformly match start-of-string and delimiters
    masked = " " .. masked
    masked = string.gsub(masked, "([%s%(%[%{])(https?://" .. urlChars .. ")", function(prefix, url)
        local formatted = FormatUrlToken(prefix, url)
        tinsert(savedLinks, formatted)
        return "\001HC" .. tostring(#savedLinks) .. "\002"
    end)
    masked = string.gsub(masked, "([%s%(%[%{])(www%." .. urlChars .. ")", FormatUrlToken)
    masked = string.sub(masked, 2)

    if #savedLinks > 0 then
        masked = string.gsub(masked, "\001HC(%d+)\002", function(idx)
            return savedLinks[tonumber(idx)] or ""
        end)
    end

    return false, masked, ...
end

local function HandleHyperlink(link)
    local mod = ns.module
    if not mod or not mod.enabled or not mod.db or not mod.db.clickableUrls then
        return
    end
    if not HearthCore:IsAccessibleString(link) then
        return
    end
    local linkType, addonTag, payload = strsplit(":", link, 3)
    if
        linkType == "addon"
        and addonTag == "HearthCoreURL"
        and HearthCore:IsAccessibleString(payload)
        and (payload:match("^https?://") or payload:match("^www%."))
        and not payload:find("[%c|%s]")
        and ns.Copy
    then
        ns.Copy:ShowPopup("Copy URL", payload)
    end
end

local function EnsureItemRefHook()
    if itemRefHooked then
        return
    end
    itemRefHooked = true
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link)
            HandleHyperlink(link)
        end)
    elseif SetItemRef then
        hooksecurefunc("SetItemRef", function(link)
            HandleHyperlink(link)
        end)
    end
end

function Links:Apply(enabled)
    EnsureItemRefHook()
    if enabled and not filterActive then
        filterActive = true
        for _, event in ipairs(CHAT_EVENTS) do
            HearthCore:AddMessageEventFilter(event, UrlMessageFilter)
        end
    elseif not enabled and filterActive then
        filterActive = false
        for _, event in ipairs(CHAT_EVENTS) do
            HearthCore:RemoveMessageEventFilter(event, UrlMessageFilter)
        end
    end
end
