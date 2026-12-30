local _, ns = ...

local DEFAULTS = {
    includePhase2 = false,
    sourceFilters = {
        dungeon = true,
        raid = true,
        quest = true,
        crafted = true,
        rep = true,
        pvp = true,
        vendor = true,
        world = true,
    },
    lastSpecByClass = {},
    customWeights = {},
}

local mod = {}
ns.module = mod

local slashRegistered = false

local function RefreshIfVisible()
    if mod.enabled and ns.UI and ns.UI:IsShown() then
        ns.UI:Recalculate()
    end
end

local function RegisterSlashCommands()
    if slashRegistered then
        return
    end
    slashRegistered = true
    SLASH_HEARTHCOREBIS1 = "/bis"
    SLASH_HEARTHCOREBIS2 = "/hcbis"
    SlashCmdList["HEARTHCOREBIS"] = function(msg)
        local trimmed = strtrim(msg or "")
        if strlower(trimmed) == "weights" then
            ns.UI:OpenWeights()
            return
        end
        local lvl = tonumber(trimmed)
        if lvl and lvl >= 1 and lvl <= 60 then
            ns.UI:Show(lvl)
        else
            ns.UI:Toggle()
        end
    end
end

function mod:ToggleWindow()
    ns.UI:Toggle()
end

function mod:OpenAtLevel(level)
    ns.UI:Show(level)
end

function mod:OpenWeights()
    ns.UI:OpenWeights()
end

function mod:OnInitialize()
    RegisterSlashCommands()
end

local pending = false
local function InventoryChanged()
    if pending or not ns.UI:IsShown() then
        return
    end
    pending = true
    C_Timer.After(0, function()
        pending = false
        if mod.enabled then
            ns.UI:RefreshInventory()
        end
    end)
end
function mod:OnEnable()
    RegisterSlashCommands()
    HearthCore:RegisterEvent(self, "PLAYER_EQUIPMENT_CHANGED", InventoryChanged)
    HearthCore:RegisterEvent(self, "BAG_UPDATE_DELAYED", InventoryChanged)
    HearthCore:RegisterEvent(self, "PLAYER_LEVEL_UP", function(_, _, newLevel)
        if mod.enabled and ns.UI and ns.UI:IsShown() then
            ns.UI:SetLevel(newLevel)
        end
    end)
end

function mod:OnDisable()
    if ns.UI then
        ns.UI:Hide()
    end
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Best in Slot")
    ui.CreateDescription(
        panel,
        "Native Blizzard-style Best-in-Slot gear calculator for World of Warcraft: Forever. "
            .. "Use /bis, /bis <level>, or /hc bis to open the window."
    )
    ui.CreateSpacer(panel, 4)

    ui.CreateButton(panel, "Open Best in Slot", 170, function()
        ns.UI:Show()
    end)
    ui.CreateButton(panel, "Edit Stat Weights", 170, function()
        ns.UI:OpenWeights()
    end)
    ui.CreateButton(panel, "Reset Custom Weights", 170, function()
        if ns.Weights then
            ns.Weights:ResetAll(mod.db)
        end
        HearthCore:Print("All custom stat weights reset to defaults.")
        RefreshIfVisible()
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateCheckbox(
        panel,
        "Include Phase 2 Items",
        "Shows Phase 2 raid and endgame items alongside Phase 1 gear.",
        function()
            return mod.db.includePhase2
        end,
        function(val)
            mod.db.includePhase2 = val
            RefreshIfVisible()
        end
    )

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Default Item Sources")
    for _, srcInfo in ipairs(ns.Engine.SOURCE_TYPES) do
        local key = srcInfo.key
        ui.CreateCheckbox(
            panel,
            srcInfo.label,
            "Include items obtained from " .. srcInfo.label .. " in BiS rankings.",
            function()
                return mod.db.sourceFilters[key] ~= false
            end,
            function(val)
                mod.db.sourceFilters[key] = val
                RefreshIfVisible()
            end
        )
    end
end

HearthCore:RegisterModule("BiS", "Best in Slot", DEFAULTS, mod)
