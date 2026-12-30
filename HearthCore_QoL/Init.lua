local _, ns = ...
local mod = {}

function mod:OnEnable()
    HearthCore:RegisterSlashCommand("notes", "Toggle account-wide notes", ns.ToggleNotes)
end

function mod:OnDisable()
    HearthCore:UnregisterSlashCommand("notes")
    ns.HideNotes()
end

function mod:BuildSettings(panel, ui)
    ui.CreateHeader(panel, "Notes")
    ui.CreateDescription(panel, "Use /hc notes to open your notepad. Notes are shared across this account.")
    ui.CreateButton(panel, "Open Notes", 120, function()
        if self.enabled then
            ns.ShowNotes()
        else
            HearthCore:Print("Enable Quality of Life in HearthCore settings to use Notes.")
        end
    end)
end

HearthCore:RegisterModule("QoL", "Quality of Life", {}, mod)
