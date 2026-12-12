local _, ns = ...

local Features = {}
ns.Features = Features

local wheelHooked = {}
local scrollBottomButtons = {}
local originalAddMessage = {}
local editBoxHooked = {}
local savedEditBoxPoints = {}
local historyRestored = false
local keywordFilterActive = false
local cachedKeywords = {}
local lastKeywordSound = 0

local MAX_HISTORY_LINES = 30

local KEYWORD_EVENTS = {
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_RAID",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
}

local CLASS_COLOR_CHAT_TYPES = {
    "CHANNEL",
    "GUILD",
    "INSTANCE_CHAT",
    "INSTANCE_CHAT_LEADER",
    "OFFICER",
    "PARTY",
    "PARTY_LEADER",
    "RAID",
    "RAID_LEADER",
    "RAID_WARNING",
    "SAY",
    "WHISPER",
    "YELL",
}

local CHANNEL_REPLACEMENTS = {
    { "%[(%d+)%.%s*General.-%]", "[%1.Gen]" },
    { "%[(%d+)%.%s*Trade.-%]", "[%1.T]" },
    { "%[(%d+)%.%s*LocalDefense.-%]", "[%1.LD]" },
    { "%[(%d+)%.%s*LookingForGroup.-%]", "[%1.LFG]" },
    { "%[(%d+)%.%s*Services.-%]", "[%1.Svc]" },
    { "%[Guild%]", "[G]" },
    { "%[Officer%]", "[O]" },
    { "%[Party Leader%]", "[PL]" },
    { "%[Party%]", "[P]" },
    { "%[Raid Leader%]", "[RL]" },
    { "%[Raid Warning%]", "[RW]" },
    { "%[Raid%]", "[R]" },
    { "%[Instance Leader%]", "[IL]" },
    { "%[Instance%]", "[I]" },
}

local function UpdateScrollBottomButton(chatFrame)
    local btn = scrollBottomButtons[chatFrame]
    if not btn then
        return
    end
    local mod = ns.module
    if mod and mod.enabled and mod.db and mod.db.improvedScroll and chatFrame.AtBottom and not chatFrame:AtBottom() then
        btn:Show()
    else
        btn:Hide()
    end
end

local function EnsureScrollBottomButton(chatFrame)
    if scrollBottomButtons[chatFrame] then
        return scrollBottomButtons[chatFrame]
    end
    local btn = CreateFrame("Button", nil, chatFrame)
    btn:SetSize(22, 22)
    btn:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", -2, 2)
    btn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollEnd-Up")
    btn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollEnd-Down")
    btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    btn:Hide()
    btn:SetScript("OnClick", function()
        chatFrame:ScrollToBottom()
        btn:Hide()
    end)
    scrollBottomButtons[chatFrame] = btn
    return btn
end

local function ShortenChannelNames(text)
    if type(text) ~= "string" then
        return text
    end
    local result = text
    for _, rule in ipairs(CHANNEL_REPLACEMENTS) do
        result = string.gsub(result, rule[1], rule[2], 1)
    end
    return result
end

local function EnsureAddMessageWrapper(chatFrame)
    if originalAddMessage[chatFrame] then
        return
    end
    local orig = chatFrame.AddMessage
    if type(orig) ~= "function" then
        return
    end
    originalAddMessage[chatFrame] = orig
    chatFrame.AddMessage = function(self, text, r, g, b, id, ...)
        local mod = ns.module
        if mod and mod.enabled and mod.db and mod.db.shortChannels and HearthCore:IsAccessibleString(text) then
            text = ShortenChannelNames(text)
        end
        orig(self, text, r, g, b, id, ...)
        UpdateScrollBottomButton(self)
    end
end

local function ApplyScrollSupport(chatFrame, enabled)
    EnsureScrollBottomButton(chatFrame)
    if enabled then
        chatFrame:EnableMouseWheel(true)
    end
    if not wheelHooked[chatFrame] then
        wheelHooked[chatFrame] = true
        chatFrame:HookScript("OnMouseWheel", function(self, delta)
            local mod = ns.module
            if not mod or not mod.enabled or not mod.db or not mod.db.improvedScroll then
                return
            end
            if IsControlKeyDown() then
                if delta > 0 then
                    self:ScrollToTop()
                else
                    self:ScrollToBottom()
                end
            elseif IsShiftKeyDown() then
                for _ = 1, 4 do
                    if delta > 0 then
                        self:ScrollUp()
                    else
                        self:ScrollDown()
                    end
                end
            end
            UpdateScrollBottomButton(self)
        end)
    end
    UpdateScrollBottomButton(chatFrame)
end

