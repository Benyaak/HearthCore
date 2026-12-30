local _, ns = ...

local UI = {}
ns.UI = UI

local FRAME_NAME = "HearthCoreLootFrame"
local FRAME_WIDTH = 760
local FRAME_HEIGHT = 500
local ITEM_ROW_HEIGHT = 48
local ROLL_ROW_HEIGHT = 24
local MAX_ITEM_ROWS = 25
local page = 1
local MAX_ROLL_ROWS = 60

local mainFrame = nil
local copyFrame = nil
local manualDialog = nil
local clearConfirmUntil = 0

local state = {
    modeFilter = "all",
    activeOnly = false,
    searchText = "",
    selectedSessionId = nil,
}

local STATUS_META = {
    active = { text = "ROLLING", color = "|cff33ff66" },
    pending = { text = "PENDING", color = "|cffffcc33" },
    won = { text = "WON", color = "|cffaaaaaa" },
    passed = { text = "PASSED", color = "|cff888888" },
    expired = { text = "EXPIRED", color = "|cff777777" },
}

local CHOICE_BADGE_COLORS = {
    need = "|cff33ff66[NEED]|r",
    de = "|cffaa66ff[DE]|r",
    greed = "|cffffcc33[GREED]|r",
    pass = "|cff888888[PASS]|r",
    autopass = "|cff666666[AUTO]|r",
    undecided = "|cff777777[WAIT]|r",
}

local function SetFrameTitle(frame, text)
    if frame.SetTitle then
        frame:SetTitle(text)
    elseif frame.TitleContainer and frame.TitleContainer.TitleText then
        frame.TitleContainer.TitleText:SetText(text)
    elseif frame.TitleText then
        frame.TitleText:SetText(text)
    elseif frame.customTitle then
        frame.customTitle:SetText(text)
    end
end

local function SetFramePortraitIcon(frame, iconId)
    if not frame or not iconId then
        return
    end
    if frame.SetPortraitToAsset then
        pcall(frame.SetPortraitToAsset, frame, iconId)
        return
    end
    local portrait = frame.portrait or (frame.PortraitContainer and frame.PortraitContainer.portrait)
    if not portrait and frame.GetName and frame:GetName() then
        portrait = _G[frame:GetName() .. "Portrait"]
    end
    if portrait then
        if SetPortraitToTexture then
            pcall(SetPortraitToTexture, portrait, iconId)
        elseif portrait.SetTexture then
            portrait:SetTexture(iconId)
        end
    end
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

local function CreateInsetBox(parent)
    local ok, inset = pcall(CreateFrame, "Frame", nil, parent, "InsetFrameTemplate")
    if ok and inset then
        return inset
    end
    local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    inset = CreateFrame("Frame", nil, parent, tpl)
    if inset.SetBackdrop then
        inset:SetBackdrop({
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        inset:SetBackdropColor(0.05, 0.05, 0.06, 0.75)
        inset:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
    end
    return inset
end

local function CreateCopyPopup(text)
    if not copyFrame then
        local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "HearthCoreLootCopyPopup", UIParent, tpl)
        f:SetSize(460, 280)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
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
        title:SetText("|cffE87A30Copy Roll Summary|r  |cff999999(Ctrl+C / Cmd+C)|r")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

        local scroll = CreateNativeScrollFrame("HearthCoreLootCopyScroll", f)
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 12)

        local eb = CreateFrame("EditBox", nil, scroll)
        eb:SetMultiLine(true)
        eb:SetMaxLetters(0)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(410)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function()
            f:Hide()
        end)
        scroll:SetScrollChild(eb)
        f.editBox = eb

        tinsert(UISpecialFrames, "HearthCoreLootCopyPopup")
        copyFrame = f
    end

    copyFrame:Show()
    copyFrame.editBox:SetText(text or "")
    copyFrame.editBox:SetFocus()
    copyFrame.editBox:HighlightText()
end

function UI:OpenManualRollDialog()
    if not ns.module.enabled then
        return
    end
    if not manualDialog then
        local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "HearthCoreLootManualDialog", UIParent, tpl)
        f:SetSize(380, 134)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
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
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
        title:SetText("|cffE87A30Start Manual Master Loot Roll|r")

        local desc = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -34)
        desc:SetText("Enter an item name or paste an item link (+ optional note):")

        local eb = CreateFrame("EditBox", "HearthCoreLootManualEB", f, "InputBoxTemplate")
        eb:SetSize(344, 24)
        eb:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -56)
        eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function()
            f:Hide()
        end)

        local startBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        startBtn:SetSize(110, 24)
        startBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
        startBtn:SetText("Start Tracking")

        local cancelBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        cancelBtn:SetSize(80, 24)
        cancelBtn:SetPoint("RIGHT", startBtn, "LEFT", -8, 0)
        cancelBtn:SetText("Cancel")
        cancelBtn:SetScript("OnClick", function()
            f:Hide()
        end)

        local function Submit()
            local text = eb:GetText() or ""
            local s = ns.Tracker:StartManualMasterRoll(text)
            if s then
                f:Hide()
                state.selectedSessionId = s.id
                UI:Show()
            end
        end

        startBtn:SetScript("OnClick", Submit)
        eb:SetScript("OnEnterPressed", Submit)

        tinsert(UISpecialFrames, "HearthCoreLootManualDialog")
        manualDialog = f
        manualDialog.editBox = eb
    end

    manualDialog.editBox:SetText("")
    manualDialog:Show()
    manualDialog.editBox:SetFocus()
