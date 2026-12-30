local _, ns = ...

local DEFAULTS = {
    outputFormat = "hc1",
    includeEquipment = true,
    includeBags = true,
    includeBank = true,
    cacheBank = true,
    minimalProfile = false,
    includeProfessions = true,
    includeTalents = true,
    includeReputations = true,
    includeCurrencies = true,
    includeItemLinks = true,
    bankCache = {},
}

local mod = {}
ns.module = mod
ns.isBankOpen = false

local bankScanPending = false

local function ScheduleBankScan()
    if not mod.db.cacheBank or bankScanPending or not ns.isBankOpen or not mod.enabled then
        return
    end
    bankScanPending = true
    C_Timer.After(0.2, function()
        bankScanPending = false
        if ns.isBankOpen and mod.enabled then
            ns.Collector:CacheBank()
        end
    end)
end

function mod:OnEnable()
    HearthCore:RegisterEvent(self, "BANKFRAME_OPENED", function()
        ns.isBankOpen = true
        ScheduleBankScan()
    end)
    HearthCore:RegisterEvent(self, "BANKFRAME_CLOSED", function()
        ns.isBankOpen = false
    end)
    HearthCore:RegisterEvent(self, "PLAYERBANKSLOTS_CHANGED", function()
        if ns.isBankOpen then
            ScheduleBankScan()
        end
    end)
    HearthCore:RegisterEvent(self, "BAG_UPDATE_DELAYED", function()
        if ns.isBankOpen then
            ScheduleBankScan()
        end
    end)

    HearthCore:RegisterSlashCommand("export", "Open Character Export window", function(arg)
        local fmt = strlower(strtrim(arg or ""))
        if fmt == "json" then
            ns.Popup:Show("json")
        elseif fmt == "hc1" then
            ns.Popup:Show("hc1")
        else
            ns.Popup:Show()
        end
    end)
end

function mod:OnDisable()
    ns.isBankOpen = false
    bankScanPending = false
    if ns.Popup then
        ns.Popup:Hide()
    end
    HearthCore:UnregisterSlashCommand("export")
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Character Export")
    ui.CreateDescription(
        panel,
        "Generate a compact HC1:<base64> character export string (or raw JSON) for the HearthCore web app. "
            .. "Run /hc export, /hc export json, or click the button below."
    )
    ui.CreateSpacer(panel, 6)

    ui.CreateButton(panel, "Open Character Export", 190, function()
        ns.Popup:Show()
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Included Data")

    ui.CreateCheckbox(panel, "Equipped Gear", "Include all equipped items, enchants, gems, and bonus IDs.", function()
        return mod.db.includeEquipment
    end, function(val)
        mod.db.includeEquipment = val
    end)

    ui.CreateCheckbox(panel, "Bag Inventory", "Include backpack, equipped bags, and reagent bag slots.", function()
        return mod.db.includeBags
    end, function(val)
        mod.db.includeBags = val
    end)

    ui.CreateCheckbox(
        panel,
        "Save Bank Locally",
        "Keep a bank snapshot per character when visiting the bank.",
        function()
            return mod.db.cacheBank
        end,
        function(val)
            mod.db.cacheBank = val
            if val then
                ScheduleBankScan()
            end
        end
    )
    ui.CreateCheckbox(
        panel,
        "Minimal Character Profile",
        "Only name and money in the profile. Other export categories keep their own settings.",
        function()
            return mod.db.minimalProfile
        end,
        function(val)
            mod.db.minimalProfile = val
        end
    )
    ui.CreateCheckbox(
        panel,
        "Bank Inventory (Cached)",
        "Include the saved snapshot or live bank. Local saving is controlled separately.",
        function()
            return mod.db.includeBank
        end,
        function(val)
            mod.db.includeBank = val
        end
    )

    ui.CreateCheckbox(panel, "Professions", "Include primary and secondary professions and skill ranks.", function()
        return mod.db.includeProfessions
    end, function(val)
        mod.db.includeProfessions = val
    end)

    ui.CreateCheckbox(panel, "Talents", "Include active talent build, spec info, and purchased nodes.", function()
        return mod.db.includeTalents
    end, function(val)
        mod.db.includeTalents = val
    end)

    ui.CreateCheckbox(panel, "Reputations", "Include faction standings and reaction thresholds.", function()
        return mod.db.includeReputations
    end, function(val)
        mod.db.includeReputations = val
    end)

    ui.CreateCheckbox(panel, "Currencies", "Include character currency balances and caps.", function()
        return mod.db.includeCurrencies
    end, function(val)
        mod.db.includeCurrencies = val
    end)

    ui.CreateCheckbox(panel, "Include Full Item Links", "Include raw item hyperlink strings for each item.", function()
        return mod.db.includeItemLinks
    end, function(val)
        mod.db.includeItemLinks = val
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Output Options")

    ui.CreateCheckbox(panel, "Default to Raw JSON", "Show readable JSON instead of HC1:<base64> by default.", function()
        return mod.db.outputFormat == "json"
    end, function(val)
        mod.db.outputFormat = val and "json" or "hc1"
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateButton(panel, "Clear Cached Bank Data", 190, function()
        ns.Collector:ClearBankCache()
        HearthCore:Print("Cleared cached bank data for this character.")
    end)
    local confirmUntil
    ui.CreateButton(panel, "Clear Bank (All Characters)", 220, function()
        if confirmUntil and GetTime() < confirmUntil then
            wipe(mod.db.bankCache)
            confirmUntil = nil
            HearthCore:Print("Cleared all saved bank snapshots.")
        else
            confirmUntil = GetTime() + 5
            HearthCore:Print("Click again within 5 seconds to clear all saved bank snapshots.")
        end
    end)
end

HearthCore:RegisterModule("Export", "Character Export", DEFAULTS, mod)
