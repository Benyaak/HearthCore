local _, ns = ...

local DEFAULTS = {
    copyChat = true,
    clickableUrls = true,
    improvedScroll = true,
    arrowKeysWithoutAlt = true,
    editBoxOnTop = false,
    persistHistory = false,
    classColors = true,
    unclampChat = true,
    disableFade = false,
    keywords = "",
    keywordSound = true,
    historyByCharacter = {},
    clickToTarget = true,
    clickToTargetCombo = "ALT-LeftButton",
}

local mod = {}
ns.module = mod

local function RefreshAll()
    if not mod.enabled then
        return
    end
    ns.Copy:Apply(mod.db.copyChat)
    ns.Links:Apply(mod.db.clickableUrls)
    ns.Features:ApplyAll(true)
    ns.Target:Apply(mod.db.clickToTarget)
end

function mod:OnInitialize()
    if not self.db.historyVersion then
        self.db.persistHistory = false
        self.db.historyVersion = 2
    end
end

function mod:OnEnable()
    RefreshAll()
end

function mod:OnDisable()
    ns.Copy:Apply(false)
    ns.Links:Apply(false)
    ns.Features:ApplyAll(false)
    ns.Target:Apply(false)
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Chat Utilities")
    ui.CreateDescription(panel, "Lightweight quality-of-life enhancements for WoW chat frames.")
    ui.CreateSpacer(panel, 4)

    ui.CreateCheckbox(
        panel,
        "Copy Chat Button",
        "Adds a small copy button to the top-right corner of chat windows.",
        function()
            return mod.db.copyChat
        end,
        function(val)
            mod.db.copyChat = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(panel, "Clickable URLs", "Makes http/https/www links clickable to open a copy popup.", function()
        return mod.db.clickableUrls
    end, function(val)
        mod.db.clickableUrls = val
        RefreshAll()
    end)

    ui.CreateCheckbox(
        panel,
        "Improved Mouse Scroll",
        "Enables Shift+Scroll for fast scrolling, Ctrl+Scroll for top/bottom, and a Scroll-to-Bottom button.",
        function()
            return mod.db.improvedScroll
        end,
        function(val)
            mod.db.improvedScroll = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(
        panel,
        "Arrow Keys Without Alt",
        "Move the text cursor in the chat edit box using Left/Right arrows without holding Alt.",
        function()
            return mod.db.arrowKeysWithoutAlt
        end,
        function(val)
            mod.db.arrowKeysWithoutAlt = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(
        panel,
        "Place Edit Box Above Chat",
        "Moves the chat input box to the top edge of each chat frame.",
        function()
            return mod.db.editBoxOnTop
        end,
        function(val)
            mod.db.editBoxOnTop = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(
        panel,
        "Persist Sent Message History",
        "Locally saves up to 30 non-private chat lines per character. Commands and whispers are excluded.",
        function()
            return mod.db.persistHistory
        end,
        function(val)
            mod.db.persistHistory = val
            RefreshAll()
        end
    )

    ui.CreateButton(panel, "Clear Saved Chat (All)", 190, function()
        mod.db.sentHistory = nil
        mod.db.historyByCharacter = {}
        HearthCore:Print("Cleared saved chat history for all characters.")
    end)
    ui.CreateCheckbox(panel, "Class-Colored Player Names", "Enables class colors in standard chat channels.", function()
        return mod.db.classColors
    end, function(val)
        mod.db.classColors = val
        RefreshAll()
    end)

    ui.CreateCheckbox(
        panel,
        "Unclamp Chat Frames",
        "Allows dragging chat frames all the way to the edges of the screen.",
        function()
            return mod.db.unclampChat
        end,
        function(val)
            mod.db.unclampChat = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(
        panel,
        "Disable Chat Text Fading",
        "Keeps chat lines visible instead of fading out after inactivity.",
        function()
            return mod.db.disableFade
        end,
        function(val)
            mod.db.disableFade = val
            RefreshAll()
        end
    )

    ui.CreateSpacer(panel, 6)
    ui.CreateEditBox(
        panel,
        "Keyword Alerts (comma-separated)",
        "Highlights matching words in chat (e.g. 'ubrs, onyxia, enchant'). Leave empty to disable.",
        function()
            return mod.db.keywords
        end,
        function(val)
            mod.db.keywords = val
            RefreshAll()
        end
    )

    ui.CreateCheckbox(
        panel,
        "Play Sound on Keyword Match",
        "Plays a subtle notification sound when a keyword alert triggers (max once every 3s).",
        function()
            return mod.db.keywordSound
        end,
        function(val)
            mod.db.keywordSound = val
        end
    )

    ui.CreateSpacer(panel, 6)
    ui.CreateCheckbox(
        panel,
        "Click-to-Target Player in Chat",
        "Hold the configured modifier combination and click a player's name in chat to target them (out of combat).",
        function()
            return mod.db.clickToTarget
        end,
        function(val)
            mod.db.clickToTarget = val
            RefreshAll()
        end
    )

    ui.CreateClickComboPicker(
        panel,
        "Target Player Combination",
        "Click the button, then hold Alt, Ctrl, and/or Shift and click a mouse button to bind.",
        function()
            return mod.db.clickToTargetCombo
        end,
        function(val)
            mod.db.clickToTargetCombo = val
            RefreshAll()
        end,
        DEFAULTS.clickToTargetCombo
    )
end

HearthCore:RegisterModule("Chat", "Chat Utilities", DEFAULTS, mod)