end

local function MatchesFilters(session)
    if state.modeFilter ~= "all" and session.mode ~= state.modeFilter then
        return false
    end
    if state.activeOnly and session.status ~= "active" then
        return false
    end
    local q = strlower(strtrim(state.searchText or ""))
    if q ~= "" then
        local matched = false
        if session.itemName and string.find(strlower(session.itemName), q, 1, true) then
            matched = true
        end
        if not matched and session.note and string.find(strlower(session.note), q, 1, true) then
            matched = true
        end
        if not matched and session.rolls then
            for name in pairs(session.rolls) do
                if string.find(strlower(name), q, 1, true) then
                    matched = true
                    break
                end
            end
        end
        if not matched and session.winners then
            for _, w in ipairs(session.winners) do
                if w.player and string.find(strlower(w.player), q, 1, true) then
                    matched = true
                    break
                end
            end
        end
        if not matched then
            return false
        end
    end
    return true
end

local function CreateBaseWindow()
    local f
    local templates = { "PortraitFrameTemplate", "ButtonFrameTemplate", "BasicFrameTemplateWithInset" }
    for _, tpl in ipairs(templates) do
        local ok, created = pcall(CreateFrame, "Frame", FRAME_NAME, UIParent, tpl)
        if ok and created then
            f = created
            f.nativeTemplate = tpl
            break
        end
    end

    if not f then
        local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", FRAME_NAME, UIParent, tpl)
        if f.SetBackdrop then
            f:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true,
                tileSize = 32,
                edgeSize = 32,
                insets = { left = 8, right = 8, top = 8, bottom = 8 },
            })
        end
        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
        local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        title:SetPoint("TOP", f, "TOP", 0, -10)
        f.customTitle = title
    end

    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local db = ns.module and ns.module.db
        if db then
            local point, _, relPoint, x, y = self:GetPoint()
            db.windowPos = { point = point, relPoint = relPoint, x = x, y = y }
        end
    end)

    if f.Inset and f.Inset.Hide then
        f.Inset:Hide()
    end

    tinsert(UISpecialFrames, FRAME_NAME)
    return f
end

local MODE_TABS = {
    { key = "all", label = "All" },
    { key = "group", label = "Group Loot" },
    { key = "master", label = "Master Loot" },
}

local function UpdateTabSelection(frame)
    if not frame or not frame.modeTabs then
        return
    end
    local activeIdx = 1
    for idx, tab in ipairs(frame.modeTabs) do
        local isSelected = (tab.modeKey == state.modeFilter)
        if isSelected then
            activeIdx = idx
        end
        if tab.isFallbackButton then
            if isSelected then
                tab:Disable()
            else
                tab:Enable()
            end
        end
    end
    if PanelTemplates_SetTab and frame.modeTabs[1] and not frame.modeTabs[1].isFallbackButton then
        pcall(PanelTemplates_SetTab, frame, activeIdx)
    end
end