local function RecordHistoryLine(text)
    local mod = ns.module
    if not mod or not mod.db or type(text) ~= "string" or text == "" then
        return
    end
    if string.sub(text, 1, 1) == "/" and string.len(text) > 120 then
        return
    end
    local history = mod.db.sentHistory
    if type(history) ~= "table" then
        history = {}
        mod.db.sentHistory = history
    end
    if history[#history] == text then
        return
    end
    tinsert(history, text)
    while #history > MAX_HISTORY_LINES do
        tremove(history, 1)
    end
end

local function SaveEditBoxPoints(eb)
    if savedEditBoxPoints[eb] then
        return
    end
    local points = {}
    local numPoints = eb:GetNumPoints()
    for i = 1, numPoints do
        local point, relativeTo, relativePoint, xOfs, yOfs = eb:GetPoint(i)
        tinsert(points, { point, relativeTo, relativePoint, xOfs, yOfs })
    end
    savedEditBoxPoints[eb] = points
end

local function RestoreEditBoxPoints(eb)
    local points = savedEditBoxPoints[eb]
    if not points then
        return
    end
    eb:ClearAllPoints()
    for _, p in ipairs(points) do
        eb:SetPoint(p[1], p[2], p[3], p[4], p[5])
    end
end

local function ApplyEditBoxTweaks(chatFrame, db, enabled)
    local eb = chatFrame.editBox or _G[chatFrame:GetName() .. "EditBox"]
    if not eb then
        return
    end

    if eb.SetAltArrowKeyMode then
        eb:SetAltArrowKeyMode(not (enabled and db.arrowKeysWithoutAlt))
    end

    if enabled and db.editBoxOnTop then
        SaveEditBoxPoints(eb)
        eb:ClearAllPoints()
        eb:SetPoint("BOTTOMLEFT", chatFrame, "TOPLEFT", -5, 2)
        eb:SetPoint("BOTTOMRIGHT", chatFrame, "TOPRIGHT", 5, 2)
    else
        RestoreEditBoxPoints(eb)
    end

    if not editBoxHooked[eb] then
        editBoxHooked[eb] = true
        eb:HookScript("OnEnterPressed", function(self)
            local mod = ns.module
            if mod and mod.enabled and mod.db and mod.db.persistHistory then
                local text = self:GetText()
                if text and text ~= "" then
                    RecordHistoryLine(text)
                end
            end
        end)
    end

    if enabled and db.persistHistory and not historyRestored and type(db.sentHistory) == "table" then
        historyRestored = true
        for _, line in ipairs(db.sentHistory) do
            if type(line) == "string" and line ~= "" then
                eb:AddHistoryLine(line)
            end
        end
    end
end

function Features:RefreshKeywords()
    wipe(cachedKeywords)
    local mod = ns.module
    if not mod or not mod.db then
        return
    end
    for _, token in ipairs(HearthCore:SplitList(mod.db.keywords)) do
        tinsert(cachedKeywords, strlower(token))
    end
end

local function KeywordMessageFilter(_, _, msg, sender, ...)
    local mod = ns.module
    if not mod or not mod.enabled or not mod.db or #cachedKeywords == 0 then
        return false
    end
    if not HearthCore:IsAccessibleString(msg) then
        return false
    end
    local playerName = UnitName("player")
    if HearthCore:IsAccessibleString(sender) and HearthCore:IsAccessibleString(playerName) then
        local shortSender = strsplit("-", sender, 2)
        if shortSender == playerName then
            return false
        end
    end

    local lowerMsg = strlower(msg)
    local matched = false
    for _, kw in ipairs(cachedKeywords) do
        if string.find(lowerMsg, kw, 1, true) then
            matched = true
            break
        end
    end
    if not matched then
        return false
    end

    -- Preserve hyperlinks while highlighting matched keywords in gold
    local savedLinks = {}
    local masked = string.gsub(msg, "(|H.-|h.-|h)", function(link)
        tinsert(savedLinks, link)
        return "\001HK" .. tostring(#savedLinks) .. "\002"
    end)

    for _, kw in ipairs(cachedKeywords) do
        local escaped = string.gsub(kw, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        local caseInsensitive = string.gsub(escaped, "%a", function(ch)
            return "[" .. string.lower(ch) .. string.upper(ch) .. "]"
        end)
        masked = string.gsub(masked, "(" .. caseInsensitive .. ")", "|cffFFD100%1|r")
    end

    if #savedLinks > 0 then
        masked = string.gsub(masked, "\001HK(%d+)\002", function(idx)
            return savedLinks[tonumber(idx)] or ""
        end)
    end

    if mod.db.keywordSound and PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then
        local now = GetTime()
        if now - lastKeywordSound >= 3 then
            lastKeywordSound = now
            PlaySound(SOUNDKIT.TELL_MESSAGE, "Master")
        end
    end

    return false, "|cffE87A30[!]|r " .. masked, sender, ...
end

local function SetKeywordFilterActive(active)
    if active and not keywordFilterActive then
        keywordFilterActive = true
        for _, event in ipairs(KEYWORD_EVENTS) do
            HearthCore:AddMessageEventFilter(event, KeywordMessageFilter)
        end
    elseif not active and keywordFilterActive then
        keywordFilterActive = false
        for _, event in ipairs(KEYWORD_EVENTS) do
            HearthCore:RemoveMessageEventFilter(event, KeywordMessageFilter)
        end
    end
end

local function ApplyClassColors(enabled)
    local setter = SetChatColorNameByClass or ToggleChatColorNamesByClassGroup
    if not setter or not ChatTypeInfo then
        return
    end
    for _, chatType in ipairs(CLASS_COLOR_CHAT_TYPES) do
        if ChatTypeInfo[chatType] then
            pcall(setter, chatType, enabled and true or false)
        end
    end
end

function Features:ApplyAll(enabled)
    local mod = ns.module
    local db = mod and mod.db or {}
    local total = NUM_CHAT_WINDOWS or 10

    for i = 1, total do
        local cf = _G["ChatFrame" .. i]
        if cf and cf ~= COMBATLOG then
            EnsureAddMessageWrapper(cf)
            ApplyScrollSupport(cf, enabled and db.improvedScroll)
            ApplyEditBoxTweaks(cf, db, enabled)
            cf:SetClampedToScreen(not (enabled and db.unclampChat))
            cf:SetFading(not (enabled and db.disableFade))
        end
    end

    if enabled then
        ApplyClassColors(db.classColors)
        self:RefreshKeywords()
        SetKeywordFilterActive(#cachedKeywords > 0)
    else
        SetKeywordFilterActive(false)
    end
end
