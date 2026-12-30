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

-- Recreate the notes window with only SavedVariables carried across sessions.
local function openNotesSession()
    local window
    local buttons, rows = {}, {}
    env.UISpecialFrames = {}
    env.ChatFrameUtil = { InsertLink = function() end }
    env.ChatEdit_InsertLink = function() end
    env.C_Timer = {
        After = function(_, callback)
            window.nextFrame = callback
        end,
    }
    env.hooksecurefunc = function(target, method, handler)
        if target == "ChatEdit_InsertLink" then
            window.legacyInsert = method
            return
        end
        assert(target == env.ChatFrameUtil and method == "InsertLink")
        window.insertLink = handler
    end
    env.SetItemRef = function(link)
        window.opened = link
    end
    env.CreateFrame = function(kind, id, parent, template)
        local widget = {
            focused = false,
            SetFocus = function(self)
                self.focused = true
            end,
            ClearFocus = function(self)
                self.focused = false
            end,
            HasFocus = function(self)
                return self.focused
            end,
            IsVisible = function(self)
                return window:IsShown() and self.visible ~= false
            end,
            Insert = function(self, link)
                self:SetText(self.text .. link)
            end,
            SetScrollChild = function(self, child)
                if id == "HearthCoreNotesScroll" then
                    window.body = child
                end
            end,
            GetStringHeight = function()
                return 16
            end,
            CreateFontString = env.CreateFrame,
            CreateTexture = env.CreateFrame,
            SetShown = function(self, visible)
                self.visible = visible
            end,
            SetScript = function(self, event, fn)
                self[event] = fn
            end,
            SetText = function(self, text)
                self.text = text
                if kind == "Button" then
                    buttons[text] = self
                elseif kind == "EditBox" and rawget(self, "OnTextChanged") then
                    self:OnTextChanged(false)
                end
            end,
            GetText = function(self)
                return self.text
            end,
            Show = function(self)
                self.visible = true
            end,
            Hide = function(self)
                self.visible = false
                if rawget(self, "OnHide") then
                    self:OnHide()
                end
            end,
            IsShown = function(self)
                return self.visible
            end,
        }
        if id == "HearthCoreNotesFrame" then
            window = widget
            window.buttons = buttons
            window.rows = rows
        elseif kind == "Button" and not template then
            table.insert(rows, widget)
        elseif id == "HearthCoreNotesSearch" then
            window.search = widget
        elseif template == "InputBoxTemplate" then
            window.title = widget
        end
        return setmetatable(widget, {
            __index = function()
                return function() end
            end,
        })
    end
    local ns = {}
    loadFile("HearthCore_QoL/Notes", ns)
    ns.ToggleNotes()
    return ns, window
end

local function typeText(box, text)
    box:SetText(text)
    box:OnTextChanged(true)
end