local function CreateModeTabs(frame)
    frame.modeTabs = {}
    local prevTab = nil
    for idx, info in ipairs(MODE_TABS) do
        local tabName = FRAME_NAME .. "Tab" .. tostring(idx)
        local ok, tab = pcall(CreateFrame, "Button", tabName, frame, "PanelTabButtonTemplate")
        if not ok or not tab then
            ok, tab = pcall(CreateFrame, "Button", tabName, frame, "CharacterFrameTabButtonTemplate")
        end
        if not ok or not tab then
            tab = CreateFrame("Button", tabName, frame, "UIPanelButtonTemplate")
            tab.isFallbackButton = true
            tab:SetHeight(24)
        end

        tab:SetID(idx)
        tab.modeKey = info.key
        tab:SetText(info.label)
        if idx == 1 then
            if tab.isFallbackButton then
                tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, -2)
            else
                tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 10, 2)
            end
        else
            local xGap = tab.isFallbackButton and 4 or -14
            tab:SetPoint("LEFT", prevTab, "RIGHT", xGap, 0)
        end
        if tab.isFallbackButton then
            tab:SetWidth(math.max(92, (tab:GetTextWidth() or 60) + 24))
        elseif PanelTemplates_TabResize then
            pcall(PanelTemplates_TabResize, tab, 12)
        end

        tab:SetScript("OnClick", function(self)
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            end
            state.modeFilter = self.modeKey
            UpdateTabSelection(frame)
            UI:Refresh()
        end)

        tinsert(frame.modeTabs, tab)
        prevTab = tab
    end

    if PanelTemplates_SetNumTabs and #frame.modeTabs > 0 and not frame.modeTabs[1].isFallbackButton then
        pcall(PanelTemplates_SetNumTabs, frame, #frame.modeTabs)
    end
    UpdateTabSelection(frame)
end

local function CreateItemRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(242, ITEM_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -((index - 1) * ITEM_ROW_HEIGHT) - 2)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, (index % 2 == 0) and 0.035 or 0.0)
    row.bg = bg

    local selectedTex = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    selectedTex:SetAllPoints()
    selectedTex:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    selectedTex:SetBlendMode("ADD")
    selectedTex:SetVertexColor(0.95, 0.78, 0.25, 0.45)
    selectedTex:Hide()
    row.selectedTex = selectedTex

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.32)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local border = row:CreateTexture(nil, "OVERLAY")
    border:SetSize(34, 34)
    border:SetPoint("CENTER", icon, "CENTER", 0, 0)
    border:SetTexture("Interface\\Common\\WhiteIconFrame")
    row.border = border

    local nameText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
    nameText:SetPoint("RIGHT", row, "RIGHT", -40, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    local timeText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    timeText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -5, -4)
    timeText:SetJustifyH("RIGHT")
    row.timeText = timeText

    local metaText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    metaText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    metaText:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    metaText:SetJustifyH("LEFT")
    metaText:SetWordWrap(false)
    row.metaText = metaText

    local previewText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    previewText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 0)
    previewText:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    previewText:SetJustifyH("LEFT")
    previewText:SetWordWrap(false)
    row.previewText = previewText

    row:SetScript("OnClick", function(self)
        if not self.session then
            return
        end
        state.selectedSessionId = self.session.id
        UI:Refresh()
    end)

    row:Hide()
    return row
end

local function CreateRollRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(422, ROLL_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -((index - 1) * ROLL_ROW_HEIGHT))

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, (index % 2 == 0) and 0.04 or 0.01)
    row.bg = bg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)

    local typeText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    typeText:SetPoint("LEFT", row, "LEFT", 6, 0)
    typeText:SetWidth(68)
    typeText:SetJustifyH("LEFT")
    row.typeText = typeText

    local playerText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    playerText:SetPoint("LEFT", typeText, "RIGHT", 4, 0)
    playerText:SetWidth(160)
    playerText:SetJustifyH("LEFT")
    playerText:SetWordWrap(false)
    row.playerText = playerText

    local rollText = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    rollText:SetPoint("LEFT", playerText, "RIGHT", 4, 0)
    rollText:SetWidth(78)
    rollText:SetJustifyH("RIGHT")
    row.rollText = rollText

    local infoText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    infoText:SetPoint("LEFT", rollText, "RIGHT", 10, 0)
    infoText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    infoText:SetJustifyH("RIGHT")
    infoText:SetWordWrap(false)
    row.infoText = infoText

    row:SetScript("OnEnter", function(self)
        local r = self.rollData
        local s = self.sessionData
        if not r or not s or s.mode ~= "master" then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ns.Tracker:FormatPlayerName(r.player, r.classFile), 1, 1, 1)
        local primaryTime = ns.Tracker:FormatClock(r.at, true)
        local firstLabel = string.format("First roll: %d (%d-%d)", r.roll, r.min or 1, r.max or 100)
        GameTooltip:AddDoubleLine(firstLabel, primaryTime, 0.2, 1, 0.4, 0.75, 0.75, 0.75)
        if r.duplicates and #r.duplicates > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Recent ignored duplicate rolls:", 1, 0.6, 0)
            for _, d in ipairs(r.duplicates) do
                local dupLabel = string.format("  %d (%d-%d)", d.roll, d.min or 1, d.max or 100)
                local dupTime = ns.Tracker:FormatClock(d.at, true)
                GameTooltip:AddDoubleLine(dupLabel, dupTime, 0.85, 0.85, 0.85, 0.65, 0.65, 0.65)
            end
        end
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row:Hide()
    return row
end

