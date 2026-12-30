local rootCategory = nil
local moduleCategories = {}
local corePanelBuilt = false
local moduleListAnchor = nil
local moduleListCheckboxes = {}
local slashHandlers = {}
local widgetCounter = 0

local function NextWidgetName(prefix)
    widgetCounter = widgetCounter + 1
    return prefix .. tostring(widgetCounter)
end

local function CreateScrollablePanel(name)
    local outer = CreateFrame("Frame")
    outer.name = name
    outer:Hide()

    local scrollName = NextWidgetName("HearthCoreScroll_")
    local ok, scrollFrame = pcall(CreateFrame, "ScrollFrame", scrollName, outer, "UIPanelScrollFrameTemplate")
    if not ok or not scrollFrame then
        ok, scrollFrame = pcall(CreateFrame, "ScrollFrame", scrollName, outer, "ScrollFrameTemplate")
    end
    if not ok or not scrollFrame then
        scrollFrame = CreateFrame("ScrollFrame", scrollName, outer)
    end
    scrollFrame:SetPoint("TOPLEFT", outer, "TOPLEFT", 4, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", outer, "BOTTOMRIGHT", -26, 8)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(560, 600)
    scrollFrame:SetScrollChild(content)

    outer.scrollFrame = scrollFrame
    outer.content = content
    outer.yOffset = -12
    outer.refreshers = {}
    outer:SetScript("OnShow", function(self)
        for _, fn in ipairs(self.refreshers) do
            fn()
        end
    end)
    return outer
end

local function UpdateContentHeight(panel)
    if panel and panel.content then
        panel.content:SetHeight(math.max(400, math.abs(panel.yOffset) + 24))
    end
end

local UI = {}

function UI.CreateHeader(panel, text)
    local content = panel.content
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", 16, panel.yOffset)
    fs:SetText(text)
    panel.yOffset = panel.yOffset - 26
    return fs
end

function UI.CreateDescription(panel, text)
    local content = panel.content
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", 16, panel.yOffset)
    fs:SetWidth(520)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(true)
    fs:SetText(text)
    local height = math.max(18, fs:GetStringHeight() + 8)
    panel.yOffset = panel.yOffset - height
    return fs
end

function UI.CreateSpacer(panel, pixels)
    panel.yOffset = panel.yOffset - (pixels or 10)
end

function UI.CreateCheckbox(panel, label, tooltip, getFn, setFn)
    local content = panel.content
    local cb = CreateFrame("CheckButton", NextWidgetName("HearthCoreCB_"), content, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", content, "TOPLEFT", 14, panel.yOffset)

    local textRegion = cb.Text or _G[cb:GetName() .. "Text"]
    if textRegion then
        textRegion:SetText(label)
        textRegion:SetFontObject("GameFontHighlight")
    end

    cb:SetChecked(getFn() and true or false)
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        setFn(checked)
    end)

    if tooltip and tooltip ~= "" then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    cb.RefreshValue = function(self)
        self:SetChecked(getFn() and true or false)
    end
    if panel.refreshers then
        tinsert(panel.refreshers, function()
            cb:RefreshValue()
        end)
    end

    panel.yOffset = panel.yOffset - 28
    return cb
end

function UI.CreateSlider(panel, label, minVal, maxVal, step, getFn, setFn)
    local content = panel.content
    local container = CreateFrame("Frame", nil, content)
    container:SetPoint("TOPLEFT", content, "TOPLEFT", 18, panel.yOffset)
    container:SetSize(320, 44)

    local title = container:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local slider = CreateFrame("Slider", NextWidgetName("HearthCoreSlider_"), container, template)
    slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    slider:SetSize(240, 14)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step or 1)
    slider:SetObeyStepOnDrag(true)
    if slider.SetBackdrop then
        slider:SetBackdrop({
            bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
            edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
            tile = true,
            tileSize = 8,
            edgeSize = 8,
            insets = { left = 3, right = 3, top = 6, bottom = 6 },
        })
    end

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    thumb:SetSize(24, 24)
    slider:SetThumbTexture(thumb)

    local function UpdateTitle(val)
        title:SetText(string.format("%s: |cffE87A30%d|r", label, math.floor(val + 0.5)))
    end

    local suppressCallback = false
    local initial = getFn() or minVal
    slider:SetValue(initial)
    UpdateTitle(initial)

    slider:SetScript("OnValueChanged", function(_, value)
        if suppressCallback then
            return
        end
        local rounded = math.floor((value / (step or 1)) + 0.5) * (step or 1)
        UpdateTitle(rounded)
        setFn(rounded)
    end)

    slider.RefreshValue = function(self)
        suppressCallback = true
        local val = getFn() or minVal
        self:SetValue(val)
        UpdateTitle(val)
        suppressCallback = false
    end
    if panel.refreshers then
        tinsert(panel.refreshers, function()
            slider:RefreshValue()
        end)
    end

    panel.yOffset = panel.yOffset - 50
    return slider
