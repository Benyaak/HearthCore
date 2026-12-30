local _, ns = ...

local Engine = {}
ns.Engine = Engine

local DATA_ADDON_NAME = "HearthCore_BiS_Data"

-- Source type constants (match scripts/generate_bis_data.py)
Engine.SOURCE_TYPES = {
    { id = 1, key = "dungeon", label = "Dungeons", shortLabel = "Dungeons", tag = "Dungeon", color = "|cff4fc3f7" },
    { id = 2, key = "raid", label = "Raids", shortLabel = "Raids", tag = "Raid", color = "|cffa335ee" },
    { id = 4, key = "quest", label = "Quests", shortLabel = "Quests", tag = "Quest", color = "|cffffd54f" },
    { id = 5, key = "crafted", label = "Crafted", shortLabel = "Crafted", tag = "Crafted", color = "|cff81c784" },
    { id = 7, key = "rep", label = "Reputation", shortLabel = "Rep", tag = "Rep", color = "|cff4db6ac" },
    { id = 8, key = "pvp", label = "PvP", shortLabel = "PvP", tag = "PvP", color = "|cffe57373" },
    { id = 6, key = "vendor", label = "Vendors", shortLabel = "Vendors", tag = "Vendor", color = "|cffcfd8dc" },
    { id = 3, key = "world", label = "World / BoE", shortLabel = "World", tag = "World", color = "|cffb0bec5" },
}

local SOURCE_INFO_BY_ID = {}
for _, info in ipairs(Engine.SOURCE_TYPES) do
    SOURCE_INFO_BY_ID[info.id] = info
end

-- Display slots in standard Character Sheet order
Engine.DISPLAY_SLOTS = {
    { key = "HEAD", name = "Head", dataSlot = 1, invSlot = 1, icon = 136516 },
    { key = "NECK", name = "Neck", dataSlot = 2, invSlot = 2, icon = 136519 },
    { key = "SHOULDER", name = "Shoulder", dataSlot = 3, invSlot = 3, icon = 136526 },
    { key = "BACK", name = "Back", dataSlot = 4, invSlot = 15, icon = 136521 },
    { key = "CHEST", name = "Chest", dataSlot = 5, invSlot = 5, icon = 136512 },
    { key = "WRIST", name = "Wrist", dataSlot = 6, invSlot = 9, icon = 136530 },
    { key = "HANDS", name = "Hands", dataSlot = 7, invSlot = 10, icon = 136515 },
    { key = "WAIST", name = "Waist", dataSlot = 8, invSlot = 6, icon = 136529 },
    { key = "LEGS", name = "Legs", dataSlot = 9, invSlot = 7, icon = 136517 },
    { key = "FEET", name = "Feet", dataSlot = 10, invSlot = 8, icon = 136513 },
    { key = "FINGER1", name = "Finger 1", dataSlot = 11, invSlot = 11, icon = 136514 },
    { key = "FINGER2", name = "Finger 2", dataSlot = 11, invSlot = 12, icon = 136514, secondary = true },
    { key = "TRINKET1", name = "Trinket 1", dataSlot = 12, invSlot = 13, icon = 136528 },
    { key = "TRINKET2", name = "Trinket 2", dataSlot = 12, invSlot = 14, icon = 136528, secondary = true },
    { key = "MAINHAND", name = "Main Hand", dataSlot = 13, invSlot = 16, icon = 136518, isMainHand = true },
    { key = "OFFHAND", name = "Off Hand", dataSlot = 13, invSlot = 17, icon = 136524, isOffHand = true },
    { key = "RANGED", name = "Ranged / Relic", dataSlot = 14, invSlot = 18, icon = 136520, isRanged = true },
}

local QUALITY_COLORS = {
    [0] = "|cff9d9d9d",
    [1] = "|cffffffff",
    [2] = "|cff1eff00",
    [3] = "|cff0070dd",
    [4] = "|cffa335ee",
    [5] = "|cffff8000",
    [6] = "|cffe6cc80",
}

