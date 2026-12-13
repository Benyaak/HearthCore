local _, ns = ...

local WeightsUI = {}
ns.WeightsUI = WeightsUI

local DRAWER_NAME = "HearthCoreBiSWeightsFrame"
local IMPORT_NAME = "HearthCoreBiSWeightsImportFrame"
local DRAWER_WIDTH = 316
local DRAWER_HEIGHT = 530
local HEADER_ROW_HEIGHT = 20
local STAT_ROW_HEIGHT = 26

local drawerFrame = nil
local importFrame = nil
local mainParent = nil
local showAllStats = false
local activeEditBox = nil
local suppressFocusCommit = false

local headerPool = {}
local statRowPool = {}
local visibleEditBoxes = {}

local function GetContextSpecDB()
    local ctx = ns.Engine:GetPlayerContext()
    local specKey = ns.UI and ns.UI.GetCurrentSpecKey and ns.UI:GetCurrentSpecKey() or nil
    local spec = ns.Specs:GetSpecByKey(ctx.classToken, specKey)
    local mod = ns.module
    return ctx, spec, mod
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

local function CommitEditBox(eb)
    if not eb or not eb.statData then
        return false
    end
    local data = eb.statData
    local parsed = ns.Weights:ParseNumber(eb:GetText())
    if parsed == nil then
        eb:SetText(ns.Weights:FormatNumber(data.value))
        return false
    end
    if math.abs(parsed - data.value) < 1e-6 then
        eb:SetText(ns.Weights:FormatNumber(parsed))
        return false
    end

    local ctx, spec, mod = GetContextSpecDB()
    if not spec or not mod or not mod.db then
        eb:SetText(ns.Weights:FormatNumber(data.value))
        return false
    end

    ns.Weights:SetWeight(ctx.classToken, spec.key, data.meta, parsed, mod.db)
    ns.UI:Recalculate()
    return true
end

local function AcquireHeaderRow(idx)
    if headerPool[idx] then
        return headerPool[idx]
    end
    local row = CreateFrame("Frame", nil, drawerFrame.scrollContent)
    row:SetSize(260, HEADER_ROW_HEIGHT)

    local text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    text:SetPoint("LEFT", row, "LEFT", 4, -1)
    text:SetJustifyH("LEFT")
    row.text = text

    local line = row:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("LEFT", text, "RIGHT", 6, 0)
    line:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    line:SetColorTexture(0.6, 0.5, 0.3, 0.3)

    headerPool[idx] = row
    return row
end

