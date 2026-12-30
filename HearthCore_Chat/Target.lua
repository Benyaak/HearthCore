local _, ns = ...

local Target = {}
ns.Target = Target

local DEFAULT_COMBO = "ALT-LeftButton"
local REARM_MAX_DISTANCE = 6
local OVERLAY_WIDTH = 24
local OVERLAY_HEIGHT = 16
local MAX_MOUSE_BUTTON_SUFFIX = 5

local combatGuardFrame = nil
local secureButton = nil
local hookedChatFrames = {}
local tempWindowHooked = false

local activeSuffix = nil
local hoveredChatFrame = nil
local hoveredPlayer = nil
local armedChatFrame = nil
local armedPlayer = nil
local rearmAnchor = nil
local mouseDownOnOverlay = false
local pendingDisarm = false
local pendingCombatHide = false

local function IsFeatureEnabled()
    local mod = ns.module
    return mod and mod.enabled and mod.db and mod.db.clickToTarget and true or false
end

local function GetActiveCombo()
    local mod = ns.module
    local combo = mod and mod.db and mod.db.clickToTargetCombo
    if HearthCore:ParseClickCombo(combo) then
        return combo
    end
    return DEFAULT_COMBO
end

local function GetOwnNormalizedRealm()
    if GetNormalizedRealmName then
        local realm = GetNormalizedRealmName()
        if HearthCore:IsAccessibleString(realm) and realm ~= "" then
            return realm
        end
    end
    if GetRealmName then
        local realm = GetRealmName()
        if HearthCore:IsAccessibleString(realm) and realm ~= "" then
            return string.gsub(realm, "%s+", "")
        end
    end
    return nil
end

local function ExtractPlayerNameFromLink(link)
    if not HearthCore:IsAccessibleString(link) then
        return nil
    end
    local linkType, rawName = strsplit(":", link, 3)
    if linkType ~= "player" and linkType ~= "playerCommunity" then
        return nil
    end
    if not rawName or rawName == "" or string.len(rawName) > 80 then
        return nil
    end
    if string.find(rawName, "[%c]") or string.sub(rawName, 1, 1) == "/" then
        return nil
    end
    local name, realm = strsplit("-", rawName, 2)
    if not name or name == "" or string.find(name, "[^%a\128-\255]") then
        return nil
    end
    if realm and realm ~= "" then
        if string.find(realm, "[^%w\128-\255%-']") then
            return nil
        end
        local ownRealm = GetOwnNormalizedRealm()
        if ownRealm and strlower(realm) == strlower(ownRealm) then
            return name
        end
        return rawName
    end
    return name
end

local function HideTargetTooltip()
    if secureButton and GameTooltip and GameTooltip:GetOwner() == secureButton then
        GameTooltip:Hide()
    end
end

local function ShowTargetTooltip(playerName, combo)
    if not secureButton or not GameTooltip then
        return
    end
    GameTooltip:SetOwner(secureButton, "ANCHOR_CURSOR")
    GameTooltip:SetText("Target " .. playerName, 1, 0.82, 0)
    GameTooltip:AddLine(HearthCore:FormatClickCombo(combo) .. " to target", 0.85, 0.85, 0.85)
    GameTooltip:Show()
end

local function ClearButtonSuffixes()
    if not secureButton or InCombatLockdown() then
        return
    end
    for i = 1, MAX_MOUSE_BUTTON_SUFFIX do
        local suffix = tostring(i)
        secureButton:SetAttribute("type" .. suffix, nil)
        secureButton:SetAttribute("macrotext" .. suffix, nil)
    end
    activeSuffix = nil
end

local function Disarm(reason)
    HideTargetTooltip()
    if reason == "modifier" and armedPlayer and armedChatFrame then
        local x, y = GetCursorPosition()
        rearmAnchor = {
            x = x,
            y = y,
            cf = armedChatFrame,
            player = armedPlayer,
        }
    end
    armedChatFrame = nil
    armedPlayer = nil
    pendingDisarm = false
    mouseDownOnOverlay = false
    if reason ~= "modifier" then
        hoveredChatFrame = nil
        hoveredPlayer = nil
        rearmAnchor = nil
    end
    if secureButton and secureButton:IsShown() then
        if not InCombatLockdown() then
            secureButton:Hide()
            pendingCombatHide = false
        else
            pendingCombatHide = true
        end
    end
end

local function EnsureSecureButton()
    if secureButton then
        return secureButton
    end
    combatGuardFrame = CreateFrame("Frame", "HearthCoreChatTargetGuard", UIParent)
    combatGuardFrame:SetAllPoints(UIParent)
    if RegisterStateDriver then
        RegisterStateDriver(combatGuardFrame, "visibility", "[combat] hide; show")
    end

    local btn = CreateFrame("Button", "HearthCoreChatTargetButton", combatGuardFrame, "SecureActionButtonTemplate")
    btn:SetFrameStrata("TOOLTIP")
    btn:SetFrameLevel(100)
    btn:SetSize(OVERLAY_WIDTH, OVERLAY_HEIGHT)
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:Hide()

    btn:HookScript("OnMouseDown", function()
        mouseDownOnOverlay = true
    end)
    btn:HookScript("OnMouseUp", function()
        mouseDownOnOverlay = false
        if pendingDisarm then
            Disarm("modifier")
        end
    end)
    btn:HookScript("OnLeave", function()
        Disarm("leave")
    end)

    secureButton = btn
    return secureButton
end

