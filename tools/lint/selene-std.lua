-- Selene standard definitions. Resolve paths, nested fields and write permissions
-- through luacheck itself: no parallel path allowlist to drift from .luacheckrc.
local config = require('luacheck.config')
local options = require('luacheck.options')
local conf, load_error = config.load_config('.luacheckrc')
assert(conf, load_error or 'missing .luacheckrc')
local stack, stack_error = config.stack_configs({ conf })
assert(stack, stack_error or 'invalid luacheck configuration')
-- Host files use Selene's built-in lua51 signatures; emit only their VM extras.
local standards = { v2 = conf.options.stds.v2, lua51 = {} }

-- Required arguments, optional suffixes (?), variadic tails. Only names granted
-- by the resolved policy are emitted. No base library at all for game code.
local signatures = {
    assert = 'any string',
    error = 'string number?',
    ipairs = 'table',
    next = 'table any?',
    pairs = 'table',
    pcall = 'function ...?',
    select = 'any ...',
    tonumber = 'any number?',
    tostring = 'any',
    type = 'any',
    unpack = 'table number? number?',
    xpcall = 'function function',
    ['math.abs'] = 'number',
    ['math.ceil'] = 'number',
    ['math.floor'] = 'number',
    ['math.fmod'] = 'number number',
    ['math.max'] = 'number ...',
    ['math.min'] = 'number ...',
    ['math.modf'] = 'number',
    ['math.random'] = 'number? number?',
    ['math.sqrt'] = 'number',
    ['string.byte'] = 'string number? number?',
    ['string.char'] = 'number ...?',
    ['string.find'] = 'string string number? bool?',
    ['string.format'] = 'string ...',
    ['string.gmatch'] = 'string string',
    ['string.gsub'] = 'string string any number?',
    ['string.len'] = 'string',
    ['string.lower'] = 'string',
    ['string.match'] = 'string string number?',
    ['string.rep'] = 'string number',
    ['string.reverse'] = 'string',
    ['string.sub'] = 'string number number?',
    ['string.upper'] = 'string',
    ['table.concat'] = 'table string? number? number?',
    ['table.insert'] = 'table any any?',
    ['table.maxn'] = 'table',
    ['table.remove'] = 'table number?',
    ['table.sort'] = 'table function?',
    ['bit.band'] = 'number number ...?',
    print = '...?',
    require = 'string',
    PG_Import = 'string',
    Get_Timer_Remaining_Time = 'any',
    ServerTacticalStrategicScriptEvent_Handler = 'table',
    MainObjectiveTimerComplete = '...?',
    AIEventTest = 'table',
    Create_Timer = '',
    Stop_Timer = 'any',
    Is_Timer_Active = 'any',
    Start_Timer = 'any bool number function',
    Get_Instance_Name = '',
    Get_Is_Campaign = '',
    Get_Is_Human_Attacker = '',
    Is_Player_Human = 'any',
    Client_Set_Victory_Scale = 'any number',
    Force_Team_Win = 'any number',
    Force_Team_Loss = 'any number',
    Get_Object_By_Name = 'string',
    Is_Object_Valid = 'any',
    Get_Object_ID = 'any',
    Get_Object_Name = 'any',
    Get_Capture_Point_Owning_Team = 'any',
    Get_Player_Currency = 'any',
    Get_Object_X = 'any',
    Get_Object_Y = 'any',
    Get_Terrain_Region_Bits_At_Location = 'number number',
    Register_Global_Signal = 'string function table?',
    ['PGGame.Register_Global_Signal'] = 'string function table?',
    Unregister_Global_Signal = 'any',
    Register_Object_Signal = 'any string function table?',
    Unregister_Object_Signal = 'any',
    ['Misc.StartTacticalStrategicGameEvent'] = 'string',
    ['Misc.GiveTacticalSupply'] = 'any number',
    ['Misc.SearchAllPlayerList'] = 'any string',
    ['Misc.GetObjectsInRadius'] = 'any number',
    ['Misc.IsObjectValid'] = 'any',
    ['Misc.GetDifficulty'] = 'number?',
    ['TGWAI.Print'] = 'table any',
    ['DefenseManager.Print'] = 'table any',
    ['PreBattleManager.Print'] = 'table any',
    ['PGServer.Can_See_Position'] = 'any number number',
    ['PGServer.Order_Company_Garrison_Trench'] = 'any any',
    ['PGServer.Order_Company_Ungarrison'] = 'any',
    ['PGServer.Order_Company_With_Target_Position'] = 'any string number number',
    ['PGServer.Order_Company_With_Target_Object'] = 'any string any',
    ['PGServer.Set_Company_Formation'] = 'any string',
    ['PGServer.Retreat_Company'] = 'any',
    ['PGServer.Can_Ability_Target_Position'] = 'any string number number',
    ['PGServer.Use_Ability_Item_With_Target_Position'] = 'any string number number number?',
    ['Misc.DialogBox_Display_Popup'] = 'string string function',
    ['Misc.ListBoxText_Set_Text'] = 'string any string bool',
    ['Misc.ListBoxText_Add_Text'] = 'string string bool',
    ['Misc.ListBoxText_Set_Hidden'] = 'string bool',
    ['V2Engine.Log'] = 'string string',
    ['V2Engine.Check_Structure_Placement'] = 'string number number number number',
    ['V2Engine.Clear_Work_Veto_Circles'] = '',
    ['V2Engine.Add_Work_Veto_Circle'] = 'number number number number?',
    ['V2Engine.Remove_Structure'] = 'number',
    ['PGServer.Create_Object'] = 'any string number number number bool',
    ['PGServer.Is_Target_Within_Company_Firing_Range'] = 'any any',
    ['PGGame.Get_Company_From_Object'] = 'any',
    ['V2Engine.Get_Trench_Links'] = 'number',
    ['V2Engine.Get_Native_Recreate_Suppressed'] = '',
    ['V2Engine.Set_Native_Recreate'] = 'bool',
    ['V2Engine.Clear_Native_Recreate_Rules'] = '',
    ['V2Engine.Get_Region_State'] = 'number',
    ['V2Engine.Set_Native_Recreate_Rule'] = 'number number string string?',
    ['V2Engine.Ping'] = 'string',
    ['V2Engine.Get_Info'] = '',
    ['V2Engine.KV_Clear'] = '',
    ['V2Engine.KV_Del'] = 'string',
    ['V2Engine.On_Before_Cache_Tactical'] = 'function',
    ['V2Engine.Get_Object_Health'] = 'number',
    ['V2Engine.Set_Object_Health'] = 'number number',
    ['V2Engine.Get_Trench_Occupied'] = 'number',
    ['V2Engine.Is_Tactical_Return'] = '',
    ['V2Engine.Consume_Tactical_Return'] = '',
    ['V2Engine.KV_Get'] = 'string',
    ['V2Engine.KV_Set'] = 'string string',
    ['PGServer.Server_Register_Strategic_Event_Popped_Up'] = 'function',
    ['PGServer.Server_Register_Strategic_Event_Closed'] = 'function',
    ['PGServer.Add_Strategic_Region_Effect'] = 'string string',
    ['PGServer.Remove_Strategic_Region_Effect'] = 'string string',
    ['PGServer.Start_Strategic_Event'] = 'string',
    ['PGGame.Get_Player_Currency'] = 'any',
    ['PGGame.Get_Player_Strategic_Currency'] = 'any',
    ['PGGame.Get_Campaign_Game_Round'] = '',
    ['PGGame.Get_Campaign_Date_Year'] = '',
    ['PGGame.Get_Campaign_Date_Month'] = '',
    V2_EntryRead = '',
    V2_ReturnRoute = 'string any',
    ['PGAI.Get_Local_Player'] = '',
    ['PGAI.AIUtilStrategic_Convert_Resources_To_Supply'] = 'number',
    ['PGAI.AIUtilStrategic_Build_Object'] = 'string number',
    ['PGAI.AIUtilStrategic_Get_Espionage_Mission_Resource_Cost'] = 'number',
    ['PGGame.Get_Is_Campaign'] = '',
    ['PGGame.Get_Is_Human_Attacker'] = '',
    ['PGGame.Get_First_Player_Of_Faction'] = 'number',
    ['PGGame.Get_Players'] = 'any',
    ['PGGame.Get_Player_Team_ID'] = 'any',
    ['PGGame.Is_Player_Human'] = 'any',
    ['PGGame.Get_Instance_Name'] = '',
    ['PGGame.Get_Campaign_Custom_Difficulty_Endless'] = '',
    ['PGGame.Get_Object_Attribute_Value'] = 'any string',
    ['PGGame.Get_Player_Population'] = 'any',
    ['PGGame.Get_Player_Max_Population'] = 'any',
    ['PGServer.Get_Company_Reinforcement_Limit'] = 'any string',
    ['PGGame.Get_Terrain_Region_Bits_At_Location'] = 'number number',
    ['PGGame.Get_Terrain_Region_Name'] = 'number',
    ['PGGame.Get_Map_Playable_Boundary_Coordinates'] = '',
    ['PGGame.Get_Player_Supply'] = 'any',
    ['PGGame.Create_ObjectSet'] = '',
    ['PGGame.ObjectSet_Values'] = 'any',
    ['PGGame.Collect_Trench_Objects_Connected_To_Point'] = 'any any number?',
    ['PGGame.Get_Object_By_ID'] = 'number',
    ['PGGame.Get_Object_Name'] = 'any',
    ['PGGame.Get_Capture_Point_Owning_Team'] = 'any',
    ['PGGame.Get_Company_Health'] = 'any',
    ['PGGame.Get_Company_Max_Health'] = 'any',
    ['PGGame.Get_Trench_Occupied_By_Company'] = 'any',
    ['PGGame.Get_Companies_Occupying_Trench'] = 'any any',
    ['PGGame.Create_Timer'] = '',
    ['PGGame.Start_Timer'] = 'any bool number function',
    ['PGGame.Is_Timer_Active'] = 'any',
    ['PGGame.Stop_Timer'] = 'any',
    ['PGGame.Get_Object_By_Name'] = 'string',
    ['PGGame.Collect_Player_Objects'] = 'any any',
    ['PGGame.Collect_Objects_By_Classification'] = 'any string',
    ['PGGame.Collect_Objects_By_Type'] = 'any string',
    ['PGGame.Collect_Objects_In_Range_Of_Point'] = 'any number number number',
    ['PGGame.Get_Nearest_Passable_Point'] = 'any string number number',
    ['PGGame.Is_Object_In_State'] = 'any string',
    ['PGGame.Is_Object_State_String_Valid'] = 'string',
    ['PGGame.Get_Trench_Occupation'] = 'any any',
    ['PGGame.Is_Object_Valid'] = 'any',
    ['PGGame.Get_Object_ID'] = 'any',
    ['PGGame.Get_Object_Type_Name'] = 'any',
    ['PGGame.Get_Object_Classification'] = 'any',
    ['PGGame.Get_Environment_Player'] = '',
    ['PGGame.Get_Object_Owner_Player'] = 'any',
    ['PGGame.Get_Object_X'] = 'any',
    ['PGGame.Get_Object_Y'] = 'any',
    ['PGGame.Get_Object_Facing'] = 'any',
    ['PGGame.Get_Player_Faction'] = 'any',
    ['PGGame.Get_Trench_Max_Occupation'] = 'any',
    ['TGWStrategicEventManager.StartStrategicEvent'] = 'table string',
    ['PGServer.Modify_Player_Currency'] = 'any number',
    ['PGServer.Get_Current_Defender_Strategic_Region'] = '',
    ['PGServer.Get_Current_Front_Battle_Count'] = '',
    ['PGServer.Switch_Instance'] = 'string string string string string',
    ['PGServer.Server_Register_Bark_Started_Event'] = 'string function',
    ['PGServer.Server_Unregister_Cinematic_Event'] = 'any',
    ['ClientGUIUtils.Client_Start_Bark'] = 'bool string',
    ['PGServer.Request_Create_Structure'] = 'any string number number number bool bool',
    V2_TESTBegin = 'function',
    ['PGServer.Console_Log'] = 'string',
    ['PGServer.Set_Object_Y'] = 'any number',
    ['PGServer.Set_Owner_Player'] = 'any any',
    ['PGServer.Set_Capture_Point_Owning_Team'] = 'any any',
    ['PGServer.Set_Object_Attribute'] = 'any string number',
    ['PGServer.Create_EffectApplicationStruct'] = '',
    ['PGServer.Activate_Effect_Generator'] = 'string any',
    ['PGServer.Deactivate_Effect_Generator'] = 'number',
    ['PGServer.Remove_Object_State'] = 'any string',
    ['PGServer.Add_Object_State'] = 'any string',
    ['PGServer.Send_AI_Function_Call'] = 'any string ...?',
    ['PGServer.Kill_Object'] = 'any',
    ['PGServer.Get_Current_Front_Age'] = '',
    loadfile = 'string',
    Register_GUI_Event_Signal = 'string any function table?',
    Client_Start_SFX_Event_2D = 'string',
    GUI_Construct_Dialog_Params = 'string string function',
    GUI_Display_Dialog_Box = 'table',
    ['PGGame.Register_Network_Message_Handler'] = 'function',
    ['PGGame.Client_Send_Network_Message'] = 'bool string string',
    ['PGGame.Server_Send_Network_Message'] = 'string string',
    ['PGGame.Localize'] = 'string',
    ['ModSettings.Register'] = 'table',
    ['ModSettings.Set'] = 'string string any',
    ['TGWV2.Settings_Read'] = '',
    ['TGWV2.Settings_Write'] = 'string',
    ['TGWV2.DLL_State_Read'] = '',
    ['TGWV2.DLL_List_Write'] = 'string',
    ['TGWV2.Request_Restart'] = '',
    ['TGWV2.Core_Reset_Crash_Stop'] = '',
    ['TGWV2.Mod_Call'] = 'string string ?string',
    ['CompanyBehaviors.GetEngageCombat'] = '',
    ['CompanyBehaviors.GetControlArea'] = '',
}