end

function UI.CreateEditBox(panel, label, tooltip, getFn, setFn)
    local content = panel.content
    local title = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 18, panel.yOffset)
    title:SetText(label)
    panel.yOffset = panel.yOffset - 18

    local eb = CreateFrame("EditBox", NextWidgetName("HearthCoreEB_"), content, "InputBoxTemplate")
    eb:SetPoint("TOPLEFT", content, "TOPLEFT", 22, panel.yOffset)
    eb:SetSize(380, 24)
    eb:SetAutoFocus(false)
    eb:SetText(getFn() or "")
    eb:SetCursorPosition(0)

    local hint = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", eb, "RIGHT", 8, 0)
    hint:SetText("Press Enter to apply")

    local function Commit(self)
        self:ClearFocus()
    end

    eb:SetScript("OnEnterPressed", Commit)
    eb:SetScript("OnEditFocusLost", function(self)
        setFn(self:GetText() or "")
    end)
    eb:SetScript("OnEscapePressed", function(self)
        self:SetText(getFn() or "")
        self:ClearFocus()
    end)

    if tooltip and tooltip ~= "" then
        eb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        eb:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    eb.RefreshValue = function(self)
        self:SetText(getFn() or "")
    end
    if panel.refreshers then
        tinsert(panel.refreshers, function()
            eb:RefreshValue()
        end)
    end

    panel.yOffset = panel.yOffset - 32
    return eb
end

