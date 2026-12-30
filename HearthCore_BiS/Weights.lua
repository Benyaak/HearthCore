local _, ns = ...

local Weights = {}
ns.Weights = Weights

local EPSILON = 1e-6
local MAX_WEIGHT = 100000

local IGNORED_PAWN_KEYS = {
    class = true,
    spec = true,
    color = true,
    provider = true,
    role = true,
    subrole = true,
    icontex = true,
    icontexturepath = true,
    unenchantedcolor = true,
    donotshow1hupgrades = true,
    donotshow2hupgrades = true,
    normalizationfactor = true,
    isferal = true,
    percharacteroptions = true,
    version = true,
    v1 = true,
    pawn = true,
    name = true,
    scale = true,
    itemlevel = true,
    ilvl = true,
    meta = true,
    redsocket = true,
    yellowsocket = true,
    bluesocket = true,
    socket = true,
    prismaticsocket = true,
}

local aliasMap = nil
local metaById = nil
local metaByField = nil

local function NormalizeKey(raw)
    return string.gsub(string.lower(strtrim(tostring(raw or ""))), "[%s_%-]", "")
end

local function EnsureMetaIndexes()
    if aliasMap then
        return
    end
    aliasMap = {}
    metaById = {}
    metaByField = {}

    for _, meta in ipairs(ns.Specs.STAT_META or {}) do
        if meta.id ~= nil then
            metaById[meta.id] = meta
        elseif meta.field then
            metaByField[meta.field] = meta
        end

        if meta.key then
            aliasMap[NormalizeKey(meta.key)] = meta
        end
        if meta.label then
            aliasMap[NormalizeKey(meta.label)] = meta
        end
        if meta.pawnKey then
            aliasMap[NormalizeKey(meta.pawnKey)] = meta
        end
        if meta.aliases then
            for _, alias in ipairs(meta.aliases) do
                aliasMap[NormalizeKey(alias)] = meta
            end
        end
    end
end

local function IsFinite(num)
    return type(num) == "number" and num == num and num ~= math.huge and num ~= -math.huge
end

local function ValuesEqual(a, b)
    return math.abs((a or 0) - (b or 0)) < EPSILON
end

local function PruneSpecEntry(db, classToken, specKey)
    if type(db) ~= "table" or type(db.customWeights) ~= "table" then
        return
    end
    local classTbl = db.customWeights[classToken]
    if type(classTbl) ~= "table" then
        return
    end
    local specTbl = classTbl[specKey]
    if type(specTbl) ~= "table" then
        return
    end

    if type(specTbl.weights) == "table" and next(specTbl.weights) == nil then
        specTbl.weights = nil
    end
    if next(specTbl) == nil then
        classTbl[specKey] = nil
    end
    if next(classTbl) == nil then
        db.customWeights[classToken] = nil
    end
end

function Weights:FormatNumber(val)
    if not IsFinite(val) or math.abs(val) < EPSILON then
        return "0"
    end
    local clamped = math.max(0, math.min(MAX_WEIGHT, val))
    if clamped < EPSILON then
        return "0"
    end
    local s = string.format("%.4f", clamped)
    s = string.gsub(s, "(%.%d-)0+$", "%1")
    s = string.gsub(s, "%.$", "")
    if s == "-0" or s == "" then
        return "0"
    end
    return s
end

function Weights:ParseNumber(text)
    if type(text) == "number" then
        if not IsFinite(text) then
            return nil
        end
        return math.max(0, math.min(MAX_WEIGHT, text))
    end
    if type(text) ~= "string" then
        return nil
    end
    local trimmed = strtrim(text)
    if trimmed == "" then
        return 0
    end
    local normalized = string.gsub(trimmed, ",", ".")
    local num = tonumber(normalized)
    if not IsFinite(num) then
        return nil
    end
    if num < 0 then
        num = 0
    elseif num > MAX_WEIGHT then
        num = MAX_WEIGHT
    end
    return num
end