local function AcquireStatRow(idx)
    if statRowPool[idx] then
        return statRowPool[idx]
    end

    local row = CreateFrame("Frame", nil, drawerFrame.scrollContent)
    row:SetSize(260, STAT_ROW_HEIGHT)
    row:EnableMouse(true)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    row.bg = bg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.25)

    local ebName = DRAWER_NAME .. "Edit" .. tostring(idx)
    local eb = CreateFrame("EditBox", ebName, row, "InputBoxTemplate")
    eb:SetSize(62, 20)
    eb:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(9)
    eb:SetJustifyH("RIGHT")
    eb:SetFontObject("GameFontHighlightSmall")
    row.editBox = eb

    local resetBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    resetBtn:SetSize(28, 18)
    resetBtn:SetPoint("RIGHT", eb, "LEFT", -6, 0)
    resetBtn:SetText("Def")
    resetBtn:Hide()
    row.resetBtn = resetBtn

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", row, "LEFT", 6, 0)
    label:SetPoint("RIGHT", resetBtn, "LEFT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label

    eb:SetScript("OnEditFocusGained", function(self)
        activeEditBox = self
        self:HighlightText()
    end)

    eb:SetScript("OnEditFocusLost", function(self)
        if activeEditBox == self then
            activeEditBox = nil
        end
        if suppressFocusCommit or self.skipNextFocusLost then
            self.skipNextFocusLost = nil
            return
        end
        CommitEditBox(self)
    end)

    eb:SetScript("OnEnterPressed", function(self)
        self.skipNextFocusLost = true
        CommitEditBox(self)
        self:ClearFocus()
    end)

    eb:SetScript("OnEscapePressed", function(self)
        self.skipNextFocusLost = true
        if self.statData then
            self:SetText(ns.Weights:FormatNumber(self.statData.value))
        end
        self:ClearFocus()
    end)

    eb:SetScript("OnTabPressed", function(self)
        local targetIdx = self.visibleIndex or 1
        local backwards = IsShiftKeyDown and IsShiftKeyDown()
        self.skipNextFocusLost = true
        CommitEditBox(self)
        self:ClearFocus()
        local count = #visibleEditBoxes
        if count > 0 then
            local nextIdx = backwards and (targetIdx - 1) or (targetIdx + 1)
            if nextIdx < 1 then
                nextIdx = count
            elseif nextIdx > count then
                nextIdx = 1
            end
            local nextBox = visibleEditBoxes[nextIdx]
            if nextBox and nextBox:IsShown() then
                nextBox:SetFocus()
            end
        end
    end)

    resetBtn:SetScript("OnClick", function(self)
        local data = self.statData
        if not data then
            return
        end
        suppressFocusCommit = true
        if activeEditBox then
            activeEditBox:ClearFocus()
        end
        local ctx, spec, mod = GetContextSpecDB()
        if spec and mod and mod.db then
            ns.Weights:ResetStat(ctx.classToken, spec.key, data.meta, mod.db)
        end
        suppressFocusCommit = false
        ns.UI:Recalculate()
    end)

    resetBtn:SetScript("OnEnter", function(self)
        local data = self.statData
        if not data then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Reset to Default", 1, 1, 1)
        GameTooltip:AddLine("Default weight: " .. ns.Weights:FormatNumber(data.defaultValue), 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)

    resetBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row:SetScript("OnEnter", function(self)
        local data = self.statData
        if not data then
            return
        end
        local meta = data.meta
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(meta.label, 1, 0.82, 0)
        if meta.desc then
            GameTooltip:AddLine(meta.desc, 0.9, 0.9, 0.9, true)
        end
        if meta.isRating then
            GameTooltip:AddLine("Scales at lower target levels (up to 2.0x).", 0.65, 0.85, 1.0, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Default:", ns.Weights:FormatNumber(data.defaultValue), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Current:", ns.Weights:FormatNumber(data.value), 0.8, 0.8, 0.8, 1, 0.82, 0)
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    statRowPool[idx] = row
    return row
end

local function EnsureImportFrame()
    if importFrame then
        return importFrame
    end

    local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", IMPORT_NAME, UIParent, tpl)
    f:SetSize(460, 295)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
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

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    local instr = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    instr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
    instr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -30)
    instr:SetJustifyH("LEFT")
    instr:SetText("Paste a Pawn v1 string or stat=value list below, or copy the current scale:")

    local boxFrame = CreateInsetBox(f)
    boxFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -48)
    boxFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 82)

    local scroll = CreateNativeScrollFrame(IMPORT_NAME .. "Scroll", boxFrame)
    scroll:SetPoint("TOPLEFT", boxFrame, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", boxFrame, "BOTTOMRIGHT", -26, 6)

    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(0)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(400)
    eb:SetHeight(140)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    scroll:SetScrollChild(eb)
    f.editBox = eb
    f.scrollFrame = scroll

    local zeroCbName = IMPORT_NAME .. "ZeroCB"
    local zeroCb = CreateFrame("CheckButton", zeroCbName, f, "UICheckButtonTemplate")
    zeroCb:SetSize(22, 22)
    zeroCb:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 56)
    zeroCb:SetChecked(true)
    local zeroText = zeroCb.Text or _G[zeroCbName .. "Text"]
    if zeroText then
        zeroText:SetFontObject("GameFontHighlightSmall")
        zeroText:SetText("Set unlisted stats to 0 (keeps Weapon DPS if omitted)")
        zeroText:ClearAllPoints()
        zeroText:SetPoint("LEFT", zeroCb, "RIGHT", 2, 0)
    end
    f.zeroCheck = zeroCb

    local statusLabel = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 38)
    statusLabel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 38)
    statusLabel:SetJustifyH("LEFT")
    statusLabel:SetWordWrap(false)
    f.statusLabel = statusLabel

    local importBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    importBtn:SetSize(108, 22)
    importBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
    importBtn:SetText("Import & Apply")
    importBtn:SetScript("OnClick", function()
        suppressFocusCommit = true
        if activeEditBox then
            activeEditBox:ClearFocus()
        end
        suppressFocusCommit = false

        local ctx, spec, mod = GetContextSpecDB()
        if not spec or not mod or not mod.db then
            f.statusLabel:SetText("|cffff4444Unable to resolve current spec.|r")
            return
        end

        local zeroUnlisted = f.zeroCheck:GetChecked() and true or false
        local text = f.editBox:GetText()
        local ok, msg = ns.Weights:ImportScaleString(ctx.classToken, spec.key, text, mod.db, zeroUnlisted)
        if ok then
            f.statusLabel:SetText("|cff33ff33" .. msg .. "|r")
            ns.UI:Recalculate()
        else
            f.statusLabel:SetText("|cffff4444" .. msg .. "|r")
        end
    end)

    local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    selectBtn:SetSize(84, 22)
    selectBtn:SetPoint("LEFT", importBtn, "RIGHT", 8, 0)
    selectBtn:SetText("Select All")
    selectBtn:SetScript("OnClick", function()
        f.editBox:SetFocus()
        f.editBox:HighlightText()
    end)

    local loadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    loadBtn:SetSize(96, 22)
    loadBtn:SetPoint("LEFT", selectBtn, "RIGHT", 8, 0)
    loadBtn:SetText("Load Current")
    loadBtn:SetScript("OnClick", function()
        local ctx, spec, mod = GetContextSpecDB()
        if not spec then
            return
        end
        local exported = ns.Weights:ExportScaleString(ctx.classToken, spec.key, mod and mod.db or nil)
        f.editBox:SetText(exported)
        f.editBox:SetFocus()
        f.editBox:HighlightText()
        f.statusLabel:SetText("|cffaaaaaaLoaded current scale for " .. spec.name .. ".|r")
    end)

    local cancelBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    cancelBtn:SetSize(70, 22)
    cancelBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
    cancelBtn:SetText("Close")
    cancelBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    tinsert(UISpecialFrames, IMPORT_NAME)
    importFrame = f
    return f
