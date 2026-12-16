-- Deliberately narrower than pglua/Utils/Sandbox.lua (build 17044257):
-- no dynamic loaders, global table, external state, clock or hidden RNG.
stds.v2 = {read_globals = {
    'assert', 'error', 'ipairs', 'next', 'pairs', 'pcall', 'select', 'tonumber',
    'tostring', 'type', 'unpack', 'xpcall',
    math = {fields = {'abs', 'ceil', 'floor', 'fmod', 'huge', 'max', 'min', 'modf', 'sqrt'}},
    string = {fields = {'byte', 'char', 'find', 'format', 'gmatch', 'gsub', 'len',
                        'lower', 'match', 'rep', 'reverse', 'sub', 'upper'}},
    table = {fields = {'concat', 'insert', 'maxn', 'remove', 'sort'}}
}}
std = 'v2'
files['mod/Data/luaversions/current/lua/V2/Log.lua'] = {read_globals = {'print'}}
-- The shipped skirmish VM. Mechanics do not inherit these writable names.
files['mod/Data/luaversions/current/lua/MapScripts'] = {
    read_globals = {'require', 'print', 'Get_Timer_Remaining_Time'}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua'] = {
    globals = {
        'InstanceInfo', 'MapData', 'Misc', 'SetObjectiveText', 'GamePhaseStarted_Handler',
        'VictoryCPCheck', 'MainObjectiveTimerComplete', 'ServerTacticalStrategicScriptEvent_Handler'
    },
    read_globals = {
        'Faction1Control', 'Faction2Control', 'Phase01_ObjectiveObjects', 'Get_Capture_Point_Owning_Team',
        'Stop_Timer', 'Create_Timer', 'Start_Timer'
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Campaign.lua'] = {
    globals = {'Main','V2_StockMain','V2_Initialize','V2_Signal','V2_LoadRuntime',
               'V2_State','V2_Runtime','V2_Busy','V2_ShowReceipt','V2_DismissReceipt'},
    read_globals = {'PG','PGGame','Register_Global_Signal','Unregister_Global_Signal',
                    Misc = {fields = {'DialogBox_Display_Popup'}},
                    TGWStrategicEventManager = {fields = {CampaignInstances = {fields = {
                        'CAMPAIGN_STRATEGIC_ALLIES_01', V2_MEMORY_1916 = {read_only = false}
                    }}}}}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Front.lua'] = {
    globals = {'SetObjectiveText'},
    read_globals = {'Get_Instance_Name','MapData','Phase01_ObjectiveObjects',
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Battle_Count','Get_Current_Front_Age'}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Add_Text','ListBoxText_Set_Hidden'}}}
}
-- The private TEST-only entry is not a mod source. No gameplay privilege in mod/.
files['tools/lua/V2_TESTFinish.lua'] = {
    globals = {'GamePhaseStarted_Handler'},
    read_globals = {'PG','MapData','Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name',
        'Is_Player_Human','Client_Set_Victory_Scale','Force_Team_Win','Force_Team_Loss',
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}}}
}
-- Isolate read-only TEST state getters from the shipping and result-request sandboxes.
files['tools/lua/V2_TESTState.lua'] = {
    globals = {'SetObjectiveText'},
    read_globals = {'MapData', PGGame = {fields = {'Get_Campaign_Game_Round','Get_Campaign_Date_Year',
        'Get_Campaign_Date_Month','Get_Player_Supply'}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Add_Text'}}}
}