function UI.CreateButton(panel, label, width, onClickFn)
    local content = panel.content
    local btn = CreateFrame("Button", NextWidgetName("HearthCoreBtn_"), content, "UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, panel.yOffset)
    btn:SetSize(width or 150, 24)
    btn:SetText(label)
    btn:SetScript("OnClick", onClickFn)
    panel.yOffset = panel.yOffset - 32
    return btn
end

local MOD_KEY_GROUPS = {
    LCTRL = "ctrl",
    RCTRL = "ctrl",
    LSHIFT = "shift",
    RSHIFT = "shift",
    LALT = "alt",
    RALT = "alt",
}

function UI.CreateClickComboPicker(panel, label, tooltip, getFn, setFn, defaultVal)
    local content = panel.content
    local title = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 18, panel.yOffset)
    title:SetText(label)
    panel.yOffset = panel.yOffset - 18

    local btn = CreateFrame("Button", NextWidgetName("HearthCoreComboBtn_"), content, "UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT", content, "TOPLEFT", 20, panel.yOffset)
    btn:SetSize(210, 24)
    btn:RegisterForClicks("AnyUp")

    local resetBtn = CreateFrame("Button", NextWidgetName("HearthCoreBtn_"), content, "UIPanelButtonTemplate")
    resetBtn:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    resetBtn:SetSize(64, 24)
    resetBtn:SetText("Reset")

    local hint = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)
    hint:SetWidth(220)
    hint:SetJustifyH("LEFT")
    hint:SetText("Click to change")

    local capturing = false

    local function FormatComboButtonText(combo)
        return "|cffE87A30" .. HearthCore:FormatClickCombo(combo) .. "|r"
    end

    local function SetCaptureState(active)
        capturing = active
        btn:EnableKeyboard(active)
        if btn.SetPropagateKeyboardInput and not InCombatLockdown() then
            btn:SetPropagateKeyboardInput(not active)
        end
    end

    local function GetHeldModifiers(downKey, upKey)
        local ctrl = IsControlKeyDown() and true or false
        local shift = IsShiftKeyDown() and true or false
        local alt = IsAltKeyDown() and true or false
        local downGroup = downKey and MOD_KEY_GROUPS[downKey]
        local upGroup = upKey and MOD_KEY_GROUPS[upKey]
        if downGroup == "ctrl" then
            ctrl = true
        elseif downGroup == "shift" then
            shift = true
        elseif downGroup == "alt" then
            alt = true
        end
        if upGroup == "ctrl" then
            ctrl = false
        elseif upGroup == "shift" then
            shift = false
        elseif upGroup == "alt" then
            alt = false
        end
        return ctrl, shift, alt
    end

    local function UpdatePreview(downKey, upKey)
        local ctrl, shift, alt = GetHeldModifiers(downKey, upKey)
        local labels = {}
        if ctrl then
            tinsert(labels, "Ctrl")
        end
        if shift then
            tinsert(labels, "Shift")
        end
        if alt then
            tinsert(labels, "Alt")
        end
        if #labels > 0 then
            btn:SetText("|cffFFD100" .. table.concat(labels, " + ") .. " + Click...|r")
        else
            btn:SetText("|cffFFD100Hold modifier + Click...|r")
        end
    end

    local function StopCapture(hintText)
        SetCaptureState(false)
        btn:SetText(FormatComboButtonText(getFn()))
        hint:SetText(hintText or "Click to change")
    end

    btn:SetText(FormatComboButtonText(getFn()))

    btn:SetScript("OnClick", function(_, mouseButton)
        if not capturing then
            if mouseButton ~= "LeftButton" then
                return
            end
            SetCaptureState(true)
            btn:SetText("|cffFFD100Hold modifier + Click...|r")
            hint:SetText("|cffFFD100Press Esc to cancel|r")
            return
        end
        local parts = {}
        if IsControlKeyDown() then
            tinsert(parts, "CTRL")
        end
        if IsShiftKeyDown() then
            tinsert(parts, "SHIFT")
        end
        if IsAltKeyDown() then
            tinsert(parts, "ALT")
        end
        if #parts == 0 then
            hint:SetText("|cffff6666Hold Alt, Ctrl, or Shift + click|r")
            return
        end
        local combo = table.concat(parts, "-") .. "-" .. tostring(mouseButton)
        if HearthCore:ParseClickCombo(combo) then
            setFn(combo)
            StopCapture("|cff33ff33Saved!|r")
        else
            hint:SetText("|cffff6666Unsupported mouse button|r")
        end
    end)

    btn:SetScript("OnKeyDown", function(_, key)
        if not capturing then
            return
        end
        if key == "ESCAPE" then
            StopCapture("Cancelled")
        elseif MOD_KEY_GROUPS[key] then
            UpdatePreview(key, nil)
        end
    end)

    btn:SetScript("OnKeyUp", function(_, key)
        if not capturing then
            return
        end
        if MOD_KEY_GROUPS[key] then
            UpdatePreview(nil, key)
        end
    end)

    btn:SetScript("OnHide", function()
        if capturing then
            StopCapture("Click to change")
        end
    end)

    if tooltip and tooltip ~= "" then
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    resetBtn:SetScript("OnClick", function()
        local val = defaultVal or "ALT-LeftButton"
        setFn(val)
        StopCapture("Reset to default")
    end)

    btn.RefreshValue = function()
        StopCapture("Click to change")
    end
    if panel.refreshers then
        tinsert(panel.refreshers, function()
            btn:RefreshValue()
        end)
    end

    panel.yOffset = panel.yOffset - 32
    return btn
end

local function RegisterCategory(panel, displayName, isRoot)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        if isRoot then
            local cat = Settings.RegisterCanvasLayoutCategory(panel, displayName)
            Settings.RegisterAddOnCategory(cat)
            return cat
        elseif rootCategory and Settings.RegisterCanvasLayoutSubcategory then
            local sub = Settings.RegisterCanvasLayoutSubcategory(rootCategory, panel, displayName)
            return sub
        end
    end
    if InterfaceOptions_AddCategory then
        if not isRoot then
            panel.parent = "HearthCore"
        end
        InterfaceOptions_AddCategory(panel)
        return panel
    end
    return panel
end

