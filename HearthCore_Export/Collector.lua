local _, ns = ...

local Collector = {}
ns.Collector = Collector

local Codec = ns.Codec

local EQUIPMENT_SLOTS = {
    { id = 1, name = "HEAD" },
    { id = 2, name = "NECK" },
    { id = 3, name = "SHOULDER" },
    { id = 4, name = "SHIRT" },
    { id = 5, name = "CHEST" },
    { id = 6, name = "WAIST" },
    { id = 7, name = "LEGS" },
    { id = 8, name = "FEET" },
    { id = 9, name = "WRIST" },
    { id = 10, name = "HANDS" },
    { id = 11, name = "FINGER1" },
    { id = 12, name = "FINGER2" },
    { id = 13, name = "TRINKET1" },
    { id = 14, name = "TRINKET2" },
    { id = 15, name = "BACK" },
    { id = 16, name = "MAINHAND" },
    { id = 17, name = "OFFHAND" },
    { id = 18, name = "RANGED" },
    { id = 19, name = "TABARD" },
}

local REGION_NAMES = {
    [1] = "US",
    [2] = "KR",
    [3] = "EU",
    [4] = "TW",
    [5] = "CN",
}

local function GetCharKey()
    local name = UnitName("player") or "Unknown"
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName())
        or (GetRealmName and GetRealmName())
        or "Unknown"
    return name .. "-" .. realm
end

local function SafeToNumber(val)
    if val == nil or val == "" then
        return nil
    end
    return tonumber(val)
end

local function SplitColons(str)
    local parts = {}
    local start = 1
    while true do
        local pos = string.find(str, ":", start, true)
        if not pos then
            tinsert(parts, string.sub(str, start))
            break
        end
        tinsert(parts, string.sub(str, start, pos - 1))
        start = pos + 1
    end
    return parts
end

local function ParseItemLink(link)
    local parsed = {}
    if type(link) ~= "string" or link == "" then
        return parsed
    end

    parsed.linkName = string.match(link, "%[(.+)%]")
    local payload = string.match(link, "item:([^|]+)")
    if not payload then
        return parsed
    end

    local fields = SplitColons(payload)
    local enchantId = SafeToNumber(fields[2])
    if enchantId and enchantId > 0 then
        parsed.enchantId = enchantId
    end

    local gems = {}
    for i = 3, 6 do
        local gemId = SafeToNumber(fields[i])
        if gemId and gemId > 0 then
            tinsert(gems, gemId)
        end
    end
    if #gems > 0 then
        parsed.gems = gems
    end

    local suffixId = SafeToNumber(fields[7])
    if suffixId and suffixId ~= 0 then
        parsed.suffixId = suffixId
    end

    local numBonuses = SafeToNumber(fields[13])
    if numBonuses and numBonuses > 0 then
        local bonusIds = {}
        for i = 14, math.min(#fields, 13 + numBonuses) do
            local bonusId = SafeToNumber(fields[i])
            if bonusId and bonusId > 0 then
                tinsert(bonusIds, bonusId)
            end
        end
        if #bonusIds > 0 then
            parsed.bonusIds = bonusIds
        end
    end

    return parsed
end

local function GetItemDetails(itemId, link)
    local query = link or itemId
    local details = {}
    if not query then
        return details
    end

    local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getItemInfo then
        local ok, name, _, quality, itemLevel, _, _, _, _, _, icon = pcall(getItemInfo, query)
        if ok and name then
            details.name = name
            details.quality = quality
            details.itemLevel = itemLevel
            details.icon = icon
        end
    end

    local getDetailedIlvl = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if getDetailedIlvl and link then
        local ok, detailedIlvl = pcall(getDetailedIlvl, link)
        if ok and type(detailedIlvl) == "number" and detailedIlvl > 0 then
            details.itemLevel = detailedIlvl
        end
    end

    return details
end

local function GetSpellName(spellId)
    if not spellId then
        return nil
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellId)
        if ok and info and info.name then
            return info.name
        end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, spellId)
        if ok and name then
            return name
        end
    end
    return nil
