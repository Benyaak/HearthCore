local _, ns = ...

local UI = {}
ns.UI = UI

local FRAME_NAME = "HearthCoreBiSFrame"
local FRAME_WIDTH = 790
local FRAME_HEIGHT = 530
local SLOT_ROW_HEIGHT = 38
local ITEM_ROW_HEIGHT = 52
local MAX_VISIBLE_CANDIDATES = 25

local mainFrame = nil
local state = {
    specKey = nil,
    level = nil,
    selectedSlotKey = "HEAD",
    results = nil,
    isCustomWeights = false,
    modifiedWeightCount = 0,
}

local QUALITY_RGB = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 },
}

local function GetClassColorHex(classToken)
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] then
        local c = RAID_CLASS_COLORS[classToken]
        if c.colorStr then
            return "|c" .. c.colorStr
        end
        return string.format(
            "|cff%02x%02x%02x",
            math.floor((c.r or 1) * 255 + 0.5),
            math.floor((c.g or 1) * 255 + 0.5),
            math.floor((c.b or 1) * 255 + 0.5)
        )
    end
    return "|cffffffff"
end

local function GetItemNameAndIcon(itemId, fallbackName, fallbackIcon)
    local name, icon
    if C_Item and C_Item.GetItemInfo then
        local n, _, _, _, _, _, _, _, _, tex = C_Item.GetItemInfo(itemId)
        name, icon = n, tex
    elseif GetItemInfo then
        local n, _, _, _, _, _, _, _, _, tex = GetItemInfo(itemId)
        name, icon = n, tex
    end
    if not icon and C_Item and C_Item.GetItemIconByID then
        icon = C_Item.GetItemIconByID(itemId)
    elseif not icon and GetItemIcon then
        icon = GetItemIcon(itemId)
    end
    return name or fallbackName or ("Item #" .. tostring(itemId)), icon or fallbackIcon or 134400, name ~= nil
end

local pendingItems = {}
local function RequestItemDataAsync(itemId)
    if not itemId or pendingItems[itemId] then
        return
    end
    if Item and Item.CreateFromItemID then
        local ok, obj = pcall(Item.CreateFromItemID, Item, itemId)
        if ok and obj and obj.ContinueOnItemLoad then
            pendingItems[itemId] = true
            obj:ContinueOnItemLoad(function()
                pendingItems[itemId] = nil
                if mainFrame and mainFrame:IsShown() then
                    UI:UpdateLoadedItem(itemId)
                end
            end)
            return
        end
    end
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemId)
    end
end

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
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local mod = ns.module
        if mod and mod.db then
            local point, _, relPoint, x, y = self:GetPoint()
            mod.db.windowPos = { point = point, relPoint = relPoint, x = x, y = y }
        end
        if ns.WeightsUI and ns.WeightsUI:IsShown() then
            ns.WeightsUI:UpdateAnchor(self)
        end
    end)
    f:SetScript("OnHide", function()
        if ns.WeightsUI then
            ns.WeightsUI:OnMainFrameHide()
        end
    end)

    -- Hide default inner inset if ButtonFrameTemplate created one so we control our 2-pane insets cleanly
    if f.Inset and f.Inset.Hide then
        f.Inset:Hide()
    end

    tinsert(UISpecialFrames, FRAME_NAME)
    return f
end

