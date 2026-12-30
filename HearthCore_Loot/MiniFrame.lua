local _, ns = ...

local MiniFrame = {}
ns.MiniFrame = MiniFrame

local FRAME_NAME = "HearthCoreLootMiniFrame"
local FRAME_WIDTH = 312
local FRAME_HEIGHT = 264
local CARD_HEIGHT = 54
local MAX_CARDS = 50

local miniFrame = nil
local openedManually = false
local hideTimerSeq = 0

local STATUS_BADGES = {
    active = { text = "LIVE", color = "|cff33ff66" },
    pending = { text = "PEND", color = "|cffffcc33" },
    won = { text = "WON", color = "|cffaaaaaa" },
    passed = { text = "PASS", color = "|cff888888" },
    expired = { text = "EXP", color = "|cff777777" },
}

local function CancelAutoHide()
    hideTimerSeq = hideTimerSeq + 1
end

local function PromoteToManual()
    openedManually = true
    CancelAutoHide()
end

local function IsMouseOverMini()
    if not miniFrame or not miniFrame:IsShown() then
        return false
    end
    if miniFrame.IsMouseOver then
        return miniFrame:IsMouseOver()
    end
    return false
end

local function CreateNativeScrollFrame(name, parent)
    local ok, sf = pcall(CreateFrame, "ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    if not ok or not sf then
        ok, sf = pcall(CreateFrame, "ScrollFrame", name, parent, "ScrollFrameTemplate")
    end
    if not ok or not sf then
        sf = CreateFrame("ScrollFrame", name, parent)
    end
    return sf
end

local function UpdateHistoryToggleButton(f)
    if not f or not f.historyBtn then
        return
    end
    local db = ns.module and ns.module.db
    local showHist = (not db) or (db.miniShowHistory ~= false)
    f.historyBtn:SetText(showHist and "All" or "Live")
end

local function ShowCardTooltip(self)
    local session = self.session
    if not session then
        return
    end
    local Tracker = ns.Tracker
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if session.itemLink then
        pcall(GameTooltip.SetHyperlink, GameTooltip, session.itemLink)
    elseif session.itemId then
        pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(session.itemId))
    else
        GameTooltip:SetText(session.itemName or "Loot Roll", 1, 1, 1)
    end

    GameTooltip:AddLine(" ")
    local modeLabel = (session.mode == "master") and "Master Loot" or "Group Loot"
    local timeStr = Tracker:FormatClock(session.startedAt, true)
    local zoneTime = (session.zone or "") .. (timeStr ~= "" and ("  " .. timeStr) or "")
    GameTooltip:AddDoubleLine("|cffE87A30" .. modeLabel .. "|r", zoneTime, 1, 0.82, 0, 0.75, 0.75, 0.75)

    if session.note then
        GameTooltip:AddLine("Note: " .. session.note, 0.9, 0.85, 0.65, true)
    end

    local rows, meta = Tracker:GetSortedRolls(session)
    if #meta.tiedNames > 1 then
        local tieMsg = string.format("TIE at %d: %s", meta.topRoll or 0, table.concat(meta.tiedNames, ", "))
        GameTooltip:AddLine(tieMsg, 1, 0.55, 0)
    end

    local shown = 0
    for _, row in ipairs(rows) do
        shown = shown + 1
        if shown > 8 then
            GameTooltip:AddLine(string.format("... and %d more (click to open)", #rows - 8), 0.65, 0.65, 0.65)
            break
        end
        local nameText = Tracker:FormatPlayerName(row.player, row.classFile)
        if session.mode == "group" then
            local label = Tracker:GetChoiceLabel(row.choice)
            local rollStr = row.roll and tostring(row.roll) or "-"
            local winTag = row.isWinner and " |cffFFD100[WIN]|r" or ""
            GameTooltip:AddDoubleLine(label .. "  " .. nameText .. winTag, rollStr, 0.9, 0.9, 0.9, 1, 1, 1)
        else
            local tag
            if row.category == "os" then
                tag = string.format("|cff4da6ff[OS 1-%d]|r", row.max or 99)
            elseif row.category == "irregular" then
                tag = string.format("|cffff4444[! %d-%d]|r", row.min or 0, row.max or 0)
            else
                tag = string.format("|cff33ff66#%d|r", row.rank or 0)
            end
            local dup = ""
            if row.duplicates and #row.duplicates > 0 then
                dup = string.format(" |cffff9900(+%d)|r", row.duplicateCount or #row.duplicates)
            end
            local winTag = row.isWinner and " |cffFFD100[AWARD]|r" or ""
            GameTooltip:AddDoubleLine(tag .. " " .. nameText .. dup .. winTag, tostring(row.roll), 1, 1, 1, 1, 1, 1)
        end
    end

    if #rows == 0 then
        GameTooltip:AddLine("No rolls recorded yet.", 0.65, 0.65, 0.65)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: Open details  |  Shift-Click: Link  |  Ctrl-Click: Preview", 0.55, 0.55, 0.55)
    GameTooltip:Show()
end

local function CreateCard(parent, index)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(FRAME_WIDTH - 42, CARD_HEIGHT - 2)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -((index - 1) * CARD_HEIGHT))

    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, (index % 2 == 0) and 0.04 or 0.02)
    card.bg = bg

    local activeBar = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    activeBar:SetWidth(3)
    activeBar:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    activeBar:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
    activeBar:SetColorTexture(0.91, 0.48, 0.19, 1)
    activeBar:Hide()
    card.activeBar = activeBar

    local hl = card:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.85, 0.45, 0.14)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", card, "LEFT", 7, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.icon = icon

    local border = card:CreateTexture(nil, "OVERLAY")
    border:SetSize(30, 30)
    border:SetPoint("CENTER", icon, "CENTER", 0, 0)
    border:SetTexture("Interface\\Common\\WhiteIconFrame")
    card.border = border

    local topLine = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    topLine:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 1)
    topLine:SetPoint("RIGHT", card, "RIGHT", -56, 0)
    topLine:SetJustifyH("LEFT")
    topLine:SetWordWrap(false)
    card.topLine = topLine

    local badge = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    badge:SetPoint("TOPRIGHT", card, "TOPRIGHT", -5, -8)
    badge:SetJustifyH("RIGHT")
    card.badge = badge

    local midLine = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    midLine:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    midLine:SetPoint("RIGHT", card, "RIGHT", -5, 0)
    midLine:SetJustifyH("LEFT")
    midLine:SetWordWrap(false)
    card.midLine = midLine

    local bottomLine = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    bottomLine:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, -1)
    bottomLine:SetPoint("RIGHT", card, "RIGHT", -5, 0)
    bottomLine:SetJustifyH("LEFT")
    bottomLine:SetWordWrap(false)
    card.bottomLine = bottomLine

    card:SetScript("OnEnter", ShowCardTooltip)
    card:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    card:SetScript("OnClick", function(self)
        PromoteToManual()
        local session = self.session
        if not session then
            return
        end
        local link = session.itemLink or (session.itemId and ("item:" .. tostring(session.itemId)))
        if IsShiftKeyDown and IsShiftKeyDown() and link and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        elseif IsControlKeyDown and IsControlKeyDown() and link and DressUpItemLink then
            DressUpItemLink(link)
        elseif ns.UI and ns.UI.ShowSession then
            ns.UI:ShowSession(session.id)
        end
    end)

    card:Hide()
    return card