end

local function GetContainerNumSlotsCompat(bagId)
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, count = pcall(C_Container.GetContainerNumSlots, bagId)
        if ok and type(count) == "number" then
            return count
        end
        return 0
    end
    if GetContainerNumSlots then
        return GetContainerNumSlots(bagId) or 0
    end
    return 0
end

local function GetContainerNumFreeSlotsCompat(bagId)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        local ok, freeSlots, bagType = pcall(C_Container.GetContainerNumFreeSlots, bagId)
        if ok then
            return freeSlots, bagType
        end
        return nil, nil
    end
    if GetContainerNumFreeSlots then
        return GetContainerNumFreeSlots(bagId)
    end
    return nil, nil
end

local function GetBagNameCompat(bagId)
    if C_Container and C_Container.GetBagName then
        local ok, name = pcall(C_Container.GetBagName, bagId)
        if ok then
            return name
        end
        return nil
    end
    if GetBagName then
        return GetBagName(bagId)
    end
    return nil
end

local function GetContainerItemCompat(bagId, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bagId, slot)
        if not ok or type(info) ~= "table" or not info.itemID then
            return nil
        end
        return {
            itemId = info.itemID,
            count = info.stackCount or 1,
            quality = info.quality,
            icon = info.iconFileID,
            link = info.hyperlink,
            isBound = info.isBound,
        }
    end
    if GetContainerItemInfo then
        local icon, count, _, quality, _, _, link, _, _, itemId, isBound = GetContainerItemInfo(bagId, slot)
        if not itemId then
            return nil
        end
        return {
            itemId = itemId,
            count = count or 1,
            quality = quality,
            icon = icon,
            link = link,
            isBound = isBound,
        }
    end
    return nil
end

local function BagIdToInventoryId(bagId)
    if C_Container and C_Container.ContainerIDToInventoryID then
        local ok, invId = pcall(C_Container.ContainerIDToInventoryID, bagId)
        if ok then
            return invId
        end
        return nil
    end
    if ContainerIDToInventoryID then
        return ContainerIDToInventoryID(bagId)
    end
    return nil
end

local function ApplyParsedLink(entry, parsed, includeLinks, link)
    if parsed.enchantId then
        entry.enchantId = parsed.enchantId
    end
    if parsed.gems then
        entry.gems = Codec.Array(parsed.gems)
    end
    if parsed.suffixId then
        entry.suffixId = parsed.suffixId
    end
    if parsed.bonusIds then
        entry.bonusIds = Codec.Array(parsed.bonusIds)
    end
    if includeLinks and link then
        entry.link = link
    end
end

local function ScanContainer(bagId, includeLinks)
    local numSlots = GetContainerNumSlotsCompat(bagId)
    if numSlots <= 0 then
        return nil, 0
    end

    local freeSlots, bagType = GetContainerNumFreeSlotsCompat(bagId)
    local bagName = GetBagNameCompat(bagId)
    local containerItemId = nil
    if bagId >= 1 and GetInventoryItemID then
        local invId = BagIdToInventoryId(bagId)
        if invId then
            local ok, id = pcall(GetInventoryItemID, "player", invId)
            if ok and id then
                containerItemId = id
            end
        end
    end

    local items = {}
    local itemCount = 0
    for slot = 1, numSlots do
        local info = GetContainerItemCompat(bagId, slot)
        if info then
            local parsed = ParseItemLink(info.link)
            local details = GetItemDetails(info.itemId, info.link)
            local entry = {
                slot = slot,
                itemId = info.itemId,
                name = details.name or parsed.linkName,
                count = info.count or 1,
                quality = info.quality ~= nil and info.quality or details.quality,
                itemLevel = details.itemLevel,
                icon = info.icon or details.icon,
                isBound = info.isBound and true or false,
            }
            ApplyParsedLink(entry, parsed, includeLinks, info.link)
            tinsert(items, entry)
            itemCount = itemCount + 1
        end
    end

    local container = {
        bagId = bagId,
        name = bagName,
        numSlots = numSlots,
        freeSlots = freeSlots,
        bagType = bagType,
        containerItemId = containerItemId,
        items = Codec.Array(items),
    }
    return container, itemCount
