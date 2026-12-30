local _, ns = ...

local Parser = {}
ns.Parser = Parser

local function EscapeLuaPattern(text)
    return (string.gsub(text, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function Parser:ShortName(fullName)
    if not HearthCore:IsAccessibleString(fullName) or fullName == "" then
        return "Unknown"
    end
    local name, realm = strsplit("-", fullName, 2)
    if
        realm
        and realm ~= ""
        and GetNormalizedRealmName
        and strlower(realm) ~= strlower(GetNormalizedRealmName() or "")
    then
        return fullName
    end
    return name ~= "" and name or fullName
end

function Parser:ExtractItemLinks(text)
    local links = {}
    if not HearthCore:IsAccessibleString(text) or text == "" then
        return links
    end
    for link in string.gmatch(text, "(|c%x+|Hitem:[^|]+|h%[.-%]|h|r)") do
        tinsert(links, link)
    end
    if #links == 0 then
        for link in string.gmatch(text, "(|Hitem:[^|]+|h%[.-%]|h)") do
            tinsert(links, link)
        end
    end
    return links
end

function Parser:ExtractFirstItemLink(text)
    local links = self:ExtractItemLinks(text)
    return links[1]
end

function Parser:ExtractItemId(link)
    if not HearthCore:IsAccessibleString(link) then
        return nil
    end
    local idStr = string.match(link, "item:(%d+)")
    return idStr and tonumber(idStr) or nil
end

function Parser:ExtractItemName(link)
    if not HearthCore:IsAccessibleString(link) then
        return nil
    end
    return string.match(link, "%[(.-)%]")
end

function Parser:GetItemKey(link)
    if not HearthCore:IsAccessibleString(link) or link == "" then
        return nil
    end
    local itemId = self:ExtractItemId(link)
    local itemName = self:ExtractItemName(link)
    if itemId and itemName then
        return tostring(itemId) .. ":" .. itemName
    end
    if itemId then
        return tostring(itemId)
    end
    return link
end

local function CompileGlobalPattern(globalName)
    local template = _G[globalName]
    if type(template) ~= "string" or template == "" then
        return nil
    end

    local out = { "^" }
    local captureMap = {}
    local captureIsNum = {}
    local captureCount = 0
    local seqArg = 0
    local idx = 1
    local len = string.len(template)

    while idx <= len do
        local pctPos = string.find(template, "%", idx, true)
        if not pctPos then
            tinsert(out, EscapeLuaPattern(string.sub(template, idx)))
            break
        end

        if pctPos > idx then
            tinsert(out, EscapeLuaPattern(string.sub(template, idx, pctPos - 1)))
        end

        local nextChar = string.sub(template, pctPos + 1, pctPos + 1)
        if nextChar == "%" then
            tinsert(out, "%%")
            idx = pctPos + 2
        else
            local posDigits, spec = string.match(template, "^%%(%d+)%$([sdu])", pctPos)
            local argIdx
            local advance
            if posDigits and spec then
                argIdx = tonumber(posDigits)
                advance = string.len(posDigits) + 3
            else
                spec = string.match(template, "^%%([sdu])", pctPos)
                if spec then
                    seqArg = seqArg + 1
                    argIdx = seqArg
                    advance = 2
                end
            end

            if spec and argIdx then
                captureCount = captureCount + 1
                captureMap[captureCount] = argIdx
                if spec == "d" or spec == "u" then
                    captureIsNum[captureCount] = true
                    tinsert(out, "(%d+)")
                else
                    captureIsNum[captureCount] = false
                    tinsert(out, "(.-)")
                end
                idx = pctPos + advance
            else
                tinsert(out, "%%")
                idx = pctPos + 1
            end
        end
    end

    if captureCount == 0 then
        return nil
    end

    tinsert(out, "$")
    return {
        pattern = table.concat(out),
        captureMap = captureMap,
        captureIsNum = captureIsNum,
        captureCount = captureCount,
    }
end

local function MatchCompiled(compiled, msg)
    if not compiled or not msg then
        return nil
    end
    local caps = { string.match(msg, compiled.pattern) }
    if #caps == 0 then
        return nil
    end
    local args = {}
    for i = 1, compiled.captureCount do
        local val = caps[i]
        if compiled.captureIsNum[i] then
            val = tonumber(val)
        end
        args[compiled.captureMap[i]] = val
    end
    return args
end

local LOOT_RULE_DEFS = {
    -- Winner messages (no-spam variants first)
    {
        global = "LOOT_ROLL_YOU_WON_NO_SPAM_NEED",
        kind = "win",
        isSelf = true,
        rollType = "need",
        args = { "item", "roll" },
    },
    {
        global = "LOOT_ROLL_YOU_WON_NO_SPAM_GREED",
        kind = "win",
        isSelf = true,
        rollType = "greed",
        args = { "item", "roll" },
    },
    {
        global = "LOOT_ROLL_YOU_WON_NO_SPAM_DE",
        kind = "win",
        isSelf = true,
        rollType = "de",
        args = { "item", "roll" },
    },
    {
        global = "LOOT_ROLL_WON_NO_SPAM_NEED",
        kind = "win",
        isSelf = false,
        rollType = "need",
        args = { "player", "item", "roll" },
    },
    {
        global = "LOOT_ROLL_WON_NO_SPAM_GREED",
        kind = "win",
        isSelf = false,
        rollType = "greed",
        args = { "player", "item", "roll" },
    },
    {
        global = "LOOT_ROLL_WON_NO_SPAM_DE",
        kind = "win",
        isSelf = false,
        rollType = "de",
        args = { "player", "item", "roll" },
    },
    {
        global = "LOOT_ROLL_YOU_WON",
        kind = "win",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_WON",
        kind = "win",
        isSelf = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ROLL_ALL_PASSED",
        kind = "all_passed",
        args = { "item" },
    },
    -- Numeric roll messages (role bonus variant before standard need)
    {
        global = "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS",
        kind = "roll",
        choice = "need",
        args = { "roll", "item", "player" },
    },
    {
        global = "LOOT_ROLL_ROLLED_NEED",
        kind = "roll",
        choice = "need",
        args = { "roll", "item", "player" },
    },
    {
        global = "LOOT_ROLL_ROLLED_GREED",
        kind = "roll",
        choice = "greed",
        args = { "roll", "item", "player" },
    },
    {
        global = "LOOT_ROLL_ROLLED_DE",
        kind = "roll",
        choice = "de",
        args = { "roll", "item", "player" },
    },
    -- Auto-pass before standard pass
    {
        global = "LOOT_ROLL_PASSED_SELF_AUTO",
        kind = "choice",
        choice = "autopass",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_PASSED_AUTO",
        kind = "choice",
        choice = "autopass",
        isSelf = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ROLL_PASSED_AUTO_FEMALE",
        kind = "choice",
        choice = "autopass",
        isSelf = false,
        args = { "player", "item" },
    },
    -- Choice selections
    {
        global = "LOOT_ROLL_NEED_SELF",
        kind = "choice",
        choice = "need",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_NEED",
        kind = "choice",
        choice = "need",
        isSelf = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ROLL_GREED_SELF",
        kind = "choice",
        choice = "greed",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_GREED",
        kind = "choice",
        choice = "greed",
        isSelf = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ROLL_DISENCHANT_SELF",
        kind = "choice",
        choice = "de",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_DISENCHANT",
        kind = "choice",
        choice = "de",
        isSelf = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ROLL_PASSED_SELF",
        kind = "choice",
        choice = "pass",
        isSelf = true,
        args = { "item" },
    },
    {
        global = "LOOT_ROLL_PASSED",
        kind = "choice",
        choice = "pass",
        isSelf = false,
        args = { "player", "item" },
    },
    -- Loot received (MULTIPLE before single)
    {
        global = "LOOT_ITEM_SELF_MULTIPLE",
        kind = "loot_received",
        isSelf = true,
        isPushed = false,
        args = { "item", "count" },
    },
    {
        global = "LOOT_ITEM_MULTIPLE",
        kind = "loot_received",
        isSelf = false,
        isPushed = false,
        args = { "player", "item", "count" },
    },
    {
        global = "LOOT_ITEM_SELF",
        kind = "loot_received",
        isSelf = true,
        isPushed = false,
        args = { "item" },
    },
    {
        global = "LOOT_ITEM",
        kind = "loot_received",
        isSelf = false,
        isPushed = false,
        args = { "player", "item" },
    },
    {
        global = "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
        kind = "loot_received",
        isSelf = true,
        isPushed = true,
        args = { "item", "count" },
    },
    {
        global = "LOOT_ITEM_PUSHED_MULTIPLE",
        kind = "loot_received",
        isSelf = false,
        isPushed = true,
        args = { "player", "item", "count" },
    },
    {
        global = "LOOT_ITEM_PUSHED_SELF",
        kind = "loot_received",
        isSelf = true,
        isPushed = true,
        args = { "item" },
    },
    {
        global = "LOOT_ITEM_PUSHED",
        kind = "loot_received",
        isSelf = false,
        isPushed = true,
        args = { "player", "item" },
    },
}

local compiledLootRules = nil
local compiledRollRule = nil

local function EnsureCompiled()
    if compiledLootRules then
        return
    end
    compiledLootRules = {}
    for _, def in ipairs(LOOT_RULE_DEFS) do
        local compiled = CompileGlobalPattern(def.global)
        if compiled then
            tinsert(compiledLootRules, {
                def = def,
                compiled = compiled,
            })
        end
    end
    compiledRollRule = CompileGlobalPattern("RANDOM_ROLL_RESULT")
end

function Parser:ParseLootMessage(msg)
    if not HearthCore:IsAccessibleString(msg) or msg == "" then
        return nil
    end
    EnsureCompiled()

    for _, rule in ipairs(compiledLootRules) do
        local matched = MatchCompiled(rule.compiled, msg)
        if matched then
            local def = rule.def
            local result = {
                kind = def.kind,
                choice = def.choice,
                rollType = def.rollType,
                isPushed = def.isPushed and true or false,
                count = 1,
            }

            for i, fieldName in ipairs(def.args) do
                result[fieldName] = matched[i]
            end

            if def.isSelf then
                result.player = self:ShortName(UnitName("player") or "You")
            elseif result.player then
                result.player = self:ShortName(result.player)
            end

            if result.item then
                local link = self:ExtractFirstItemLink(result.item) or result.item
                result.itemLink = link
                result.itemId = self:ExtractItemId(link)
                result.itemName = self:ExtractItemName(link) or result.item
                result.item = nil
            end

            if result.roll ~= nil then
                result.roll = tonumber(result.roll)
            end
            if result.count ~= nil then
                result.count = tonumber(result.count) or 1
            end

            return result
        end
    end

    return nil
end

function Parser:IsSpammyRollMessage(msg, suppressWinners)
    local parsed = self:ParseLootMessage(msg)
    if not parsed then
        return false
    end
    if parsed.kind == "choice" or parsed.kind == "roll" then
        return true
    end
    if suppressWinners and (parsed.kind == "win" or parsed.kind == "all_passed") then
        return true
    end
    return false
end

function Parser:ParseSystemRoll(msg)
    if not HearthCore:IsAccessibleString(msg) or msg == "" then
        return nil
    end
    EnsureCompiled()
    if not compiledRollRule then
        return nil
    end
    local matched = MatchCompiled(compiledRollRule, msg)
    if not matched then
        return nil
    end
    local player = self:ShortName(matched[1])
    local roll = tonumber(matched[2])
    local minRoll = tonumber(matched[3])
    local maxRoll = tonumber(matched[4])
    if not player or not roll or not minRoll or not maxRoll then
        return nil
    end
    return {
        player = player,
        roll = roll,
        min = minRoll,
        max = maxRoll,
    }
end

local ROLL_INTENT_KEYWORDS = {
    "roll",
    "ms",
    "os",
    "sr",
    "bis",
    "bid",
    "100",
    "99",
    "main",
    "off",
    "tmog",
    "transmog",
    "free",
    "need",
    "greed",
}

local function HasRollIntent(note)
    if note == "" then
        return true
    end
    local lower = strlower(note)
    for _, kw in ipairs(ROLL_INTENT_KEYWORDS) do
        if string.find(lower, kw, 1, true) then
            return true
        end
    end
    return false
end

function Parser:ParseMasterLootAnnouncement(msg, isMasterOrRW)
    if not HearthCore:IsAccessibleString(msg) or msg == "" then
        return nil
    end

    local links = self:ExtractItemLinks(msg)
    if #links == 0 then
        return nil
    end

    -- Group by item key so multi-item boss loot dumps are ignored while repeated tokens count as copies
    local primaryLink = links[1]
    local primaryKey = self:GetItemKey(primaryLink)
    local count = 0
    for _, link in ipairs(links) do
        if self:GetItemKey(link) ~= primaryKey then
            return nil
        end
        count = count + 1
    end

    -- Remove item links to inspect the remaining text for quantity and roll notes
    local stripped = msg
    for _, link in ipairs(links) do
        local startPos, endPos = string.find(stripped, link, 1, true)
        if startPos and endPos then
            stripped = string.sub(stripped, 1, startPos - 1) .. " " .. string.sub(stripped, endPos + 1)
        end
    end
    stripped = strtrim(string.gsub(stripped, "%s+", " "))

    if count == 1 then
        local mult = string.match(stripped, "^x(%d+)") or string.match(stripped, "%sx(%d+)%s")
        if not mult then
            mult = string.match(stripped, "%sx(%d+)$") or string.match(stripped, "^(%d+)x%s")
        end
        if not mult then
            mult = string.match(stripped, "%s(%d+)x$")
        end
        local n = mult and tonumber(mult) or nil
        if n and n >= 1 then
            count = math.min(n, 10)
        end
    end

    if not isMasterOrRW and not HasRollIntent(stripped) then
        return nil
    end

    return {
        itemLink = primaryLink,
        itemId = self:ExtractItemId(primaryLink),
        itemName = self:ExtractItemName(primaryLink) or "Unknown Item",
        itemCount = math.max(1, math.min(count, 10)),
        note = stripped,
    }
end
