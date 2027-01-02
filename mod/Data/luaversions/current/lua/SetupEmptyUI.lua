-- Great War V2 UI bootstrap entrypoint.
-- Replaces the engine's UI scene loader hook cleanly without stock boilerplate.

Lazy = PG_Import('Utils.LazyAPI')

---@type table<string, table|false>
local loaded_modules = {}

---@param key string
---@param loader fun(): any
---@return table?
local function resolve_module(key, loader)
    local cached = loaded_modules[key]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    local ok, mod = pcall(loader)
    if ok and type(mod) == 'table' then
        loaded_modules[key] = mod
        return mod
    end
    loaded_modules[key] = false
    return nil
end

---@return table?
local function mod_settings_ui()
    return resolve_module('mod_settings', function()
        return require('UI.V2_ModSettingsUI')
    end)
end

---@return table?
local function dll_mods_ui()
    return resolve_module('dll_mods', function()
        return require('UI.V2_DllModsUI')
    end)
end

---@return table?
local function star_recovery_ui()
    return resolve_module('star_recovery', function()
        return require('UI.V2_StarRecoveryUI')
    end)
end

---@type table<string, fun(scene: any)>
local SCENE_ATTACHERS = {
    UI_GameOptionsConsolidated = function(scene)
        local ui = mod_settings_ui()
        if ui and type(ui.attach) == 'function' then
            pcall(ui.attach, scene)
        end
    end,
    UI_ModManager_Scene = function(scene)
        local ui = dll_mods_ui()
        if ui and type(ui.attach) == 'function' then
            pcall(ui.attach, scene, { require_bridge = true, lazy = Lazy })
        end
    end,
    Strategic_UI = function(scene)
        local ui = star_recovery_ui()
        if ui and type(ui.attach) == 'function' then
            pcall(ui.attach, scene, { lazy = Lazy, trace = print })
        end
    end,
}

---@param file_name string
---@param ... any
function Load_User_UI_File(file_name, ...)
    local chunk, err = loadfile(ScriptRootPath .. 'lua/UI/' .. file_name .. '.lua')
    if type(chunk) ~= 'function' then
        print('[V2_UI] failed to load ' .. tostring(file_name) .. ': ' .. tostring(err))
        return
    end
    chunk(...)
    local attach = SCENE_ATTACHERS[file_name]
    if attach then
        attach((...))
    end
end

function SaveLoad_Init() end

function Main_NoLoad() end

function Main_Load() end

function Main_Common()
    local mod_ui = mod_settings_ui()
    if mod_ui and type(mod_ui.init_client) == 'function' then
        pcall(mod_ui.init_client, Lazy)
    end
    local star_ui = star_recovery_ui()
    if star_ui and type(star_ui.init_client) == 'function' then
        pcall(star_ui.init_client, Lazy)
    end
end

function Main()
    if PG.IsLoad then
        Main_Load()
    else
        Main_NoLoad()
    end
    Main_Common()
end