local RATING_STATS = {
    [17] = true, -- Hit
    [18] = true, -- Crit
    [19] = true, -- Haste
    [21] = true, -- Expertise
    [22] = true, -- Defense
    [23] = true, -- Block Rating
    [25] = true, -- Dodge
    [26] = true, -- Parry
}

local itemIndexById = nil

function Engine:GetQualityColor(quality)
    return QUALITY_COLORS[quality or 1] or "|cffffffff"
end

function Engine:EnsureDataLoaded()
    if HearthCoreBiSData and HearthCoreBiSData.bySlot then
        if not itemIndexById then
            self:BuildItemIndex()
        end
        return true
    end

    local loaded = false
    if C_AddOns and C_AddOns.LoadAddOn then
        local ok, res = pcall(C_AddOns.LoadAddOn, DATA_ADDON_NAME)
        loaded = ok and res and true or false
    elseif LoadAddOn then
        local ok, res = pcall(LoadAddOn, DATA_ADDON_NAME)
        loaded = ok and res and true or false
    end

    if HearthCoreBiSData and HearthCoreBiSData.bySlot then
        self:BuildItemIndex()
        return true
    end

    return loaded and HearthCoreBiSData ~= nil
end

function Engine:BuildItemIndex()
    itemIndexById = {}
    if not HearthCoreBiSData or not HearthCoreBiSData.bySlot then
        return
    end
    for _, list in pairs(HearthCoreBiSData.bySlot) do
        for _, item in ipairs(list) do
            itemIndexById[item.id] = item
        end
    end
end

function Engine:GetItemById(itemId)
    if not itemId then
        return nil
    end
    if not itemIndexById then
        self:BuildItemIndex()
    end
    return itemIndexById and itemIndexById[itemId] or nil
end

function Engine:GetPlayerContext()
    local _, classToken = UnitClass("player")
    local raceName, raceToken = UnitRace("player")
    local factionToken = UnitFactionGroup("player")
    local factionId = (factionToken == "Horde") and 2 or 1
    local level = UnitLevel("player") or 60
    return {
        classToken = classToken or "WARRIOR",
        raceName = raceName or "Human",
        raceToken = raceToken or "Human",
        factionToken = factionToken or "Alliance",
        factionId = factionId,
        level = level,
    }
end

function Engine:GetOwnedItemMap()
    local equipped = {}
    local bags = {}

    for _, slotInfo in ipairs(self.DISPLAY_SLOTS) do
        local itemId = GetInventoryItemID and GetInventoryItemID("player", slotInfo.invSlot) or nil
        if itemId then
            equipped[slotInfo.invSlot] = itemId
        end
    end

    local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local getItemId = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    if getNumSlots and getItemId then
        for bag = 0, 4 do
            local numSlots = getNumSlots(bag) or 0
            for slot = 1, numSlots do
                local id = getItemId(bag, slot)
                if id then
                    bags[id] = true
                end
            end
        end
    end

    return equipped, bags
end

local function IsClassAllowed(item, classId)
    if not item.cl then
        return true
    end
    for _, allowed in ipairs(item.cl) do
        if allowed == classId then
            return true
        end
    end
    return false
end

local function GetMatchingSources(item, factionId, sourceFilters)
    local sources = item.s
    if not sources or #sources == 0 then
        return nil
    end

    local filtered
    for i, src in ipairs(sources) do
        local info = SOURCE_INFO_BY_ID[src.t]
        if (not src.f or src.f == factionId) and (not sourceFilters or (info and sourceFilters[info.key] ~= false)) then
            if filtered then
                tinsert(filtered, src)
            end
        elseif not filtered then
            filtered = {}
            for j = 1, i - 1 do
                filtered[j] = sources[j]
            end
        end
    end
    if not filtered then
        return sources
    end
    if #filtered > 0 then
        return filtered
    end
end

