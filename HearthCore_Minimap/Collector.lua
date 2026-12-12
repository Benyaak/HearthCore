local _, ns = ...

local Collector = {}
ns.Collector = Collector

local collected = {}
local collectedOrder = {}
local savedStates = {}
local hookedButtons = {}
local pendingRefresh = false
local ldbCallbackRegistered = false

local BLIZZARD_IGNORE_EXACT = {
    AddonCompartmentFrame = true,
    ExpansionLandingPageMinimapButton = true,
    GameTimeFrame = true,
    GarrisonLandingPageMinimapButton = true,
    LibDBIcon10_HearthCore = true,
    MiniMapBattlefieldFrame = true,
    MiniMapChallengeMode = true,
    MiniMapInstanceDifficulty = true,
    MiniMapLFGFrame = true,
    MiniMapMailFrame = true,
    MiniMapTracking = true,
    MiniMapTrackingButton = true,
    MiniMapTrackingFrame = true,
    MiniMapWorldMapButton = true,
    MinimapBackdrop = true,
    MinimapCluster = true,
    MinimapCompassTexture = true,
    MinimapToggleButton = true,
    MinimapZoneTextButton = true,
    MinimapZoomIn = true,
    MinimapZoomOut = true,
    QueueStatusButton = true,
    QueueStatusMinimapButton = true,
    TimeManagerClockButton = true,
}

local IGNORE_PATTERNS = {
    "^Minimap",
    "^MiniMap",
    "^QueueStatus",
    "^TimeManager",
    "^GameTime",
    "^AddonCompartment",
    "^ExpansionLandingPage",
    "^GarrisonLandingPage",
    "^HearthCore",
    "^ZGVMarker",
    "^QuestieFrame",
    "^HandyNotesPin",
    "^GatherMatePin",
    "^HereBeDragons",
    "^TomTom",
    "^RSMinimap",
    "^FarmHud",
}

local function ShouldIgnoreName(name, excludedTokens)
    if type(name) ~= "string" or name == "" then
        return true
    end
    if BLIZZARD_IGNORE_EXACT[name] then
        return true
    end
    for _, pattern in ipairs(IGNORE_PATTERNS) do
        if string.match(name, pattern) then
            return true
        end
    end
    if excludedTokens then
        local lowerName = strlower(name)
        for _, token in ipairs(excludedTokens) do
            if string.find(lowerName, token, 1, true) then
                return true
            end
        end
    end
    return false
end

local function BuildExcludedTokens(db)
    local tokens = {}
    if not db or type(db.excluded) ~= "string" then
        return tokens
    end
    for _, raw in ipairs(HearthCore:SplitList(db.excluded)) do
        tinsert(tokens, strlower(raw))
    end
    return tokens
end

local function HasInteractiveHandler(button)
    if not button.GetScript then
        return true
    end
    if button:GetScript("OnClick") or button:GetScript("OnMouseUp") or button:GetScript("OnMouseDown") then
        return true
    end
    return false
end

local function IsCollectibleMinimapChild(child, excludedTokens)
    if not child or type(child) ~= "table" or not child.GetName then
        return false
    end
    if child.IsProtected and child:IsProtected() then
        return false
    end
    local name = child:GetName()
    if not HearthCore:IsAccessibleString(name) or ShouldIgnoreName(name, excludedTokens) then
        return false
    end
    if not child:IsObjectType("Button") then
        return false
    end
    if child.IsEnabled and not child:IsEnabled() then
        return false
    end
    if child.IsMouseEnabled and not child:IsMouseEnabled() then
        return false
    end
    if not string.match(name, "^LibDBIcon10_") and not HasInteractiveHandler(child) then
        return false
    end
    local shown = child:IsShown()
    if not HearthCore:IsAccessibleValue(shown) then
        return false
    end
    if not shown and not collected[child] then
        return false
    end
    local w, h = child:GetSize()
    if not HearthCore:IsAccessibleValue(w) or not HearthCore:IsAccessibleValue(h) then
        return false
    end
    if not w or not h or w < 14 or h < 14 or w > 64 or h > 64 then
        return false
    end
    return true
end