end

local function EnsureDrawerFrame(parentFrame)
    if drawerFrame then
        if parentFrame and drawerFrame:GetParent() ~= parentFrame then
            drawerFrame:SetParent(parentFrame)
        end
        return drawerFrame
    end

    local f
    local templates = { "BasicFrameTemplateWithInset", "ButtonFrameTemplate" }
    for _, tpl in ipairs(templates) do
        local ok, created = pcall(CreateFrame, "Frame", DRAWER_NAME, parentFrame or UIParent, tpl)
        if ok and created then
            f = created
            break
        end
    end

    if not f then
        local tpl = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", DRAWER_NAME, parentFrame or UIParent, tpl)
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

    if f.Inset and f.Inset.Hide then
        f.Inset:Hide()
    end

    f:SetSize(DRAWER_WIDTH, DRAWER_HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)

    local statusText = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -30)
    statusText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -30)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
    f.statusText = statusText

    local showAllName = DRAWER_NAME .. "ShowAllCB"
    local showAllCb = CreateFrame("CheckButton", showAllName, f, "UICheckButtonTemplate")
    showAllCb:SetSize(22, 22)
    showAllCb:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -47)
    showAllCb:SetChecked(showAllStats)
    local showAllText = showAllCb.Text or _G[showAllName .. "Text"]
    if showAllText then
        showAllText:SetFontObject("GameFontHighlightSmall")
        showAllText:SetText("Show All Stats")
        showAllText:ClearAllPoints()
        showAllText:SetPoint("LEFT", showAllCb, "RIGHT", 2, 0)
    end
    showAllCb:SetScript("OnClick", function(self)
        showAllStats = self:GetChecked() and true or false
        WeightsUI:Refresh()
    end)
    f.showAllCheck = showAllCb

    local listInset = CreateInsetBox(f)
    listInset:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -72)
    listInset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)

    local scroll = CreateNativeScrollFrame(DRAWER_NAME .. "Scroll", listInset)
    scroll:SetPoint("TOPLEFT", listInset, "TOPLEFT", 4, -6)
    scroll:SetPoint("BOTTOMRIGHT", listInset, "BOTTOMRIGHT", -26, 6)
    f.scrollFrame = scroll

    local scrollContent = CreateFrame("Frame", nil, scroll)
    scrollContent:SetSize(264, 400)
    scroll:SetScrollChild(scrollContent)
    f.scrollContent = scrollContent

    local importBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    importBtn:SetSize(96, 22)
    importBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
    importBtn:SetText("Import/Export")
    importBtn:SetScript("OnClick", function()
        WeightsUI:ShowImportDialog()
    end)
    f.importBtn = importBtn

    local applyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    applyBtn:SetSize(64, 22)
    applyBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
    applyBtn:SetText("Apply")
    applyBtn:SetScript("OnClick", function()
        if activeEditBox then
            local box = activeEditBox
            box.skipNextFocusLost = true
            box:ClearFocus()
            if not CommitEditBox(box) then
                ns.UI:Recalculate()
            end
        else
            ns.UI:Recalculate()
        end
    end)
    f.applyBtn = applyBtn

    local resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetBtn:SetSize(96, 22)
    resetBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
    resetBtn:SetText("Reset Defaults")
    resetBtn:SetScript("OnClick", function()
        suppressFocusCommit = true
        if activeEditBox then
            activeEditBox:ClearFocus()
        end
        local ctx, spec, mod = GetContextSpecDB()
        if spec and mod and mod.db then
            ns.Weights:ResetSpec(ctx.classToken, spec.key, mod.db)
        end
        suppressFocusCommit = false
        ns.UI:Recalculate()
    end)
    f.resetBtn = resetBtn

    f:SetScript("OnHide", function()
        activeEditBox = nil
    end)

    f:Hide()
    drawerFrame = f
    return f
