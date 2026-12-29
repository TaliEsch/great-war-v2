-- SetupEmptyUI.lua

Lazy = PG_Import('Utils.LazyAPI')
-- Stock Lazy.Copy_API_Into_Table(_G, Lazy) omitted (no _G; all 45 stock UI scenes copy Lazy themselves).

local mod_settings_ui = nil
local dll_mods_ui = nil
local star_recovery_ui = nil

local function get_mod_settings_ui()
    if mod_settings_ui == nil then
        local ui = require('UI.V2_ModSettingsUI')
        if type(ui) == 'table' then
            mod_settings_ui = ui
        end
    end
    return mod_settings_ui
end

local function get_dll_mods_ui()
    if dll_mods_ui == nil then
        local ok, ui = pcall(function()
            return require('UI.V2_DllModsUI')
        end)
        if ok and type(ui) == 'table' then
            dll_mods_ui = ui
        else
            dll_mods_ui = false
        end
    end
    return dll_mods_ui ~= false and dll_mods_ui or nil
end

local function get_star_recovery_ui()
    if star_recovery_ui == nil then
        local ok, ui = pcall(function()
            return require('UI.V2_StarRecoveryUI')
        end)
        if ok and type(ui) == 'table' then
            star_recovery_ui = ui
        else
            star_recovery_ui = false
        end
    end
    return star_recovery_ui ~= false and star_recovery_ui or nil
end

---@param file_name string
---@param ... any
function Load_User_UI_File(file_name, ...)
    print('got filename = ', file_name)
    local script, msg = loadfile(ScriptRootPath .. 'lua/UI/' .. file_name .. '.lua')
    if type(script) == 'function' then
        script(...)
        if file_name == 'UI_GameOptionsConsolidated' then
            local ui = get_mod_settings_ui()
            if ui and type(ui.attach) == 'function' then
                pcall(ui.attach, (...))
            end
        elseif file_name == 'UI_ModManager_Scene' then
            local ui = get_dll_mods_ui()
            if ui and type(ui.attach) == 'function' then
                pcall(ui.attach, (...), { require_bridge = true, lazy = Lazy })
            end
        elseif file_name == 'Strategic_UI' then
            local ui = get_star_recovery_ui()
            if ui and type(ui.attach) == 'function' then
                pcall(ui.attach, (...), { lazy = Lazy, trace = print })
            end
        end
    else
        print(
            string.format('Error loading %s, script: %s, msg: %s', file_name, tostring(script), tostring(msg))
        )
    end
end

function SaveLoad_Init() end

function Main_NoLoad() end

function Main_Load() end

function Main_Common()
    local ui = get_mod_settings_ui()
    if ui and type(ui.init_client) == 'function' then
        pcall(ui.init_client, Lazy)
    end
    local star_ui = get_star_recovery_ui()
    if star_ui and type(star_ui.init_client) == 'function' then
        pcall(star_ui.init_client, Lazy)
    end
end

function Main()
    if not PG.IsLoad then
        Main_NoLoad()
    else
        Main_Load()
    end

    Main_Common()
end