local function CreateSpecTabs(frame, classToken)
    if frame.specTabs then
        for _, tab in ipairs(frame.specTabs) do
            tab:Hide()
            tab:SetParent(nil)
        end
    end
    frame.specTabs = {}

    local specs = ns.Specs:GetClassSpecs(classToken)
    local prevTab = nil
    for idx, spec in ipairs(specs) do
        local tabName = FRAME_NAME .. "Tab" .. tostring(idx)
        local tab = _G[tabName]
        if not tab then
            local ok, created = pcall(CreateFrame, "Button", tabName, frame, "PanelTabButtonTemplate")
            if not ok or not created then
                ok, created = pcall(CreateFrame, "Button", tabName, frame, "CharacterFrameTabButtonTemplate")
            end
            if not ok or not created then
                created = CreateFrame("Button", tabName, frame, "UIPanelButtonTemplate")
                created.isFallbackButton = true
                created:SetHeight(24)
            end
            tab = created
        else
            tab:SetParent(frame)
            tab:Show()
        end

        tab:SetID(idx)
        tab.specKey = spec.key
        tab:SetText(spec.name)
        tab:ClearAllPoints()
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
            UI:SelectSpec(self.specKey)
        end)

        tab:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(spec.name, 1, 1, 1)
            GameTooltip:AddLine("Role: " .. spec.role, 0.85, 0.85, 0.85)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        tinsert(frame.specTabs, tab)
        prevTab = tab
    end

    if PanelTemplates_SetNumTabs and #frame.specTabs > 0 and not frame.specTabs[1].isFallbackButton then
        pcall(PanelTemplates_SetNumTabs, frame, #frame.specTabs)
    end
end

local function UpdateTabSelection(frame)
    if not frame or not frame.specTabs then
        return
    end
    local activeIdx = 1
    for idx, tab in ipairs(frame.specTabs) do
        local isSelected = (tab.specKey == state.specKey)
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
    if PanelTemplates_SetTab and frame.specTabs[1] and not frame.specTabs[1].isFallbackButton then
        pcall(PanelTemplates_SetTab, frame, activeIdx)
    end
end

local function CreateSlotRow(parent, index, slotInfo)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(218, SLOT_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -((index - 1) * SLOT_ROW_HEIGHT) - 2)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if index % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.03)
    else
        bg:SetColorTexture(0, 0, 0, 0.0)
    end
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
    hl:SetAlpha(0.35)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(slotInfo.icon)
    row.icon = icon

    local border = row:CreateTexture(nil, "OVERLAY")
    border:SetSize(30, 30)
    border:SetPoint("CENTER", icon, "CENTER", 0, 0)
    border:SetTexture("Interface\\Common\\WhiteIconFrame")
    border:SetVertexColor(0.5, 0.5, 0.5, 0.85)
    row.border = border

    local slotLabel = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    slotLabel:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
    slotLabel:SetWidth(122)
    slotLabel:SetJustifyH("LEFT")
    slotLabel:SetWordWrap(false)
    slotLabel:SetText(slotInfo.name)
    row.slotLabel = slotLabel

    local itemLabel = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    itemLabel:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 1)
    itemLabel:SetPoint("RIGHT", row, "RIGHT", -44, 0)
    itemLabel:SetJustifyH("LEFT")
    itemLabel:SetWordWrap(false)
    row.itemLabel = itemLabel

    local badge = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    badge:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    badge:SetJustifyH("RIGHT")
    row.badge = badge

    row.slotKey = slotInfo.key
    row:SetScript("OnClick", function(self)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        UI:SelectSlot(self.slotKey)
    end)

    return row
end

local function CreateCandidateRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(486, ITEM_ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, -((index - 1) * ITEM_ROW_HEIGHT) - 2)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    if index % 2 == 0 then
        bg:SetColorTexture(1, 1, 1, 0.035)
    else
        bg:SetColorTexture(0, 0, 0, 0.0)
    end
    row.bg = bg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.3)

    local rankText = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    rankText:SetPoint("LEFT", row, "LEFT", 6, 0)
    rankText:SetWidth(26)
    rankText:SetJustifyH("CENTER")
    row.rankText = rankText

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", rankText, "RIGHT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local border = row:CreateTexture(nil, "OVERLAY")
    border:SetSize(38, 38)
    border:SetPoint("CENTER", icon, "CENTER", 0, 0)
    border:SetTexture("Interface\\Common\\WhiteIconFrame")
    row.border = border

    local nameText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    nameText:SetPoint("RIGHT", row, "RIGHT", -72, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    local metaText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    metaText:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    metaText:SetPoint("RIGHT", row, "RIGHT", -72, 0)
    metaText:SetJustifyH("LEFT")
    metaText:SetWordWrap(false)
    row.metaText = metaText

    local sourceText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sourceText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    sourceText:SetPoint("RIGHT", row, "RIGHT", -72, 0)
    sourceText:SetJustifyH("LEFT")
    sourceText:SetWordWrap(false)
    row.sourceText = sourceText

    local scoreText = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    scoreText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -7)
    scoreText:SetJustifyH("RIGHT")
    row.scoreText = scoreText

    local deltaText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    deltaText:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 8)
    deltaText:SetJustifyH("RIGHT")
    row.deltaText = deltaText

    row:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry or not entry.item then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. tostring(entry.item.id))
        GameTooltip:AddLine(" ")
        local headerTitle = state.isCustomWeights and "|cffE87A30HearthCore BiS (Custom)|r"
            or "|cffE87A30HearthCore BiS|r"
        GameTooltip:AddDoubleLine(
            headerTitle,
            string.format("Score: %.1f (%.0f%% of Best)", entry.score, entry.pctOfBest),
            1,
            0.82,
            0,
            1,
            1,
            1
        )
        if entry.item.fx then
            GameTooltip:AddLine("Effect: " .. entry.item.fx, 0.2, 1.0, 0.2, true)
        end
        if entry.sources and #entry.sources > 0 then
            GameTooltip:AddLine("Obtained from:", 1, 0.82, 0)
            for _, src in ipairs(entry.sources) do
                GameTooltip:AddLine("  " .. ns.Engine:FormatSource(src), 0.9, 0.9, 0.9, true)
            end
        end
        GameTooltip:Show()
        if IsShiftKeyDown and IsShiftKeyDown() and GameTooltip_ShowCompareItem then
            pcall(GameTooltip_ShowCompareItem, GameTooltip)
        end
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row:SetScript("OnClick", function(self)
        local entry = self.entry
        if not entry or not entry.item then
            return
        end
        local itemLink = select(2, (C_Item and C_Item.GetItemInfo or GetItemInfo)(entry.item.id))
        if not itemLink then
            itemLink = "item:" .. tostring(entry.item.id)
        end
        if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
            ChatEdit_InsertLink(itemLink)
        elseif IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
            DressUpItemLink(itemLink)
        end
    end)

    row:Hide()
    return row