end

local function EnsureMiniFrame()
    if miniFrame then
        return miniFrame
    end

    local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", FRAME_NAME, UIParent, tpl)
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("RIGHT", UIParent, "RIGHT", -24, 60)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        PromoteToManual()
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local db = ns.module and ns.module.db
        if db then
            local point, _, relPoint, x, y = self:GetPoint()
            db.miniPos = { point = point, relPoint = relPoint, x = x, y = y }
        end
    end)
    f:SetScript("OnMouseDown", function()
        PromoteToManual()
    end)

    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(0.06, 0.06, 0.08, 0.94)
        f:SetBackdropBorderColor(0.85, 0.48, 0.20, 0.85)
    end

    -- Header bar
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -5)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -5)
    header:SetHeight(22)

    local title = header:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("LEFT", header, "LEFT", 4, 0)
    title:SetText("|cffE87A30Loot Rolls|r")
    f.titleText = title

    local statusText = header:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    statusText:SetPoint("LEFT", title, "RIGHT", 6, 0)
    f.statusText = statusText

    local closeBtn = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", 2, 0)
    closeBtn:SetScript("OnClick", function()
        MiniFrame:Hide()
    end)

    local fullBtn = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    fullBtn:SetSize(38, 18)
    fullBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    fullBtn:SetText("Full")
    fullBtn:SetScript("OnClick", function()
        PromoteToManual()
        if ns.UI then
            ns.UI:Show()
        end
    end)
    fullBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Open Full Loot Tracker", 1, 1, 1)
        GameTooltip:Show()
    end)
    fullBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local historyBtn = CreateFrame("Button", nil, header, "UIPanelButtonTemplate")
    historyBtn:SetSize(38, 18)
    historyBtn:SetPoint("RIGHT", fullBtn, "LEFT", -3, 0)
    historyBtn:SetScript("OnClick", function()
        PromoteToManual()
        local db = ns.module and ns.module.db
        if db then
            db.miniShowHistory = db.miniShowHistory == false
        end
        UpdateHistoryToggleButton(f)
        MiniFrame:Refresh()
    end)
    historyBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Toggle History View", 1, 1, 1)
        GameTooltip:AddLine("All: show live rolls + history.\nLive: show active rolls only.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    historyBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    f.historyBtn = historyBtn
    UpdateHistoryToggleButton(f)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -2)
    divider:SetColorTexture(0.85, 0.48, 0.20, 0.4)

    local scroll = CreateNativeScrollFrame(FRAME_NAME .. "Scroll", f)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -32)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 6)
    f.scrollFrame = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(FRAME_WIDTH - 40, 200)
    scroll:SetScrollChild(content)
    f.content = content

    local emptyText = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    emptyText:SetPoint("CENTER", scroll, "CENTER", 0, 10)
    emptyText:SetWidth(FRAME_WIDTH - 64)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetWordWrap(true)
    emptyText:Hide()
    f.emptyText = emptyText

    f.cards = {}
    for i = 1, MAX_CARDS do
        f.cards[i] = CreateCard(content, i)
    end

    local db = ns.module and ns.module.db
    if db and db.miniPos then
        local pos = db.miniPos
        if pos.point and pos.relPoint and pos.x and pos.y then
            f:ClearAllPoints()
            f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
        end
    end

    f:Hide()
    f:SetScript("OnHide", function()
        MiniFrame:ReleaseRows()
    end)
    miniFrame = f
    return f