local sample = "Raid\nCumpără poțiuni"
env.HearthCoreNotes = sample
local notes, window = openNotesSession()
assert(window.editor:GetText() == sample)
typeText(window.title, "Raid")
window.buttons["+ New Note"]:OnClick()
assert(window.editor:GetText() == "")
typeText(window.title, "Shopping")
typeText(window.editor, "Flasks")
assert(window.rows[1].label:GetText() == "Shopping")
typeText(window.search, "  SHOP  ")
assert(window.rows[1]:IsShown() and not window.rows[2]:IsShown())
typeText(window.search, "Cumpără")
assert(window.rows[1].label:GetText() == "Raid")
window.rows[1]:OnClick()
assert(window.editor:GetText() == sample)
typeText(window.editor, sample .. " [50%]")
typeText(window.search, "[50%]")
assert(window.editor:GetText() == sample .. " [50%]")
typeText(window.editor, sample)
assert(not window.rows[1]:IsShown() and window.editor:GetText() == sample)
typeText(window.search, "missing")
assert(not window.buttons.Delete:IsShown() and not window.rows[1]:IsShown())
window.search:OnEscapePressed()
assert(window.rows[2]:IsShown())
window.rows[2]:OnClick()
assert(window.title:GetText() == "Raid" and window.editor:GetText() == sample)
notes.ToggleNotes()
assert(not window:IsShown())
notes, window = openNotesSession()
assert(window.editor:GetText() == sample)
window.buttons.Delete:OnClick()
assert(window.buttons["Delete Note"]:IsShown())
window.buttons.Cancel:OnClick()
assert(#env.HearthCoreNotes.items == 2)
window.buttons.Delete:OnClick()
window.rows[1]:OnClick()
assert(not window.buttons["Delete Note"]:IsShown())
assert(window.editor:GetText() == "Flasks")
typeText(window.search, "flasks")
window.buttons.Delete:OnClick()
window.buttons["Delete Note"]:OnClick()
assert(not window.rows[1]:IsShown() and not window.buttons.Delete:IsShown())
window.search:OnEscapePressed()
assert(window.editor:GetText() == sample)
window.buttons.Delete:OnClick()
window.buttons["Delete Note"]:OnClick()
assert(#env.HearthCoreNotes.items == 0 and not window.buttons.Delete:IsShown())
typeText(window.search, "abc")
window.buttons["+ New Note"]:OnClick()
assert(window.search:GetText() == "" and window.rows[1]:IsShown())
assert(window.editor:GetText() == "" and window.title:GetText() == "")
typeText(window.title, "Older")
window.buttons["+ New Note"]:OnClick()
typeText(window.title, "Newer")
window.rows[2]:OnClick()
window.buttons.Pin:OnClick()
assert(window.rows[1].noteIndex == 2 and window.title:GetText() == "Older")
window.buttons["+ New Note"]:OnClick()
typeText(window.title, "Newest")
assert(window.rows[1].noteIndex == 3 and window.rows[2].noteIndex == 1)
window.buttons.Pin:OnClick()
notes.HideNotes()
notes, window = openNotesSession()
assert(window.rows[1].noteIndex == 1 and window.rows[2].noteIndex == 3)
assert(window.buttons.Unpin:GetText() == "Unpin")
window.buttons.Unpin:OnClick()
typeText(window.search, "er")
assert(window.rows[1].noteIndex == 3 and window.rows[2].noteIndex == 2)
window.search:OnEscapePressed()
window.rows[2]:OnClick()
assert(window.title:GetText() == "Newest")
window.buttons.Delete:OnClick()
window.buttons["Delete Note"]:OnClick()
typeText(window.search, "older")
window.rows[1]:OnClick()
window.buttons.Delete:OnClick()
window.buttons["Delete Note"]:OnClick()
assert(#env.HearthCoreNotes.items == 1 and env.HearthCoreNotes.items[1].title == "Newer")
local link = "|cff0070dd|Hitem:123:0:0|h[Blue Sword]|h|r"
window.insertLink(link)
assert(window.editor:GetText() == "")
window.editor:SetFocus()
window.insertLink("|Hspell:123|h[Spell]|h")
assert(window.editor:GetText() == "")
typeText(window.editor, "Need ")
window.insertLink(link)
window.legacyInsert(link)
window.nextFrame()
assert(env.HearthCoreNotes.items[1].body == "Need " .. link)
window.buttons.Read:OnClick()
window.body:OnHyperlinkClick("spell:123", "Spell", "LeftButton")
assert(not rawget(window, "opened"))
window.body:OnHyperlinkClick("item:123:0:0", link, "LeftButton")
assert(window.opened == "item:123:0:0")
window.buttons.Edit:OnClick()
assert(window.body == window.editor)
notes.HideNotes()
window.insertLink(link)
notes, window = openNotesSession()
typeText(window.search, "blue sword")
assert(window.editor:GetText() == "Need " .. link)
notes.HideNotes()
print("HearthCore regression checks passed", count)
