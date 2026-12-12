local _, ns = ...

local Copy = {}
ns.Copy = Copy

local copyFrame = nil
local copyButtons = {}

function Copy:StripFormatting(text)
    if not HearthCore:IsAccessibleString(text) then
        return ""
    end
    local clean = text
    clean = string.gsub(clean, "|c%x%x%x%x%x%x%x%x", "")
    clean = string.gsub(clean, "|cn[^:]+:", "")
    clean = string.gsub(clean, "|r", "")
    clean = string.gsub(clean, "|H.-|h(.-)|h", "%1")
    clean = string.gsub(clean, "|T.-|t", "")
    clean = string.gsub(clean, "|A.-|a", "")
    clean = string.gsub(clean, "|K.-|k", "")
    clean = string.gsub(clean, "||", "|")
    return clean
end

local function EnsureCopyFrame()
    if copyFrame then
        return copyFrame
    end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "HearthCoreChatCopyFrame", UIParent, template)
    f:SetSize(540, 360)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
        f:SetBackdropBorderColor(0.85, 0.48, 0.20, 0.9)
    end

    local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    f.titleText = title

    local hint = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -12)
    hint:SetText("Press Ctrl+C / Cmd+C to copy")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    local ok, scroll = pcall(CreateFrame, "ScrollFrame", "HearthCoreChatCopyScroll", f, "UIPanelScrollFrameTemplate")
    if not ok or not scroll then
        ok, scroll = pcall(CreateFrame, "ScrollFrame", "HearthCoreChatCopyScroll", f, "ScrollFrameTemplate")
    end
    if not ok or not scroll then
        scroll = CreateFrame("ScrollFrame", "HearthCoreChatCopyScroll", f)
    end
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 12)

    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(0)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(490)
    eb:SetHeight(300)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    scroll:SetScrollChild(eb)
    f.editBox = eb
    f.scrollFrame = scroll

    tinsert(UISpecialFrames, "HearthCoreChatCopyFrame")
    copyFrame = f
    return copyFrame
end

function Copy:ShowPopup(titleText, text)
    local f = EnsureCopyFrame()
    f.titleText:SetText("|cffE87A30HearthCore|r - " .. (titleText or "Copy Text"))
    f.editBox:SetText(text or "")
    f:Show()
    f.editBox:SetFocus()
    f.editBox:HighlightText()
    f.scrollFrame:UpdateScrollChildRect()
end

local function CopyChatFrameLines(chatFrame)
    if not chatFrame or not chatFrame.GetNumMessages then
        return
    end
    local count = chatFrame:GetNumMessages()
    if count == 0 then
        Copy:ShowPopup(chatFrame.name or "Chat", "")
        return
    end
    local lines = {}
    local startIdx = math.max(1, count - 200)
    for i = startIdx, count do
        local msg = chatFrame:GetMessageInfo(i)
        if HearthCore:IsAccessibleString(msg) and msg ~= "" then
            tinsert(lines, Copy:StripFormatting(msg))
        end
    end
    Copy:ShowPopup(chatFrame.name or "Chat", table.concat(lines, "\n"))
end

local function GetOrCreateCopyButton(chatFrame)
    if copyButtons[chatFrame] then
        return copyButtons[chatFrame]
    end
    local btn = CreateFrame("Button", nil, chatFrame)
    btn:SetSize(20, 20)
    btn:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", -2, -2)
    btn:SetAlpha(0.25)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")

    btn:SetScript("OnEnter", function(self)
        self:SetAlpha(1.0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Copy Chat", 1, 1, 1)
        GameTooltip:AddLine("Click to copy recent messages from this window.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetAlpha(0.25)
        GameTooltip:Hide()
    end)
    btn:SetScript("OnClick", function()
        CopyChatFrameLines(chatFrame)
    end)

    copyButtons[chatFrame] = btn
    return btn
end

function Copy:Apply(enabled)
    local total = NUM_CHAT_WINDOWS or 10
    for i = 1, total do
        local cf = _G["ChatFrame" .. i]
        if cf and cf ~= COMBATLOG then
            if enabled then
                local btn = GetOrCreateCopyButton(cf)
                btn:Show()
            elseif copyButtons[cf] then
                copyButtons[cf]:Hide()
            end
        end
    end
end
