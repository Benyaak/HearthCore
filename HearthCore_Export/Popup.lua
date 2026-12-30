local _, ns = ...

local Popup = {}
ns.Popup = Popup

local exportFrame = nil
local currentText = ""
local activeFormat = "hc1"

local function FormatSize(byteCount)
    if byteCount >= 1024 then
        return string.format("%.1f KB", byteCount / 1024)
    end
    return string.format("%d B", byteCount)
end

local function UpdateFormatButton(f)
    if not f or not f.formatBtn then
        return
    end
    if activeFormat == "json" then
        f.formatBtn:SetText("Format: Raw JSON")
    else
        f.formatBtn:SetText("Format: HC1 Base64")
    end
end

local function RefreshExport(f)
    if not f or not ns.module or not ns.module.db then
        return
    end
    local db = ns.module.db
    local payload, stats = ns.Collector:BuildPayload(db)
    local rawJson = activeFormat == "json"
    local text, byteCount = ns.Codec:BuildExportString(payload, rawJson)
    currentText = text or ""

    local parts = {}
    local header = stats.charName or "Character"
    if stats.level then
        header = header .. " (Lv " .. tostring(stats.level)
        if stats.className then
            header = header .. " " .. stats.className
        end
        header = header .. ")"
    end
    tinsert(parts, header)

    if db.includeEquipment ~= false then
        tinsert(parts, string.format("Gear: %d", stats.equipCount))
    end
    if db.includeBags ~= false then
        tinsert(parts, string.format("Bags: %d", stats.bagItems))
    end
    if db.includeBank ~= false then
        local bankLabel = stats.bankCached and string.format("Bank: %d", stats.bankItems) or "Bank: uncached"
        tinsert(parts, bankLabel)
    end
    tinsert(parts, FormatSize(byteCount))
    f.summaryText:SetText(table.concat(parts, "  |  "))

    if db.includeBank ~= false and not stats.bankCached then
        f.bankNotice:Show()
    else
        f.bankNotice:Hide()
    end

    UpdateFormatButton(f)
    f.editBox:SetText(currentText)
    f.editBox:SetFocus()
    f.editBox:HighlightText()
    f.scrollFrame:UpdateScrollChildRect()
end

local function EnsureExportFrame()
    if exportFrame then
        return exportFrame
    end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "HearthCoreExportFrame", UIParent, template)
    f:SetSize(600, 430)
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
    title:SetText("|cffE87A30HearthCore|r - Character Export")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    local summary = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
    summary:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -30)
    summary:SetJustifyH("LEFT")
    f.summaryText = summary

    local bankNotice = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bankNotice:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -46)
    bankNotice:SetText("|cffFFCC33Tip: Open your bank once to cache bank items for export.|r")
    bankNotice:Hide()
    f.bankNotice = bankNotice

    local refreshBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    refreshBtn:SetSize(84, 22)
    refreshBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -64)
    refreshBtn:SetText("Refresh")
    refreshBtn:SetScript("OnClick", function()
        RefreshExport(f)
    end)

    local formatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    formatBtn:SetSize(148, 22)
    formatBtn:SetPoint("LEFT", refreshBtn, "RIGHT", 6, 0)
    formatBtn:SetScript("OnClick", function()
        activeFormat = activeFormat == "json" and "hc1" or "json"
        RefreshExport(f)
    end)
    f.formatBtn = formatBtn

    local selectAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    selectAllBtn:SetSize(88, 22)
    selectAllBtn:SetPoint("LEFT", formatBtn, "RIGHT", 6, 0)
    selectAllBtn:SetText("Select All")
    selectAllBtn:SetScript("OnClick", function()
        f.editBox:SetFocus()
        f.editBox:HighlightText()
    end)

    local hint = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("RIGHT", f, "TOPRIGHT", -14, -75)
    hint:SetText("Press Ctrl+C / Cmd+C to copy")

    local scroll = CreateFrame("ScrollFrame", "HearthCoreExportScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -94)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 12)

    local eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(0)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(548)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function()
        f:Hide()
    end)
    eb:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= currentText then
            self:SetText(currentText)
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(eb)
    f.editBox = eb
    f.scrollFrame = scroll

    tinsert(UISpecialFrames, "HearthCoreExportFrame")
    f:SetScript("OnHide", function()
        currentText = ""
        eb:SetText("")
    end)
    exportFrame = f
    return exportFrame
end

function Popup:Show(overrideFormat)
    if overrideFormat == "json" or overrideFormat == "hc1" then
        activeFormat = overrideFormat
    elseif ns.module and ns.module.db then
        activeFormat = ns.module.db.outputFormat == "json" and "json" or "hc1"
    else
        activeFormat = "hc1"
    end

    local f = EnsureExportFrame()
    f:Show()
    RefreshExport(f)
end

function Popup:Hide()
    if exportFrame then
        exportFrame:Hide()
    end
end