local function CanEquipInDisplaySlot(item, slotInfo, classInfo, spec, targetLevel)
    -- Armor type proficiency
    if item.a then
        local maxArmor = ns.Specs:GetMaxArmorType(classInfo.token, targetLevel)
        if item.a > maxArmor then
            return false
        end
    end

    -- Weapons & Off-hands (dataSlot 13)
    if slotInfo.isMainHand then
        local h = item.h or 0
        local w = item.w or 0
        -- HandType: 1=MainHand, 2=OneHand, 3=OffHand, 4=TwoHand
        if h == 3 or w == 5 or w == 7 then
            return false
        end
        if h == 4 then
            if not classInfo.weapons2H[w] then
                return false
            end
            if spec.weaponStyle == "1H_SHIELD" or spec.weaponStyle == "DW" or spec.weaponStyle == "DW_DAGGER" then
                return false
            end
        else
            if not classInfo.weapons1H[w] then
                return false
            end
            if spec.weaponStyle == "DW_DAGGER" and w ~= 2 then
                return false
            end
        end
        return true
    end

    if slotInfo.isOffHand then
        local h = item.h or 0
        local w = item.w or 0
        if h == 1 or h == 4 then
            return false
        end
        if w == 7 then
            if not classInfo.offHands[7] then
                return false
            end
            -- Pure 2H specs generally don't want shields recommended unless comparing 1H+OH
            return spec.weaponStyle == "1H_SHIELD" or spec.weaponStyle == "CASTER_SHIELD"
        end
        if w == 5 then
            if not classInfo.offHands[5] then
                return false
            end
            return spec.weaponStyle == "CASTER" or spec.weaponStyle == "CASTER_SHIELD" or spec.weaponStyle == "FERAL"
        end
        -- Dual-wield off-hand weapon
        if classInfo.dualWieldLevel and targetLevel >= classInfo.dualWieldLevel then
            if spec.weaponStyle == "DW" or spec.weaponStyle == "DW_DAGGER" or spec.weaponStyle == "HUNTER" then
                return classInfo.weapons1H[w] == true
            end
        end
        return false
    end

    -- Ranged / Relic (dataSlot 14)
    if slotInfo.isRanged then
        local r = item.r or 0
        return classInfo.ranged[r] == true
    end

    return true
end

function Engine:ScoreItem(item, spec, slotInfo, targetLevel, raceToken, weightProfile)
    local score = 0
    local weights = (weightProfile and weightProfile.weights) or spec.weights
    local dpsWeight = (weightProfile and weightProfile.dpsWeight ~= nil) and weightProfile.dpsWeight
        or (spec.dpsWeight or 0)
    local rangedDpsWeight = (weightProfile and weightProfile.rangedDpsWeight ~= nil) and weightProfile.rangedDpsWeight
        or (spec.rangedDpsWeight or 0)
    local procScale = (weightProfile and weightProfile.procScale) or 1.0
    local ratingScale = math.min(2.0, 60 / math.max(15, targetLevel or 60))

    if item.st then
        for statId, val in pairs(item.st) do
            local w = weights[statId]
            if w and w ~= 0 then
                if RATING_STATS[statId] then
                    score = score + (val * w * ratingScale)
                else
                    score = score + (val * w)
                end
            end
        end
    end

    -- Weapon DPS & swing speed contribution
    if item.dps and item.dps > 0 then
        local dpsW = 0
        if slotInfo.isRanged then
            dpsW = rangedDpsWeight
        elseif slotInfo.isOffHand then
            dpsW = dpsWeight * 0.45
        elseif slotInfo.isMainHand then
            dpsW = dpsWeight
        end

        if dpsW > 0 then
            local weaponScore = item.dps * dpsW
            local spd = item.spd or 0
            if spd > 0 then
                if spec.speedPref == "SLOW" then
                    if slotInfo.isRanged or item.h == 4 then
                        weaponScore = weaponScore * (1 + math.max(-0.08, math.min(0.14, (spd - 2.8) * 0.1)))
                    else
                        weaponScore = weaponScore * (1 + math.max(-0.08, math.min(0.12, (spd - 2.2) * 0.1)))
                    end
                elseif spec.speedPref == "SLOW_MH" then
                    if slotInfo.isMainHand then
                        weaponScore = weaponScore * (1 + math.max(-0.08, math.min(0.12, (spd - 2.2) * 0.1)))
                    elseif slotInfo.isOffHand then
                        weaponScore = weaponScore * (1 + math.max(-0.06, math.min(0.08, (2.0 - spd) * 0.08)))
                    end
                elseif spec.speedPref == "FAST" and slotInfo.isMainHand then
                    weaponScore = weaponScore * (1 + math.max(-0.06, math.min(0.08, (2.2 - spd) * 0.08)))
                end
            end

            -- Racial weapon skill bonus
            local racial = ns.Specs.RACE_WEAPON_BONUSES[raceToken]
            if racial then
                if slotInfo.isRanged and racial.ranged and item.r and racial.ranged[item.r] then
                    weaponScore = weaponScore * racial.ranged[item.r]
                elseif (slotInfo.isMainHand or slotInfo.isOffHand) and racial.melee and item.w then
                    if racial.melee[item.w] then
                        weaponScore = weaponScore * racial.melee[item.w]
                    end
                end
            end

            score = score + weaponScore
        end
    end

    -- Curated proc / on-use bonus for iconic non-stat effects
    if item.pb and spec.roleKey and item.pb[spec.roleKey] then
        score = score + (item.pb[spec.roleKey] * procScale)
    end

    return score
