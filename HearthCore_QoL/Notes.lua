local _, ns = ...
local window

local function EnableItemLinks(widget)
    if not widget.SetHyperlinksEnabled then
        return
    end
    widget:SetHyperlinksEnabled(true)
    widget:SetScript("OnHyperlinkClick", function(_, link, text, button)
        if button == "LeftButton" and link:match("^item:%d+") and SetItemRef then
            SetItemRef(link, text, button)
        end
    end)
    widget:SetScript("OnHyperlinkEnter", function(self, link)
        if link:match("^item:%d+") then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetHyperlink(link)
        end
    end)
    widget:SetScript("OnHyperlinkLeave", function(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
end

local function HookItemInsertion(editor, save)
    local lastLink, lastSource
    local function InsertItem(link, source)
        if not editor:IsVisible() or not editor:HasFocus() or not HearthCore:IsAccessibleString(link) then
            return
        end
        if not link:match("|Hitem:%d+[^|]*|h.-|h") then
            return
        end
        -- Some clients forward the legacy function to the modern one in the same click.
        if lastLink == link and lastSource ~= source then
            return
        end
        if not lastLink then
            C_Timer.After(0, function()
                lastLink, lastSource = nil, nil
            end)
        end
        lastLink, lastSource = link, source
        editor:Insert(link)
        save(editor)
    end

    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
            InsertItem(link, "modern")
        end)
    end
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            InsertItem(link, "legacy")
        end)
    end
end

local function DisplayTitle(note)
    local label = strtrim(note.title)
    return label ~= "" and label or "Untitled"
end

local function LoadNotes()
    if type(HearthCoreNotes) == "string" then
        HearthCoreNotes = { items = { { title = "My Notes", body = HearthCoreNotes } }, selected = 1 }
    elseif not HearthCoreNotes then
        HearthCoreNotes = { items = { { title = "", body = "" } }, selected = 1 }
    end
    return HearthCoreNotes
end