end

local function EnsureMainFrame()
    if mainFrame then
        return mainFrame
    end

    local f = CreateBaseWindow()
    SetFrameTitle(f, "HearthCore - Best in Slot")

    -- Level & Stat Weight controls anchored right-to-left on top header area
    local maxLvlBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    maxLvlBtn:SetSize(32, 22)
    maxLvlBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -30)
    maxLvlBtn:SetText("60")
    maxLvlBtn:SetScript("OnClick", function()
        UI:SetLevel(60)
    end)

    local myLvlBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    myLvlBtn:SetSize(52, 22)
    myLvlBtn:SetPoint("RIGHT", maxLvlBtn, "LEFT", -3, 0)
    myLvlBtn:SetText("My Lvl")
    myLvlBtn:SetScript("OnClick", function()
        UI:SetLevel(UnitLevel("player") or 60)
    end)

    local plusBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    plusBtn:SetSize(20, 22)
    plusBtn:SetPoint("RIGHT", myLvlBtn, "LEFT", -5, 0)
    plusBtn:SetText("+")
    plusBtn:SetScript("OnClick", function()
        UI:SetLevel((state.level or 60) + 1)
    end)

    local levelBox = CreateFrame("EditBox", FRAME_NAME .. "LevelBox", f, "InputBoxTemplate")
    levelBox:SetSize(30, 22)
    levelBox:SetPoint("RIGHT", plusBtn, "LEFT", -4, 0)
    levelBox:SetAutoFocus(false)
    levelBox:SetNumeric(true)
    levelBox:SetMaxLetters(2)
    levelBox:SetJustifyH("CENTER")
    levelBox:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        local val = tonumber(self:GetText())
        if val then
            UI:SetLevel(val)
        else
            self:SetText(tostring(state.level or 60))
        end
    end)
    levelBox:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(state.level or 60))
        self:ClearFocus()
    end)
    f.levelBox = levelBox

    local minusBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    minusBtn:SetSize(20, 22)
    minusBtn:SetPoint("RIGHT", levelBox, "LEFT", -8, 0)
    minusBtn:SetText("-")
    minusBtn:SetScript("OnClick", function()
        UI:SetLevel((state.level or 60) - 1)
    end)

    local levelLabel = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    levelLabel:SetPoint("RIGHT", minusBtn, "LEFT", -5, 0)
    levelLabel:SetText("Lvl:")

    local weightsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    weightsBtn:SetSize(104, 22)
    weightsBtn:SetPoint("RIGHT", levelLabel, "LEFT", -10, 0)
    weightsBtn:SetText("Stat Weights")
    weightsBtn:SetScript("OnClick", function()
        if ns.WeightsUI then
            ns.WeightsUI:Toggle(f)
        end
    end)
    weightsBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Stat Weights", 1, 1, 1)
        GameTooltip:AddLine("Edit stat weight scales for the active specialization.", 0.9, 0.9, 0.9, true)
        if state.isCustomWeights then
            GameTooltip:AddLine(
                string.format("Custom scale active (%d edited).", state.modifiedWeightCount or 0),
                0.91,
                0.48,
                0.19
            )
        else
            GameTooltip:AddLine("Currently using spec default weights.", 0.7, 0.7, 0.7)
        end
        GameTooltip:Show()
    end)
    weightsBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    f.weightsBtn = weightsBtn

    -- Top character & role subtitle bar
    local charInfo = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    charInfo:SetPoint("TOPLEFT", f, "TOPLEFT", 68, -32)
    charInfo:SetPoint("RIGHT", weightsBtn, "LEFT", -8, 0)
    charInfo:SetJustifyH("LEFT")
    charInfo:SetWordWrap(false)
    f.charInfoText = charInfo

    -- Source filter strip (native UICheckButtonTemplate checkboxes)
    local filterBar = CreateFrame("Frame", nil, f)
    filterBar:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -58)
    filterBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -58)
    filterBar:SetHeight(24)

    f.filterChecks = {}
    local fx = 0
    for idx, srcInfo in ipairs(ns.Engine.SOURCE_TYPES) do
        local cbName = FRAME_NAME .. "FilterCB" .. tostring(idx)
        local cb = CreateFrame("CheckButton", cbName, filterBar, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb:SetPoint("LEFT", filterBar, "LEFT", fx, 0)
        local labelRegion = cb.Text or _G[cbName .. "Text"]
        local labelStr = srcInfo.shortLabel or srcInfo.label
        if labelRegion then
            labelRegion:SetFontObject("GameFontHighlightSmall")
            labelRegion:SetText(labelStr)
            labelRegion:ClearAllPoints()
            labelRegion:SetPoint("LEFT", cb, "RIGHT", 1, 0)
        end
        cb.filterKey = srcInfo.key
        cb:SetScript("OnClick", function(self)
            local mod = ns.module
            if mod and mod.db and mod.db.sourceFilters then
                mod.db.sourceFilters[self.filterKey] = self:GetChecked() and true or false
            end
            UI:Recalculate()
        end)
        tinsert(f.filterChecks, cb)
        local textW = math.max(#labelStr * 6.2, labelRegion and labelRegion:GetStringWidth() or 0)
        fx = fx + 24 + textW + 10
    end

    -- Phase 2 toggle on far right of filter strip
    local p2Name = FRAME_NAME .. "Phase2CB"
    local p2cb = CreateFrame("CheckButton", p2Name, filterBar, "UICheckButtonTemplate")
    p2cb:SetSize(22, 22)
    p2cb:SetPoint("RIGHT", filterBar, "RIGHT", -56, 0)
    local p2Text = p2cb.Text or _G[p2Name .. "Text"]
    if p2Text then
        p2Text:SetFontObject("GameFontNormalSmall")
        p2Text:SetText("Phase 2")
        p2Text:ClearAllPoints()
        p2Text:SetPoint("LEFT", p2cb, "RIGHT", 1, 0)
    end
    p2cb:SetScript("OnClick", function(self)
        local mod = ns.module
        if mod and mod.db then
            mod.db.includePhase2 = self:GetChecked() and true or false
        end
        UI:Recalculate()
    end)
    f.phase2Check = p2cb

    -- Left Pane: Equipment Slots (native InsetFrameTemplate)
    local leftInset = CreateInsetBox(f)
    leftInset:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -88)
    leftInset:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 32)
    leftInset:SetWidth(248)

    local slotScroll = CreateNativeScrollFrame(FRAME_NAME .. "SlotScroll", leftInset)
    slotScroll:SetPoint("TOPLEFT", leftInset, "TOPLEFT", 4, -6)
    slotScroll:SetPoint("BOTTOMRIGHT", leftInset, "BOTTOMRIGHT", -26, 6)

    local slotContent = CreateFrame("Frame", nil, slotScroll)
    slotContent:SetSize(222, #ns.Engine.DISPLAY_SLOTS * SLOT_ROW_HEIGHT + 8)
    slotScroll:SetScrollChild(slotContent)

    f.slotRows = {}
    for idx, slotInfo in ipairs(ns.Engine.DISPLAY_SLOTS) do
        f.slotRows[slotInfo.key] = CreateSlotRow(slotContent, idx, slotInfo)
    end

    -- Right Pane: Ranked BiS Candidates & Sources (native InsetFrameTemplate)
    local rightInset = CreateInsetBox(f)
    rightInset:SetPoint("TOPLEFT", leftInset, "TOPRIGHT", 8, 0)
    rightInset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 32)

    -- Right pane header strip (selected slot + currently equipped summary)
    local rightHeader = CreateFrame("Frame", nil, rightInset)
    rightHeader:SetPoint("TOPLEFT", rightInset, "TOPLEFT", 8, -6)
    rightHeader:SetPoint("TOPRIGHT", rightInset, "TOPRIGHT", -8, -6)
    rightHeader:SetHeight(44)

    local slotTitle = rightHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    slotTitle:SetPoint("TOPLEFT", rightHeader, "TOPLEFT", 2, -1)
    f.rightSlotTitle = slotTitle

    local adviceText = rightHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    adviceText:SetPoint("TOPRIGHT", rightHeader, "TOPRIGHT", -4, -4)
    adviceText:SetJustifyH("RIGHT")
    f.rightAdviceText = adviceText

    local equippedSummary = rightHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    equippedSummary:SetPoint("BOTTOMLEFT", rightHeader, "BOTTOMLEFT", 2, 4)
    equippedSummary:SetPoint("BOTTOMRIGHT", rightHeader, "BOTTOMRIGHT", -4, 4)
    equippedSummary:SetJustifyH("LEFT")
    equippedSummary:SetWordWrap(false)
    f.rightEquippedText = equippedSummary

    local divider = rightInset:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", rightHeader, "BOTTOMLEFT", 0, -2)
    divider:SetPoint("TOPRIGHT", rightHeader, "BOTTOMRIGHT", 0, -2)
    divider:SetColorTexture(0.6, 0.5, 0.3, 0.35)

    local itemScroll = CreateNativeScrollFrame(FRAME_NAME .. "ItemScroll", rightInset)
    itemScroll:SetPoint("TOPLEFT", rightHeader, "BOTTOMLEFT", -2, -6)
    itemScroll:SetPoint("BOTTOMRIGHT", rightInset, "BOTTOMRIGHT", -26, 6)
    f.itemScroll = itemScroll

    local itemContent = CreateFrame("Frame", nil, itemScroll)
    itemContent:SetSize(490, 400)
    itemScroll:SetScrollChild(itemContent)
    f.itemContent = itemContent

    local emptyText = itemContent:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyText:SetPoint("CENTER", itemScroll, "CENTER", 0, 20)
    emptyText:SetWidth(420)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetText("No matching items found for the selected level and source filters.")
    emptyText:Hide()
    f.emptyText = emptyText

    f.candidateRows = {}
    for idx = 1, MAX_VISIBLE_CANDIDATES do
        f.candidateRows[idx] = CreateCandidateRow(itemContent, idx)
    end

    -- Footer bar
    local footerLeft = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerLeft:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 11)
    f.footerLeft = footerLeft

    local footerRight = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    footerRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 11)
    footerRight:SetText("Hover: Compare Tooltip  |  Shift-Click: Link  |  Ctrl-Click: Preview")

    -- Restore saved position if present
    local mod = ns.module
    if mod and mod.db and mod.db.windowPos then
        local pos = mod.db.windowPos
        if pos.point and pos.relPoint and pos.x and pos.y then
            f:ClearAllPoints()
            f:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
        end
    end

    f:Hide()
    mainFrame = f
    return f