end

function Engine:FormatSource(src)
    if not src or not HearthCoreBiSData then
        return "Unknown Source", ""
    end
    local info = SOURCE_INFO_BY_ID[src.t]
    local tag = info and (info.color .. "[" .. info.tag .. "]|r") or "[Source]"
    local zones = HearthCoreBiSData.zones or {}
    local npcs = HearthCoreBiSData.npcs or {}
    local profs = HearthCoreBiSData.professions or {}
    local factions = HearthCoreBiSData.factions or {}
    local repLevels = HearthCoreBiSData.repLevels or {}

    local detail = ""
    if src.t == 1 or src.t == 2 or src.t == 3 then
        local who = (src.n and npcs[src.n]) or src.o or "Drop"
        local where = src.z and zones[src.z] or nil
        if where and who ~= where then
            detail = where .. " - " .. who
        elseif where then
            detail = where
        else
            detail = who
        end
    elseif src.t == 4 then
        local qname = src.q or "Quest Reward"
        local where = src.z and zones[src.z] or nil
        if where then
            detail = qname .. " (" .. where .. ")"
        else
            detail = qname
        end
    elseif src.t == 5 then
        local prof = (src.p and profs[src.p]) or "Profession"
        detail = prof
    elseif src.t == 6 then
        local vendor = (src.n and npcs[src.n]) or src.v or "Vendor"
        local where = src.z and zones[src.z] or nil
        if where then
            detail = vendor .. " (" .. where .. ")"
        else
            detail = vendor
        end
    elseif src.t == 7 then
        local fac = (src.rf and factions[src.rf]) or "Reputation"
        local rep = (src.rl and repLevels[src.rl]) or nil
        if rep then
            detail = fac .. " (" .. rep .. ")"
        else
            detail = fac
        end
    elseif src.t == 8 then
        detail = "Honor / Battleground Reward"
    end

    return tag .. " " .. detail, detail
end