local function SaveButtonState(button, ldbName)
    if savedStates[button] then
        return
    end
    local points = {}
    local numPoints = button:GetNumPoints()
    for i = 1, numPoints do
        local point, relativeTo, relativePoint, xOfs, yOfs = button:GetPoint(i)
        tinsert(points, { point, relativeTo, relativePoint, xOfs, yOfs })
    end
    local w, h = button:GetSize()
    savedStates[button] = {
        parent = button:GetParent(),
        points = points,
        strata = button:GetFrameStrata(),
        level = button:GetFrameLevel(),
        fixedStrata = button.HasFixedFrameStrata and button:HasFixedFrameStrata() or false,
        fixedLevel = button.HasFixedFrameLevel and button:HasFixedFrameLevel() or false,
        scale = button:GetScale(),
        alpha = button.GetAlpha and button:GetAlpha() or 1,
        width = w,
        height = h,
        movable = button:IsMovable(),
        showOnMouseover = button.showOnMouseover and true or false,
        hasDragScript = button.GetScript and (button:GetScript("OnDragStart") ~= nil) or false,
        ldbName = ldbName,
    }
end

local function HookCollectedButton(button)
    if hookedButtons[button] then
        return
    end
    hookedButtons[button] = true

    button:HookScript("OnClick", function(self, mouseButton)
        local mod = ns.module
        if not mod or not mod.enabled or not collected[self] then
            return
        end
        if IsShiftKeyDown() and mouseButton == "RightButton" then
            Collector:ExcludeButton(self)
            return
        end
        if mod.db and mod.db.hideOnButtonClick and ns.Drawer then
            ns.Drawer:Hide()
        end
    end)
end

local function RestoreButton(button)
    local state = savedStates[button]
    if not state then
        return
    end
    if button.IsProtected and button:IsProtected() and InCombatLockdown() then
        return
    end

    button:SetParent(state.parent or Minimap)
    button:ClearAllPoints()
    if #state.points > 0 then
        for _, p in ipairs(state.points) do
            button:SetPoint(p[1], p[2], p[3], p[4], p[5])
        end
    else
        button:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
    end
    if state.strata then
        button:SetFrameStrata(state.strata)
    end
    if state.level then
        button:SetFrameLevel(state.level)
    end
    if button.SetFixedFrameStrata then
        button:SetFixedFrameStrata(state.fixedStrata and true or false)
    end
    if button.SetFixedFrameLevel then
        button:SetFixedFrameLevel(state.fixedLevel and true or false)
    end
    button:SetScale(state.scale or 1)
    if state.width and state.height and state.width > 0 and state.height > 0 then
        button:SetSize(state.width, state.height)
    end
    button:SetMovable(state.movable and true or false)
    if state.hasDragScript and button.RegisterForDrag then
        button:RegisterForDrag("LeftButton")
    end
    if state.showOnMouseover then
        button.showOnMouseover = true
    end
    if button.SetAlpha then
        button:SetAlpha(state.alpha or 1)
    end

    if state.ldbName and LibStub then
        local ldbIcon = LibStub("LibDBIcon-1.0", true)
        if ldbIcon and ldbIcon.Refresh then
            pcall(ldbIcon.Refresh, ldbIcon, state.ldbName)
        end
        if state.showOnMouseover and ldbIcon and ldbIcon.ShowOnEnter then
            pcall(ldbIcon.ShowOnEnter, ldbIcon, state.ldbName, true)
        end
    end
    savedStates[button] = nil
end

local function RemoveCollected(button)
    if not collected[button] then
        return
    end
    collected[button] = nil
    for i = #collectedOrder, 1, -1 do
        if collectedOrder[i] == button then
            tremove(collectedOrder, i)
            break
        end
    end
    RestoreButton(button)
end

local function SuppressButtonHoverFade(button)
    if button.showOnMouseover then
        button.showOnMouseover = false
    end
    if button.fadeOut and button.fadeOut.Stop then
        button.fadeOut:Stop()
    end
    if button.SetAlpha then
        button:SetAlpha(1)
    end
end

local function CollectButton(button, ldbName)
    if collected[button] then
        SuppressButtonHoverFade(button)
        return
    end
    SaveButtonState(button, ldbName)
    HookCollectedButton(button)
    button:SetMovable(false)
    if button.RegisterForDrag then
        button:RegisterForDrag()
    end
    SuppressButtonHoverFade(button)
    collected[button] = true
    tinsert(collectedOrder, button)
end

function Collector:ExcludeButton(button)
    local name = button and button:GetName()
    local mod = ns.module
    if not name or not mod or not mod.db then
        return
    end
    local existing = strtrim(mod.db.excluded or "")
    if existing == "" then
        mod.db.excluded = name
    else
        mod.db.excluded = existing .. ", " .. name
    end
    RemoveCollected(button)
    if ns.Drawer then
        ns.Drawer:Layout()
    end
    HearthCore:Print("Excluded minimap icon:", name)
end