function Weights:GetDefaultValue(spec, meta)
    if not spec or not meta then
        return 0
    end
    if meta.field then
        return spec[meta.field] or 0
    end
    if meta.id ~= nil and spec.weights then
        return spec.weights[meta.id] or 0
    end
    return 0
end

function Weights:GetEffectiveProfile(classToken, specKey, db)
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec then
        return nil
    end

    local effectiveWeights = {}
    for statId, defVal in pairs(spec.weights or {}) do
        effectiveWeights[statId] = defVal
    end

    local dpsWeight = spec.dpsWeight or 0
    local rangedDpsWeight = spec.rangedDpsWeight or 0
    local modifiedMap = {}
    local modifiedCount = 0

    local savedClass = db and db.customWeights and db.customWeights[classToken]
    local savedSpec = savedClass and savedClass[spec.key]
    if type(savedSpec) == "table" then
        if type(savedSpec.weights) == "table" then
            for rawId, rawVal in pairs(savedSpec.weights) do
                local statId = tonumber(rawId)
                local val = tonumber(rawVal)
                if statId ~= nil and val ~= nil and IsFinite(val) then
                    local clamped = math.max(0, math.min(MAX_WEIGHT, val))
                    local defVal = (spec.weights and spec.weights[statId]) or 0
                    if not ValuesEqual(clamped, defVal) then
                        effectiveWeights[statId] = clamped
                        modifiedMap[statId] = true
                        modifiedCount = modifiedCount + 1
                    end
                end
            end
        end

        if savedSpec.dpsWeight ~= nil then
            local val = tonumber(savedSpec.dpsWeight)
            if val ~= nil and IsFinite(val) then
                local clamped = math.max(0, math.min(MAX_WEIGHT, val))
                if not ValuesEqual(clamped, spec.dpsWeight or 0) then
                    dpsWeight = clamped
                    modifiedMap["dpsWeight"] = true
                    modifiedCount = modifiedCount + 1
                end
            end
        end

        if savedSpec.rangedDpsWeight ~= nil then
            local val = tonumber(savedSpec.rangedDpsWeight)
            if val ~= nil and IsFinite(val) then
                local clamped = math.max(0, math.min(MAX_WEIGHT, val))
                if not ValuesEqual(clamped, spec.rangedDpsWeight or 0) then
                    rangedDpsWeight = clamped
                    modifiedMap["rangedDpsWeight"] = true
                    modifiedCount = modifiedCount + 1
                end
            end
        end
    end

    local procScale = 1.0
    if modifiedCount > 0 then
        local defaultSum = 0
        local currentSum = 0
        for statId, defVal in pairs(spec.weights or {}) do
            if defVal > 0 then
                defaultSum = defaultSum + defVal
                currentSum = currentSum + (effectiveWeights[statId] or 0)
            end
        end
        if defaultSum > EPSILON then
            procScale = currentSum / defaultSum
        end
    end

    return {
        weights = effectiveWeights,
        dpsWeight = dpsWeight,
        rangedDpsWeight = rangedDpsWeight,
        isCustom = modifiedCount > 0,
        modifiedCount = modifiedCount,
        modifiedMap = modifiedMap,
        procScale = procScale,
    }
end

function Weights:SetWeight(classToken, specKey, meta, newValue, db)
    if type(db) ~= "table" or not meta then
        return false
    end
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec then
        return false
    end
    local parsed = self:ParseNumber(newValue)
    if parsed == nil then
        return false
    end

    local defVal = self:GetDefaultValue(spec, meta)
    if ValuesEqual(parsed, defVal) then
        if db.customWeights and db.customWeights[classToken] and db.customWeights[classToken][spec.key] then
            local specTbl = db.customWeights[classToken][spec.key]
            if meta.field then
                specTbl[meta.field] = nil
            elseif meta.id ~= nil and type(specTbl.weights) == "table" then
                specTbl.weights[meta.id] = nil
            end
            PruneSpecEntry(db, classToken, spec.key)
        end
        return true
    end

    if type(db.customWeights) ~= "table" then
        db.customWeights = {}
    end
    if type(db.customWeights[classToken]) ~= "table" then
        db.customWeights[classToken] = {}
    end
    if type(db.customWeights[classToken][spec.key]) ~= "table" then
        db.customWeights[classToken][spec.key] = {}
    end

    local specTbl = db.customWeights[classToken][spec.key]
    if meta.field then
        specTbl[meta.field] = parsed
    elseif meta.id ~= nil then
        if type(specTbl.weights) ~= "table" then
            specTbl.weights = {}
        end
        specTbl.weights[meta.id] = parsed
    end

    return true
