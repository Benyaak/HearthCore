local modules = {}
local moduleOrder = {}
local playerLoggedIn = false

local function InitializeModule(mod)
    if mod.initialized then
        return
    end
    mod.db = HearthCore:GetModuleDB(mod.name, mod.defaults)
    mod.initialized = true
    if type(mod.OnInitialize) == "function" then
        HearthCore:SafeCall(mod.OnInitialize, mod)
    end
    if type(mod.BuildSettings) == "function" and HearthCore.RegisterModuleSettings then
        HearthCore:RegisterModuleSettings(mod.name, mod.displayName, function(panel, ui)
            mod:BuildSettings(panel, ui)
        end)
    end
end

function HearthCore:RegisterModule(name, displayName, defaults, definition)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if modules[name] then
        return modules[name]
    end
    local mod = definition or {}
    mod.name = name
    mod.displayName = displayName or name
    mod.defaults = defaults or {}
    mod.initialized = false
    mod.enabled = false

    modules[name] = mod
    tinsert(moduleOrder, name)

    if self:IsDBReady() then
        InitializeModule(mod)
        if playerLoggedIn and self:IsModuleEnabled(name) then
            self:EnableModule(name)
        end
    end

    if self.RefreshModuleList then
        self:RefreshModuleList()
    end
    return mod
end

function HearthCore:GetModule(name)
    return modules[name]
end

function HearthCore:FindModule(query)
    if type(query) ~= "string" then
        return nil
    end
    local trimmed = strtrim(query)
    if trimmed == "" then
        return nil
    end
    if modules[trimmed] then
        return modules[trimmed]
    end
    local target = strlower(trimmed)
    for _, name in ipairs(moduleOrder) do
        local mod = modules[name]
        if strlower(mod.name) == target or strlower(mod.displayName) == target then
            return mod
        end
    end
    return nil
end

function HearthCore:GetModules()
    local list = {}
    for _, name in ipairs(moduleOrder) do
        tinsert(list, modules[name])
    end
    return list
end

function HearthCore:EnableModule(name)
    local mod = modules[name]
    if not mod then
        return false
    end
    if not mod.initialized then
        InitializeModule(mod)
    end
    self:SetModuleEnabled(name, true)
    if mod.enabled then
        return true
    end
    mod.enabled = true
    if type(mod.OnEnable) == "function" then
        if not self:SafeCall(mod.OnEnable, mod) then
            self:DisableModule(name)
            return false
        end
    end
    self:Debug("Enabled module:", name)
    return true
end

function HearthCore:DisableModule(name)
    local mod = modules[name]
    if not mod then
        return false
    end
    self:SetModuleEnabled(name, false)
    if not mod.enabled then
        return true
    end
    mod.enabled = false
    self:UnregisterAllEvents(mod)
    if type(mod.OnDisable) == "function" then
        self:SafeCall(mod.OnDisable, mod)
    end
    self:Debug("Disabled module:", name)
    return true
end

function HearthCore:OnDatabaseReady()
    for _, name in ipairs(moduleOrder) do
        InitializeModule(modules[name])
    end
    if self.BuildCoreSettings then
        self:BuildCoreSettings()
    end
end

local loginListener = {}
HearthCore:RegisterEvent(loginListener, "PLAYER_LOGIN", function()
    playerLoggedIn = true
    HearthCore:UnregisterEvent(loginListener, "PLAYER_LOGIN")
    for _, name in ipairs(moduleOrder) do
        local mod = modules[name]
        if not mod.initialized then
            InitializeModule(mod)
        end
        if HearthCore:IsModuleEnabled(name) then
            HearthCore:EnableModule(name)
        end
    end
    if HearthCore.RefreshModuleList then
        HearthCore:RefreshModuleList()
    end
end)