end

function WeightsUI:UpdateAnchor(parentFrame)
    local target = parentFrame or mainParent
    if not drawerFrame or not target then
        return
    end
    drawerFrame:ClearAllPoints()
    local screenW = (GetScreenWidth and GetScreenWidth()) or 1920
    local rightEdge = target.GetRight and target:GetRight() or 0
    if rightEdge > 0 and (rightEdge + DRAWER_WIDTH + 8) > screenW then
        drawerFrame:SetPoint("TOPRIGHT", target, "TOPLEFT", -4, 0)
    else
        drawerFrame:SetPoint("TOPLEFT", target, "TOPRIGHT", 4, 0)
    end
end

function WeightsUI:ShowImportDialog()
    local f = EnsureImportFrame()
    local ctx, spec, mod = GetContextSpecDB()
    if not spec then
        return
    end
    f.titleText:SetText("|cffE87A30HearthCore BiS|r - Import / Export Weights (" .. spec.name .. ")")
    f.editBox:SetText(ns.Weights:ExportScaleString(ctx.classToken, spec.key, mod and mod.db or nil))
    f.statusLabel:SetText("")
    f:Show()
    if f.scrollFrame and f.scrollFrame.UpdateScrollChildRect then
        f.scrollFrame:UpdateScrollChildRect()
    end
    f.editBox:SetFocus()
    f.editBox:HighlightText()
end