end

function Weights:ResetStat(classToken, specKey, meta, db)
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec or not meta then
        return false
    end
    local defVal = self:GetDefaultValue(spec, meta)
    return self:SetWeight(classToken, spec.key, meta, defVal, db)
end

function Weights:ResetSpec(classToken, specKey, db)
    if type(db) ~= "table" or type(db.customWeights) ~= "table" then
        return
    end
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    local targetKey = spec and spec.key or specKey
    local classTbl = db.customWeights[classToken]
    if type(classTbl) == "table" and targetKey then
        classTbl[targetKey] = nil
        if next(classTbl) == nil then
            db.customWeights[classToken] = nil
        end
    end
end

function Weights:ResetAll(db)
    if type(db) == "table" then
        db.customWeights = {}
    end
end

function Weights:GetVisibleStats(classToken, specKey, db, showAll)
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec then
        return {}
    end
    local profile = self:GetEffectiveProfile(classToken, spec.key, db)
    local rows = {}

    for _, meta in ipairs(ns.Specs.STAT_META or {}) do
        local defVal = self:GetDefaultValue(spec, meta)
        local curVal
        local isModified
        if meta.field then
            curVal = profile[meta.field] or 0
            isModified = profile.modifiedMap[meta.field] == true
        else
            curVal = (profile.weights and profile.weights[meta.id]) or 0
            isModified = profile.modifiedMap[meta.id] == true
        end

        if showAll or defVal > 0 or curVal > 0 or isModified then
            tinsert(rows, {
                meta = meta,
                value = curVal,
                defaultValue = defVal,
                isModified = isModified,
            })
        end
    end

    return rows
end

function Weights:ExportScaleString(classToken, specKey, db)
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec then
        return ""
    end
    local profile = self:GetEffectiveProfile(classToken, spec.key, db)
    local classInfo = ns.Specs:GetClassInfo(classToken)
    local className = (classInfo and classInfo.name) or classToken
    local parts = {}

    for _, meta in ipairs(ns.Specs.STAT_META or {}) do
        local val
        if meta.field then
            val = profile[meta.field] or 0
        else
            val = (profile.weights and profile.weights[meta.id]) or 0
        end
        if meta.pawnKey and (val > EPSILON or (meta.field and profile.modifiedMap[meta.field])) then
            tinsert(parts, meta.pawnKey .. "=" .. self:FormatNumber(val))
        end
    end

    local title = className .. " - " .. spec.name
    return string.format('( Pawn: v1: "%s": %s )', title, table.concat(parts, ", "))
end

local function StripPawnHeader(rawText)
    local body = strtrim(rawText or "")
    if string.sub(body, 1, 1) == "(" and string.sub(body, -1) == ")" then
        body = strtrim(string.sub(body, 2, -2))
    end

    local lower = string.lower(body)
    if string.sub(lower, 1, 5) == "pawn:" then
        body = strtrim(string.sub(body, 6))
        body = string.gsub(body, "^[vV]%d+:%s*", "")
        if string.sub(body, 1, 1) == '"' then
            local stripped = string.match(body, '^"[^"]-"%s*:%s*(.*)$')
            if stripped then
                body = stripped
            end
        elseif string.sub(body, 1, 1) == "'" then
            local stripped = string.match(body, "^'[^']-'%s*:%s*(.*)$")
            if stripped then
                body = stripped
            end
        else
            local stripped = string.match(body, "^[^:=,]+:%s*(.*)$")
            if stripped then
                body = stripped
            end
        end
    end

    return strtrim(body)
