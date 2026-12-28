local _, ns = ...

local DEFAULTS = {
    minimap = {
        hide = false,
        minimapPos = 180,
    },
    columns = 5,
    iconSize = 32,
    spacing = 4,
    hideOnClickOutside = true,
    hideOnButtonClick = true,
    excluded = "",
}

local ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Rune_01"
local ldbRegistered = false
local warnedMissingLibs = false

local mod = {}
ns.module = mod

function ns.GetAnchorButton()
    local ldbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if ldbIcon and ldbIcon.GetMinimapButton then
        return ldbIcon:GetMinimapButton("HearthCore")
    end
    return _G["LibDBIcon10_HearthCore"]
end

local function EnsureMinimapButton()
    if ldbRegistered then
        return
    end
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    local ldbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not ldb or not ldbIcon then
        if not warnedMissingLibs then
            warnedMissingLibs = true
            HearthCore:Print("Minimap Collector requires LibDataBroker-1.1 and LibDBIcon-1.0.")
        end
        return
    end

    local dataObj = ldb:NewDataObject("HearthCore", {
        type = "launcher",
        text = "HearthCore",
        icon = ICON_TEXTURE,
        OnClick = function(_, mouseButton)
            if mouseButton == "RightButton" then
                HearthCore:OpenSettings("Minimap")
            else
                ns.Drawer:Toggle()
            end
        end,
        OnTooltipShow = function(tooltip)
            if not tooltip or not tooltip.AddLine then
                return
            end
            tooltip:AddLine("|cffE87A30HearthCore|r")
            tooltip:AddLine(string.format("Collected icons: %d", ns.Collector:GetCount()), 1, 1, 1)
            tooltip:AddLine(" ")
            tooltip:AddLine("|cff00ff00Left-Click:|r Toggle icon drawer", 0.85, 0.85, 0.85)
            tooltip:AddLine("|cff00ff00Right-Click:|r Open Minimap settings", 0.85, 0.85, 0.85)
            tooltip:AddLine("|cff00ff00Shift + Right-Click icon:|r Exclude from drawer", 0.85, 0.85, 0.85)
        end,
    })

    ldbIcon:Register("HearthCore", dataObj, mod.db.minimap)
    ldbRegistered = true
end

function mod:OnEnable()
    EnsureMinimapButton()
    local ldbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if ldbIcon then
        mod.db.minimap.hide = false
        if ldbIcon.Refresh then
            ldbIcon:Refresh("HearthCore", mod.db.minimap)
        elseif ldbIcon.Show then
            ldbIcon:Show("HearthCore")
        end
    end

    HearthCore:RegisterEvent(self, "PLAYER_REGEN_ENABLED", function()
        ns.Collector:FlushPending()
    end)

    -- Scan after login and once more after delayed addons create their minimap buttons
    C_Timer.After(0.5, function()
        if mod.enabled then
            ns.Collector:Scan()
        end
    end)
    C_Timer.After(3.0, function()
        if mod.enabled then
            ns.Collector:Scan()
        end
    end)
end

function mod:OnDisable()
    if ns.Drawer then
        ns.Drawer:Hide()
    end
    ns.Collector:RestoreAll()
    local ldbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if ldbIcon and ldbIcon.Hide then
        ldbIcon:Hide("HearthCore")
    end
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Minimap Collector")
    ui.CreateDescription(
        panel,
        "Collects addon minimap buttons into a single drawer. "
            .. "Shift + Right-Click any icon inside the drawer to return it to the minimap."
    )
    ui.CreateSpacer(panel, 6)

    ui.CreateSlider(panel, "Columns", 1, 12, 1, function()
        return mod.db.columns
    end, function(val)
        mod.db.columns = val
        ns.Drawer:Layout()
    end)

    ui.CreateSlider(panel, "Icon Size", 24, 48, 2, function()
        return mod.db.iconSize
    end, function(val)
        mod.db.iconSize = val
        ns.Drawer:Layout()
    end)

    ui.CreateSlider(panel, "Icon Spacing", 2, 12, 1, function()
        return mod.db.spacing
    end, function(val)
        mod.db.spacing = val
        ns.Drawer:Layout()
    end)

    ui.CreateCheckbox(
        panel,
        "Hide drawer when clicking outside",
        "Automatically closes the icon drawer if you click anywhere else on the screen.",
        function()
            return mod.db.hideOnClickOutside
        end,
        function(val)
            mod.db.hideOnClickOutside = val
        end
    )

    ui.CreateCheckbox(
        panel,
        "Hide drawer after clicking an icon",
        "Automatically closes the drawer after launching an addon from inside it.",
        function()
            return mod.db.hideOnButtonClick
        end,
        function(val)
            mod.db.hideOnButtonClick = val
        end
    )

    ui.CreateSpacer(panel, 6)
    ui.CreateEditBox(
        panel,
        "Excluded Button Names (comma-separated)",
        "Buttons whose frame name contains any of these terms stay directly on the minimap.",
        function()
            return mod.db.excluded
        end,
        function(val)
            mod.db.excluded = val
            ns.Collector:Scan()
        end
    )

    ui.CreateButton(panel, "Rescan Minimap", 160, function()
        ns.Collector:Scan()
        HearthCore:Print(string.format("Minimap rescanned (%d icons collected).", ns.Collector:GetCount()))
    end)
end

function mod:PrintDiagnostics()
    if ns.Collector and ns.Collector.PrintDiagnostics then
        ns.Collector:PrintDiagnostics()
    end
end

HearthCore:RegisterModule("Minimap", "Minimap Collector", DEFAULTS, mod)