local function Arm(chatFrame, playerName)
    if not IsFeatureEnabled() or not playerName or InCombatLockdown() then
        return
    end
    local combo = GetActiveCombo()
    local _, _, suffix = HearthCore:ParseClickCombo(combo)
    if not suffix or not HearthCore:IsClickComboModifierDown(combo) then
        return
    end

    local btn = EnsureSecureButton()
    if activeSuffix and activeSuffix ~= suffix then
        btn:SetAttribute("type" .. activeSuffix, nil)
        btn:SetAttribute("macrotext" .. activeSuffix, nil)
    end
    btn:SetAttribute("type" .. suffix, "macro")
    btn:SetAttribute("macrotext" .. suffix, "/targetexact " .. playerName)
    activeSuffix = suffix

    local x, y = GetCursorPosition()
    local scale = UIParent and UIParent:GetEffectiveScale() or 1
    if not scale or scale == 0 then
        scale = 1
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)

    armedChatFrame = chatFrame
    armedPlayer = playerName
    rearmAnchor = nil
    pendingDisarm = false
    pendingCombatHide = false

    btn:Show()
    ShowTargetTooltip(playerName, combo)
end

local function HookChatFrame(chatFrame)
    if not chatFrame or chatFrame == COMBATLOG or hookedChatFrames[chatFrame] then
        return
    end
    hookedChatFrames[chatFrame] = true

    chatFrame:HookScript("OnHyperlinkEnter", function(self, link)
        if not IsFeatureEnabled() then
            return
        end
        local playerName = ExtractPlayerNameFromLink(link)
        if playerName then
            hoveredChatFrame = self
            hoveredPlayer = playerName
            rearmAnchor = nil
            if HearthCore:IsClickComboModifierDown(GetActiveCombo()) then
                Arm(self, playerName)
            end
        elseif not (secureButton and secureButton:IsShown()) then
            hoveredChatFrame = nil
            hoveredPlayer = nil
        end
    end)

    chatFrame:HookScript("OnHyperlinkLeave", function(self)
        if secureButton and secureButton:IsShown() then
            return
        end
        if hoveredChatFrame == self then
            hoveredChatFrame = nil
            hoveredPlayer = nil
        end
    end)

    chatFrame:HookScript("OnMouseWheel", function(self)
        if armedChatFrame == self then
            Disarm("leave")
        end
    end)
end

local function HookAllChatFrames()
    local total = NUM_CHAT_WINDOWS or 10
    for i = 1, total do
        HookChatFrame(_G["ChatFrame" .. i])
    end
    if type(CHAT_FRAMES) == "table" then
        for _, frameName in ipairs(CHAT_FRAMES) do
            HookChatFrame(_G[frameName])
        end
    end
    if not tempWindowHooked and FCF_OpenTemporaryWindow then
        tempWindowHooked = true
        hooksecurefunc("FCF_OpenTemporaryWindow", HookAllChatFrames)
    end
end

local function OnModifierStateChanged()
    if not IsFeatureEnabled() then
        return
    end
    if HearthCore:IsClickComboModifierDown(GetActiveCombo()) then
        if armedPlayer then
            return
        end
        if hoveredPlayer and hoveredChatFrame then
            Arm(hoveredChatFrame, hoveredPlayer)
        elseif rearmAnchor then
            local x, y = GetCursorPosition()
            local withinX = math.abs(x - rearmAnchor.x) <= REARM_MAX_DISTANCE
            local withinY = math.abs(y - rearmAnchor.y) <= REARM_MAX_DISTANCE
            if withinX and withinY and rearmAnchor.cf and MouseIsOver(rearmAnchor.cf) then
                Arm(rearmAnchor.cf, rearmAnchor.player)
            else
                rearmAnchor = nil
            end
        end
    elseif armedPlayer then
        if mouseDownOnOverlay then
            pendingDisarm = true
        else
            Disarm("modifier")
        end
    end
end

local function OnCombatStart()
    HideTargetTooltip()
    if secureButton and secureButton:IsShown() then
        pendingCombatHide = true
    end
    hoveredChatFrame = nil
    hoveredPlayer = nil
    armedChatFrame = nil
    armedPlayer = nil
    rearmAnchor = nil
    mouseDownOnOverlay = false
    pendingDisarm = false
end

local function OnCombatEnd()
    if IsFeatureEnabled() then
        EnsureSecureButton()
    end
    if secureButton and (pendingCombatHide or secureButton:IsShown()) then
        secureButton:Hide()
    end
    pendingCombatHide = false
    if not IsFeatureEnabled() then
        HearthCore:UnregisterEvent(Target, "PLAYER_REGEN_ENABLED")
    end
end

function Target:Apply(enabled)
    if enabled then
        HookAllChatFrames()
        if not InCombatLockdown() then
            EnsureSecureButton()
            Disarm("apply")
            ClearButtonSuffixes()
        end
        HearthCore:RegisterEvent(Target, "MODIFIER_STATE_CHANGED", OnModifierStateChanged)
        HearthCore:RegisterEvent(Target, "PLAYER_REGEN_DISABLED", OnCombatStart)
        HearthCore:RegisterEvent(Target, "PLAYER_REGEN_ENABLED", OnCombatEnd)
    else
        Disarm("disable")
        HearthCore:UnregisterEvent(Target, "MODIFIER_STATE_CHANGED")
        HearthCore:UnregisterEvent(Target, "PLAYER_REGEN_DISABLED")
        if not pendingCombatHide then
            HearthCore:UnregisterEvent(Target, "PLAYER_REGEN_ENABLED")
        end
    end
end