function HearthCore:RefreshModuleList()
    if not corePanelBuilt or not moduleListAnchor then
        return
    end
    local y = moduleListAnchor.startY
    local list = self:GetModules()
    if #list == 0 then
        moduleListAnchor.emptyLabel:Show()
        return
    end
    moduleListAnchor.emptyLabel:Hide()

    for _, mod in ipairs(list) do
        local cb = moduleListCheckboxes[mod.name]
        if not cb then
            local cbName = NextWidgetName("HearthCoreModCB_")
            cb = CreateFrame("CheckButton", cbName, moduleListAnchor.parent, "UICheckButtonTemplate")
            cb:SetScript("OnClick", function(btn)
                if btn:GetChecked() then
                    HearthCore:EnableModule(mod.name)
                else
                    HearthCore:DisableModule(mod.name)
                end
                btn:SetChecked(HearthCore:IsModuleEnabled(mod.name))
            end)
            moduleListCheckboxes[mod.name] = cb
        end
        cb:ClearAllPoints()
        cb:SetPoint("TOPLEFT", moduleListAnchor.parent, "TOPLEFT", 14, y)
        local textRegion = cb.Text or _G[cb:GetName() .. "Text"]
        if textRegion then
            textRegion:SetText(mod.displayName .. "  |cff888888(" .. mod.name .. ")|r")
            textRegion:SetFontObject("GameFontHighlight")
        end
        cb:SetChecked(self:IsModuleEnabled(mod.name))
        y = y - 28
    end
end

function HearthCore:BuildCoreSettings()
    if corePanelBuilt then
        return
    end
    corePanelBuilt = true

    local panel = CreateScrollablePanel("HearthCore")
    UI.CreateHeader(panel, "|cffE87A30HearthCore|r  |cff888888v" .. tostring(self.version) .. "|r")
    UI.CreateDescription(
        panel,
        "Modular Quality-of-Life suite for World of Warcraft: Forever. Use /hc or /hearth to open these options."
    )
    UI.CreateSpacer(panel, 6)

    UI.CreateCheckbox(
        panel,
        "Enable Debug Logging",
        "Prints diagnostic messages from HearthCore and its modules to chat.",
        function()
            return HearthCoreDB and HearthCoreDB.core and HearthCoreDB.core.debug
        end,
        function(val)
            if HearthCoreDB and HearthCoreDB.core then
                HearthCoreDB.core.debug = val
            end
            HearthCore.debugMode = val
        end
    )

    UI.CreateSpacer(panel, 10)
    UI.CreateHeader(panel, "Loaded Modules")
    UI.CreateDescription(panel, "Toggle individual HearthCore modules on or off immediately.")

    local emptyLabel = panel.content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyLabel:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 18, panel.yOffset)
    emptyLabel:SetText("No HearthCore modules are currently loaded.")

    moduleListAnchor = {
        parent = panel.content,
        startY = panel.yOffset,
        emptyLabel = emptyLabel,
    }
    tinsert(panel.refreshers, function()
        self:RefreshModuleList()
    end)

    UpdateContentHeight(panel)
    rootCategory = RegisterCategory(panel, "HearthCore", true)
    self:RefreshModuleList()
end

function HearthCore:RegisterModuleSettings(moduleName, displayName, builderFn)
    if not corePanelBuilt then
        self:BuildCoreSettings()
    end
    if moduleCategories[moduleName] then
        return
    end
    local panel = CreateScrollablePanel(displayName or moduleName)
    tinsert(panel.refreshers, function()
        if not builderFn then
            return
        end
        local fn = builderFn
        builderFn = nil
        self:SafeCall(fn, panel, UI)
        UpdateContentHeight(panel)
    end)
    moduleCategories[moduleName] = RegisterCategory(panel, displayName or moduleName, false)
end

local function ResolveCategoryID(target)
    if type(target) == "table" then
        if target.GetID then
            return target:GetID()
        end
        return target.ID
    end
    return target
end

function HearthCore:OpenSettings(moduleName)
    if InCombatLockdown() then
        self:Print("Cannot open settings during combat.")
        return
    end
    if not corePanelBuilt then
        self:BuildCoreSettings()
    end
    local target = (moduleName and moduleCategories[moduleName]) or rootCategory
    if Settings and Settings.OpenToCategory and target then
        local ok = pcall(Settings.OpenToCategory, ResolveCategoryID(target))
        if not ok and target ~= rootCategory and rootCategory then
            pcall(Settings.OpenToCategory, ResolveCategoryID(rootCategory))
        end
        return
    end
    if InterfaceOptionsFrame_OpenToCategory and target then
        InterfaceOptionsFrame_OpenToCategory(target)
        InterfaceOptionsFrame_OpenToCategory(target)
    end
