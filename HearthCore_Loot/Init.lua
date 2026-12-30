local _, ns = ...

local DEFAULTS = {
    minQuality = 2,
    maxHistory = 100,
    nextSessionId = 1,
    history = {},
    autoShowMini = true,
    autoHideMini = true,
    autoHideDelay = 20,
    miniShowHistory = true,
    mlRollTimeout = 60,
    mlAuthority = "officer",
    trackUnlinkedRolls = "ml_only",
    showUndecided = true,
    chatSummary = false,
    suppressRollSpam = false,
}

local mod = {}
ns.module = mod

local slashRegistered = false
local listenerRegistered = false
local itemRefHooked = false
local spamFilterActive = false

local AUTHORITY_ORDER = { "ml_only", "officer", "anyone" }
local AUTHORITY_LABELS = {
    ml_only = "ML / Raid Warning Only",
    officer = "ML / Leaders / Assists",
    anyone = "Any Group Member",
}

local UNLINKED_ORDER = { "off", "ml_only", "group" }
local UNLINKED_LABELS = {
    off = "Off",
    ml_only = "Master Loot Only",
    group = "Any Group / Raid",
}

local QUALITY_LABELS = {
    [0] = "Poor (Grey)+",
    [1] = "Common (White)+",
    [2] = "Uncommon (Green)+",
    [3] = "Rare (Blue)+",
    [4] = "Epic (Purple)+",
}