function WeightsUI:Refresh()
    if not drawerFrame or not drawerFrame:IsShown() then
        return
    end

    local ctx, spec, mod = GetContextSpecDB()
    if not spec then
        return
    end

    local db = mod and mod.db or nil
    local profile = ns.Weights:GetEffectiveProfile(ctx.classToken, spec.key, db)
    local visibleStats = ns.Weights:GetVisibleStats(ctx.classToken, spec.key, db, showAllStats)

    SetFrameTitle(drawerFrame, "Stat Weights - " .. spec.name)
    if profile.isCustom then
        drawerFrame.statusText:SetText(
            string.format("|cffE87A30Custom scale|r (%d edited)", profile.modifiedCount)
        )
    else
        drawerFrame.statusText:SetText("|cffaaaaaaUsing default weights|r")
    end

    drawerFrame.showAllCheck:SetChecked(showAllStats)
    if drawerFrame.resetBtn then
        drawerFrame.resetBtn:SetEnabled(profile.isCustom)
    end

    local byCategory = {}
    for _, entry in ipairs(visibleStats) do
        local cat = entry.meta.category or "primary"
        if not byCategory[cat] then
            byCategory[cat] = {}
        end
        tinsert(byCategory[cat], entry)
    end

    for _, row in ipairs(headerPool) do
        row:Hide()
    end
    for _, row in ipairs(statRowPool) do
        row:Hide()
        row.statData = nil
    end
    wipe(visibleEditBoxes)

    local headerIdx = 0
    local statIdx = 0
    local yOffset = -2

    for _, catInfo in ipairs(ns.Specs.STAT_CATEGORIES or {}) do
        local list = byCategory[catInfo.key]
        if list and #list > 0 then
            headerIdx = headerIdx + 1
            local hdr = AcquireHeaderRow(headerIdx)
            hdr.text:SetText(catInfo.label)
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", drawerFrame.scrollContent, "TOPLEFT", 2, yOffset)
            hdr:Show()
            yOffset = yOffset - HEADER_ROW_HEIGHT

            for rowNum, entry in ipairs(list) do
                statIdx = statIdx + 1
                local row = AcquireStatRow(statIdx)
                row.statData = entry
                row.resetBtn.statData = entry
                row.editBox.statData = entry
                row.editBox.visibleIndex = statIdx

                if rowNum % 2 == 0 then
                    row.bg:SetColorTexture(1, 1, 1, 0.035)
                else
                    row.bg:SetColorTexture(0, 0, 0, 0)
                end

                if entry.isModified then
                    row.label:SetText("|cffE87A30" .. entry.meta.label .. "|r")
                    row.resetBtn:Show()
                else
                    row.label:SetText(entry.meta.label)
                    row.resetBtn:Hide()
                end

                if activeEditBox ~= row.editBox then
                    row.editBox:SetText(ns.Weights:FormatNumber(entry.value))
                end

                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", drawerFrame.scrollContent, "TOPLEFT", 2, yOffset)
                row:Show()
                tinsert(visibleEditBoxes, row.editBox)
                yOffset = yOffset - STAT_ROW_HEIGHT
            end

            yOffset = yOffset - 4
        end
    end

    drawerFrame.scrollContent:SetHeight(math.max(360, math.abs(yOffset) + 8))
    if drawerFrame.scrollFrame and drawerFrame.scrollFrame.UpdateScrollChildRect then
        drawerFrame.scrollFrame:UpdateScrollChildRect()
    end
end

function WeightsUI:IsShown()
    return drawerFrame and drawerFrame:IsShown() or false
end

function WeightsUI:Show(parentFrame)
    if parentFrame then
        mainParent = parentFrame
    end
    local f = EnsureDrawerFrame(mainParent)
    self:UpdateAnchor(mainParent)
    f:Show()
    self:Refresh()
end

function WeightsUI:Hide()
    if drawerFrame and drawerFrame:IsShown() then
        drawerFrame:Hide()
    end
end

function WeightsUI:Toggle(parentFrame)
    if self:IsShown() then
        self:Hide()
    else
        self:Show(parentFrame)
    end
end

function WeightsUI:OnMainFrameHide()
    if importFrame and importFrame:IsShown() then
        importFrame:Hide()
    end
end
