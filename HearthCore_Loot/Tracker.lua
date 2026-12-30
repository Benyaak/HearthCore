local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local Parser = ns.Parser

Tracker.QUALITY_RGB = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 },
}

local CHOICE_RANK = {
    need = 1,
    de = 2,
    greed = 3,
    pass = 4,
    autopass = 5,
    undecided = 6,
}

local CHOICE_LABELS = {
    need = "NEED",
    de = "DE",
    greed = "GREED",
    pass = "PASS",
    autopass = "AUTO",
    undecided = "WAIT",
}

local LOOT_METHOD_LABELS = {
    master = "Master Loot",
    group = "Group Loot",
    nbg = "Need Before Greed",
    ffa = "Free for All",
    roundrobin = "Round Robin",
    personal = "Personal Loot",
}

local ML_PENDING_EXPIRE_SECONDS = 900
local ML_UNLINKED_MATCH_SECONDS = 300
local AWARD_DEDUP_SECONDS = 2
local GL_EXPIRE_GRACE_SECONDS = 15

local state = {
    lootMethod = "group",
    masterLooter = nil,
    rosterByName = {},
    classCache = {},
    recentAwards = {},
    listeners = {},
    ticker = nil,
}

local function GetDB()
    return ns.module and ns.module.db or nil
end

function Tracker:GetQualityColorHex(quality)
    local rgb = self.QUALITY_RGB[quality or 1] or self.QUALITY_RGB[1]
    return string.format(
        "|cff%02x%02x%02x",
        math.floor(rgb[1] * 255 + 0.5),
        math.floor(rgb[2] * 255 + 0.5),
        math.floor(rgb[3] * 255 + 0.5)
    )
end

function Tracker:GetClassColorHex(classFile)
    if classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        if c.colorStr then
            return "|c" .. c.colorStr
        end
        return string.format(
            "|cff%02x%02x%02x",
            math.floor((c.r or 1) * 255 + 0.5),
            math.floor((c.g or 1) * 255 + 0.5),
            math.floor((c.b or 1) * 255 + 0.5)
        )
    end
    return "|cffffffff"
end

function Tracker:GetPlayerClass(shortName)
    if not shortName then
        return nil
    end
    local entry = state.rosterByName[shortName]
    if entry and entry.classFile then
        return entry.classFile
    end
    return state.classCache[shortName]
end

function Tracker:FormatPlayerName(shortName, classFile)
    local cls = classFile or self:GetPlayerClass(shortName)
    return self:GetClassColorHex(cls) .. tostring(shortName or "Unknown") .. "|r"
end

function Tracker:FormatClock(ts, includeSeconds)
    if not ts then
        return ""
    end
    if date then
        return date(includeSeconds and "%H:%M:%S" or "%H:%M", ts)
    end
    return ""
end

function Tracker:RegisterListener(fn)
    if type(fn) == "function" then
        tinsert(state.listeners, fn)
    end
end

local summaries = setmetatable({}, { __mode = "k" })
local preview
function Tracker:GetDisplayHistory()
    return preview or self:GetHistory()
end
function Tracker:EndPreview()
    preview = nil
end
function Tracker:InvalidateSummaries()
    wipe(summaries)
end
local function NotifyListeners(reason, session)
    if session then
        summaries[session] = nil
    end
    if reason ~= "preview" and reason ~= "item_loaded" then
        preview = nil
    end
    for _, fn in ipairs(state.listeners) do
        HearthCore:SafeCall(fn, reason, session)
    end
end

local function NormalizeLootMethod(raw)
    if type(raw) == "string" then
        local lower = strlower(raw)
        if lower == "master" or lower == "masterlooter" then
            return "master"
        elseif lower == "group" or lower == "grouploot" then
            return "group"
        elseif lower == "needbeforegreed" then
            return "nbg"
        elseif lower == "freeforall" then
            return "ffa"
        elseif lower == "roundrobin" then
            return "roundrobin"
        elseif lower == "personalloot" then
            return "personal"
        end
        return lower
    end
    if type(raw) == "number" and Enum and Enum.LootMethod then
        if raw == Enum.LootMethod.Masterlooter then
            return "master"
        elseif raw == Enum.LootMethod.Group then
            return "group"
        elseif raw == Enum.LootMethod.Needbeforegreed then
            return "nbg"
        elseif raw == Enum.LootMethod.Freeforall then
            return "ffa"
        elseif raw == Enum.LootMethod.Roundrobin then
            return "roundrobin"
        elseif raw == Enum.LootMethod.Personal then
            return "personal"
        end
    end
    return "group"
end

local function QueryLootMethod()
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, method, partyID, raidID = pcall(C_PartyInfo.GetLootMethod)
        if ok and method ~= nil then
            return method, partyID, raidID
        end
    end
    if GetLootMethod then
        local ok, method, partyID, raidID = pcall(GetLootMethod)
        if ok and method ~= nil then
            return method, partyID, raidID
        end
    end
    return "group", nil, nil
end

local function InRaid()
    return IsInRaid and IsInRaid() and true or false
end

local function InGroup()
    return (IsInGroup and IsInGroup() and true or false) or InRaid()
end

local function GetMemberCount()
    if GetNumGroupMembers then
        return GetNumGroupMembers() or 0
    end
    return 0
end

local function UnitKey(unit)
    if not UnitName then
        return
    end
    local name, realm = UnitName(unit)
    if HearthCore:IsAccessibleString(name) and HearthCore:IsAccessibleString(realm) and realm ~= "" then
        return name .. "-" .. realm
    end
    return name
end

local function CacheUnit(unit, isLeader, isAssistant, mlName)
    if not unit then
        return nil
    end
    local name = UnitKey(unit)
    if not HearthCore:IsAccessibleString(name) or name == "" then
        return nil
    end
    local short = Parser:ShortName(name)
    local classFile = nil
    if UnitClass then
        local _, token = UnitClass(unit)
        if HearthCore:IsAccessibleString(token) then
            classFile = token
        end
    end
    if classFile then
        state.classCache[short] = classFile
    end
    state.rosterByName[short] = {
        name = short,
        classFile = classFile or state.classCache[short],
        isLeader = isLeader and true or false,
        isAssistant = isAssistant and true or false,
        isMasterLooter = (mlName and short == mlName) and true or false,
    }
    return short