local function EnsureMainFrame()
    if mainFrame then
        return mainFrame
    end

    local f = CreateBaseWindow()
    SetFrameTitle(f, "HearthCore - Loot Tracker")
    SetFramePortraitIcon(f, "Interface\\Icons\\INV_Misc_Coin_01")

    -- Top bar controls
    local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clearBtn:SetSize(64, 22)
    clearBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -30)
    clearBtn:SetText("Clear")
    clearBtn:SetScript("OnClick", function(self)
        local now = GetTime()
        if now <= clearConfirmUntil then
            clearConfirmUntil = 0
            self:SetText("Clear")
            ns.Tracker:ClearHistory()
        else
            clearConfirmUntil = now + 4
            self:SetText("Confirm?")
            if C_Timer and C_Timer.After then
                C_Timer.After(4.1, function()
                    if GetTime() > clearConfirmUntil then
                        self:SetText("Clear")
                    end
                end)
            end
        end
    end)
    f.clearBtn = clearBtn

    local mlBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    mlBtn:SetSize(74, 22)
    mlBtn:SetPoint("RIGHT", clearBtn, "LEFT", -4, 0)
    mlBtn:SetText("+ ML Roll")
    mlBtn:SetScript("OnClick", function()
        UI:OpenManualRollDialog()
    end)

    local miniBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    miniBtn:SetSize(52, 22)
    miniBtn:SetPoint("RIGHT", mlBtn, "LEFT", -4, 0)
    miniBtn:SetText("Mini")
    miniBtn:SetScript("OnClick", function()
        if ns.MiniFrame then
            ns.MiniFrame:Toggle()
        end
    end)

    local groupText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    groupText:SetPoint("TOPLEFT", f, "TOPLEFT", 68, -32)
    groupText:SetPoint("RIGHT", miniBtn, "LEFT", -8, 0)
    groupText:SetJustifyH("LEFT")
    groupText:SetWordWrap(false)
    f.groupText = groupText

    -- Filter strip
    local filterBar = CreateFrame("Frame", nil, f)
    filterBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -58)
    filterBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -58)
    filterBar:SetHeight(24)

    local searchLabel = filterBar:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    searchLabel:SetPoint("LEFT", filterBar, "LEFT", 0, 0)
    searchLabel:SetText("Search:")

    local searchBox = CreateFrame("EditBox", FRAME_NAME .. "Search", filterBar, "InputBoxTemplate")
    searchBox:SetSize(210, 20)
    searchBox:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        state.searchText = self:GetText() or ""
        UI:Refresh()
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    f.searchBox = searchBox

    local clearSearchBtn = CreateFrame("Button", nil, filterBar, "UIPanelButtonTemplate")
    clearSearchBtn:SetSize(20, 20)
    clearSearchBtn:SetPoint("LEFT", searchBox, "RIGHT", 4, 0)
    clearSearchBtn:SetText("x")
    clearSearchBtn:SetScript("OnClick", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
        state.searchText = ""
        UI:Refresh()
    end)

    local activeCheck = CreateFrame("CheckButton", FRAME_NAME .. "ActiveOnlyCB", filterBar, "UICheckButtonTemplate")
    activeCheck:SetSize(22, 22)
    activeCheck:SetPoint("LEFT", clearSearchBtn, "RIGHT", 14, 0)
    local activeLabel = activeCheck.Text or _G[FRAME_NAME .. "ActiveOnlyCBText"]
    if activeLabel then
        activeLabel:SetFontObject("GameFontHighlightSmall")
        activeLabel:SetText("Active Only")
        activeLabel:ClearAllPoints()
        activeLabel:SetPoint("LEFT", activeCheck, "RIGHT", 2, 0)
    end
    activeCheck:SetScript("OnClick", function(self)
        state.activeOnly = self:GetChecked() and true or false
        UI:Refresh()
    end)
    f.activeCheck = activeCheck

    -- Left Pane: Item Feed
    local leftInset = CreateInsetBox(f)
    leftInset:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -88)
    leftInset:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 32)
    leftInset:SetWidth(272)

    local itemScroll = CreateNativeScrollFrame(FRAME_NAME .. "ItemScroll", leftInset)
    itemScroll:SetPoint("TOPLEFT", leftInset, "TOPLEFT", 4, -6)
    itemScroll:SetPoint("BOTTOMRIGHT", leftInset, "BOTTOMRIGHT", -26, 6)

    local itemContent = CreateFrame("Frame", nil, itemScroll)
    itemContent:SetSize(244, 400)
    itemScroll:SetScrollChild(itemContent)
    f.itemContent = itemContent

    local itemEmpty = itemContent:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    itemEmpty:SetPoint("CENTER", itemScroll, "CENTER", 0, 12)
    itemEmpty:SetWidth(210)
    itemEmpty:SetJustifyH("CENTER")
    itemEmpty:SetWordWrap(true)
    itemEmpty:Hide()
    f.itemEmpty = itemEmpty

    f.itemRows = {}
    for i = 1, MAX_ITEM_ROWS do
        f.itemRows[i] = CreateItemRow(itemContent, i)
    end

    -- Right Pane: Detail Breakdown
    local rightInset = CreateInsetBox(f)
    rightInset:SetPoint("TOPLEFT", leftInset, "TOPRIGHT", 8, 0)
    rightInset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 32)

    local detailHeader = CreateFrame("Frame", nil, rightInset)
    detailHeader:SetPoint("TOPLEFT", rightInset, "TOPLEFT", 8, -8)
    detailHeader:SetPoint("TOPRIGHT", rightInset, "TOPRIGHT", -8, -8)
    detailHeader:SetHeight(72)
    f.detailHeader = detailHeader

    local itemBtn = CreateFrame("Button", nil, detailHeader)
    itemBtn:SetSize(38, 38)
    itemBtn:SetPoint("TOPLEFT", detailHeader, "TOPLEFT", 2, -2)

    local itemIcon = itemBtn:CreateTexture(nil, "ARTWORK")
    itemIcon:SetAllPoints()
    itemIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.detailIcon = itemIcon

    local itemBorder = itemBtn:CreateTexture(nil, "OVERLAY")
    itemBorder:SetSize(40, 40)
    itemBorder:SetPoint("CENTER", itemBtn, "CENTER", 0, 0)
    itemBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    f.detailBorder = itemBorder

    itemBtn:SetScript("OnEnter", function(self)
        local s = ns.Tracker:GetSessionById(state.selectedSessionId)
        if not s then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if s.itemLink then
            pcall(GameTooltip.SetHyperlink, GameTooltip, s.itemLink)
        elseif s.itemId then
            pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(s.itemId))
        else
            GameTooltip:SetText(s.itemName or "Item", 1, 1, 1)
        end
        GameTooltip:Show()
        if IsShiftKeyDown and IsShiftKeyDown() and GameTooltip_ShowCompareItem then
            pcall(GameTooltip_ShowCompareItem, GameTooltip)
        end
    end)
    itemBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    itemBtn:SetScript("OnClick", function()
        local s = ns.Tracker:GetSessionById(state.selectedSessionId)
        if not s then
            return
        end
        local link = s.itemLink or (s.itemId and ("item:" .. tostring(s.itemId)))
        if not link then
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
            ChatEdit_InsertLink(link)
        elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
            DressUpItemLink(link)
        end
    end)

    local copyBtn = CreateFrame("Button", nil, detailHeader, "UIPanelButtonTemplate")
    copyBtn:SetSize(56, 22)
    copyBtn:SetPoint("TOPRIGHT", detailHeader, "TOPRIGHT", -2, -2)
    copyBtn:SetText("Copy")
    copyBtn:SetScript("OnClick", function()
        local s = ns.Tracker:GetSessionById(state.selectedSessionId)
        if s then
            CreateCopyPopup(ns.Tracker:FormatPlainSummary(s))
        end
    end)
    f.copyBtn = copyBtn

    local mlActionBtn = CreateFrame("Button", nil, detailHeader, "UIPanelButtonTemplate")
    mlActionBtn:SetSize(84, 22)
    mlActionBtn:SetPoint("RIGHT", copyBtn, "LEFT", -4, 0)
    mlActionBtn:SetScript("OnClick", function()
        local s = ns.Tracker:GetSessionById(state.selectedSessionId)
        if not s or s.mode ~= "master" then
            return
        end
        if s.status == "active" then
            ns.Tracker:CloseMasterRoll(s.id)
        else
            ns.Tracker:ReopenMasterRoll(s.id)
        end
    end)
    f.mlActionBtn = mlActionBtn

    local detailTitle = detailHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    detailTitle:SetPoint("TOPLEFT", itemBtn, "TOPRIGHT", 8, -1)
    detailTitle:SetPoint("RIGHT", mlActionBtn, "LEFT", -8, 0)
    detailTitle:SetJustifyH("LEFT")
    detailTitle:SetWordWrap(false)
    f.detailTitle = detailTitle

    local detailMeta = detailHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    detailMeta:SetPoint("TOPLEFT", detailTitle, "BOTTOMLEFT", 0, -4)
    detailMeta:SetPoint("RIGHT", detailHeader, "RIGHT", -2, 0)
    detailMeta:SetJustifyH("LEFT")
    detailMeta:SetWordWrap(false)
    f.detailMeta = detailMeta

    local detailNote = detailHeader:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    detailNote:SetPoint("BOTTOMLEFT", detailHeader, "BOTTOMLEFT", 4, 4)
    detailNote:SetPoint("RIGHT", detailHeader, "RIGHT", -2, 0)
    detailNote:SetJustifyH("LEFT")
    detailNote:SetWordWrap(false)
    f.detailNote = detailNote

    local banner = CreateFrame("Frame", nil, rightInset)
    banner:SetPoint("TOPLEFT", detailHeader, "BOTTOMLEFT", 0, -2)
    banner:SetPoint("TOPRIGHT", detailHeader, "BOTTOMRIGHT", 0, -2)
    banner:SetHeight(24)

    local bannerBg = banner:CreateTexture(nil, "BACKGROUND")
    bannerBg:SetAllPoints()
    bannerBg:SetColorTexture(0.2, 0.2, 0.2, 0.5)
    f.bannerBg = bannerBg

    local bannerText = banner:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    bannerText:SetPoint("LEFT", banner, "LEFT", 8, 0)
    bannerText:SetPoint("RIGHT", banner, "RIGHT", -8, 0)
    bannerText:SetJustifyH("LEFT")
    bannerText:SetWordWrap(false)
    f.bannerText = bannerText
    f.banner = banner

    -- Column headers
    local colHeader = CreateFrame("Frame", nil, rightInset)
    colHeader:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -4)
    colHeader:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", -22, -4)
    colHeader:SetHeight(18)

    local hType = colHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hType:SetPoint("LEFT", colHeader, "LEFT", 6, 0)
    hType:SetWidth(68)
    hType:SetJustifyH("LEFT")
    hType:SetText("Type")

    local hPlayer = colHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hPlayer:SetPoint("LEFT", hType, "RIGHT", 4, 0)
    hPlayer:SetWidth(160)
    hPlayer:SetJustifyH("LEFT")
    hPlayer:SetText("Player")

    local hRoll = colHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hRoll:SetPoint("LEFT", hPlayer, "RIGHT", 4, 0)
    hRoll:SetWidth(78)
    hRoll:SetJustifyH("RIGHT")
    hRoll:SetText("Roll")

    local hInfo = colHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    hInfo:SetPoint("LEFT", hRoll, "RIGHT", 10, 0)
    hInfo:SetPoint("RIGHT", colHeader, "RIGHT", -6, 0)
    hInfo:SetJustifyH("RIGHT")
    hInfo:SetText("Info")
    f.colHeader = colHeader

    local rollScroll = CreateNativeScrollFrame(FRAME_NAME .. "RollScroll", rightInset)
    rollScroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", -2, -2)
    rollScroll:SetPoint("BOTTOMRIGHT", rightInset, "BOTTOMRIGHT", -26, 6)
    f.rollScroll = rollScroll

    local rollContent = CreateFrame("Frame", nil, rollScroll)
    rollContent:SetSize(424, 300)
    rollScroll:SetScrollChild(rollContent)
    f.rollContent = rollContent

    local detailEmpty = rightInset:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    detailEmpty:SetPoint("CENTER", rightInset, "CENTER", 0, 0)
    detailEmpty:SetWidth(360)
    detailEmpty:SetJustifyH("CENTER")
    detailEmpty:SetWordWrap(true)
    local emptyMsg = "Select a loot roll on the left to inspect all rolls.\nUse /hc loot test to generate sample rolls."
    detailEmpty:SetText(emptyMsg)
    f.detailEmpty = detailEmpty

    f.rollRows = {}
    for i = 1, MAX_ROLL_ROWS do
        f.rollRows[i] = CreateRollRow(rollContent, i)
    end

    -- Footer bar
    local footerLeft = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerLeft:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 11)
    f.footerLeft = footerLeft

    local function PageButton(label, offset, delta)
        local button = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        button:SetSize(38, 20)
        button:SetText(label)
        button:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", offset, 7)
        button:SetScript("OnClick", function()
            page = page + delta
            state.selectedSessionId = nil
            itemScroll:SetVerticalScroll(0)
            UI:Refresh()
        end)
        return button
    end
    f.prev = PageButton("<", 208, -1)
    f.nextPage = PageButton(">", 250, 1)
    local footerRight = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 11)
    footerRight:SetText("Hover: Tooltip  |  Shift-Click: Link  |  Ctrl-Click: Preview")

    CreateModeTabs(f)

    local db = ns.module and ns.module.db
    if db and db.windowPos then
        local pos = db.windowPos
        if pos.point and pos.relPoint and pos.x and pos.y then
            f:ClearAllPoints()
            f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
        end
    end

    f:Hide()
    f:SetScript("OnHide", function()
        UI:ReleaseRows()
    end)
    mainFrame = f
    return f
