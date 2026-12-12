local moduleDefaults = {}
local dbReady = false

local CORE_DEFAULTS = {
    core = {
        debug = false,
    },
    modules = {},
    moduleEnabled = {},
}

local function EnsureRootDB()
    if type(HearthCoreDB) ~= "table" then
        HearthCoreDB = {}
    end
    HearthCore:ApplyDefaults(HearthCoreDB, CORE_DEFAULTS)
    HearthCore.debugMode = HearthCoreDB.core.debug and true or false
    dbReady = true
end

function HearthCore:IsDBReady()
    return dbReady
end

function HearthCore:GetModuleDB(moduleName, defaults)
    if not dbReady then
        EnsureRootDB()
    end
    if defaults then
        moduleDefaults[moduleName] = self:DeepCopy(defaults)
    end
    if type(HearthCoreDB.modules[moduleName]) ~= "table" then
        HearthCoreDB.modules[moduleName] = {}
    end
    local saved = HearthCoreDB.modules[moduleName]
    if defaults then
        self:ApplyDefaults(saved, defaults)
    end
    return saved
end

function HearthCore:ResetModuleDB(moduleName)
    if not dbReady then
        EnsureRootDB()
    end
    local defaults = moduleDefaults[moduleName]
    if defaults then
        HearthCoreDB.modules[moduleName] = self:DeepCopy(defaults)
    else
        HearthCoreDB.modules[moduleName] = {}
    end
    return HearthCoreDB.modules[moduleName]
end

function HearthCore:IsModuleEnabled(moduleName)
    if not dbReady then
        EnsureRootDB()
    end
    if HearthCoreDB.moduleEnabled[moduleName] == nil then
        HearthCoreDB.moduleEnabled[moduleName] = true
    end
    return HearthCoreDB.moduleEnabled[moduleName]
end

function HearthCore:SetModuleEnabled(moduleName, enabled)
    if not dbReady then
        EnsureRootDB()
    end
    HearthCoreDB.moduleEnabled[moduleName] = enabled and true or false
end

local dbLoader = {}
HearthCore:RegisterEvent(dbLoader, "ADDON_LOADED", function(_, _, loadedAddon)
    if loadedAddon ~= HearthCore.name then
        return
    end
    EnsureRootDB()
    HearthCore:UnregisterEvent(dbLoader, "ADDON_LOADED")
    if HearthCore.OnDatabaseReady then
        HearthCore:OnDatabaseReady()
    end
end)