end

function MiniFrame:ReleaseRows()
    if not miniFrame then
        return
    end
    for _, card in ipairs(miniFrame.cards) do
        card.session, card.summary = nil, nil
        card:Hide()
    end
end
function MiniFrame:Refresh()
    if not miniFrame or not miniFrame:IsShown() then
        return
    end
    local Tracker = ns.Tracker
    local db = ns.module and ns.module.db
    local showHist = (not db) or (db.miniShowHistory ~= false)
    UpdateHistoryToggleButton(miniFrame)

    local allHistory = Tracker:GetDisplayHistory()
    local display = {}
    local activeCount = 0
    for _, s in ipairs(allHistory) do
        if s.status == "active" then
            activeCount = activeCount + 1
            if #display < MAX_CARDS then
                display[#display + 1] = s
            end
        end
    end
    if showHist or allHistory ~= Tracker:GetHistory() then
        for _, s in ipairs(allHistory) do
            if #display >= MAX_CARDS then
                break
            end
            if s.status ~= "active" then
                display[#display + 1] = s
            end
        end
    end
    if activeCount > 0 then
        miniFrame.statusText:SetText(string.format("|cff33ff66%d live|r", activeCount))
    else
        miniFrame.statusText:SetText(string.format("|cff999999%d saved|r", #allHistory))
    end

    local count = math.min(#display, MAX_CARDS)
    for i = 1, MAX_CARDS do
        local card = miniFrame.cards[i]
        if i <= count then
            local s = display[i]
            local summary = Tracker:GetSummary(s)
            if card.summary ~= summary then
                card.summary = summary
                card.session = s
                local qRgb = Tracker.QUALITY_RGB[s.itemQuality or 1] or Tracker.QUALITY_RGB[1]
                card.icon:SetTexture(s.itemIcon or 134400)
                card.border:SetVertexColor(qRgb[1], qRgb[2], qRgb[3], 0.95)

                local modeTag = (s.mode == "master") and "|cffE87A30[ML]|r " or "|cff4da6ff[GL]|r "
                local qHex = Tracker:GetQualityColorHex(s.itemQuality)
                local nameStr = s.itemName or "Unknown Item"
                if (s.itemCount or 1) > 1 then
                    nameStr = nameStr .. " x" .. tostring(s.itemCount)
                end
                card.topLine:SetText(modeTag .. qHex .. nameStr .. "|r")

                local statusInfo = STATUS_BADGES[s.status] or STATUS_BADGES.expired
                card.badge:SetText(statusInfo.color .. statusInfo.text .. "|r")

                local timeStr = Tracker:FormatClock(s.startedAt, false)
                local tally = Tracker:GetTallyText(s)
                card.midLine:SetText(tally .. (timeStr ~= "" and ("  |cff666666" .. timeStr .. "|r") or ""))
                card.bottomLine:SetText(Tracker:GetInlinePreview(s))

                if s.status == "active" then
                    card.activeBar:Show()
                    card.bg:SetColorTexture(0.91, 0.48, 0.19, 0.08)
                else
                    card.activeBar:Hide()
                    card.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.018)
                end

                card:Show()
            end
        elseif card.session then
            card.summary = nil
            card.session = nil
            card:Hide()
        end
    end

    if count == 0 then
        if showHist then
            miniFrame.emptyText:SetText("No loot rolls recorded yet.\nUse /hc loot test to preview sample rolls.")
        else
            miniFrame.emptyText:SetText("No active rolls right now.\nClick 'All' to browse roll history.")
        end
        miniFrame.emptyText:Show()
    else
        miniFrame.emptyText:Hide()
    end

    miniFrame.content:SetHeight(math.max(180, count * CARD_HEIGHT + 4))
end

function MiniFrame:Show(isAuto)
    if not ns.module.enabled then
        return
    end
    if isAuto and not ns.module.db.autoShowMini then
        self:Refresh()
        return
    end
    local f = EnsureMiniFrame()
    if isAuto then
        CancelAutoHide()
        if not f:IsShown() then
            openedManually = false
            f:Show()
        end
    else
        PromoteToManual()
        f:Show()
    end
    self:Refresh()
end

function MiniFrame:Hide()
    CancelAutoHide()
    openedManually = false
    if miniFrame then
        miniFrame:Hide()
    end
end

function MiniFrame:Toggle()
    if not ns.module.enabled then
        return
    end
    local f = EnsureMiniFrame()
    if f:IsShown() then
        self:Hide()
    else
        self:Show(false)
    end
end

function MiniFrame:IsShown()
    return miniFrame and miniFrame:IsShown() and true or false
end

function MiniFrame:OnSessionResolved()
    if not miniFrame or not miniFrame:IsShown() then
        return
    end
    self:Refresh()
    if openedManually then
        return
    end
    local db = ns.module and ns.module.db
    if not db or db.autoHideMini == false then
        return
    end
    if ns.Tracker:HasActiveSessions() then
        return
    end

    CancelAutoHide()
    local mySeq = hideTimerSeq
    local delay = math.max(5, tonumber(db.autoHideDelay) or 20)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function()
            if mySeq ~= hideTimerSeq or openedManually then
                return
            end
            if not miniFrame or not miniFrame:IsShown() then
                return
            end
            if ns.Tracker:HasActiveSessions() then
                return
            end
            if IsMouseOverMini() then
                -- Re-check shortly if the user is hovering the tooltip
                MiniFrame:OnSessionResolved()
                return
            end
            miniFrame:Hide()
        end)
    end
end