end

function UI:SyncFilterControls()
    if not mainFrame then
        return
    end
    local mod = ns.module
    local filters = mod and mod.db and mod.db.sourceFilters or {}
    for _, cb in ipairs(mainFrame.filterChecks or {}) do
        cb:SetChecked(filters[cb.filterKey] ~= false)
    end
    if mainFrame.phase2Check then
        mainFrame.phase2Check:SetChecked(mod and mod.db and mod.db.includePhase2 and true or false)
    end
end

function UI:UpdateLoadedItem(id)
    for key, row in pairs(mainFrame.slotRows) do
        local res = state.results[key]
        local top = res and res.candidates[1]
        if top and top.item.id == id and not res.coveredByTwoHand then
            local name, icon = GetItemNameAndIcon(id, top.item.n, res.slot.icon)
            row.icon:SetTexture(icon)
            row.itemLabel:SetText(ns.Engine:GetQualityColor(top.item.q) .. name .. "|r")
        end
    end
    for _, row in ipairs(mainFrame.candidateRows) do
        local e = row.entry
        if e and e.item.id == id then
            local name, icon = GetItemNameAndIcon(id, e.item.n)
            row.icon:SetTexture(icon)
            local tag = e.isEquipped and "  |cff33ff33[Equipped]|r" or e.inBags and "  |cff4fc3f7[In Bags]|r" or ""
            row.nameText:SetText(ns.Engine:GetQualityColor(e.item.q) .. name .. "|r" .. tag)
        end
    end