function Collector:Scan()
    local mod = ns.module
    if not mod or not mod.enabled then
        return
    end
    if InCombatLockdown() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false

    local excludedTokens = BuildExcludedTokens(mod.db)

    -- Re-evaluate already collected buttons against updated exclusion list and hover fade
    local toRemove = {}
    for _, btn in ipairs(collectedOrder) do
        local name = btn:GetName()
        if ShouldIgnoreName(name, excludedTokens) then
            tinsert(toRemove, btn)
        else
            SuppressButtonHoverFade(btn)
        end
    end
    for _, btn in ipairs(toRemove) do
        RemoveCollected(btn)
    end

    -- 1. Scan LibDBIcon-1.0 registered buttons
    local ldbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if ldbIcon and ldbIcon.GetButtonList then
        for _, ldbName in ipairs(ldbIcon:GetButtonList()) do
            if ldbName ~= "HearthCore" then
                local btn = ldbIcon:GetMinimapButton(ldbName)
                local btnName = btn and btn.GetName and btn:GetName()
                local btnShown = btn and btn.IsShown and btn:IsShown()
                local btnEnabled = not btn or not btn.IsEnabled or btn:IsEnabled()
                local btnMouse = not btn or not btn.IsMouseEnabled or btn:IsMouseEnabled()
                local hasName = btn and HearthCore:IsAccessibleString(btnName)
                local validBtn = hasName and HearthCore:IsAccessibleValue(btnShown)
                local canCollect = collected[btn] or (btnShown and btnEnabled and btnMouse)
                if validBtn and canCollect and not ShouldIgnoreName(btnName, excludedTokens) then
                    CollectButton(btn, ldbName)
                end
            end
        end
        if not ldbCallbackRegistered and ldbIcon.RegisterCallback then
            ldbCallbackRegistered = true
            ldbIcon.RegisterCallback(Collector, "LibDBIcon_IconCreated", function(_, _, ldbName)
                if ldbName ~= "HearthCore" and ns.module and ns.module.enabled then
                    C_Timer.After(0.1, function()
                        Collector:Scan()
                    end)
                end
            end)
        end
    end

    -- 2. Scan direct Minimap children for non-LibDBIcon addon buttons
    if Minimap and Minimap.GetChildren then
        local children = { Minimap:GetChildren() }
        for _, child in ipairs(children) do
            if IsCollectibleMinimapChild(child, excludedTokens) then
                local childName = child:GetName()
                local ldbName = childName and string.match(childName, "^LibDBIcon10_(.+)$") or nil
                CollectButton(child, ldbName)
            end
        end
    end

    if ns.Drawer then
        ns.Drawer:Layout()
    end
    HearthCore:Debug("Minimap scan complete. Collected:", #collectedOrder)
end

function Collector:RestoreAll()
    if InCombatLockdown() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false
    for i = #collectedOrder, 1, -1 do
        local btn = collectedOrder[i]
        collected[btn] = nil
        collectedOrder[i] = nil
        RestoreButton(btn)
    end
end

function Collector:GetButtons()
    return collectedOrder
end

function Collector:GetCount()
    return #collectedOrder
end

function Collector:FlushPending()
    if pendingRefresh and not InCombatLockdown() then
        local mod = ns.module
        if mod and mod.enabled then
            self:Scan()
        else
            self:RestoreAll()
        end
    end
end

function Collector:PrintDiagnostics()
    local count = #collectedOrder
    HearthCore:Print(string.format("Minimap drawer icons (%d):", count))
    if count == 0 then
        return
    end
    for i, btn in ipairs(collectedOrder) do
        local name = (btn.GetName and btn:GetName()) or "<unnamed>"
        local strata = (btn.GetFrameStrata and btn:GetFrameStrata()) or "?"
        local level = (btn.GetFrameLevel and btn:GetFrameLevel()) or -1
        local fixedS = (btn.HasFixedFrameStrata and btn:HasFixedFrameStrata()) and "Y" or "N"
        local fixedL = (btn.HasFixedFrameLevel and btn:HasFixedFrameLevel()) and "Y" or "N"
        local alpha = (btn.GetAlpha and btn:GetAlpha()) or 1
        local enabled = (not btn.IsEnabled or btn:IsEnabled()) and "Y" or "N"
        local mouse = (not btn.IsMouseEnabled or btn:IsMouseEnabled()) and "Y" or "N"
        local onClick = (btn.GetScript and btn:GetScript("OnClick")) and "Y" or "N"
        local onUp = (btn.GetScript and btn:GetScript("OnMouseUp")) and "Y" or "N"
        local loc = string.format("%s:%d fixed=%s/%s a=%.2f", strata, level, fixedS, fixedL, alpha)
        local state = string.format("en=%s mouse=%s click=%s/%s", enabled, mouse, onClick, onUp)
        HearthCore:Print(string.format(" %d. %s | %s %s", i, name, loc, state))
    end
end