end

function Tracker:UpdateGroupState()
    if state.grouped and not InGroup() then
        for _, s in ipairs(self:GetHistory()) do
            if (s.status == "active" or s.status == "pending") and not s.manual then
                s.status = "expired"
                s.groupSnapshot = nil
                NotifyListeners("session_resolved", s)
            end
        end
        wipe(state.recentAwards)
    end
    state.grouped = InGroup()
    wipe(state.rosterByName)
    wipe(state.classCache)

    local method, partyID, raidID = QueryLootMethod()
    state.lootMethod = NormalizeLootMethod(method)

    local mlName = nil
    if raidID and raidID > 0 and UnitName then
        local rawName = UnitKey("raid" .. tostring(raidID))
        if HearthCore:IsAccessibleString(rawName) and rawName ~= "" then
            mlName = Parser:ShortName(rawName)
        end
    elseif partyID ~= nil and UnitName then
        local unit = (partyID == 0) and "player" or ("party" .. tostring(partyID))
        local rawName = UnitKey(unit)
        if HearthCore:IsAccessibleString(rawName) and rawName ~= "" then
            mlName = Parser:ShortName(rawName)
        end
    end
    state.masterLooter = mlName

    local playerIsLeader = UnitIsGroupLeader and UnitIsGroupLeader("player") and true or false
    local playerIsAssist = UnitIsGroupAssistant and UnitIsGroupAssistant("player") and true or false
    CacheUnit("player", playerIsLeader, playerIsAssist, mlName)

    if InRaid() then
        local total = GetMemberCount()
        for i = 1, total do
            local name, rank, fileName
            if GetRaidRosterInfo then
                local rName, rRank, _, _, _, rFile = GetRaidRosterInfo(i)
                name, rank, fileName = rName, rRank, rFile
            end
            if HearthCore:IsAccessibleString(name) and name ~= "" then
                local short = Parser:ShortName(name)
                if HearthCore:IsAccessibleString(fileName) then
                    state.classCache[short] = fileName
                end
                state.rosterByName[short] = {
                    name = short,
                    classFile = fileName or state.classCache[short],
                    isLeader = (rank == 2),
                    isAssistant = (rank == 1),
                    isMasterLooter = (mlName and short == mlName) and true or false,
                }
            else
                local unit = "raid" .. tostring(i)
                local isLead = UnitIsGroupLeader and UnitIsGroupLeader(unit) and true or false
                local isAsst = UnitIsGroupAssistant and UnitIsGroupAssistant(unit) and true or false
                CacheUnit(unit, isLead, isAsst, mlName)
            end
        end
    elseif InGroup() then
        local total = GetMemberCount()
        for i = 1, math.max(4, total - 1) do
            local unit = "party" .. tostring(i)
            local isLead = UnitIsGroupLeader and UnitIsGroupLeader(unit) and true or false
            local isAsst = UnitIsGroupAssistant and UnitIsGroupAssistant(unit) and true or false
            CacheUnit(unit, isLead, isAsst, mlName)
        end
    end
end

function Tracker:GetGroupSummary()
    if not InGroup() then
        return "Solo"
    end
    local count = GetMemberCount()
    local kind = InRaid() and string.format("Raid (%d)", count) or string.format("Party (%d)", count)
    local methodLabel = LOOT_METHOD_LABELS[state.lootMethod] or state.lootMethod
    if state.lootMethod == "master" and state.masterLooter then
        return string.format("%s - %s (ML: %s)", kind, methodLabel, state.masterLooter)
    end
    return string.format("%s - %s", kind, methodLabel)
end

function Tracker:IsInGroupMember(shortName)
    if not shortName then
        return false
    end
    return state.rosterByName[shortName] ~= nil
end

function Tracker:IsMasterOrOfficer(senderShort, event)
    if event == "CHAT_MSG_RAID_WARNING" then
        return true
    end
    local db = GetDB()
    local authority = (db and db.mlAuthority) or "officer"
    if authority == "anyone" then
        return true
    end
    if state.masterLooter and senderShort == state.masterLooter then
        return true
    end
    local member = state.rosterByName[senderShort]
    if authority == "ml_only" then
        if not state.masterLooter and member and member.isLeader then
            return true
        end
        return false
    end
    -- "officer": Master Looter, Leader, or Assistant
    if member and (member.isMasterLooter or member.isLeader or member.isAssistant) then
        return true
    end
    return false
end

function Tracker:GetHistory()
    local db = GetDB()
    if not db then
        return {}
    end
    if type(db.history) ~= "table" then
        db.history = {}
    end
    return db.history
end

function Tracker:GetSessionById(sessionId)
    if not sessionId then
        return nil
    end
    for _, session in ipairs(sessionId < 0 and self:GetDisplayHistory() or self:GetHistory()) do
        if session.id == sessionId then
            return session
        end
    end
    return nil
end

function Tracker:GetActiveCount()
    local count = 0
    for _, session in ipairs(self:GetHistory()) do
        if session.status == "active" then
            count = count + 1
        end
    end
    return count
end

function Tracker:HasActiveSessions()
    return self:GetActiveCount() > 0
end

function Tracker:PruneHistory()
    local db = GetDB()
    if not db then
        return
    end
    local maxEntries = math.max(20, math.min(500, math.floor(tonumber(db.maxHistory) or 100)))
    db.maxHistory = maxEntries
    local history = Tracker:GetHistory()
    while #history > maxEntries do
        tremove(history)
    end
end

local function AllocateSessionId()
    local db = GetDB()
    if not db then
        return time()
    end
    local nextId = (tonumber(db.nextSessionId) or 1)
    db.nextSessionId = nextId + 1
    return nextId
end

local function FetchItemInfoSafe(query)
    if not query then
        return nil, nil, nil
    end
    local name, quality, icon
    if C_Item and C_Item.GetItemInfo then
        local ok, n, _, q, _, _, _, _, _, _, tex = pcall(C_Item.GetItemInfo, query)
        if ok then
            name, quality, icon = n, q, tex
        end
    elseif GetItemInfo then
        local ok, n, _, q, _, _, _, _, _, _, tex = pcall(GetItemInfo, query)
        if ok then
            name, quality, icon = n, q, tex
        end
    end
    if not icon and C_Item and C_Item.GetItemIconByID then
        local ok, tex = pcall(C_Item.GetItemIconByID, query)
        if ok then
            icon = tex
        end
    elseif not icon and GetItemIcon then
        local ok, tex = pcall(GetItemIcon, query)
        if ok then
            icon = tex
        end
    end
    return name, quality, icon
