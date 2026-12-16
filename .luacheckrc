std = 'lua51'
-- The shipped skirmish VM. Mechanics do not inherit these writable names.
files['mod/Data/luaversions/current/lua/MapScripts'] = {
    read_globals = {'Get_Timer_Remaining_Time'}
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