local must_use = {
    ipairs = true,
    next = true,
    pairs = true,
    select = true,
    tonumber = true,
    tostring = true,
    type = true,
    unpack = true,
    ['table.concat'] = true,
    ['table.maxn'] = true,
    ['bit.band'] = true,
}

local function definition(name, writable, path)
    if writable then
        return 'property: full-write'
    end
    if signatures[name] then
        local args = {}
        local signature = signatures[name]
        if path == 'tools/lua/V2_TESTAdvance.lua' and name == 'V2Engine.Set_Native_Recreate' then
            signature = 'bool number number'
        elseif path == 'tools/lua/V2_TESTDefault.lua' and name == 'PGServer.Switch_Instance' then
            signature = 'string'
        end
        for kind, optional in signature:gmatch('([^%s?]+)(%??)') do
            local suffix = optional == '?' and ', required: false' or ''
            args[#args + 1] = '{type: "' .. kind .. '"' .. suffix .. '}'
        end
        local pure = must_use[name] or name:match('^math%.') or name:match('^string%.')
        return 'args: [' .. table.concat(args, ', ') .. ']' .. (pure and ', must_use: true' or '')
    end
    return 'property: read-only'
end

-- Replay strings get their one method, not write access to arbitrary fields.
local strings = { FIELD_BANDS = true, FIELD_COORDS = true, PAIRED_TRACES = true, OBSERVER_ANCHORS = true }
local function collect(lines, prefix, fields, writable, path)
    for key, field in pairs(fields) do
        local name = prefix .. key
        local write = writable
        if field.read_only ~= nil then
            write = not field.read_only
        end
        if field.fields then
            -- A new scope can rebind an import without writing to that import's fields.
            if write and name == 'InstanceInfo' and path == 'tools/lua/return/V2_ApproachOrders.lua' then
                lines[#lines + 1] = '  InstanceInfo: {property: override-fields}'
            end
            collect(lines, name .. '.', field.fields, write, path)
        elseif strings[name] then
            lines[#lines + 1] = '  '
                .. name
                .. '.gmatch: {method: true, args: [{type: string}], must_use: true}'
        else
            lines[#lines + 1] = '  ' .. name .. ': {' .. definition(name, write, path) .. '}'
        end
    end
end

local function save(path, text)
    local f, open_error = io.open(arg[1] .. '/' .. path, 'w')
    assert(f, open_error or ('cannot open ' .. path))
    local written, write_error = f:write(text)
    assert(written, write_error or ('cannot write ' .. path))
    local closed, close_error = f:close()
    assert(closed, close_error or ('cannot close ' .. path))
end

-- arg[1] is the private output directory; path indices start at zero.
for i = 2, #arg do
    local layers = stack:get_options(arg[i])
    local base
    for _, layer in ipairs(layers) do
        base = layer.std or base
    end
    assert(standards[base], 'unexpected Lua standard for ' .. arg[i])
    local policy = options.normalize(layers, standards)
    local lines = {}
    collect(lines, '', policy.std.fields or {}, false, arg[i])
    local std = base == 'lua51' and 'lua51' or ''
    if #lines > 0 then
        local name = 'scope' .. (i - 2)
        save(name .. '.yml', 'lua_versions: [lua51]\nglobals:\n' .. table.concat(lines, '\n') .. '\n')
        std = std == '' and name or std .. '+' .. name
    end
    assert(std ~= '', 'empty Selene standard for ' .. arg[i])
    save((i - 2) .. '.toml', 'std = "' .. std .. '"\n' .. [[
[lints]
high_cyclomatic_complexity = "deny"
[config.high_cyclomatic_complexity]
maximum_complexity = 15
]])
end