end

local function RenderDetailPane(f, session)
    local Tracker = ns.Tracker
    if not session then
        for _, row in ipairs(f.rollRows) do
            row.sessionData, row.rollData = nil, nil
        end
        f.detailHeader:Hide()
        f.banner:Hide()
        f.colHeader:Hide()
        f.rollScroll:Hide()
        f.detailEmpty:Show()
        return
    end

    f.detailEmpty:Hide()
    f.detailHeader:Show()
    f.banner:Show()
    f.colHeader:Show()
    f.rollScroll:Show()

    local qRgb = Tracker.QUALITY_RGB[session.itemQuality or 1] or Tracker.QUALITY_RGB[1]
    f.detailIcon:SetTexture(session.itemIcon or 134400)
    f.detailBorder:SetVertexColor(qRgb[1], qRgb[2], qRgb[3], 0.95)

    local qHex = Tracker:GetQualityColorHex(session.itemQuality)
    local titleStr = qHex .. tostring(session.itemName or "Unknown Item") .. "|r"
    if (session.itemCount or 1) > 1 then
        titleStr = titleStr .. "  |cffffffffx" .. tostring(session.itemCount) .. "|r"
    end
    f.detailTitle:SetText(titleStr)

    local modeStr = (session.mode == "master") and "Master Loot" or "Group Loot"
    local timeStr = Tracker:FormatClock(session.startedAt, true)
    local zoneStr = session.zone or "Unknown"
    local charStr = session.character or ""
    local metaLine = string.format("%s  |  %s  |  %s  |  %s", modeStr, zoneStr, timeStr, charStr)
    f.detailMeta:SetText(metaLine)

    if session.mode == "master" then
        f.mlActionBtn:SetShown(not session.isTest)
        f.mlActionBtn:SetText(session.status == "active" and "Close Rolls" or "Reopen")
        if session.unlinked then
            f.detailNote:SetText("|cffffcc33Unlinked /roll session|r  (will auto-link if item is awarded)")
        elseif session.announcedBy then
            local notePart = session.note and (': "' .. session.note .. '"') or ""
            f.detailNote:SetText("Announced by " .. Tracker:FormatPlayerName(session.announcedBy) .. notePart)
        else
            f.detailNote:SetText(session.note and ("Note: " .. session.note) or "")
        end
    else
        f.mlActionBtn:Hide()
        f.detailNote:SetText(Tracker:GetTallyText(session))
    end

    local rows, meta = Tracker:GetSortedRolls(session)

    -- Status / Winner banner
    if session.status == "passed" then
        f.bannerBg:SetColorTexture(0.25, 0.25, 0.25, 0.6)
        f.bannerText:SetText("|cffaaaaaaEveryone passed on this item.|r")
    elseif session.winners and #session.winners > 0 then
        f.bannerBg:SetColorTexture(0.45, 0.34, 0.08, 0.65)
        local wParts = {}
        for _, w in ipairs(session.winners) do
            local rStr = w.roll and (" (" .. tostring(w.roll) .. ")") or ""
            tinsert(wParts, Tracker:FormatPlayerName(w.player, w.classFile) .. rStr)
        end
        local verb = (session.mode == "master") and "Awarded to: " or "Winner: "
        local text = verb .. table.concat(wParts, ", ")
        if session.mode == "master" and meta.highestRoller then
            local w0 = session.winners[1]
            if w0 and w0.player ~= meta.highestRoller then
                local highestName = Tracker:FormatPlayerName(meta.highestRoller)
                local suffix = string.format("   |cffcccccc(Highest: %s %d)|r", highestName, meta.highestRoll or 0)
                text = text .. suffix
            end
        end
        f.bannerText:SetText(text)
    elseif session.mode == "master" and #meta.tiedNames > 1 then
        f.bannerBg:SetColorTexture(0.55, 0.28, 0.05, 0.75)
        local tieMsg = string.format("|cffffbb33TIE at %d:|r %s", meta.topRoll or 0, table.concat(meta.tiedNames, ", "))
        f.bannerText:SetText(tieMsg)
    elseif session.status == "active" then
        f.bannerBg:SetColorTexture(0.08, 0.35, 0.14, 0.6)
        f.bannerText:SetText("|cff33ff66Rolling in progress...|r  " .. Tracker:GetTallyText(session))
    elseif session.status == "pending" then
        f.bannerBg:SetColorTexture(0.40, 0.32, 0.08, 0.6)
        f.bannerText:SetText("|cffffcc33Rolls closed - awaiting item award.|r")
    else
        f.bannerBg:SetColorTexture(0.22, 0.22, 0.22, 0.55)
        f.bannerText:SetText("|cff999999Session expired without a recorded winner.|r")
    end

    local count = math.min(#rows, MAX_ROLL_ROWS)
    for i = 1, MAX_ROLL_ROWS do
        local row = f.rollRows[i]
        if i <= count then
            local r = rows[i]
            row.rollData = r
            row.sessionData = session
            local muted = (session.mode == "group" and (r.choice == "pass" or r.choice == "autopass"))

            if session.mode == "group" then
                row.typeText:SetText(CHOICE_BADGE_COLORS[r.choice] or CHOICE_BADGE_COLORS.undecided)
                row.playerText:SetText(Tracker:FormatPlayerName(r.player, r.classFile))
                row.rollText:SetText(r.roll and tostring(r.roll) or "-")
                if r.isWinner then
                    row.infoText:SetText("|cffFFD100Winner|r")
                    row.bg:SetColorTexture(0.95, 0.78, 0.25, 0.14)
                else
                    row.infoText:SetText(r.choice == "autopass" and "Auto-passed" or "")
                    row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)
                end
                row:SetAlpha(muted and 0.58 or 1.0)
            else
                row:SetAlpha(1.0)
                if r.category == "os" then
                    row.typeText:SetText("|cff4da6ff[OS]|r")
                elseif r.category == "irregular" then
                    row.typeText:SetText("|cffff4444[!]|r")
                else
                    local rankColor = (r.rank == 1) and "|cffFFD100" or "|cffcccccc"
                    row.typeText:SetText(string.format("%s#%d|r", rankColor, r.rank or 0))
                end

                row.playerText:SetText(Tracker:FormatPlayerName(r.player, r.classFile))
                if r.min ~= 1 or r.max ~= 100 then
                    row.rollText:SetText(string.format("%d |cff888888(%d-%d)|r", r.roll, r.min or 1, r.max or 100))
                else
                    row.rollText:SetText(tostring(r.roll))
                end

                local infos = {}
                if r.isWinner then
                    tinsert(infos, "|cffFFD100Awarded|r")
                end
                if r.duplicates and #r.duplicates > 0 then
                    tinsert(infos, string.format("|cffff9900+%d dup|r", r.duplicateCount or #r.duplicates))
                end
                row.infoText:SetText(table.concat(infos, " "))

                if r.isWinner then
                    row.bg:SetColorTexture(0.95, 0.78, 0.25, 0.16)
                elseif r.category == "irregular" then
                    row.bg:SetColorTexture(0.65, 0.12, 0.12, 0.18)
                else
                    row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.01)
                end
            end
            row:Show()
        else
            row.rollData = nil
            row.sessionData = nil
            row:Hide()
        end
    end

    f.rollContent:SetHeight(math.max(240, count * ROLL_ROW_HEIGHT + 8))
end

function UI:ReleaseRows()
    if not mainFrame then
        return
    end
    for _, row in ipairs(mainFrame.itemRows) do
        row.session, row.summary = nil, nil
        row:Hide()
    end
    for _, row in ipairs(mainFrame.rollRows) do
        row.sessionData, row.rollData = nil, nil
        row:Hide()
    end
end
function UI:Refresh()
    if not mainFrame or not mainFrame:IsShown() then
        return
    end
    local Tracker = ns.Tracker
    mainFrame.groupText:SetText(Tracker:GetGroupSummary())

    local allHistory = Tracker:GetDisplayHistory()
    local filtered = {}
    local selected
    for _, s in ipairs(allHistory) do
        if MatchesFilters(s) then
            tinsert(filtered, s)
            if s.id == state.selectedSessionId then
                selected = s
                page = math.ceil(#filtered / MAX_ITEM_ROWS)
            end
        end
    end
    local pages = math.max(1, math.ceil(#filtered / MAX_ITEM_ROWS))
    page = math.max(1, math.min(page, pages))
    local first = (page - 1) * MAX_ITEM_ROWS
    selected = selected or filtered[first + 1]
    state.selectedSessionId = selected and selected.id
    mainFrame.prev:SetEnabled(page > 1)
    mainFrame.nextPage:SetEnabled(page < pages)
    local count = math.min(#filtered - first, MAX_ITEM_ROWS)
    for i = 1, MAX_ITEM_ROWS do
        local row = mainFrame.itemRows[i]
        if i <= count then
            local s = filtered[first + i]
            local summary = Tracker:GetSummary(s)
            if row.summary ~= summary then
                row.summary = summary
                row.session = s
                local qRgb = Tracker.QUALITY_RGB[s.itemQuality or 1] or Tracker.QUALITY_RGB[1]
                row.icon:SetTexture(s.itemIcon or 134400)
                row.border:SetVertexColor(qRgb[1], qRgb[2], qRgb[3], 0.95)

                local qHex = Tracker:GetQualityColorHex(s.itemQuality)
                local nameStr = s.itemName or "Unknown Item"
                if (s.itemCount or 1) > 1 then
                    nameStr = nameStr .. " x" .. tostring(s.itemCount)
                end
                row.nameText:SetText(qHex .. nameStr .. "|r")
                row.timeText:SetText(Tracker:FormatClock(s.startedAt, false))

                local modeTag = (s.mode == "master") and "|cffE87A30[ML]|r" or "|cff4da6ff[GL]|r"
                local st = STATUS_META[s.status] or STATUS_META.expired
                row.metaText:SetText(
                    string.format("%s %s%s|r  %s", modeTag, st.color, st.text, Tracker:GetTallyText(s))
                )
                row.previewText:SetText(Tracker:GetInlinePreview(s))
            end
            if selected and s.id == selected.id then
                row.selectedTex:Show()
            else
                row.selectedTex:Hide()
            end
            row:Show()
        else
            row.summary = nil
            row.session = nil
            row:Hide()
        end
    end

    if count == 0 then
        if #allHistory == 0 then
            mainFrame.itemEmpty:SetText("No loot rolls saved yet.\nUse /hc loot test to load samples.")
        else
            mainFrame.itemEmpty:SetText("No rolls match your current filters.")
        end
        mainFrame.itemEmpty:Show()
    else
        mainFrame.itemEmpty:Hide()
    end

    mainFrame.itemContent:SetHeight(math.max(300, count * ITEM_ROW_HEIGHT + 8))
    mainFrame.footerLeft:SetText(
        string.format(
            "%s%d-%d / %d",
            selected and selected.isTest and "Test " or "",
            count > 0 and first + 1 or 0,
            first + count,
            #filtered
        )
    )

    RenderDetailPane(mainFrame, selected)
end

function UI:Show()
    if not ns.module.enabled then
        return
    end
    local f = EnsureMainFrame()
    f:Show()
    self:Refresh()
end

function UI:Hide()
    if mainFrame then
        mainFrame:Hide()
    end
end

function UI:Toggle()
    if not ns.module.enabled then
        return
    end
    local f = EnsureMainFrame()
    if f:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

function UI:IsShown()
    return mainFrame and mainFrame:IsShown() and true or false
end

function UI:ShowSession(sessionId)
    if sessionId > 0 then
        ns.Tracker:EndPreview()
    end
    state.selectedSessionId = sessionId
    self:Show()
end