end

local function BackfillItemInfo(session)
    local itemId = session.itemId
    if not itemId then
        return
    end
    local name, quality, icon = FetchItemInfoSafe(session.itemLink or itemId)
    if name then
        session.itemName = name
    end
    if quality ~= nil then
        session.itemQuality = quality
    end
    if icon then
        session.itemIcon = icon
    end

    if session.itemName and session.itemQuality ~= nil and session.itemIcon then
        return
    end

    if Item and Item.CreateFromItemID then
        local ok, obj = pcall(Item.CreateFromItemID, Item, itemId)
        if ok and obj and obj.ContinueOnItemLoad then
            obj:ContinueOnItemLoad(function()
                local loadedName, loadedQuality, loadedIcon = FetchItemInfoSafe(session.itemLink or itemId)
                local changed = false
                if loadedName and session.itemName ~= loadedName then
                    session.itemName = loadedName
                    changed = true
                end
                if loadedQuality ~= nil and session.itemQuality ~= loadedQuality then
                    session.itemQuality = loadedQuality
                    changed = true
                end
                if loadedIcon and session.itemIcon ~= loadedIcon then
                    session.itemIcon = loadedIcon
                    changed = true
                end
                if changed then
                    NotifyListeners("item_loaded", session)
                end
            end)
            return
        end
    end
    if C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, itemId)
    end
end

local function CurrentZone()
    if GetRealZoneText then
        local z = GetRealZoneText()
        if HearthCore:IsAccessibleString(z) and z ~= "" then
            return z
        end
    end
    return "Unknown"
end

local function CurrentCharacter()
    return UnitName("player") .. "-" .. (GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName())
end