end

function UI:RenderSlotList()
    if not mainFrame or not state.results then
        return
    end
    for _, slotInfo in ipairs(ns.Engine.DISPLAY_SLOTS) do
        local row = mainFrame.slotRows[slotInfo.key]
        local res = state.results[slotInfo.key]
        if row and res then
            row.selectedTex:SetShown(slotInfo.key == state.selectedSlotKey)

            local top = res.candidates[1]
            if res.coveredByTwoHand then
                row.icon:SetTexture(slotInfo.icon)
                row.border:SetVertexColor(0.45, 0.45, 0.45, 0.8)
                row.itemLabel:SetText("|cff888888Covered by Two-Hand|r")
                row.badge:SetText("|cff8888882H|r")
            elseif top then
                local item = top.item
                local name, iconTex, ready = GetItemNameAndIcon(item.id, item.n, slotInfo.icon)
                row.icon:SetTexture(iconTex)
                local rgb = QUALITY_RGB[item.q or 1] or QUALITY_RGB[1]
                row.border:SetVertexColor(rgb[1], rgb[2], rgb[3], 0.9)
                row.itemLabel:SetText(ns.Engine:GetQualityColor(item.q) .. name .. "|r")

                if top.isEquipped or (res.equippedScore > 0 and res.equippedScore >= res.bestScore * 0.995) then
                    row.badge:SetText("|cff33ff33BiS|r")
                elseif top.inBags then
                    row.badge:SetText("|cff4fc3f7Bag|r")
                elseif top.deltaPct and top.deltaPct > 0.5 then
                    row.badge:SetText(string.format("|cff33ff33+%.0f%%|r", top.deltaPct))
                else
                    row.badge:SetText("")
                end

                if not ready then
                    RequestItemDataAsync(item.id, function()
                        UI:UpdateLoadedItem(item.id)
                    end)
                end
            else
                row.icon:SetTexture(slotInfo.icon)
                row.border:SetVertexColor(0.4, 0.4, 0.4, 0.7)
                row.itemLabel:SetText("|cff777777No items|r")
                row.badge:SetText("")
            end
        end
    end
