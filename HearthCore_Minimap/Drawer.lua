local _, ns = ...

local Drawer = {}
ns.Drawer = Drawer

local drawerFrame = nil
local emptyLabel = nil
local outsideWatcher = nil

local function IsMouseOverFrame(frame)
    if not frame or not frame:IsShown() then
        return false
    end
    if frame.IsMouseOver then
        return frame:IsMouseOver()
    end
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not left or not right or not top or not bottom then
        return false
    end
    local x, y = GetCursorPosition()
    local scale = frame:GetEffectiveScale() or 1
    x = x / scale
    y = y / scale
    return x >= left and x <= right and y >= bottom and y <= top
end

local function SetOutsideWatcherActive(active)
    if not outsideWatcher then
        outsideWatcher = CreateFrame("Frame")
        outsideWatcher:SetScript("OnEvent", function()
            local mod = ns.module
            if not mod or not mod.db or not mod.db.hideOnClickOutside then
                return
            end
            if not drawerFrame or not drawerFrame:IsShown() then
                return
            end
            if IsMouseOverFrame(drawerFrame) then
                return
            end
            local anchor = ns.GetAnchorButton and ns.GetAnchorButton()
            if anchor and IsMouseOverFrame(anchor) then
                return
            end
            Drawer:Hide()
        end)
    end
    if active then
        outsideWatcher:RegisterEvent("GLOBAL_MOUSE_DOWN")
    else
        outsideWatcher:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end
end

local function HasValidPosition(frame)
    if not frame or not frame.GetCenter or not frame.GetLeft then
        return false
    end
    local left = frame:GetLeft()
    local x, y = frame:GetCenter()
    return HearthCore:IsAccessibleValue(left)
        and HearthCore:IsAccessibleValue(x)
        and HearthCore:IsAccessibleValue(y)
        and type(left) == "number"
        and type(x) == "number"
        and type(y) == "number"
end

local function AnchorDrawer(f)
    local anchor = ns.GetAnchorButton and ns.GetAnchorButton() or nil
    if not HasValidPosition(anchor) then
        anchor = HasValidPosition(Minimap) and Minimap or nil
    end

    f:ClearAllPoints()
    if not anchor then
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -180)
        return
    end

    local ax, ay = anchor:GetCenter()
    local ux, uy
    if UIParent and UIParent.GetCenter then
        ux, uy = UIParent:GetCenter()
    end
    if
        not HearthCore:IsAccessibleValue(ux)
        or not HearthCore:IsAccessibleValue(uy)
        or type(ux) ~= "number"
        or type(uy) ~= "number"
    then
        f:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
        return
    end

    local vert = (ay >= uy) and "TOP" or "BOTTOM"
    local horiz = (ax >= ux) and "RIGHT" or "LEFT"
    local relVert = (vert == "TOP") and "BOTTOM" or "TOP"
    local yOffset = (vert == "TOP") and -6 or 6

    f:SetPoint(vert .. horiz, anchor, relVert .. horiz, 0, yOffset)
end

local function EnsureDrawerFrame()
    if drawerFrame then
        return drawerFrame
    end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "HearthCoreMinimapDrawer", UIParent, template)
    f:SetFrameStrata("DIALOG")
    f:SetSize(140, 64)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    AnchorDrawer(f)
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
        f:SetBackdropColor(0.07, 0.07, 0.09, 0.94)
        f:SetBackdropBorderColor(0.85, 0.48, 0.20, 0.85)
    end

    local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
    title:SetText("|cffE87A30HearthCore|r")

    emptyLabel = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    emptyLabel:SetPoint("CENTER", f, "CENTER", 0, -8)
    emptyLabel:SetText("No icons found")

    f:SetScript("OnShow", function()
        SetOutsideWatcherActive(true)
    end)
    f:SetScript("OnHide", function()
        SetOutsideWatcherActive(false)
    end)

    tinsert(UISpecialFrames, "HearthCoreMinimapDrawer")
    drawerFrame = f
    return drawerFrame
end

function Drawer:GetFrame()
    return drawerFrame
end

function Drawer:Layout()
    local mod = ns.module
    if not mod or not mod.enabled then
        return
    end

    local f = EnsureDrawerFrame()
    AnchorDrawer(f)
    local db = mod.db
    local cols = math.max(1, db.columns or 5)
    local iconSize = math.max(20, db.iconSize or 32)
    local spacing = math.max(2, db.spacing or 4)
    local padX = 10
    local padTop = 26
    local padBottom = 10

    local buttons = ns.Collector:GetButtons()
    local count = #buttons

    if count == 0 then
        f:SetSize(140, 64)
        emptyLabel:Show()
        return
    end

    emptyLabel:Hide()
    local usedCols = math.min(cols, count)
    local rows = math.ceil(count / cols)
    local width = padX * 2 + usedCols * iconSize + math.max(0, usedCols - 1) * spacing
    local height = padTop + padBottom + rows * iconSize + math.max(0, rows - 1) * spacing
    f:SetSize(width, height)

    local baseStrata = f:GetFrameStrata()
    local baseLevel = f:GetFrameLevel() + 2
    local inCombat = InCombatLockdown()

    for index, btn in ipairs(buttons) do
        local col = (index - 1) % cols
        local row = math.floor((index - 1) / cols)
        local x = padX + col * (iconSize + spacing)
        local y = -(padTop + row * (iconSize + spacing))

        if not (inCombat and btn.IsProtected and btn:IsProtected()) then
            if btn.SetFixedFrameStrata then
                btn:SetFixedFrameStrata(false)
            end
            if btn.SetFixedFrameLevel then
                btn:SetFixedFrameLevel(false)
            end
            if btn:GetParent() ~= f then
                btn:SetParent(f)
            end
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
            btn:SetFrameStrata(baseStrata)
            btn:SetFrameLevel(baseLevel)
            btn:SetScale(1)
            btn:SetSize(iconSize, iconSize)
            if btn.showOnMouseover then
                btn.showOnMouseover = false
            end
            if btn.fadeOut and btn.fadeOut.Stop then
                btn.fadeOut:Stop()
            end
            if btn.SetAlpha then
                btn:SetAlpha(1)
            end
            btn:Show()
        end
    end
end

function Drawer:Show()
    local mod = ns.module
    if not mod or not mod.enabled then
        return
    end
    local f = EnsureDrawerFrame()
    if not ns.Collector:Scan() then
        self:Layout()
    end
    f:Show()
end

function Drawer:Hide()
    if drawerFrame and drawerFrame:IsShown() then
        drawerFrame:Hide()
    end
end

function Drawer:Toggle()
    if drawerFrame and drawerFrame:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end