end

local function CollectClient()
    local client = {}
    if GetBuildInfo then
        local version, build, _, interfaceVersion = GetBuildInfo()
        client.version = version
        client.build = build
        client.interface = interfaceVersion
    end
    if GetLocale then
        client.locale = GetLocale()
    end
    if GetCurrentRegionName then
        client.region = GetCurrentRegionName()
    elseif GetCurrentRegion then
        local regionId = GetCurrentRegion()
        client.region = REGION_NAMES[regionId] or tostring(regionId)
    end
    return client
end

local function CollectCharacter()
    local name = UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or "Unknown"
    local normalizedRealm = GetNormalizedRealmName and GetNormalizedRealmName() or realm
    local className, classFile = nil, nil
    if UnitClass then
        className, classFile = UnitClass("player")
    end
    local raceName, raceFile = nil, nil
    if UnitRace then
        raceName, raceFile = UnitRace("player")
    end
    local faction = nil
    if UnitFactionGroup then
        faction = UnitFactionGroup("player")
    end

    local guild = nil
    if GetGuildInfo then
        local guildName, rankName, rankIndex = GetGuildInfo("player")
        if guildName then
            guild = {
                name = guildName,
                rank = rankName,
                rankIndex = rankIndex,
            }
        end
    end

    local itemLevel = nil
    if GetAverageItemLevel then
        local ok, overall, equipped = pcall(GetAverageItemLevel)
        if ok and overall then
            itemLevel = {
                overall = overall,
                equipped = equipped,
            }
        end
    end

    return {
        name = name,
        realm = realm,
        normalizedRealm = normalizedRealm,
        guid = UnitGUID and UnitGUID("player") or nil,
        faction = faction,
        race = raceName,
        raceFile = raceFile,
        class = className,
        classFile = classFile,
        level = UnitLevel and UnitLevel("player") or nil,
        sex = UnitSex and UnitSex("player") or nil,
        money = GetMoney and GetMoney() or 0,
        guild = guild,
        zone = GetRealZoneText and GetRealZoneText() or nil,
        subZone = GetSubZoneText and GetSubZoneText() or nil,
        itemLevel = itemLevel,
    }
end

local function CollectEquipment(includeLinks)
    local equipment = {}
    if not GetInventoryItemID then
        return Codec.Array(equipment), 0
    end

    for _, slotInfo in ipairs(EQUIPMENT_SLOTS) do
        local itemId = GetInventoryItemID("player", slotInfo.id)
        if itemId then
            local link = GetInventoryItemLink and GetInventoryItemLink("player", slotInfo.id) or nil
            local parsed = ParseItemLink(link)
            local details = GetItemDetails(itemId, link)
            local quality = GetInventoryItemQuality and GetInventoryItemQuality("player", slotInfo.id) or nil
            local texture = GetInventoryItemTexture and GetInventoryItemTexture("player", slotInfo.id) or nil

            local entry = {
                slotId = slotInfo.id,
                slotName = slotInfo.name,
                itemId = itemId,
                name = details.name or parsed.linkName,
                quality = quality ~= nil and quality or details.quality,
                itemLevel = details.itemLevel,
                icon = texture or details.icon,
            }
            ApplyParsedLink(entry, parsed, includeLinks, link)
            tinsert(equipment, entry)
        end
    end

    return Codec.Array(equipment), #equipment
end

local function AddBagCandidate(list, seen, bagId)
    if type(bagId) == "number" and not seen[bagId] then
        seen[bagId] = true
        tinsert(list, bagId)
    end