end

function UI:RenderCandidateList(preserveScroll)
    if not mainFrame or not state.results then
        return
    end
    local res = state.results[state.selectedSlotKey]
    if not res then
        return
    end

    mainFrame.rightSlotTitle:SetText(res.slot.name)
    if res.weaponAdvice then
        mainFrame.rightAdviceText:SetText("|cffffd54f" .. res.weaponAdvice .. "|r")
    elseif res.coveredByTwoHand then
        mainFrame.rightAdviceText:SetText("|cff888888Recommended Main Hand is Two-Hand|r")
    else
        mainFrame.rightAdviceText:SetText("")
    end

    if res.equippedId then
        local eqFallback = res.equippedItem and res.equippedItem.n or ("Item #" .. tostring(res.equippedId))
        local eqName = GetItemNameAndIcon(res.equippedId, eqFallback, res.slot.icon)
        local eqColor = res.equippedItem and ns.Engine:GetQualityColor(res.equippedItem.q) or "|cffffffff"
        if res.equippedScore > 0 then
            local pct = (res.bestScore > 0) and (res.equippedScore / res.bestScore * 100) or 100
            mainFrame.rightEquippedText:SetText(
                string.format(
                    "Equipped: %s%s|r  |cffaaaaaa(Score %.1f - %.0f%% of BiS)|r",
                    eqColor,
                    eqName,
                    res.equippedScore,
                    pct
                )
            )
        else
            mainFrame.rightEquippedText:SetText(string.format("Equipped: %s%s|r", eqColor, eqName))
        end
    else
        mainFrame.rightEquippedText:SetText("|cff888888Equipped: Empty slot|r")
    end

    local candidates = res.candidates or {}
    local count = math.min(#candidates, MAX_VISIBLE_CANDIDATES)
    mainFrame.emptyText:SetShown(count == 0)

    for idx = 1, MAX_VISIBLE_CANDIDATES do
        local row = mainFrame.candidateRows[idx]
        local entry = candidates[idx]
        if entry then
            local item = entry.item
            row.entry = entry

            local rankColor = (idx == 1) and "|cffffd100" or "|cffcccccc"
            row.rankText:SetText(rankColor .. "#" .. tostring(idx) .. "|r")

            local name, iconTex, ready = GetItemNameAndIcon(item.id, item.n, res.slot.icon)
            row.icon:SetTexture(iconTex)
            local rgb = QUALITY_RGB[item.q or 1] or QUALITY_RGB[1]
            row.border:SetVertexColor(rgb[1], rgb[2], rgb[3], 0.95)

            local statusTag = ""
            if entry.isEquipped then
                statusTag = "  |cff33ff33[Equipped]|r"
            elseif entry.inBags then
                statusTag = "  |cff4fc3f7[In Bags]|r"
            end
            row.nameText:SetText(ns.Engine:GetQualityColor(item.q) .. name .. "|r" .. statusTag)

            local reqPrefix = item.re == 1 and "~Lvl " or "Req Lvl "
            local metaParts = {
                reqPrefix .. tostring(item.rl or 1),
                "iLvl " .. tostring(item.il or 0),
            }
            if item.dps and item.dps > 0 then
                tinsert(metaParts, string.format("%.1f DPS (%.2fs)", item.dps, item.spd or 0))
            end
            if item.pr then
                tinsert(metaParts, "Requires " .. (HearthCoreBiSData.professions[item.pr] or "profession"))
            end
            if item.fx then
                tinsert(metaParts, "|cff66dd66" .. item.fx .. "|r")
            end
            row.metaText:SetText(table.concat(metaParts, "  |  "))
            row.sourceText:SetText(ns.Engine:FormatAllSources(entry.sources))

            row.scoreText:SetText(string.format("%.1f", entry.score))
            if entry.isEquipped then
                row.deltaText:SetText("|cff33ff33Equipped|r")
            elseif entry.deltaPct then
                if entry.deltaPct > 0.5 then
                    row.deltaText:SetText(string.format("|cff33ff33+%.0f%%|r", entry.deltaPct))
                elseif entry.deltaPct < -0.5 then
                    row.deltaText:SetText(string.format("|cffff6666%.0f%%|r", entry.deltaPct))
                else
                    row.deltaText:SetText("|cffccccccEven|r")
                end
            else
                row.deltaText:SetText(string.format("|cffaaaaaa%.0f%% BiS|r", entry.pctOfBest))
            end

            if not ready then
                RequestItemDataAsync(item.id)
            end

            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end

    mainFrame.itemContent:SetHeight(math.max(340, count * ITEM_ROW_HEIGHT + 12))
    if not preserveScroll and mainFrame.itemScroll and mainFrame.itemScroll.SetVerticalScroll then
        mainFrame.itemScroll:SetVerticalScroll(0)
    end
end

function UI:RefreshInventory()
    if not self:IsShown() or not state.results then
        return
    end
    ns.Engine:RefreshOwned(state.results, state.params)
    self:RenderSlotList()
    self:RenderCandidateList(true)
end
function UI:Recalculate()
    if not mainFrame then
        return
    end
    local ctx = ns.Engine:GetPlayerContext()
    local mod = ns.module
    if not state.specKey then
        local savedSpec = mod and mod.db and mod.db.lastSpecByClass and mod.db.lastSpecByClass[ctx.classToken]
        state.specKey = savedSpec or ns.Specs:DetectPlayerSpecKey(ctx.classToken)
    end
    if not state.level then
        state.level = ctx.level
    end

    local spec = ns.Specs:GetSpecByKey(ctx.classToken, state.specKey)
    if not spec then
        return
    end
    state.specKey = spec.key

    if not ns.Engine:EnsureDataLoaded() then
        mainFrame.charInfoText:SetText("|cffff4444HearthCore_BiS_Data addon is missing or disabled.|r")
        return
    end

    SetFramePortraitIcon(mainFrame, spec.icon)
    local classInfo = ns.Specs:GetClassInfo(ctx.classToken)
    local className = classInfo and classInfo.name or ctx.classToken
    local classHex = GetClassColorHex(ctx.classToken)
    mainFrame.charInfoText:SetText(
        string.format(
            "%s %s%s|r  |  %s  |  |cffffd100%s|r (%s)",
            ctx.raceName,
            classHex,
            className,
            ctx.factionToken,
            spec.name,
            spec.role
        )
    )

    mainFrame.levelBox:SetText(tostring(state.level))
    UpdateTabSelection(mainFrame)
    self:SyncFilterControls()

    local db = mod and mod.db or nil
    local sourceFilters = db and db.sourceFilters or nil
    local maxPhase = (db and db.includePhase2) and 2 or 1
    local weightProfile = ns.Weights and ns.Weights:GetEffectiveProfile(ctx.classToken, spec.key, db) or nil

    state.isCustomWeights = weightProfile and weightProfile.isCustom or false
    state.modifiedWeightCount = weightProfile and weightProfile.modifiedCount or 0

    if mainFrame.weightsBtn then
        mainFrame.weightsBtn:SetText(state.isCustomWeights and "|cffffd100Stat Weights*|r" or "Stat Weights")
    end

    state.params = {
        classToken = ctx.classToken,
        specKey = spec.key,
        raceToken = ctx.raceToken,
        factionId = ctx.factionId,
        level = state.level,
        maxPhase = maxPhase,
        sourceFilters = sourceFilters,
        limit = MAX_VISIBLE_CANDIDATES,
        weightProfile = weightProfile,
        db = db,
    }
    state.results = ns.Engine:CalculateAll(state.params)

    if HearthCoreBiSData and HearthCoreBiSData.meta then
        local m = HearthCoreBiSData.meta
        local footerText =
            string.format("Forever %s  |  %d items", tostring(m.wowfBuild or "1.60"), tonumber(m.itemCount) or 0)
        if state.isCustomWeights then
            footerText = footerText .. "  |  |cffE87A30Custom Weights|r"
        end
        mainFrame.footerLeft:SetText(footerText)
    end

    self:RenderSlotList()
    self:RenderCandidateList()

    if ns.WeightsUI and ns.WeightsUI:IsShown() then
        ns.WeightsUI:Refresh()
    end
end

function UI:SelectSpec(specKey)
    state.specKey = specKey
    local ctx = ns.Engine:GetPlayerContext()
    local mod = ns.module
    if mod and mod.db then
        if type(mod.db.lastSpecByClass) ~= "table" then
            mod.db.lastSpecByClass = {}
        end
        mod.db.lastSpecByClass[ctx.classToken] = specKey
    end
    self:Recalculate()
end

function UI:SelectSlot(slotKey)
    state.selectedSlotKey = slotKey
    self:RenderSlotList()
    self:RenderCandidateList()
end

function UI:SetLevel(newLevel)
    local clamped = math.max(1, math.min(60, math.floor(tonumber(newLevel) or 60)))
    state.level = clamped
    self:Recalculate()
end

function UI:GetCurrentSpecKey()
    return state.specKey
end

function UI:OpenWeights()
    self:Show()
    if mainFrame and mainFrame:IsShown() and ns.WeightsUI then
        ns.WeightsUI:Show(mainFrame)
    end
end

function UI:IsShown()
    return mainFrame and mainFrame:IsShown() or false
end

function UI:Show(level)
    local mod = ns.module
    if not mod or not mod.enabled then
        HearthCore:Print("Best in Slot module is disabled. Enable it in /hc.")
        return
    end
    local f = EnsureMainFrame()
    local ctx = ns.Engine:GetPlayerContext()
    if not f.builtForClass or f.builtForClass ~= ctx.classToken then
        CreateSpecTabs(f, ctx.classToken)
        f.builtForClass = ctx.classToken
    end
    if not state.level then
        state.level = ctx.level
    end
    if level then
        state.level = math.max(1, math.min(60, math.floor(level)))
    end
    f:Show()
    self:Recalculate()
end

function UI:Hide()
    if mainFrame and mainFrame:IsShown() then
        mainFrame:Hide()
    end
    if ns.WeightsUI then
        ns.WeightsUI:OnMainFrameHide()
    end
end

function UI:Toggle()
    if self:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end