local GROUP_CHAT_EVENTS = {
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

local function CycleValue(list, current)
    for i, val in ipairs(list) do
        if val == current then
            return list[(i % #list) + 1]
        end
    end
    return list[1]
end

local function LootSpamFilter(_, _, msg)
    if not mod.enabled or not mod.db or not mod.db.suppressRollSpam then
        return false
    end
    if ns.Parser and ns.Parser:IsSpammyRollMessage(msg, false) then
        return true
    end
    return false
end

local function SyncSpamFilter()
    local want = mod.enabled and mod.db and mod.db.suppressRollSpam and true or false
    if want and not spamFilterActive then
        spamFilterActive = true
        HearthCore:AddMessageEventFilter("CHAT_MSG_LOOT", LootSpamFilter)
    elseif not want and spamFilterActive then
        spamFilterActive = false
        HearthCore:RemoveMessageEventFilter("CHAT_MSG_LOOT", LootSpamFilter)
    end
end

local function HandleHyperlink(link)
    if not mod.enabled or not HearthCore:IsAccessibleString(link) then
        return
    end
    local linkType, addonTag, payload = strsplit(":", link, 3)
    if linkType == "addon" and addonTag == "HearthCoreLoot" then
        local sessionId = tonumber(payload)
        if sessionId and ns.UI then
            ns.UI:ShowSession(sessionId)
        end
    end
end

local function EnsureItemRefHook()
    if itemRefHooked then
        return
    end
    itemRefHooked = true
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link)
            HandleHyperlink(link)
        end)
    elseif SetItemRef then
        hooksecurefunc("SetItemRef", function(link)
            HandleHyperlink(link)
        end)
    end
end

local refreshPending = false
local function RefreshVisible()
    refreshPending = false
    if not mod.enabled then
        return
    end
    ns.MiniFrame:Refresh()
    ns.UI:Refresh()
end

local function OnTrackerEvent(reason, session)
    if not mod.enabled then
        return
    end
    if reason == "session_updated" or reason == "item_loaded" then
        if not refreshPending and (ns.MiniFrame:IsShown() or ns.UI:IsShown()) then
            refreshPending = true
            C_Timer.After(0, RefreshVisible)
        end
        return
    end
    if reason == "history_cleared" or reason == "preview" then
        ns.MiniFrame:ReleaseRows()
        ns.UI:ReleaseRows()
    end
    if reason == "session_started" then
        if ns.MiniFrame then
            ns.MiniFrame:Show(true)
        end
    elseif reason == "session_resolved" then
        if ns.MiniFrame then
            ns.MiniFrame:OnSessionResolved()
        end
        if mod.db and mod.db.chatSummary and session then
            HearthCore:Print(ns.Tracker:FormatChatSummary(session))
        end
    else
        if ns.MiniFrame and ns.MiniFrame:IsShown() then
            ns.MiniFrame:Refresh()
        end
    end

    if ns.UI and ns.UI:IsShown() then
        ns.UI:Refresh()
    end
end

local function HandleSlash(msg)
    if not mod.enabled then
        HearthCore:Print("Loot is disabled.")
        return
    end
    local sub, arg = strsplit(" ", strtrim(msg or ""), 2)
    sub = strlower(sub or "")
    if sub == "" then
        ns.UI:Toggle()
    elseif sub == "mini" then
        ns.MiniFrame:Toggle()
    elseif sub == "roll" then
        if arg and strtrim(arg) ~= "" then
            local s = ns.Tracker:StartManualMasterRoll(arg)
            if s then
                HearthCore:Print("Started Master Loot roll tracking for:", s.itemName)
            end
        else
            ns.UI:OpenManualRollDialog()
        end
    elseif sub == "test" then
        if ns.Tracker:GetDisplayHistory() ~= ns.Tracker:GetHistory() then
            ns.Tracker:EndPreview()
            RefreshVisible()
            return
        end
        ns.Tracker:RunTestSimulation()
        ns.MiniFrame:Show(false)
        HearthCore:Print("Preview only. Run /hc loot test again to exit.")
    elseif sub == "clear" then
        ns.Tracker:ClearHistory()
        HearthCore:Print("Cleared loot roll history.")
    else
        local usage = "Loot commands: /hc loot | /hc loot mini | /hc loot roll [item] | /hc loot test | /hc loot clear"
        HearthCore:Print(usage)
    end
end

local function RegisterStandaloneSlash()
    if slashRegistered then
        return
    end
    slashRegistered = true
    SLASH_HEARTHCORELOOT1 = "/hcloot"
    SLASH_HEARTHCORELOOT2 = "/hcrolls"
    SlashCmdList["HEARTHCORELOOT"] = HandleSlash
end

function mod:OnInitialize()
    RegisterStandaloneSlash()
    EnsureItemRefHook()
    if not listenerRegistered then
        listenerRegistered = true
        ns.Tracker:RegisterListener(OnTrackerEvent)
    end
end

function mod:OnEnable()
    RegisterStandaloneSlash()
    EnsureItemRefHook()
    if not listenerRegistered then
        listenerRegistered = true
        ns.Tracker:RegisterListener(OnTrackerEvent)
    end

    HearthCore:RegisterSlashCommand("loot", "Open Loot Roll Tracker", HandleSlash)

    ns.Tracker:PrepareHistory()
    ns.Tracker:UpdateGroupState()
    ns.Tracker:StartTicker()
    SyncSpamFilter()

    HearthCore:RegisterEvent(self, "START_LOOT_ROLL", function(_, _, rollID, rollTime)
        ns.Tracker:OnStartLootRoll(rollID, rollTime)
    end)
    HearthCore:RegisterEvent(self, "CHAT_MSG_LOOT", function(_, _, msg)
        ns.Tracker:OnLootChatMessage(msg)
    end)
    HearthCore:RegisterEvent(self, "CHAT_MSG_SYSTEM", function(_, _, msg)
        ns.Tracker:OnSystemChatMessage(msg)
    end)
    for _, event in ipairs(GROUP_CHAT_EVENTS) do
        HearthCore:RegisterEvent(self, event, function(_, ev, msg, sender)
            ns.Tracker:OnGroupChatMessage(ev, msg, sender)
        end)
    end

    local function OnRosterOrLootChanged()
        ns.Tracker:UpdateGroupState()
        if ns.UI and ns.UI:IsShown() then
            ns.UI:Refresh()
        end
    end
    HearthCore:RegisterEvent(self, "GROUP_ROSTER_UPDATE", OnRosterOrLootChanged)
    HearthCore:RegisterEvent(self, "PARTY_LOOT_METHOD_CHANGED", OnRosterOrLootChanged)
    HearthCore:RegisterEvent(self, "PLAYER_ENTERING_WORLD", OnRosterOrLootChanged)
end

function mod:OnDisable()
    HearthCore:UnregisterSlashCommand("loot")
    ns.Tracker:StopTicker()
    ns.Tracker:EndPreview()
    ns.UI:ReleaseRows()
    ns.MiniFrame:ReleaseRows()
    SyncSpamFilter()
    if ns.MiniFrame then
        ns.MiniFrame:Hide()
    end
    if ns.UI then
        ns.UI:Hide()
    end
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Loot Tracker")
    ui.CreateDescription(
        panel,
        "Tracks Group Loot (Need/Greed/DE/Pass) and Master Loot (/roll) with a compact live monitor and saved history "
            .. "stored in HearthCoreDB (WTF/Account/<Account>/SavedVariables/HearthCore.lua)."
    )
    ui.CreateSpacer(panel, 4)

    ui.CreateButton(panel, "Open Loot Tracker", 180, function()
        ns.UI:Show()
    end)
    ui.CreateButton(panel, "Toggle Live Mini-Tracker", 180, function()
        ns.MiniFrame:Toggle()
    end)
    ui.CreateButton(panel, "Load Test Rolls", 180, function()
        if not mod.enabled then
            return
        end
        if ns.Tracker:GetDisplayHistory() ~= ns.Tracker:GetHistory() then
            ns.Tracker:EndPreview()
            RefreshVisible()
            return
        end
        ns.Tracker:RunTestSimulation()
        ns.MiniFrame:Show(false)
        HearthCore:Print("Loaded 3 sample loot rolls.")
    end)
    ui.CreateButton(panel, "Clear Roll History", 180, function()
        ns.Tracker:ClearHistory()
        HearthCore:Print("Cleared loot roll history.")
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Compact Monitor")

    ui.CreateCheckbox(
        panel,
        "Auto-Show Live Monitor",
        "Opens the compact floating monitor automatically when a loot roll starts.",
        function()
            return mod.db.autoShowMini
        end,
        function(val)
            mod.db.autoShowMini = val
        end
    )

    ui.CreateCheckbox(
        panel,
        "Auto-Hide After Resolve",
        "Hides the compact monitor after active rolls finish (never hides when opened manually).",
        function()
            return mod.db.autoHideMini
        end,
        function(val)
            mod.db.autoHideMini = val
        end
    )

    ui.CreateSlider(panel, "Auto-Hide Delay (seconds)", 5, 60, 5, function()
        return mod.db.autoHideDelay
    end, function(val)
        mod.db.autoHideDelay = val
    end)

    ui.CreateCheckbox(
        panel,
        "Show Roll History in Mini-Tracker",
        "Includes recent resolved rolls below active rolls in the compact monitor.",
        function()
            return mod.db.miniShowHistory
        end,
        function(val)
            mod.db.miniShowHistory = val
            if ns.MiniFrame and ns.MiniFrame:IsShown() then
                ns.MiniFrame:Refresh()
            end
        end
    )

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Tracking Rules")

    ui.CreateDescription(
        panel,
        "Minimum Item Quality: 0 = Poor, 1 = Common, 2 = Uncommon, 3 = Rare, 4 = Epic. Current: "
            .. (QUALITY_LABELS[mod.db.minQuality] or "Uncommon (Green)+")
    )
    ui.CreateSlider(panel, "Minimum Item Quality", 0, 4, 1, function()
        return mod.db.minQuality
    end, function(val)
        mod.db.minQuality = val
    end)

    ui.CreateSlider(panel, "Max History Entries", 20, 500, 10, function()
        return mod.db.maxHistory
    end, function(val)
        mod.db.maxHistory = val
        ns.Tracker:PruneHistory()
        ns.UI:ReleaseRows()
        ns.MiniFrame:ReleaseRows()
        OnTrackerEvent("settings")
    end)

    ui.CreateSlider(panel, "Master Loot Roll Timeout (sec)", 20, 180, 10, function()
        return mod.db.mlRollTimeout
    end, function(val)
        mod.db.mlRollTimeout = val
    end)

    ui.CreateCheckbox(
        panel,
        "Show Undecided Players (Group Loot)",
        "Shows party members (up to 5 players) who have not rolled yet during active Group Loot rolls.",
        function()
            return mod.db.showUndecided
        end,
        function(val)
            mod.db.showUndecided = val
            ns.Tracker:InvalidateSummaries()
            OnTrackerEvent("settings")
        end
    )

    local authLabel = "ML Announcements: " .. (AUTHORITY_LABELS[mod.db.mlAuthority] or "ML / Leaders / Assists")
    local authBtn
    authBtn = ui.CreateButton(panel, authLabel, 280, function()
        mod.db.mlAuthority = CycleValue(AUTHORITY_ORDER, mod.db.mlAuthority)
        authBtn:SetText("ML Announcements: " .. (AUTHORITY_LABELS[mod.db.mlAuthority] or ""))
    end)

    local unlinkedLabel = "Unlinked /roll: " .. (UNLINKED_LABELS[mod.db.trackUnlinkedRolls] or "Master Loot Only")
    local unlinkedBtn
    unlinkedBtn = ui.CreateButton(panel, unlinkedLabel, 280, function()
        mod.db.trackUnlinkedRolls = CycleValue(UNLINKED_ORDER, mod.db.trackUnlinkedRolls)
        unlinkedBtn:SetText("Unlinked /roll: " .. (UNLINKED_LABELS[mod.db.trackUnlinkedRolls] or ""))
    end)

    ui.CreateSpacer(panel, 6)
    ui.CreateHeader(panel, "Chat Output")

    ui.CreateCheckbox(
        panel,
        "Print 1-Line Roll Summary in Chat",
        "Prints a concise local summary with a clickable [Details] link when a roll finishes.",
        function()
            return mod.db.chatSummary
        end,
        function(val)
            mod.db.chatSummary = val
        end
    )

    ui.CreateCheckbox(
        panel,
        "Hide Individual Group Loot Roll Spam",
        "Suppresses verbose Need/Greed/Pass/Roll lines in chat (winner messages stay visible).",
        function()
            return mod.db.suppressRollSpam
        end,
        function(val)
            mod.db.suppressRollSpam = val
            SyncSpamFilter()
        end
    )
end

HearthCore:RegisterModule("Loot", "Loot Tracker", DEFAULTS, mod)