local function Button(parent, label, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetText(label)
    return button
end

local function CreateNotesWindow()
    local db = LoadNotes()
    local items = db.items
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local frame = CreateFrame("Frame", "HearthCoreNotesFrame", UIParent, template)
    frame:Hide()
    frame:SetSize(680, 420)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
    frame:SetBackdropBorderColor(0.85, 0.48, 0.20, 0.9)

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|cffE87A30HearthCore|r - Notes")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", 14, 12)
    hint:SetText("Autosave  •  Shift-click an item to insert it")

    local add = Button(frame, "+ New Note", 180)
    add:SetPoint("TOPLEFT", 14, -38)
    local search = CreateFrame("EditBox", "HearthCoreNotesSearch", frame, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", 20, -70)
    search:SetSize(174, 24)
    search:SetAutoFocus(false)
    local searchHint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchHint:SetPoint("LEFT", 2, 0)
    searchHint:SetText("Search title or content")
    local query = ""

    local list = CreateFrame("ScrollFrame", "HearthCoreNotesList", frame, "UIPanelScrollFrameTemplate")
    list:SetPoint("TOPLEFT", 14, -104)
    list:SetSize(180, 270)
    local content = CreateFrame("Frame", nil, list)
    content:SetSize(180, 270)
    list:SetScrollChild(content)
    local noResults = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    noResults:SetPoint("TOP", list, "TOP", 0, -10)
    noResults:SetText("No matching notes")

    local empty = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    empty:SetPoint("CENTER", 110, 0)
    empty:SetText("Click + New Note to get started.")
    local name = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    name:SetPoint("TOPLEFT", 238, -38)
    name:SetSize(334, 24)
    local pin = Button(frame, "Pin", 64)
    pin:SetPoint("TOPRIGHT", -36, -38)
    name:SetMaxLetters(80)
    name:SetAutoFocus(false)
    local placeholder = name:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    placeholder:SetPoint("LEFT", 2, 0)
    placeholder:SetText("Note title")

    local delete = Button(frame, "Delete", 90)
    delete:SetPoint("BOTTOMRIGHT", -14, 8)
    local mode = Button(frame, "Read", 80)
    mode:SetPoint("RIGHT", delete, "LEFT", -8, 0)
    local cancel = Button(frame, "Cancel", 80)
    cancel:SetPoint("BOTTOMRIGHT", -14, 8)
    local confirm = Button(frame, "Delete Note", 110)
    confirm:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
    local warning = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    warning:SetPoint("RIGHT", confirm, "LEFT", -8, 0)
    warning:SetText("Delete permanently?")

    local scroll = CreateFrame("ScrollFrame", "HearthCoreNotesScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 234, -74)
    scroll:SetPoint("BOTTOMRIGHT", -36, 46)
    local editor = CreateFrame("EditBox", nil, scroll)
    editor:SetMultiLine(true)
    editor:SetAutoFocus(false)
    editor:SetMaxLetters(0)
    editor:SetFontObject("ChatFontNormal")
    editor:SetWidth(410)
    scroll:SetScrollChild(editor)
    EnableItemLinks(editor)
    local preview = CreateFrame("Frame", nil, scroll)
    preview:SetWidth(410)
    preview:EnableMouse(true)
    EnableItemLinks(preview)
    local body = preview:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
    body:SetPoint("TOPLEFT")
    body:SetWidth(410)
    body:SetJustifyH("LEFT")
    preview:Hide()
    local reading = false
    local function SetReading(active)
        if reading == active then
            return
        end
        reading = active
        mode:SetText(active and "Edit" or "Read")
        if active then
            editor:ClearFocus()
            body:SetText(editor:GetText())
            preview:SetHeight(math.max(1, body:GetStringHeight()))
        end
        editor:SetShown(not active)
        preview:SetShown(active)
        scroll:SetScrollChild(active and preview or editor)
    end
    mode:SetScript("OnClick", function()
        SetReading(not reading)
        if not reading then
            editor:SetFocus()
        end
    end)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function()
        if not reading then
            editor:SetFocus()
        end
    end)
    local rows = {}
    local function RevealSelection()
        for i, row in ipairs(rows) do
            if row:IsShown() and row.noteIndex == db.selected then
                list:SetVerticalScroll(math.max(0, (i - 9) * 30))
                return
            end
        end
    end

    local function SetConfirming(active)
        confirm:SetShown(active)
        cancel:SetShown(active)
        warning:SetShown(active)
        delete:SetShown(not active and name:IsShown())
        mode:SetShown(not active and name:IsShown())
    end

    local function SelectNote(index)
        SetReading(false)
        if index then
            db.selected = index
        end
        name:ClearFocus()
        editor:ClearFocus()
        local note = items[index]
        empty:SetShown(#items == 0)
        name:SetShown(note ~= nil)
        pin:SetShown(note ~= nil)
        pin:SetText(note and note.pinned and "Unpin" or "Pin")
        scroll:SetShown(note ~= nil)
        SetConfirming(false)
        for _, row in ipairs(rows) do
            row.selected:SetShown(row.noteIndex == index)
        end
        name:SetText(note and note.title or "")
        name:SetCursorPosition(0)
        placeholder:SetShown(note ~= nil and note.title == "")
        editor:SetText(note and note.body or "")
        editor:SetCursorPosition(0)
        scroll:SetVerticalScroll(0)
    end

    local function RefreshList()
        local matches, unpinned = {}, {}
        local selected
        for i, note in ipairs(items) do
            if
                query == ""
                or strlower(DisplayTitle(note)):find(query, 1, true)
                or strlower(note.body):find(query, 1, true)
            then
                tinsert(note.pinned and matches or unpinned, i)
                if i == db.selected then
                    selected = i
                end
            end
        end
        for _, index in ipairs(unpinned) do
            tinsert(matches, index)
        end
        noResults:SetShown(query ~= "" and #matches == 0)
        content:SetHeight(math.max(270, #matches * 30))
        for i, index in ipairs(matches) do
            local row = rows[i]
            if not row then
                row = CreateFrame("Button", nil, content)
                rows[i] = row
                row:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
                row:SetSize(180, 28)
                row.selected = row:CreateTexture(nil, "BACKGROUND")
                row.selected:SetAllPoints()
                row.selected:SetColorTexture(0.91, 0.48, 0.19, 0.35)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
                row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                row.label:SetPoint("LEFT", 6, 0)
                row.label:SetWidth(168)
                row.label:SetJustifyH("LEFT")
                row.label:SetWordWrap(false)
                row:SetScript("OnClick", function(self)
                    search:ClearFocus()
                    SelectNote(self.noteIndex)
                end)
            end
            row.noteIndex = index
            row.selected:SetShown(index == db.selected)
            local note = items[index]
            local prefix = note.pinned and "|cffffbb44[Pin]|r " or ""
            row.label:SetText(prefix .. DisplayTitle(note))
            row:Show()
        end
        for i = #matches + 1, #rows do
            rows[i]:Hide()
        end
        return selected or matches[1]
    end

    pin:SetScript("OnClick", function(self)
        local note = items[db.selected]
        note.pinned = not note.pinned
        self:SetText(note.pinned and "Unpin" or "Pin")
        SetConfirming(false)
        RefreshList()
        RevealSelection()
    end)
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        searchHint:SetShown(text == "")
        query = strlower(strtrim(text))
        SelectNote(RefreshList())
        list:SetVerticalScroll(0)
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    add:SetScript("OnClick", function()
        search:ClearFocus()
        search:SetText("")
        tinsert(items, 1, { title = "", body = "" })
        RefreshList()
        SelectNote(1)
        RevealSelection()
        name:SetFocus()
    end)
    delete:SetScript("OnClick", function()
        SetConfirming(true)
    end)
    cancel:SetScript("OnClick", function()
        SetConfirming(false)
    end)
    confirm:SetScript("OnClick", function()
        table.remove(items, db.selected)
        db.selected = math.min(db.selected, #items)
        SelectNote(RefreshList())
    end)
    name:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            SetConfirming(false)
            items[db.selected].title = self:GetText()
            placeholder:SetShown(self:GetText() == "")
            RefreshList()
        end
    end)
    name:SetScript("OnEnterPressed", function()
        editor:SetFocus()
    end)
    name:SetScript("OnEscapePressed", function()
        frame:Hide()
    end)
    local function SaveBody(self)
        SetConfirming(false)
        items[db.selected].body = self:GetText()
        if query ~= "" then
            RefreshList()
        end
    end
    HookItemInsertion(editor, SaveBody)
    editor:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            SaveBody(self)
        end
    end)
    editor:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local top = scroll:GetVerticalScroll()
        local bottom = -y + height
        if -y < top then
            scroll:SetVerticalScroll(-y)
        elseif bottom > top + scroll:GetHeight() then
            scroll:SetVerticalScroll(bottom - scroll:GetHeight())
        end
    end)
    editor:SetScript("OnEscapePressed", function()
        frame:Hide()
    end)
    frame:SetScript("OnHide", function()
        SetConfirming(false)
        search:ClearFocus()
        name:ClearFocus()
        editor:ClearFocus()
    end)
    RefreshList()
    SelectNote(db.selected)
    RevealSelection()
    frame.editor = editor
    tinsert(UISpecialFrames, "HearthCoreNotesFrame")
    return frame
end

function ns.ShowNotes()
    window = window or CreateNotesWindow()
    window:Show()
    window:Raise()
    if window.editor:IsVisible() then
        window.editor:SetFocus()
    end
end

function ns.HideNotes()
    if window then
        window:Hide()
    end
end

function ns.ToggleNotes()
    if window and window:IsShown() then
        ns.HideNotes()
    else
        ns.ShowNotes()
    end
end