function Engine:FormatAllSources(sources)
    if not sources or #sources == 0 then
        return "|cff888888Unknown source|r"
    end
    local primary = self:FormatSource(sources[1])
    if #sources > 1 then
        return primary .. string.format(" |cff888888(+%d more)|r", #sources - 1)
    end
    return primary
end

local function CompareCandidates(a, b)
    if math.floor(a.score * 100 + 0.5) ~= math.floor(b.score * 100 + 0.5) then
        return a.score > b.score
    end
    if (a.item.il or 0) ~= (b.item.il or 0) then
        return (a.item.il or 0) > (b.item.il or 0)
    end
    return a.item.id < b.item.id
end

function Engine:CalculateSlot(slotInfo, params)
    if not self:EnsureDataLoaded() then
        return {
            slot = slotInfo,
            candidates = {},
            equippedItem = nil,
            equippedId = nil,
            equippedScore = 0,
            bestScore = 0,
        }
    end

    local classInfo = ns.Specs:GetClassInfo(params.classToken)
    if not classInfo then
        return { slot = slotInfo, candidates = {}, bestScore = 0, equippedScore = 0 }
    end
    -- Attach token for GetMaxArmorType helper
    classInfo.token = params.classToken

    local spec = ns.Specs:GetSpecByKey(params.classToken, params.specKey)
    local weightProfile = params.weightProfile
        or (ns.Weights and ns.Weights:GetEffectiveProfile(params.classToken, spec.key, params.db) or nil)
    local targetLevel = math.max(1, math.min(60, math.floor(params.level or 60)))
    local factionId = params.factionId or 1
    local maxPhase = params.maxPhase or 2
    local limit = params.limit or 25
    local excludeUniqueId = params.excludeUniqueId

    local rawList = HearthCoreBiSData.bySlot[slotInfo.dataSlot] or {}
    local candidates = {}

    for _, item in ipairs(rawList) do
        if (item.rl or 1) <= targetLevel and (item.p or 1) <= maxPhase then
            if (not item.f or item.f == factionId) and IsClassAllowed(item, classInfo.id) then
                if not (excludeUniqueId and item.u == 1 and item.id == excludeUniqueId) then
                    if CanEquipInDisplaySlot(item, slotInfo, classInfo, spec, targetLevel) then
                        local matchedSources = GetMatchingSources(item, factionId, params.sourceFilters)
                        if matchedSources then
                            local score =
                                self:ScoreItem(item, spec, slotInfo, targetLevel, params.raceToken, weightProfile)
                            if score > 0 then
                                tinsert(candidates, {
                                    item = item,
                                    score = score,
                                    sources = matchedSources,
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(candidates, CompareCandidates)

    local best1H, best2H
    if slotInfo.isMainHand then
        for _, entry in ipairs(candidates) do
            if entry.item.h == 4 then
                best2H = best2H or entry
            else
                best1H = best1H or entry
            end
            if best1H and best2H then
                break
            end
        end
    end
    -- Trim to top N candidates
    if #candidates > limit then
        for i = #candidates, limit + 1, -1 do
            candidates[i] = nil
        end
    end

    local result = { slot = slotInfo, candidates = candidates, best1H = best1H, best2H = best2H }
    self:RefreshSlot(result, params, spec, weightProfile, targetLevel)
    return result
end

function Engine:RefreshSlot(result, params, spec, profile, level)
    local slot = result.slot
    local id = params.equippedMap and params.equippedMap[slot.invSlot]
    local item = self:GetItemById(id)
    local score = item and self:ScoreItem(item, spec, slot, level, params.raceToken, profile) or 0
    local best = result.candidates[1]
    result.bestScore = best and best.score or 0
    result.equippedId, result.equippedItem, result.equippedScore = id, item, score
    for rank, entry in ipairs(result.candidates) do
        entry.rank = rank
        entry.pctOfBest = entry.score / result.bestScore * 100
        entry.isEquipped = id == entry.item.id
        entry.inBags = not entry.isEquipped and params.bagMap and params.bagMap[entry.item.id] == true
        entry.deltaPct = score > 0 and (entry.score - score) / score * 100 or nil
    end
end

function Engine:RefreshOwned(results, params)
    params.equippedMap, params.bagMap = self:GetOwnedItemMap()
    local spec = ns.Specs:GetSpecByKey(params.classToken, params.specKey)
    for _, result in pairs(results) do
        self:RefreshSlot(result, params, spec, params.weightProfile, params.level)
    end
end

function Engine:CalculateAll(params)
    local equippedMap, bagMap = self:GetOwnedItemMap()
    local weightProfile = params.weightProfile
        or (ns.Weights and ns.Weights:GetEffectiveProfile(params.classToken, params.specKey, params.db) or nil)
    local runParams = {
        classToken = params.classToken,
        specKey = params.specKey,
        raceToken = params.raceToken,
        factionId = params.factionId,
        level = params.level,
        maxPhase = params.maxPhase,
        sourceFilters = params.sourceFilters,
        limit = params.limit or 25,
        equippedMap = equippedMap,
        bagMap = bagMap,
        weightProfile = weightProfile,
        db = params.db,
    }

    local results = {}
    local finger1UniqueId = nil
    local trinket1UniqueId = nil

    for _, slotInfo in ipairs(self.DISPLAY_SLOTS) do
        runParams.excludeUniqueId = nil
        if slotInfo.key == "FINGER2" and finger1UniqueId then
            runParams.excludeUniqueId = finger1UniqueId
        elseif slotInfo.key == "TRINKET2" and trinket1UniqueId then
            runParams.excludeUniqueId = trinket1UniqueId
        end

        if slotInfo.isOffHand then
            local main = results.MAINHAND.best1H
            if main and main.item.u == 1 then
                runParams.excludeUniqueId = main.item.id
            end
        end
        local res
        if slotInfo.secondary then
            local primary = results[slotInfo.key == "FINGER2" and "FINGER1" or "TRINKET1"]
            local entries = {}
            for _, e in ipairs(primary.candidates) do
                if e.item.id ~= runParams.excludeUniqueId and #entries < runParams.limit then
                    entries[#entries + 1] = { item = e.item, score = e.score, sources = e.sources }
                end
            end
            res = { slot = slotInfo, candidates = entries }
            self:RefreshSlot(
                res,
                runParams,
                ns.Specs:GetSpecByKey(params.classToken, params.specKey),
                weightProfile,
                params.level
            )
            primary.candidates[runParams.limit + 1] = nil
        else
            local extra = slotInfo.key == "FINGER1" or slotInfo.key == "TRINKET1"
            if extra then
                runParams.limit = runParams.limit + 1
            end
            res = self:CalculateSlot(slotInfo, runParams)
            if extra then
                runParams.limit = runParams.limit - 1
            end
        end
        results[slotInfo.key] = res

        local top = res.candidates[1]
        if slotInfo.key == "FINGER1" and top and top.item.u == 1 then
            finger1UniqueId = top.item.id
        elseif slotInfo.key == "TRINKET1" and top and top.item.u == 1 then
            trinket1UniqueId = top.item.id
        end
    end

    -- Compare 2H Main Hand vs (best 1H Main Hand + best Off Hand) so hybrid weapon specs get accurate guidance
    local mhRes = results["MAINHAND"]
    local ohRes = results["OFFHAND"]
    if mhRes and ohRes then
        local best2H, best1H = mhRes.best2H, mhRes.best1H
        local bestOH = ohRes.candidates[1]
        if best2H and best1H and bestOH then
            local comboScore = best1H.score + bestOH.score
            if best2H.score >= comboScore then
                ohRes.coveredByTwoHand = best2H.item
                mhRes.weaponAdvice =
                    string.format("Best setup: Two-Hand (%.0f) > 1H + Off-Hand (%.0f)", best2H.score, comboScore)
            else
                mhRes.weaponAdvice =
                    string.format("Best setup: 1H + Off-Hand (%.0f) > Two-Hand (%.0f)", comboScore, best2H.score)
            end
        elseif best2H and (not best1H or (not bestOH and best2H.score >= best1H.score)) then
            ohRes.coveredByTwoHand = best2H.item
        end
    end

    return results
end