function Tracker:PrepareHistory()
    local history = self:GetHistory()
    local owner = CurrentCharacter()
    for i = #history, 1, -1 do
        local s = history[i]
        if type(s) ~= "table" or s.isTest then
            tremove(history, i)
        elseif (s.status == "active" or s.status == "pending") and s.owner ~= owner then
            s.status = "expired"
            s.groupSnapshot = nil
        end
    end
    self:InvalidateSummaries()
    self:PruneHistory()
    for _, s in ipairs(history) do
        for _, entry in pairs(s.rolls or {}) do
            local d = entry.duplicates
            if d and #d > 5 then
                entry.duplicateCount = entry.duplicateCount or #d
                entry.duplicates = { unpack(d, #d - 4, #d) }
            end
        end
    end
end

local function InsertSession(session)
    session.owner = CurrentCharacter()
    local history = Tracker:GetHistory()
    tinsert(history, 1, session)
    Tracker:PruneHistory()
    Tracker:StartTicker()
    return session
end

local function SnapshotPartyIfSmall()
    if InRaid() then
        return nil
    end
    local count = GetMemberCount()
    if count > 5 then
        return nil
    end
    local snap = {}
    for short, info in pairs(state.rosterByName) do
        snap[short] = info.classFile or state.classCache[short]
    end
    if not next(snap) then
        return nil
    end
    return snap
end

function Tracker:OnStartLootRoll(rollID, rollTime)
    local db = GetDB()
    if not db then
        return
    end

    local icon, name, count, quality
    if GetLootRollItemInfo then
        local ok, tex, n, c, q = pcall(GetLootRollItemInfo, rollID)
        if ok then
            icon, name, count, quality = tex, n, c, q
        end
    end

    local link = nil
    if GetLootRollItemLink then
        local ok, l = pcall(GetLootRollItemLink, rollID)
        if ok and HearthCore:IsAccessibleString(l) then
            link = l
        end
    end

    local minQuality = tonumber(db.minQuality) or 2
    if quality ~= nil and quality < minQuality then
        return
    end

    local duration = 60
    if type(rollTime) == "number" and rollTime > 0 then
        duration = math.floor(rollTime / 1000)
    elseif GetLootRollTimeLeft then
        local ok, left = pcall(GetLootRollTimeLeft, rollID)
        if ok and type(left) == "number" and left > 0 then
            duration = math.floor(left / 1000)
        end
    end

    self:UpdateGroupState()
    local now = time()
    local itemId = Parser:ExtractItemId(link)
    local itemKey = Parser:GetItemKey(link) or (name and ("name:" .. name)) or ("roll:" .. tostring(rollID))

    local session = {
        id = AllocateSessionId(),
        mode = "group",
        status = "active",
        rollID = rollID,
        itemKey = itemKey,
        itemLink = link,
        itemId = itemId,
        itemName = name or Parser:ExtractItemName(link) or ("Item #" .. tostring(itemId or rollID)),
        itemIcon = icon or 134400,
        itemQuality = quality or 1,
        itemCount = count or 1,
        startedAt = now,
        expiresAt = now + duration,
        resolvedAt = nil,
        zone = CurrentZone(),
        character = Parser:ShortName(UnitName("player") or "Unknown"),
        groupSnapshot = SnapshotPartyIfSmall(),
        rolls = {},
        winners = {},
    }

    InsertSession(session)
    BackfillItemInfo(session)
    NotifyListeners("session_started", session)
end

local function FindOpenGroupSession(itemKey, matcher)
    local history = Tracker:GetHistory()
    -- Iterate oldest-to-newest for FIFO disambiguation of simultaneous identical drops
    for i = #history, 1, -1 do
        local s = history[i]
        if s.mode == "group" and s.status == "active" and s.itemKey == itemKey then
            if not matcher or matcher(s) then
                return s
            end
        end
    end
    return nil
end

local function CreateLazyGroupSession(parsed)
    local db = GetDB()
    local _, quality, icon = FetchItemInfoSafe(parsed.itemLink or parsed.itemId)
    local minQuality = db and tonumber(db.minQuality) or 2
    if quality ~= nil and quality < minQuality then
        return nil
    end

    local now = time()
    local session = {
        id = AllocateSessionId(),
        mode = "group",
        status = "active",
        itemKey = Parser:GetItemKey(parsed.itemLink) or ("name:" .. tostring(parsed.itemName)),
        itemLink = parsed.itemLink,
        itemId = parsed.itemId,
        itemName = parsed.itemName or "Unknown Item",
        itemIcon = icon or 134400,
        itemQuality = quality or 1,
        itemCount = 1,
        startedAt = now,
        expiresAt = now + 60,
        resolvedAt = nil,
        zone = CurrentZone(),
        character = Parser:ShortName(UnitName("player") or "Unknown"),
        groupSnapshot = SnapshotPartyIfSmall(),
        rolls = {},
        winners = {},
    }

    InsertSession(session)
    BackfillItemInfo(session)
    NotifyListeners("session_started", session)
    return session
end

local function ClosePreviousActiveMasterSessions()
    local changed = false
    for _, s in ipairs(Tracker:GetHistory()) do
        if s.mode == "master" and s.status == "active" then
            s.status = "pending"
            changed = true
            NotifyListeners("session_updated", s)
        end
    end
    return changed
end

local function IsDuplicateAward(player, itemKey)
    local now = time()
    local key = tostring(player) .. "|" .. tostring(itemKey)
    local prev = state.recentAwards[key]
    if prev and (now - prev) <= AWARD_DEDUP_SECONDS then
        return true
    end
    state.recentAwards[key] = now
    -- Periodic light cleanup
    for k, ts in pairs(state.recentAwards) do
        if now - ts > 30 then
            state.recentAwards[k] = nil
        end
    end
    return false
end

local function HandleMasterLootAward(parsed)
    local itemKey = Parser:GetItemKey(parsed.itemLink)
    if not itemKey or not parsed.player then
        return
    end
    if IsDuplicateAward(parsed.player, itemKey) then
        return
    end

    local now = time()
    local history = Tracker:GetHistory()
    local target = nil

    -- 1. Match newest active/pending ML session with the exact item key within 15 minutes
    for _, s in ipairs(history) do
        if
            s.mode == "master"
            and (s.status == "active" or s.status == "pending")
            and not s.unlinked
            and s.itemKey == itemKey
            and (now - (s.startedAt or 0)) <= ML_PENDING_EXPIRE_SECONDS
        then
            target = s
            break
        end
    end

    -- 2. Fallback: match unlinked ML session where this recipient rolled within 5 minutes
    if not target then
        for _, s in ipairs(history) do
            if
                s.mode == "master"
                and s.unlinked
                and (s.status == "active" or s.status == "pending")
                and s.rolls
                and s.rolls[parsed.player]
                and (now - (s.startedAt or 0)) <= ML_UNLINKED_MATCH_SECONDS
            then
                target = s
                target.unlinked = false
                target.itemKey = itemKey
                target.itemLink = parsed.itemLink
                target.itemId = parsed.itemId
                target.itemName = parsed.itemName or target.itemName
                BackfillItemInfo(target)
                break
            end
        end
    end

    if not target then
        return
    end

    target.winners = target.winners or {}
    local existingRoll = target.rolls and target.rolls[parsed.player]
    tinsert(target.winners, {
        player = parsed.player,
        classFile = Tracker:GetPlayerClass(parsed.player),
        roll = existingRoll and existingRoll.roll or nil,
        category = existingRoll and existingRoll.category or nil,
        at = now,
    })

    if #target.winners >= (target.itemCount or 1) then
        target.status = "won"
        target.resolvedAt = now
        NotifyListeners("session_resolved", target)
    else
        NotifyListeners("session_updated", target)
    end
end

function Tracker:OnLootChatMessage(msg)
    local parsed = Parser:ParseLootMessage(msg)
    if not parsed then
        return
    end

    if parsed.kind == "loot_received" then
        HandleMasterLootAward(parsed)
        return
    end

    local itemKey = Parser:GetItemKey(parsed.itemLink)
    if not itemKey then
        return
    end

    local session = nil
    if parsed.kind == "choice" then
        session = FindOpenGroupSession(itemKey, function(s)
            return not (s.rolls and s.rolls[parsed.player])
        end)
        if not session then
            session = FindOpenGroupSession(itemKey)
        end
    elseif parsed.kind == "roll" then
        -- Prefer an open session where this player picked this choice and has not rolled a number yet
        session = FindOpenGroupSession(itemKey, function(s)
            local r = s.rolls and s.rolls[parsed.player]
            return r and r.choice == parsed.choice and r.roll == nil
        end)
        if not session then
            session = FindOpenGroupSession(itemKey, function(s)
                local r = s.rolls and s.rolls[parsed.player]
                return not r or r.roll == nil
            end)
        end
        if not session then
            session = FindOpenGroupSession(itemKey)
        end
    elseif parsed.kind == "win" then
        session = FindOpenGroupSession(itemKey, function(s)
            return s.rolls and s.rolls[parsed.player] ~= nil
        end)
        if not session then
            session = FindOpenGroupSession(itemKey)
        end
    elseif parsed.kind == "all_passed" then
        session = FindOpenGroupSession(itemKey)
    end

    if not session then
        session = CreateLazyGroupSession(parsed)
        if not session then
            return
        end
    end

    local now = time()
    session.rolls = session.rolls or {}

    if parsed.kind == "choice" then
        local entry = session.rolls[parsed.player]
            or {
                player = parsed.player,
                classFile = self:GetPlayerClass(parsed.player),
            }
        entry.choice = parsed.choice
        entry.at = now
        session.rolls[parsed.player] = entry
        NotifyListeners("session_updated", session)
    elseif parsed.kind == "roll" then
        local entry = session.rolls[parsed.player]
            or {
                player = parsed.player,
                classFile = self:GetPlayerClass(parsed.player),
            }
        entry.choice = parsed.choice or entry.choice
        entry.roll = parsed.roll
        entry.at = now
        session.rolls[parsed.player] = entry
        NotifyListeners("session_updated", session)
    elseif parsed.kind == "win" then
        local entry = session.rolls[parsed.player]
        if entry then
            if parsed.rollType and not entry.choice then
                entry.choice = parsed.rollType
            end
            if parsed.roll and not entry.roll then
                entry.roll = parsed.roll
            end
        elseif parsed.rollType or parsed.roll then
            session.rolls[parsed.player] = {
                player = parsed.player,
                classFile = self:GetPlayerClass(parsed.player),
                choice = parsed.rollType or "need",
                roll = parsed.roll,
                at = now,
            }
        end
        session.winners = {
            {
                player = parsed.player,
                classFile = self:GetPlayerClass(parsed.player),
                roll = parsed.roll or (entry and entry.roll) or nil,
                choice = parsed.rollType or (entry and entry.choice) or nil,
                at = now,
            },
        }
        session.status = "won"
        session.resolvedAt = now
        session.groupSnapshot = nil
        NotifyListeners("session_resolved", session)
    elseif parsed.kind == "all_passed" then
        session.status = "passed"
        session.resolvedAt = now
        session.groupSnapshot = nil
        NotifyListeners("session_resolved", session)
    end
end

function Tracker:OnGroupChatMessage(event, msg, sender)
    if not InGroup() then
        return
    end
    local senderShort = Parser:ShortName(sender)
    if not self:IsMasterOrOfficer(senderShort, event) then
        return
    end
    local isMaster = state.masterLooter ~= nil and senderShort == state.masterLooter
    local isMasterOrRW = (event == "CHAT_MSG_RAID_WARNING") or isMaster
    local ann = Parser:ParseMasterLootAnnouncement(msg, isMasterOrRW)
    if not ann then
        return
    end

    local db = GetDB()
    local timeout = db and tonumber(db.mlRollTimeout) or 60
    local _, quality, icon = FetchItemInfoSafe(ann.itemLink or ann.itemId)
    local now = time()

    ClosePreviousActiveMasterSessions()

    local session = {
        id = AllocateSessionId(),
        mode = "master",
        status = "active",
        itemKey = Parser:GetItemKey(ann.itemLink) or ("name:" .. ann.itemName),
        itemLink = ann.itemLink,
        itemId = ann.itemId,
        itemName = ann.itemName,
        itemIcon = icon or 134400,
        itemQuality = quality or 1,
        itemCount = ann.itemCount or 1,
        announcedBy = senderShort,
        note = (ann.note ~= "") and ann.note or nil,
        startedAt = now,
        expiresAt = now + timeout,
        resolvedAt = nil,
        zone = CurrentZone(),
        character = Parser:ShortName(UnitName("player") or "Unknown"),
        rolls = {},
        winners = {},
    }

    InsertSession(session)
    BackfillItemInfo(session)
    NotifyListeners("session_started", session)
end

function Tracker:StartManualMasterRoll(inputText)
    if not ns.module.enabled then
        return
    end
    local trimmed = strtrim(inputText or "")
    if trimmed == "" then
        return nil
    end

    local link = Parser:ExtractFirstItemLink(trimmed)
    local itemId = link and Parser:ExtractItemId(link) or nil
    local itemName = link and Parser:ExtractItemName(link) or trimmed
    local note = nil
    if link then
        local startPos, endPos = string.find(trimmed, link, 1, true)
        if startPos and endPos then
            local remainder = strtrim(string.sub(trimmed, 1, startPos - 1) .. " " .. string.sub(trimmed, endPos + 1))
            if remainder ~= "" then
                note = remainder
            end
        end
    end

    local db = GetDB()
    local timeout = db and tonumber(db.mlRollTimeout) or 60
    local _, quality, icon = FetchItemInfoSafe(link or itemId)
    local now = time()

    ClosePreviousActiveMasterSessions()

    local session = {
        id = AllocateSessionId(),
        mode = "master",
        status = "active",
        manual = true,
        itemKey = (link and Parser:GetItemKey(link)) or ("manual:" .. strlower(itemName)),
        itemLink = link,
        itemId = itemId,
        itemName = itemName,
        itemIcon = icon or 134400,
        itemQuality = quality or 1,
        itemCount = 1,
        announcedBy = Parser:ShortName(UnitName("player") or "You"),
        note = note,
        startedAt = now,
        expiresAt = now + timeout,
        resolvedAt = nil,
        zone = CurrentZone(),
        character = Parser:ShortName(UnitName("player") or "Unknown"),
        rolls = {},
        winners = {},
    }

    InsertSession(session)
    BackfillItemInfo(session)
    NotifyListeners("session_started", session)
    return session
end

function Tracker:CloseMasterRoll(sessionId)
    local s = self:GetSessionById(sessionId)
    if not s or s.isTest or s.mode ~= "master" or (s.owner and s.owner ~= CurrentCharacter()) then
        return
    end
    s.status = (#(s.winners or {}) > 0) and "won" or "pending"
    s.resolvedAt = s.resolvedAt or time()
    NotifyListeners("session_resolved", s)
end

function Tracker:ReopenMasterRoll(sessionId)
    local s = self:GetSessionById(sessionId)
    if not s or s.isTest or s.mode ~= "master" or (s.owner and s.owner ~= CurrentCharacter()) then
        return
    end
    ClosePreviousActiveMasterSessions()
    local db = GetDB()
    local timeout = db and tonumber(db.mlRollTimeout) or 60
    s.owner = CurrentCharacter()
    s.status = "active"
    s.expiresAt = time() + timeout
    self:StartTicker()
    NotifyListeners("session_started", s)
end

local function FindActiveMasterSession()
    for _, s in ipairs(Tracker:GetHistory()) do
        if s.mode == "master" and s.status == "active" then
            return s
        end
    end
    return nil
end

local function ClassifyRollRange(minRoll, maxRoll)
    if minRoll == 1 and maxRoll == 100 then
        return "ms"
    end
    if minRoll == 1 and maxRoll > 1 and maxRoll < 100 then
        return "os"
    end
    return "irregular"
end

function Tracker:OnSystemChatMessage(msg)
    local parsed = Parser:ParseSystemRoll(msg)
    if not parsed then
        return
    end

    local session = FindActiveMasterSession()
    local inGroup = InGroup()
    if not session then
        if not inGroup then
            return
        end
        local db = GetDB()
        local mode = db and db.trackUnlinkedRolls or "ml_only"
        if mode == "off" then
            return
        end
        if mode == "ml_only" and state.lootMethod ~= "master" then
            return
        end
        if not self:IsInGroupMember(parsed.player) then
            return
        end

        local now = time()
        local timeout = db and tonumber(db.mlRollTimeout) or 60
        session = {
            id = AllocateSessionId(),
            mode = "master",
            status = "active",
            unlinked = true,
            itemKey = "unlinked:" .. tostring(now),
            itemName = "Unlinked /roll (" .. self:FormatClock(now, false) .. ")",
            itemIcon = 134400,
            itemQuality = 1,
            itemCount = 1,
            startedAt = now,
            expiresAt = now + timeout,
            zone = CurrentZone(),
            character = Parser:ShortName(UnitName("player") or "Unknown"),
            rolls = {},
            winners = {},
        }
        InsertSession(session)
        NotifyListeners("session_started", session)
    elseif inGroup and not session.manual and not session.isTest and not self:IsInGroupMember(parsed.player) then
        return
    end

    local now = time()
    local db = GetDB()
    local timeout = db and tonumber(db.mlRollTimeout) or 60
    session.rolls = session.rolls or {}

    local category = ClassifyRollRange(parsed.min, parsed.max)
    local existing = session.rolls[parsed.player]
    if not existing then
        session.rolls[parsed.player] = {
            player = parsed.player,
            classFile = self:GetPlayerClass(parsed.player),
            roll = parsed.roll,
            min = parsed.min,
            max = parsed.max,
            category = category,
            at = now,
        }
    else
        existing.duplicates = existing.duplicates or {}
        existing.duplicateCount = (existing.duplicateCount or #existing.duplicates) + 1
        while #existing.duplicates >= 5 do
            tremove(existing.duplicates, 1)
        end
        tinsert(existing.duplicates, {
            roll = parsed.roll,
            min = parsed.min,
            max = parsed.max,
            category = category,
            at = now,
        })
    end

    session.expiresAt = now + timeout
    NotifyListeners("session_updated", session)
end

local function HasTimers()
    for _, s in ipairs(Tracker:GetHistory()) do
        if s.status == "active" or s.status == "pending" then
            return true
        end
    end
    return false
end

local function CheckExpirations()
    local now = time()
    for _, s in ipairs(Tracker:GetHistory()) do
        if s.status == "active" then
            if s.mode == "group" and s.expiresAt and now > (s.expiresAt + GL_EXPIRE_GRACE_SECONDS) then
                s.status = (#(s.winners or {}) > 0) and "won" or "expired"
                s.resolvedAt = s.resolvedAt or now
                s.groupSnapshot = nil
                NotifyListeners("session_resolved", s)
            elseif s.mode == "master" and s.expiresAt and now > s.expiresAt then
                s.status = (#(s.winners or {}) > 0) and "won" or "pending"
                s.resolvedAt = s.resolvedAt or now
                NotifyListeners("session_resolved", s)
            end
        elseif s.mode == "master" and s.status == "pending" then
            if now - (s.startedAt or now) > ML_PENDING_EXPIRE_SECONDS then
                s.status = "expired"
                NotifyListeners("session_updated", s)
            end
        end
    end
    if not HasTimers() then
        Tracker:StopTicker()
    end
end

function Tracker:StartTicker()
    if state.ticker or not (C_Timer and C_Timer.NewTicker) or not HasTimers() then
        return
    end
    state.ticker = C_Timer.NewTicker(5, CheckExpirations)
end

function Tracker:StopTicker()
    if state.ticker and state.ticker.Cancel then
        state.ticker:Cancel()
    end
    state.ticker = nil
end

local function MakeWinnerSet(session)
    local set = {}
    for _, w in ipairs(session.winners or {}) do
        if w.player then
            set[w.player] = true
        end
    end
    return set
end

function Tracker:GetSortedRolls(session)
    local rows = {}
    local meta = {
        needCount = 0,
        greedCount = 0,
        deCount = 0,
        passCount = 0,
        undecidedCount = 0,
        msCount = 0,
        osCount = 0,
        irregularCount = 0,
        totalRolls = 0,
        tiedNames = {},
    }
    if not session then
        return rows, meta
    end

    local winnerSet = MakeWinnerSet(session)
    local db = GetDB()

    if session.mode == "group" then
        local seen = {}
        for name, entry in pairs(session.rolls or {}) do
            seen[name] = true
            local choice = entry.choice or "undecided"
            if choice == "need" then
                meta.needCount = meta.needCount + 1
            elseif choice == "greed" then
                meta.greedCount = meta.greedCount + 1
            elseif choice == "de" then
                meta.deCount = meta.deCount + 1
            elseif choice == "pass" or choice == "autopass" then
                meta.passCount = meta.passCount + 1
            end
            tinsert(rows, {
                player = name,
                classFile = entry.classFile or self:GetPlayerClass(name),
                choice = choice,
                roll = entry.roll,
                isWinner = winnerSet[name] and true or false,
                at = entry.at or 0,
            })
        end

        if session.status == "active" and session.groupSnapshot and (not db or db.showUndecided ~= false) then
            for name, cls in pairs(session.groupSnapshot) do
                if not seen[name] then
                    meta.undecidedCount = meta.undecidedCount + 1
                    tinsert(rows, {
                        player = name,
                        classFile = cls or self:GetPlayerClass(name),
                        choice = "undecided",
                        roll = nil,
                        isWinner = false,
                        at = 0,
                    })
                end
            end
        end

        table.sort(rows, function(a, b)
            if a.isWinner ~= b.isWinner then
                return a.isWinner
            end
            local ra = CHOICE_RANK[a.choice] or 9
            local rb = CHOICE_RANK[b.choice] or 9
            if ra ~= rb then
                return ra < rb
            end
            local va = a.roll or -1
            local vb = b.roll or -1
            if va ~= vb then
                return va > vb
            end
            return a.player < b.player
        end)

        meta.totalRolls = meta.needCount + meta.greedCount + meta.deCount + meta.passCount
    else
        local catRank = { ms = 1, os = 2, irregular = 3 }
        for name, entry in pairs(session.rolls or {}) do
            local cat = entry.category or "ms"
            if cat == "ms" then
                meta.msCount = meta.msCount + 1
            elseif cat == "os" then
                meta.osCount = meta.osCount + 1
            else
                meta.irregularCount = meta.irregularCount + 1
            end
            tinsert(rows, {
                player = name,
                classFile = entry.classFile or self:GetPlayerClass(name),
                category = cat,
                roll = entry.roll or 0,
                min = entry.min or 1,
                max = entry.max or 100,
                duplicates = entry.duplicates,
                duplicateCount = entry.duplicateCount,
                isWinner = winnerSet[name] and true or false,
                at = entry.at or 0,
            })
        end

        table.sort(rows, function(a, b)
            local ca = catRank[a.category] or 9
            local cb = catRank[b.category] or 9
            if ca ~= cb then
                return ca < cb
            end
            if a.roll ~= b.roll then
                return a.roll > b.roll
            end
            if a.at ~= b.at then
                return a.at < b.at
            end
            return a.player < b.player
        end)

        meta.totalRolls = #rows
        local topCat = (meta.msCount > 0 and "ms") or (meta.osCount > 0 and "os") or nil
        if topCat then
            local rankIdx = 0
            local topRoll = nil
            for _, row in ipairs(rows) do
                if row.category == topCat then
                    rankIdx = rankIdx + 1
                    row.rank = rankIdx
                    if not topRoll then
                        topRoll = row.roll
                        meta.topRoll = topRoll
                        meta.topCategory = topCat
                        meta.highestRoller = row.player
                        meta.highestRoll = row.roll
                    end
                    if row.roll == topRoll then
                        tinsert(meta.tiedNames, row.player)
                    end
                end
            end
        end
    end

    return rows, meta
end

function Tracker:GetChoiceLabel(choice)
    return CHOICE_LABELS[choice] or "WAIT"
end

local function FormatTally(session, meta)
    if session.mode == "group" then
        local parts = {}
        if meta.needCount > 0 then
            tinsert(parts, string.format("|cff33ff66%dN|r", meta.needCount))
        end
        if meta.deCount > 0 then
            tinsert(parts, string.format("|cffaa66ff%dDE|r", meta.deCount))
        end
        if meta.greedCount > 0 then
            tinsert(parts, string.format("|cffffcc33%dG|r", meta.greedCount))
        end
        if meta.passCount > 0 then
            tinsert(parts, string.format("|cff888888%dP|r", meta.passCount))
        end
        if #parts == 0 then
            return "|cff888888Waiting...|r"
        end
        return table.concat(parts, " ")
    else
        local parts = {}
        if meta.msCount > 0 then
            tinsert(parts, string.format("|cff33ff66%d MS|r", meta.msCount))
        end
        if meta.osCount > 0 then
            tinsert(parts, string.format("|cff4da6ff%d OS|r", meta.osCount))
        end
        if meta.irregularCount > 0 then
            tinsert(parts, string.format("|cffff4444%d !|r", meta.irregularCount))
        end
        if #parts == 0 then
            return "|cff888888No /rolls yet|r"
        end
        return table.concat(parts, "  ")
    end
end

local function FormatPreview(self, session, rows, meta)
    if session.status == "passed" then
        return "|cff888888Everyone passed|r"
    end
    local w = session.winners and session.winners[1]
    if w and w.player then
        local rollStr = w.roll and (" (" .. tostring(w.roll) .. ")") or ""
        local verb = (session.mode == "master") and "Awarded: " or "Won: "
        return verb .. self:FormatPlayerName(w.player, w.classFile) .. rollStr
    end
    if session.mode == "master" then
        if #meta.tiedNames > 1 then
            return string.format("|cffff8800TIE %d:|r %s", meta.topRoll or 0, table.concat(meta.tiedNames, ", "))
        end
        local top = rows[1]
        if top then
            local badge = ""
            if top.category == "os" then
                badge = " [OS 1-" .. tostring(top.max) .. "]"
            elseif top.category == "irregular" then
                badge = " [!" .. tostring(top.min) .. "-" .. tostring(top.max) .. "]"
            end
            return string.format("Top: %s %d%s", self:FormatPlayerName(top.player, top.classFile), top.roll, badge)
        end
        return "|cff999999Waiting for /roll...|r"
    end
    local first = rows[1]
    if first and first.choice ~= "undecided" then
        local rollStr = first.roll and (" " .. tostring(first.roll)) or ""
        local label = self:GetChoiceLabel(first.choice)
        local who = self:FormatPlayerName(first.player, first.classFile)
        return string.format("%s: %s%s", label, who, rollStr)
    end
    return "|cff999999Waiting for rolls...|r"
end

function Tracker:GetSummary(session)
    local result = summaries[session]
    if not result then
        local rows, meta = self:GetSortedRolls(session)
        result = { tally = FormatTally(session, meta), preview = FormatPreview(self, session, rows, meta) }
        summaries[session] = result
    end
    return result
end
function Tracker:GetTallyText(session)
    return self:GetSummary(session).tally
end
function Tracker:GetInlinePreview(session)
    return self:GetSummary(session).preview
end

function Tracker:FormatPlainSummary(session)
    if not session then
        return ""
    end
    local lines = {}
    local modeLabel = (session.mode == "master") and "Master Loot" or "Group Loot"
    local header = string.format("[%s] %s", modeLabel, session.itemName or "Item")
    if (session.itemCount or 1) > 1 then
        header = header .. " x" .. tostring(session.itemCount)
    end
    tinsert(lines, header)
    if session.zone then
        tinsert(lines, string.format("%s - %s", session.zone, self:FormatClock(session.startedAt, true)))
    end
    if session.note then
        tinsert(lines, "Note: " .. session.note)
    end
    if session.winners and #session.winners > 0 then
        local wParts = {}
        for _, w in ipairs(session.winners) do
            tinsert(wParts, w.player .. (w.roll and (" (" .. tostring(w.roll) .. ")") or ""))
        end
        tinsert(lines, "Winner: " .. table.concat(wParts, ", "))
    elseif session.status == "passed" then
        tinsert(lines, "Result: Everyone passed")
    end
    tinsert(lines, "---")

    local rows = self:GetSortedRolls(session)
    for _, r in ipairs(rows) do
        if session.mode == "group" then
            local rollStr = r.roll and (" " .. tostring(r.roll)) or ""
            local winStr = r.isWinner and " [WIN]" or ""
            tinsert(lines, string.format("[%s] %s%s%s", self:GetChoiceLabel(r.choice), r.player, rollStr, winStr))
        else
            local rangeStr = (r.min ~= 1 or r.max ~= 100) and string.format(" (%d-%d)", r.min, r.max) or ""
            local tag
            if r.category == "os" then
                tag = "[OS]"
            elseif r.category == "irregular" then
                tag = "[!]"
            else
                tag = string.format("#%d", r.rank or 0)
            end
            local dupStr = (r.duplicates and #r.duplicates > 0)
                    and string.format(" (+%d dup)", r.duplicateCount or #r.duplicates)
                or ""
            local winStr = r.isWinner and " [AWARDED]" or ""
            tinsert(lines, string.format("%s %s: %d%s%s%s", tag, r.player, r.roll, rangeStr, dupStr, winStr))
        end
    end
    return table.concat(lines, "\n")
end

function Tracker:FormatChatSummary(session)
    if not session then
        return ""
    end
    local itemText = session.itemLink
    if not itemText then
        local qHex = self:GetQualityColorHex(session.itemQuality)
        itemText = qHex .. "[" .. tostring(session.itemName or "Item") .. "]|r"
    end
    local outcome
    if session.status == "passed" then
        outcome = "All passed"
    elseif session.winners and session.winners[1] then
        local w = session.winners[1]
        outcome = self:FormatPlayerName(w.player, w.classFile) .. (w.roll and (" (" .. tostring(w.roll) .. ")") or "")
    else
        outcome = self:GetTallyText(session)
    end
    local link = string.format("|cffE87A30|Haddon:HearthCoreLoot:%d|h[Details]|h|r", session.id)
    local tag = (session.mode == "master") and "[ML]" or "[GL]"
    return string.format("%s %s -> %s %s", tag, itemText, outcome, link)
end

function Tracker:ClearHistory()
    if preview then
        preview = nil
        NotifyListeners("history_cleared")
        return
    end
    self:StopTicker()
    local db = GetDB()
    if db then
        db.history = {}
    end
    NotifyListeners("history_cleared", nil)
end

function Tracker:RunTestSimulation()
    local now = time()
    local playerName = Parser:ShortName(UnitName("player") or "Hero")
    local _, playerClass = UnitClass("player")
    playerClass = playerClass or "WARRIOR"

    -- 1. Resolved Group Loot roll
    local glSession = {
        id = -1,
        mode = "group",
        status = "won",
        isTest = true,
        itemKey = "test:17076",
        itemId = 17076,
        itemLink = "|cff0070dd|Hitem:17076::::::::60:::::::|h[Staff of Dominance]|h|r",
        itemName = "Staff of Dominance",
        itemIcon = 135145,
        itemQuality = 3,
        itemCount = 1,
        startedAt = now - 240,
        resolvedAt = now - 195,
        zone = "Stratholme",
        character = playerName,
        rolls = {
            Jaina = { player = "Jaina", classFile = "MAGE", choice = "need", roll = 87, at = now - 210 },
            Anduin = { player = "Anduin", classFile = "PRIEST", choice = "need", roll = 64, at = now - 215 },
            Valeera = { player = "Valeera", classFile = "ROGUE", choice = "greed", roll = 92, at = now - 220 },
            Uther = { player = "Uther", classFile = "PALADIN", choice = "de", roll = 41, at = now - 222 },
            [playerName] = { player = playerName, classFile = playerClass, choice = "pass", at = now - 230 },
        },
        winners = {
            { player = "Jaina", classFile = "MAGE", choice = "need", roll = 87, at = now - 195 },
        },
    }

    -- 2. Resolved Master Loot roll (awarded to non-highest example)
    local mlWon = {
        id = -2,
        mode = "master",
        status = "won",
        isTest = true,
        itemKey = "test:19364",
        itemId = 19364,
        itemLink = "|cffa335ee|Hitem:19364::::::::60:::::::|h[Ashkandi, Greatsword of the Brotherhood]|h|r",
        itemName = "Ashkandi, Greatsword of the Brotherhood",
        itemIcon = 135350,
        itemQuality = 4,
        itemCount = 1,
        announcedBy = "Thrall",
        note = "MS > OS",
        startedAt = now - 140,
        resolvedAt = now - 90,
        zone = "Blackwing Lair",
        character = playerName,
        rolls = {
            Varian = {
                player = "Varian",
                classFile = "WARRIOR",
                roll = 91,
                min = 1,
                max = 100,
                category = "ms",
                at = now - 130,
            },
            Sylvanas = {
                player = "Sylvanas",
                classFile = "HUNTER",
                roll = 94,
                min = 1,
                max = 100,
                category = "ms",
                at = now - 128,
            },
            Uther = {
                player = "Uther",
                classFile = "PALADIN",
                roll = 45,
                min = 1,
                max = 99,
                category = "os",
                at = now - 120,
            },
        },
        winners = {
            { player = "Varian", classFile = "WARRIOR", roll = 91, category = "ms", at = now - 90 },
        },
    }

    -- 3. Active Master Loot roll with tie, OS /roll 99, duplicate, and irregular roll
    local mlActive = {
        id = -3,
        mode = "master",
        status = "active",
        isTest = true,
        manual = true,
        itemKey = "test:19379",
        itemId = 19379,
        itemLink = "|cffa335ee|Hitem:19379::::::::60:::::::|h[Neltharion's Tear]|h|r",
        itemName = "Neltharion's Tear",
        itemIcon = 133443,
        itemQuality = 4,
        itemCount = 1,
        announcedBy = "Thrall",
        note = "MS > OS (tie-break)",
        startedAt = now - 20,
        expiresAt = now + 90,
        zone = "Blackwing Lair",
        character = playerName,
        rolls = {
            Jaina = {
                player = "Jaina",
                classFile = "MAGE",
                roll = 88,
                min = 1,
                max = 100,
                category = "ms",
                at = now - 16,
            },
            Anduin = {
                player = "Anduin",
                classFile = "PRIEST",
                roll = 88,
                min = 1,
                max = 100,
                category = "ms",
                at = now - 14,
                duplicates = {
                    { roll = 99, min = 1, max = 100, category = "ms", at = now - 8 },
                },
            },
            Thrall = {
                player = "Thrall",
                classFile = "SHAMAN",
                roll = 72,
                min = 1,
                max = 99,
                category = "os",
                at = now - 12,
            },
            Valeera = {
                player = "Valeera",
                classFile = "ROGUE",
                roll = 97,
                min = 50,
                max = 100,
                category = "irregular",
                at = now - 10,
            },
        },
        winners = {},
    }

    preview = { mlActive, mlWon, glSession }
    NotifyListeners("preview", mlActive)
end