end

function Weights:ParseScaleString(input)
    EnsureMetaIndexes()
    local result = {
        weights = {},
        fields = {},
        count = 0,
        unknownKeys = {},
    }
    if type(input) ~= "string" then
        return result
    end

    local body = StripPawnHeader(input)
    if body == "" then
        return result
    end

    local seenTargets = {}
    local seenUnknown = {}

    for token in string.gmatch(body, "[^,;\r\n]+") do
        local piece = strtrim(token)
        if piece ~= "" then
            local rawKey, rawVal = string.match(piece, "^(.-)%s*[=:]%s*(.+)$")
            if rawKey and rawVal then
                local cleanKey = strtrim(rawKey)
                local normKey = NormalizeKey(cleanKey)
                if normKey ~= "" and not IGNORED_PAWN_KEYS[normKey] then
                    local meta = aliasMap[normKey]
                    if meta then
                        local num = self:ParseNumber(rawVal)
                        if num ~= nil then
                            if meta.field then
                                local prev = result.fields[meta.field]
                                if prev == nil then
                                    result.fields[meta.field] = num
                                else
                                    result.fields[meta.field] = math.max(prev, num)
                                end
                                if not seenTargets[meta.field] then
                                    seenTargets[meta.field] = true
                                    result.count = result.count + 1
                                end
                            elseif meta.id ~= nil then
                                local prev = result.weights[meta.id]
                                if prev == nil then
                                    result.weights[meta.id] = num
                                else
                                    result.weights[meta.id] = math.max(prev, num)
                                end
                                if not seenTargets[meta.id] then
                                    seenTargets[meta.id] = true
                                    result.count = result.count + 1
                                end
                            end
                        end
                    elseif not seenUnknown[normKey] then
                        seenUnknown[normKey] = true
                        tinsert(result.unknownKeys, cleanKey)
                    end
                end
            end
        end
    end

    return result
end

function Weights:ImportScaleString(classToken, specKey, input, db, zeroUnlisted)
    EnsureMetaIndexes()
    local spec = ns.Specs:GetSpecByKey(classToken, specKey)
    if not spec then
        return false, "Unknown specialization."
    end
    if type(db) ~= "table" then
        return false, "Settings database is not ready."
    end

    local parsed = self:ParseScaleString(input)
    if parsed.count == 0 then
        if #parsed.unknownKeys > 0 then
            return false, "Unrecognized stat keys: " .. table.concat(parsed.unknownKeys, ", ")
        end
        return false, "No valid stat=value pairs found."
    end

    if zeroUnlisted then
        self:ResetSpec(classToken, spec.key, db)
        for statId, defVal in pairs(spec.weights or {}) do
            if defVal > 0 and parsed.weights[statId] == nil then
                local meta = metaById[statId]
                if meta then
                    self:SetWeight(classToken, spec.key, meta, 0, db)
                end
            end
        end
    end

    for statId, val in pairs(parsed.weights) do
        local meta = metaById[statId]
        if meta then
            self:SetWeight(classToken, spec.key, meta, val, db)
        end
    end

    for field, val in pairs(parsed.fields) do
        local meta = metaByField[field]
        if meta then
            self:SetWeight(classToken, spec.key, meta, val, db)
        end
    end

    local notes = {}
    if zeroUnlisted then
        local keptDps = ((spec.dpsWeight or 0) > 0 and parsed.fields.dpsWeight == nil)
            or ((spec.rangedDpsWeight or 0) > 0 and parsed.fields.rangedDpsWeight == nil)
        if keptDps then
            tinsert(notes, "kept default Weapon DPS")
        end
    end
    if #parsed.unknownKeys > 0 then
        tinsert(notes, "skipped: " .. table.concat(parsed.unknownKeys, ", "))
    end

    local msg = string.format("Imported %d stat weight(s).", parsed.count)
    if #notes > 0 then
        msg = msg .. " (" .. table.concat(notes, "; ") .. ")"
    end
    return true, msg, parsed
end
