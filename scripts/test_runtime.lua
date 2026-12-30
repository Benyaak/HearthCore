-- Offline regression checks. Execute with Lua 5.1 from the repository root.
local env = setmetatable({
    tinsert = table.insert,
    tremove = table.remove,
    strlower = string.lower,
    strtrim = function(s)
        return (s:gsub("^%s*(.-)%s*$", "%1"))
    end,
    strsplit = function(_, s)
        return s:match("^([^-]+)%-?(.*)$")
    end,
    time = os.time,
    UnitName = function()
        return "Tester"
    end,
    UnitClass = function()
        return "Warrior", "WARRIOR"
    end,
    GetNormalizedRealmName = function()
        return "Local"
    end,
    wipe = function(t)
        for k in pairs(t) do
            t[k] = nil
        end
    end,
    RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)",
}, { __index = _G })
env._G = env

local function loadFile(path, ns)
    local f = assert(loadfile(path .. ".lua"))
    setfenv(f, env)
    f("HearthCore", ns)
end

loadFile("Core/Init")
local bis = {}
for _, file in ipairs({ "Specs", "Weights", "Engine" }) do
    loadFile("HearthCore_BiS/" .. file, bis)
end
for _, file in ipairs({ "Meta", "Items_Armor", "Items_Accessories", "Items_Weapons" }) do
    loadFile("HearthCore_BiS_Data/" .. file, bis)
end
local data = env.HearthCoreBiSData
local ids, count = {}, 0
for slot = 1, 14 do
    assert(#data.bySlot[slot] > 0)
    for _, item in ipairs(data.bySlot[slot]) do
        assert(item.id > 0 and not ids[item.id] and item.s and #item.s > 0)
        ids[item.id] = true
        count = count + 1
    end
end
assert(count == data.meta.itemCount)
for class, specs in pairs(bis.Specs.BY_CLASS) do
    for _, spec in ipairs(specs) do
        for _, level in ipairs({ 20, 40, 60 }) do
            for phase = 1, 2 do
                local params = {
                    classToken = class,
                    specKey = spec.key,
                    raceToken = "Human",
                    level = level,
                    maxPhase = phase,
                    sourceFilters = {},
                }
                local result = bis.Engine:CalculateAll(params)
                for _, pair in ipairs({
                    { "MAINHAND", "OFFHAND" },
                    { "FINGER1", "FINGER2" },
                    { "TRINKET1", "TRINKET2" },
                }) do
                    local a, b = result[pair[1]].candidates[1], result[pair[2]].candidates[1]
                    assert(not a or not b or not a.item.u or a.item.id ~= b.item.id)
                end
                for _, r in pairs(result) do
                    assert(#r.candidates <= 25)
                    for i, e in ipairs(r.candidates) do
                        assert(e.rank == i and e.score > 0 and e.item.rl <= level and e.item.p <= phase)
                    end
                end
            end
        end
    end
end
local db = {}
bis.Weights:SetWeight("WARRIOR", "FURY", { field = "dpsWeight" }, 0, db)
local scale = bis.Weights:ExportScaleString("WARRIOR", "FURY", db)
local restored = {}
assert(bis.Weights:ImportScaleString("WARRIOR", "FURY", scale, restored, true))
assert(bis.Weights:GetEffectiveProfile("WARRIOR", "FURY", restored).dpsWeight == 0)

local loot = { module = { enabled = true, db = { maxHistory = -1 } } }
loadFile("HearthCore_Loot/Parser", loot)
loadFile("HearthCore_Loot/Tracker", loot)
local tracker = loot.Tracker
tracker:PrepareHistory()
assert(loot.module.db.maxHistory == 20)
assert(loot.Parser:ShortName("Tester-Other") == "Tester-Other")
for i = 1, 20 do
    tracker:StartManualMasterRoll("Item " .. i)
end
local actual = tracker:GetHistory()[1]
tracker:RunTestSimulation()
assert(#tracker:GetDisplayHistory() == 3 and tracker:GetHistory()[1] == actual and tracker:GetHistory()[20].id == 1)
local initial = tracker:GetSummary(actual)
for i = 1, 11 do
    tracker:OnSystemChatMessage("Tester rolls 50 (1-100)")
end
assert(initial ~= tracker:GetSummary(actual))
assert(tracker:GetDisplayHistory() == tracker:GetHistory())
assert(#actual.rolls.Tester.duplicates == 5 and actual.rolls.Tester.duplicateCount == 10)
local export = {}
loadFile("HearthCore_Export/Codec", export)
for _, n in ipairs({ 1, 1023, 1024, 1025, 4096 }) do
    assert(export.Codec:EncodeBase64(string.rep("abc", n) .. "a") == string.rep("YWJj", n) .. "YQ==")
end
assert(export.Codec:EncodeJSON(export.Codec.Array()) == "[]")
print("HearthCore regression checks passed", count)