end

local function CollectBags(includeLinks)
    local bagIndex = Enum and Enum.BagIndex or nil
    local candidates = {}
    local seen = {}

    local backpack = (bagIndex and bagIndex.Backpack) or 0
    AddBagCandidate(candidates, seen, backpack)

    local numBags = NUM_BAG_SLOTS or 4
    for i = 1, numBags do
        AddBagCandidate(candidates, seen, i)
    end

    if bagIndex and bagIndex.ReagentBag then
        AddBagCandidate(candidates, seen, bagIndex.ReagentBag)
    end
    if bagIndex and bagIndex.Keyring then
        AddBagCandidate(candidates, seen, bagIndex.Keyring)
    end

    local containers = {}
    local totalItems = 0
    for _, bagId in ipairs(candidates) do
        local container, itemCount = ScanContainer(bagId, includeLinks)
        if container then
            tinsert(containers, container)
            totalItems = totalItems + itemCount
        end
    end

    return Codec.Array(containers), totalItems
end

local function GatherBankBagCandidates()
    local bagIndex = Enum and Enum.BagIndex or nil
    local candidates = {}
    local seen = {}

    -- Modern character bank tabs (Retail / WoW Forever)
    if C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType and Enum.BankType.Character then
        local ok, tabIds = pcall(C_Bank.FetchPurchasedBankTabIDs, Enum.BankType.Character)
        if ok and type(tabIds) == "table" then
            for _, tabId in ipairs(tabIds) do
                AddBagCandidate(candidates, seen, tabId)
            end
        end
    end

    if bagIndex then
        for i = 1, 6 do
            local key = "CharacterBankTab_" .. i
            if bagIndex[key] then
                AddBagCandidate(candidates, seen, bagIndex[key])
            end
        end
    end

    -- Standard / Classic bank containers
    local mainBank = (bagIndex and bagIndex.Bank) or BANK_CONTAINER or -1
    AddBagCandidate(candidates, seen, mainBank)

    local reagentBank = (bagIndex and bagIndex.Reagentbank) or REAGENTBANK_CONTAINER
    if reagentBank then
        AddBagCandidate(candidates, seen, reagentBank)
    end

    local addedBankBag = false
    if bagIndex then
        for i = 1, 7 do
            local key = "BankBag_" .. i
            if bagIndex[key] then
                AddBagCandidate(candidates, seen, bagIndex[key])
                addedBankBag = true
            end
        end
    end

    if not addedBankBag and NUM_BANKBAGSLOTS and NUM_BANKBAGSLOTS > 0 then
        local base = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
        for i = 1, NUM_BANKBAGSLOTS do
            AddBagCandidate(candidates, seen, base + i)
        end
    end

    return candidates
end

local function CollectBankLive(includeLinks)
    local candidates = GatherBankBagCandidates()
    local containers = {}
    local totalItems = 0
    for _, bagId in ipairs(candidates) do
        local container, itemCount = ScanContainer(bagId, includeLinks)
        if container then
            tinsert(containers, container)
            totalItems = totalItems + itemCount
        end
    end
    return containers, totalItems
end

