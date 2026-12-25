-- SetupEmptyUI.lua

Lazy = PG_Import('Utils.LazyAPI')

---@param file_name string
---@param ... any
function Load_User_UI_File(file_name, ...)
    print('got filename = ', file_name)
    local script, msg = loadfile(ScriptRootPath .. 'lua/UI/' .. file_name .. '.lua')
    if type(script) == 'function' then
        script(...)
        if file_name == 'UI_GameOptionsConsolidated' then
            local ui = require('UI.V2_ModSettingsUI')
            if type(ui) == 'table' and type(ui.attach) == 'function' then
                pcall(ui.attach, (...))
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
    local ui = require('UI.V2_ModSettingsUI')
    if type(ui) == 'table' and type(ui.init_client) == 'function' then
        pcall(ui.init_client, Lazy)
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
