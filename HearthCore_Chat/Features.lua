local _, ns = ...

local Features = {}
ns.Features = Features

local wheelHooked = {}
local scrollBottomButtons = {}
local addMessageHooked = {}
local editBoxHooked = {}
local savedEditBoxPoints = {}
local historyRestored = false
local originalFrames = {}
local originalColors = {}
local function CharacterHistory(db)
    local key = UnitGUID and UnitGUID("player") or UnitName("player") .. "-" .. GetRealmName()
    db.historyByCharacter = db.historyByCharacter or {}
    db.historyByCharacter[key] = db.historyByCharacter[key] or {}
    return db.historyByCharacter[key]
end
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

local function ApplyScrollSupport(chatFrame, enabled)
    if not enabled then
        UpdateScrollBottomButton(chatFrame)
        return
    end
    EnsureScrollBottomButton(chatFrame)
    chatFrame:EnableMouseWheel(true)
    if not addMessageHooked[chatFrame] and type(chatFrame.AddMessage) == "function" then
        addMessageHooked[chatFrame] = true
        hooksecurefunc(chatFrame, "AddMessage", UpdateScrollBottomButton)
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
    if string.find(text, "^%s*/") then
        return
    end
    local history = CharacterHistory(mod.db)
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
                local channel = self:GetAttribute("chatType")
                if not HearthCore:IsAccessibleString(channel) then
                    return
                end
                if
                    channel ~= "SAY"
                    and channel ~= "YELL"
                    and channel ~= "GUILD"
                    and channel ~= "PARTY"
                    and channel ~= "RAID"
                    and channel ~= "CHANNEL"
                then
                    return
                end
                local text = self:GetText()
                if HearthCore:IsAccessibleString(text) and text ~= "" then
                    RecordHistoryLine(text)
                end
            end
        end)
    end

    if enabled and db.persistHistory and not historyRestored then
        historyRestored = true
        for _, line in ipairs(CharacterHistory(db)) do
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
    local seen = {}
    for _, token in ipairs(HearthCore:SplitList(mod.db.keywords)) do
        local kw = strlower(token)
        if not seen[kw] then
            seen[kw] = true
            local escaped = kw:gsub("(%W)", "%%%1")
            local pattern = escaped:gsub("%a", function(ch)
                return "[" .. ch .. ch:upper() .. "]"
            end)
            tinsert(cachedKeywords, { key = kw, pattern = pattern })
        end
    end
end

local function Highlight(text)
    local parts = {}
    local pos = 1
    while pos <= #text do
        local first, last
        for _, kw in ipairs(cachedKeywords) do
            local a, b = text:find(kw.pattern, pos)
            if a and (not first or a < first or (a == first and b > last)) then
                first, last = a, b
            end
        end
        if not first then
            break
        end
        parts[#parts + 1] = text:sub(pos, first - 1) .. "|cffFFD100" .. text:sub(first, last) .. "|r"
        pos = last + 1
    end
    parts[#parts + 1] = text:sub(pos)
    return table.concat(parts)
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
        if string.find(lowerMsg, kw.key, 1, true) then
            matched = true
            break
        end
    end
    if not matched then
        return false
    end

    -- Preserve hyperlinks while highlighting matched keywords in gold
    local parts = {}
    local pos = 1
    for a, link, b in msg:gmatch("()(|H.-|h.-|h)()") do
        parts[#parts + 1] = Highlight(msg:sub(pos, a - 1))
        parts[#parts + 1] = link
        pos = b
    end
    parts[#parts + 1] = Highlight(msg:sub(pos))
    local masked = table.concat(parts)
    if masked == msg then
        return false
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

local function ApplyClassColors(enabled, restore)
    local setter = SetChatColorNameByClass or ToggleChatColorNamesByClassGroup
    if not setter or not ChatTypeInfo then
        return
    end
    for _, chatType in ipairs(CLASS_COLOR_CHAT_TYPES) do
        if ChatTypeInfo[chatType] then
            if restore then
                if originalColors[chatType] ~= nil then
                    pcall(setter, chatType, originalColors[chatType])
                end
                originalColors[chatType] = nil
            else
                if originalColors[chatType] == nil then
                    originalColors[chatType] = ChatTypeInfo[chatType].colorNameByClass and true or false
                end
                pcall(setter, chatType, enabled and true or false)
            end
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
            ApplyScrollSupport(cf, enabled and db.improvedScroll)
            ApplyEditBoxTweaks(cf, db, enabled)
            if enabled then
                originalFrames[cf] = originalFrames[cf]
                    or {
                        clamped = cf.IsClampedToScreen and cf:IsClampedToScreen(),
                        fading = cf.GetFading and cf:GetFading(),
                    }
                cf:SetClampedToScreen(not db.unclampChat)
                cf:SetFading(not db.disableFade)
            elseif originalFrames[cf] then
                if originalFrames[cf].clamped ~= nil and cf:IsClampedToScreen() == not db.unclampChat then
                    cf:SetClampedToScreen(originalFrames[cf].clamped)
                end
                if originalFrames[cf].fading ~= nil and cf:GetFading() == not db.disableFade then
                    cf:SetFading(originalFrames[cf].fading)
                end
                originalFrames[cf] = nil
            end
        end
    end

    if enabled then
        ApplyClassColors(db.classColors)
        self:RefreshKeywords()
        SetKeywordFilterActive(#cachedKeywords > 0)
    else
        ApplyClassColors(false, true)
        SetKeywordFilterActive(false)
    end
end