function Collector:CacheBank()
    if not ns.module or not ns.module.db or not ns.module.db.cacheBank then
        return false
    end
    local containers, totalItems = CollectBankLive(ns.module.db.includeItemLinks ~= false)
    if #containers == 0 then
        return false
    end
    if type(ns.module.db.bankCache) ~= "table" then
        ns.module.db.bankCache = {}
    end
    ns.module.db.bankCache[GetCharKey()] = {
        cachedAt = time(),
        containers = containers,
        itemCount = totalItems,
    }
    HearthCore:Debug(string.format("Cached %d bank containers (%d items).", #containers, totalItems))
    return true
end

function Collector:ClearBankCache()
    if not ns.module or not ns.module.db or type(ns.module.db.bankCache) ~= "table" then
        return
    end
    ns.module.db.bankCache[GetCharKey()] = nil
end

local function CopyCachedContainers(containers, includeLinks)
    local out = {}
    for _, container in ipairs(containers or {}) do
        local items = {}
        for _, item in ipairs(container.items or {}) do
            local copy = {
                slot = item.slot,
                itemId = item.itemId,
                name = item.name,
                count = item.count,
                quality = item.quality,
                itemLevel = item.itemLevel,
                icon = item.icon,
                isBound = item.isBound,
                enchantId = item.enchantId,
                suffixId = item.suffixId,
                link = includeLinks and item.link or nil,
            }
            if item.gems then
                copy.gems = Codec.Array({ unpack(item.gems) })
            end
            if item.bonusIds then
                copy.bonusIds = Codec.Array({ unpack(item.bonusIds) })
            end
            tinsert(items, copy)
        end
        tinsert(out, {
            bagId = container.bagId,
            name = container.name,
            numSlots = container.numSlots,
            freeSlots = container.freeSlots,
            bagType = container.bagType,
            containerItemId = container.containerItemId,
            items = Codec.Array(items),
        })
    end
    return Codec.Array(out)
end

local function GetBankPayload(includeLinks)
    if ns.isBankOpen and not ns.module.db.cacheBank then
        local containers, count = CollectBankLive(includeLinks)
        return { cached = #containers > 0, cachedAt = time(), containers = Codec.Array(containers) },
            count,
            #containers > 0
    elseif ns.isBankOpen then
        Collector:CacheBank()
    end

    local cache = ns.module and ns.module.db and ns.module.db.cacheBank and ns.module.db.bankCache
    local entry = cache and cache[GetCharKey()]
    if entry and type(entry.containers) == "table" and #entry.containers > 0 then
        local containers = CopyCachedContainers(entry.containers, includeLinks)
        local payload = {
            cached = true,
            cachedAt = entry.cachedAt,
            containers = containers,
        }
        return payload, entry.itemCount or 0, true
    end

    local emptyPayload = {
        cached = false,
        cachedAt = nil,
        containers = Codec.Array({}),
    }
    return emptyPayload, 0, false
end

local function CollectProfessions()
    local profs = {}
    if GetProfessions and GetProfessionInfo then
        local indices = { GetProfessions() }
        for slot = 1, 6 do
            local profIdx = indices[slot]
            if profIdx then
                local ok, name, icon, rank, maxRank, _, _, skillLine, rankMod = pcall(GetProfessionInfo, profIdx)
                if ok and name then
                    tinsert(profs, {
                        name = name,
                        skillLine = skillLine,
                        rank = rank,
                        maxRank = maxRank,
                        rankModifier = rankMod,
                        icon = icon,
                        category = slot <= 2 and "primary" or "secondary",
                    })
                end
            end
        end
        return Codec.Array(profs), #profs
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local numLines = GetNumSkillLines() or 0
        local currentHeader = nil
        for i = 1, numLines do
            local name, isHeader, _, rank, _, rankMod, maxRank = GetSkillLineInfo(i)
            if isHeader then
                currentHeader = name
            elseif
                name
                and currentHeader
                and (
                    string.find(currentHeader, "Profession", 1, true)
                    or string.find(currentHeader, "Secondary", 1, true)
                )
            then
                local isSecondary = string.find(currentHeader, "Secondary", 1, true) ~= nil
                tinsert(profs, {
                    name = name,
                    rank = rank,
                    maxRank = maxRank,
                    rankModifier = rankMod,
                    category = isSecondary and "secondary" or "primary",
                })
            end
        end
    end

    return Codec.Array(profs), #profs
end

local function CollectModernTalents()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then
        return nil
    end

    local okCfg, configId = pcall(C_ClassTalents.GetActiveConfigID)
    if not okCfg or not configId then
        return nil
    end

    local specId, specName = nil, nil
    if GetSpecialization and GetSpecializationInfo then
        local okSpec, specIdx = pcall(GetSpecialization)
        if okSpec and specIdx then
            local okInfo, id, name = pcall(GetSpecializationInfo, specIdx)
            if okInfo then
                specId = id
                specName = name
            end
        end
    end

    local exportString = nil
    if C_Traits.GenerateImportString then
        local okStr, str = pcall(C_Traits.GenerateImportString, configId)
        if okStr and type(str) == "string" and str ~= "" then
            exportString = str
        end
    end

    local nodes = {}
    if C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
        local okInfo, cfgInfo = pcall(C_Traits.GetConfigInfo, configId)
        if okInfo and cfgInfo and type(cfgInfo.treeIDs) == "table" then
            for _, treeId in ipairs(cfgInfo.treeIDs) do
                local okNodes, nodeIds = pcall(C_Traits.GetTreeNodes, treeId)
                if okNodes and type(nodeIds) == "table" then
                    for _, nodeId in ipairs(nodeIds) do
                        local okNode, nodeInfo = pcall(C_Traits.GetNodeInfo, configId, nodeId)
                        if okNode and nodeInfo and (nodeInfo.ranksPurchased or 0) > 0 then
                            local entryId = nodeInfo.activeEntry and nodeInfo.activeEntry.entryID or nil
                            local spellId, talentName = nil, nil
                            if entryId and C_Traits.GetEntryInfo then
                                local okEntry, entryInfo = pcall(C_Traits.GetEntryInfo, configId, entryId)
                                if okEntry and entryInfo and entryInfo.definitionID and C_Traits.GetDefinitionInfo then
                                    local okDef, defInfo = pcall(C_Traits.GetDefinitionInfo, entryInfo.definitionID)
                                    if okDef and defInfo then
                                        spellId = defInfo.spellID
                                        talentName = defInfo.overrideName or GetSpellName(spellId)
                                    end
                                end
                            end
                            tinsert(nodes, {
                                nodeId = nodeId,
                                entryId = entryId,
                                rank = nodeInfo.ranksPurchased,
                                maxRank = nodeInfo.maxRanks,
                                spellId = spellId,
                                name = talentName,
                            })
                        end
                    end
                end
            end
        end
    end

    return {
        system = "traits",
        specId = specId,
        specName = specName,
        exportString = exportString,
        nodes = Codec.Array(nodes),
    }
end

local function CollectClassicTalents()
    if not (GetNumTalentTabs and GetTalentTabInfo and GetNumTalents and GetTalentInfo) then
        return nil
    end

    local tabs = {}
    local nodes = {}
    local numTabs = GetNumTalentTabs() or 0
    for tab = 1, numTabs do
        local tabName, _, pointsSpent = GetTalentTabInfo(tab)
        tinsert(tabs, {
            index = tab,
            name = tabName,
            points = pointsSpent or 0,
        })
        local numTalents = GetNumTalents(tab) or 0
        for idx = 1, numTalents do
            local name, _, tier, column, rank, maxRank = GetTalentInfo(tab, idx)
            if rank and rank > 0 then
                tinsert(nodes, {
                    tab = tab,
                    index = idx,
                    name = name,
                    tier = tier,
                    column = column,
                    rank = rank,
                    maxRank = maxRank,
                })
            end
        end
    end

    return {
        system = "classic",
        tabs = Codec.Array(tabs),
        nodes = Codec.Array(nodes),
    }
end

local function CollectTalents()
    local modern = CollectModernTalents()
    if modern then
        return modern
    end
    local classic = CollectClassicTalents()
    if classic then
        return classic
    end
    return {
        system = "unknown",
        nodes = Codec.Array({}),
    }
end

local function CollectReputations()
    local reps = {}

    if C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex then
        local okNum, numFactions = pcall(C_Reputation.GetNumFactions)
        if okNum and type(numFactions) == "number" then
            for i = 1, numFactions do
                local ok, data = pcall(C_Reputation.GetFactionDataByIndex, i)
                if ok and data and data.name and not (data.isHeader and not data.isHeaderWithRep) then
                    tinsert(reps, {
                        factionId = data.factionID,
                        name = data.name,
                        reaction = data.reaction,
                        standing = data.currentStanding,
                        min = data.currentReactionThreshold,
                        max = data.nextReactionThreshold,
                        atWar = data.atWarWith and true or false,
                    })
                end
            end
            return Codec.Array(reps), #reps
        end
    end

    if GetNumFactions and GetFactionInfo then
        local numFactions = GetNumFactions() or 0
        for i = 1, numFactions do
            local name, _, reaction, barMin, barMax, barValue, atWar, _, isHeader, _, hasRep, _, _, factionId =
                GetFactionInfo(i)
            if name and not (isHeader and not hasRep) then
                tinsert(reps, {
                    factionId = factionId,
                    name = name,
                    reaction = reaction,
                    standing = barValue,
                    min = barMin,
                    max = barMax,
                    atWar = atWar and true or false,
                })
            end
        end
    end

    return Codec.Array(reps), #reps
end

local function CollectCurrencies()
    local currencies = {}
    if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo) then
        return Codec.Array(currencies), 0
    end

    local okSize, size = pcall(C_CurrencyInfo.GetCurrencyListSize)
    if not okSize or type(size) ~= "number" then
        return Codec.Array(currencies), 0
    end

    for i = 1, size do
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
        if ok and info and not info.isHeader and info.name then
            local currencyId = info.currencyTypesID
            if not currencyId and C_CurrencyInfo.GetCurrencyListLink then
                local okLink, link = pcall(C_CurrencyInfo.GetCurrencyListLink, i)
                if okLink and type(link) == "string" then
                    currencyId = SafeToNumber(string.match(link, "currency:(%d+)"))
                end
            end
            tinsert(currencies, {
                currencyId = currencyId,
                name = info.name,
                quantity = info.quantity or 0,
                maxQuantity = info.maxQuantity,
                quality = info.quality,
                icon = info.iconFileID,
            })
        end
    end

    return Codec.Array(currencies), #currencies
end

function Collector:BuildPayload(db)
    db = db or {}
    local includeLinks = db.includeItemLinks ~= false

    local character = CollectCharacter()
    local payload = {
        schemaVersion = 1,
        format = "hearthcore",
        addonVersion = HearthCore.version,
        exportedAt = time(),
        client = CollectClient(),
        character = db.minimalProfile and { name = character.name, money = character.money } or character,
    }

    local stats = {
        charName = character.name,
        level = character.level,
        className = character.class,
        equipCount = 0,
        bagItems = 0,
        bankItems = 0,
        bankCached = false,
        profCount = 0,
        repCount = 0,
        currCount = 0,
    }

    if db.includeEquipment ~= false then
        local equipment, count = CollectEquipment(includeLinks)
        payload.equipment = equipment
        stats.equipCount = count
    end

    if db.includeBags ~= false then
        local bags, count = CollectBags(includeLinks)
        payload.bags = bags
        stats.bagItems = count
    end

    if db.includeBank ~= false then
        local bank, count, cached = GetBankPayload(includeLinks)
        payload.bank = bank
        stats.bankItems = count
        stats.bankCached = cached
    end

    if db.includeProfessions ~= false then
        local profs, count = CollectProfessions()
        payload.professions = profs
        stats.profCount = count
    end

    if db.includeTalents ~= false then
        payload.talents = CollectTalents()
    end

    if db.includeReputations ~= false then
        local reps, count = CollectReputations()
        payload.reputations = reps
        stats.repCount = count
    end

    if db.includeCurrencies ~= false then
        local currencies, count = CollectCurrencies()
        payload.currencies = currencies
        stats.currCount = count
    end

    return payload, stats
end