end

function HearthCore:RegisterSlashCommand(subcommand, description, handler)
    if type(subcommand) ~= "string" or subcommand == "" or type(handler) ~= "function" then
        return
    end
    slashHandlers[strlower(subcommand)] = {
        description = description or "",
        handler = handler,
    }
end

function HearthCore:UnregisterSlashCommand(subcommand)
    if type(subcommand) ~= "string" or subcommand == "" then
        return
    end
    slashHandlers[strlower(subcommand)] = nil
end

function HearthCore_OnAddonCompartmentClick()
    HearthCore:OpenSettings()
end

SLASH_HEARTHCORE1 = "/hc"
SLASH_HEARTHCORE2 = "/hearth"
SLASH_HEARTHCORE3 = "/hearthcore"
SlashCmdList["HEARTHCORE"] = function(msg)
    local cmd, arg = strsplit(" ", strtrim(msg or ""), 2)
    cmd = strlower(cmd or "")

    if cmd == "" then
        HearthCore:OpenSettings()
    elseif cmd == "status" then
        HearthCore:Print("Version:", HearthCore.version)
        local mods = HearthCore:GetModules()
        if #mods == 0 then
            HearthCore:Print("No modules loaded.")
            return
        end
        for _, mod in ipairs(mods) do
            local state = mod.enabled and "|cff33ff33enabled|r" or "|cffff4444disabled|r"
            HearthCore:Print(" - " .. mod.displayName .. " (" .. mod.name .. "):", state)
        end
    elseif cmd == "debug" then
        local nextState = not HearthCore.debugMode
        if HearthCoreDB and HearthCoreDB.core then
            HearthCoreDB.core.debug = nextState
        end
        HearthCore.debugMode = nextState
        HearthCore:Print("Debug mode:", nextState and "ON" or "OFF")
    elseif (cmd == "enable" or cmd == "disable") and arg and arg ~= "" then
        local mod = HearthCore:FindModule(arg)
        if not mod then
            HearthCore:Print("Unknown module:", strtrim(arg))
            return
        end
        if cmd == "enable" then
            if not HearthCore:EnableModule(mod.name) then
                return
            end
            HearthCore:Print("Enabled module:", mod.displayName)
        else
            HearthCore:DisableModule(mod.name)
            HearthCore:Print("Disabled module:", mod.displayName)
        end
        HearthCore:RefreshModuleList()
    elseif cmd == "reset" and arg and arg ~= "" then
        local mod = HearthCore:FindModule(arg)
        if not mod then
            HearthCore:Print("Unknown module:", strtrim(arg))
            return
        end
        mod.db = HearthCore:ResetModuleDB(mod.name)
        if mod.enabled then
            HearthCore:DisableModule(mod.name)
            HearthCore:EnableModule(mod.name)
        end
        HearthCore:Print("Reset settings for module:", mod.displayName)
    elseif cmd == "bis" then
        local mod = HearthCore:GetModule("BiS")
        if mod and mod.ToggleWindow then
            local lvl = arg and tonumber(strtrim(arg)) or nil
            if lvl and mod.OpenAtLevel then
                mod:OpenAtLevel(lvl)
            else
                mod:ToggleWindow()
            end
        else
            HearthCore:Print("Best in Slot module is not loaded.")
        end
    elseif cmd == "icons" then
        local mod = HearthCore:GetModule("Minimap")
        if mod and mod.PrintDiagnostics then
            mod:PrintDiagnostics()
        else
            HearthCore:Print("Minimap module is not loaded.")
        end
    elseif slashHandlers[cmd] then
        HearthCore:SafeCall(slashHandlers[cmd].handler, arg)
    else
        local extras = {}
        for sub in pairs(slashHandlers) do
            tinsert(extras, sub)
        end
        table.sort(extras)
        local help = "Commands: /hc | /hc bis [level] | /hc status | /hc debug | /hc icons"
        help = help .. " | /hc enable <module> | /hc disable <module> | /hc reset <module>"
        for _, sub in ipairs(extras) do
            help = help .. " | /hc " .. sub
        end
        HearthCore:Print(help)
    end
end
