max_line_length = 120
-- tools/lint/check-lua enforces the same complexity cap (15) in both linters.
unused = true
unused_args = true
unused_secondaries = true
redefined = true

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
-- Do not implicitly add Busted globals to *_spec.lua in these directories.
for _, dir in ipairs({'test', 'tests', 'spec'}) do
    files['**/' .. dir .. '/**/*_spec.lua'] = {std = 'v2'}
end

files['mod/Data/luaversions/current/lua/V2/Log.lua'] = {read_globals = {'print'}}
-- The shipped skirmish VM. Mechanics do not inherit these writable names.
files['mod/Data/luaversions/current/lua/MapScripts'] = {
    read_globals = {'require', 'print', 'Get_Timer_Remaining_Time'}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Ground_Frost.lua'] = {
    globals = {'Check_Weather'},
    read_globals = {
        MapData = {fields = {SideAInfo = {fields = {'PlayerRef'}}, SideBInfo = {fields = {'PlayerRef'}},
                             EnvironInfo = {fields = {'PlayerRef'}}}},
        PGGame = {fields = {'Get_Is_Campaign', 'Is_Player_Human', 'Get_Environment_Player',
                            'Is_Object_In_State', 'Get_Object_ID', 'Is_Object_Valid'}},
        PGServer = {fields = {'Add_Object_State'}}
    }
}
local objective = {fields = {'Obj'}}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua'] = {
    globals = {
        'InstanceInfo', 'MapData', 'Misc', 'SetObjectiveText', 'GamePhaseStarted_Handler',
        'VictoryCPCheck', 'MainObjectiveTimerComplete', 'ServerTacticalStrategicScriptEvent_Handler',
        'V2_FieldTick'
    },
    read_globals = {
        'Faction1Control', 'Faction2Control', 'Get_Capture_Point_Owning_Team',
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective, Bonus_02 = objective, MainObjective = objective}},
        'Stop_Timer', 'Create_Timer', 'Start_Timer'
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Craters.lua'] = {
    read_globals = {
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count','Create_Object'}},
        PGGame = {fields = {'Get_Is_Campaign','Get_Instance_Name','Get_Environment_Player',
                            'Create_ObjectSet','ObjectSet_Values','Collect_Objects_In_Range_Of_Point',
                            'Is_Object_Valid','Get_Object_ID','Get_Object_By_ID','Get_Object_Owner_Player',
                            'Get_Object_Classification','Get_Object_Type_Name','Get_Object_X','Get_Object_Y',
                            'Get_Object_Facing'}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Guided_German.lua'] = {
    globals = {'Main','V2_GuidedStart'},
    read_globals = {'require', PG = {fields = {'IsLoad'}}, PGGame = {fields = {'Get_Instance_Name','Get_Campaign_Custom_Difficulty_Endless'}},
        TGWStrategicEventManager = {fields = {'StrategicEventsShared',StrategicEventsFaction2 = {fields = {
            EVENT_GUIDED_F2_CALAIS_CHAIN_05 = {read_only = false, fields = {'targetRegion','priority','requiredRegions'}},
            EVENT_GUIDED_F2_VERDUN_CHAIN_03 = {read_only = false}
        }}}}}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Bread.lua'] = {
    globals = {'Main','V2_BreadStock','V2_ZonedStockRegion','V2_ZonedRegion','V2_BreadRuntime','V2_BreadHuman','V2_BreadSignal','V2_BreadShown',
               'V2_BreadClosed','V2_BreadReady','V2_BreadStart','V2_BreadPending','V2_BreadSeen',
               'V2_BreadBriefing','V2_BreadWait','V2_BreadTry','V2_BreadOrder','V2_BreadSending','V2_BreadUpdate','V2_BreadReport','V2_BreadDeliver'},
    read_globals = {'Create_Timer','Start_Timer','Is_Player_Human','Register_Global_Signal',
        'Unregister_Global_Signal',PG = {fields = {'IsLoad'}},
        PGServer = {fields = {'Server_Register_Strategic_Event_Popped_Up',
                             'Server_Register_Strategic_Event_Closed','Start_Strategic_Event'}},
        PGGame = {fields = {'Get_Player_Faction','Get_Campaign_Game_Round','Get_Instance_Name','Get_Campaign_Custom_Difficulty_Endless',
                            'Get_Campaign_Date_Year','Get_Campaign_Date_Month','Get_Player_Currency',
                            'Get_Player_Strategic_Currency','Is_Object_Valid','Get_Object_ID'}},
        TGWStrategicEventManager = {fields = {'StrategicEventsShared','PlayerID','PlayerFaction','PlayerTurnActive','TutorialActive',
            'StartingTurn','EventTurnTracker','IntroComplete','StoredPlayerEvents',
            'StrategicEventsList','ActivePrimaryMission','ActiveObjectiveEvents',
            OnRegionOwnershipChanged = {read_only = false},
            StrategicEventsFaction1 = {fields = {EVENT_OBJ_F1_210 = {read_only = false}}},
            CampaignInstances = {fields = {'CAMPAIGN_STRATEGIC_ALLIES_01'}}}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Upkeep.lua'] = {
    globals = {'Main','V2_Shown','V2_Bill',
             'V2_Busy','V2_Cancel','V2_Delay',
             'V2_Frontier','V2_Initialize','V2_Intro','V2_Expected','V2_EnemyTurn','V2_NewMonth',
             'V2_LoadRuntime','V2_Period','V2_Players',
             'V2_Quote','V2_Receipt','V2_Report',
             'V2_Seen','V2_Signal','V2_State',
             'V2_Statement','V2_StockMain','V2_Transaction'},
    read_globals = {'Create_Timer','Start_Timer','Register_Global_Signal','Unregister_Global_Signal',
        PG = {fields = {'IsLoad'}},
        PGServer = {fields = {'Server_Register_Strategic_Event_Closed','Server_Register_Strategic_Event_Popped_Up','Modify_Player_Currency'}},
        PGGame = {fields = {'Get_Player_Faction','Get_Campaign_Game_Round','Get_Instance_Name',
             'Get_Campaign_Date_Year','Get_Campaign_Date_Month','Get_Player_Currency',
             'Get_Player_Strategic_Currency','Is_Player_Human','Get_Object_ID',
             'Is_Object_Valid','Get_Object_Type_Name','Get_Object_Owner_Player','Get_Environment_Player',
             'Create_ObjectSet','ObjectSet_Values','Collect_Objects_By_Classification'}},
        TGWStrategicEventManager = {fields = {'PlayerID','AIPlayer','PlayerTurnActive','TutorialActive','ConqueredRegions',
            'StartingTurn','StartStrategicEvent','IntroComplete','StoredPlayerEvents'}}
    }
}
-- The private march does not inherit the observer or TEST bridge profiles.
files['tools/lua/return/V2_MarchRules.lua'] = {read_globals = {'require'}}
files['tools/lua/V2_FieldPost.lua'] = {
    globals = {'V2_FieldSelection','V2_FieldReply','V2_FieldMessage'},
    read_globals = {'require','V2_ReturnRoute', PGGame = {fields = {'Get_Campaign_Game_Round',
        'Get_Instance_Name','Client_Send_Network_Message','Register_Network_Message_Handler'}}}
}
files['tools/lua/return/V2_MarchLaunch.lua'] = {
    globals = {'V2_ReturnRoute'},
    read_globals = {'require', V2Engine = {fields = {'Set_Native_Recreate','Get_Native_Recreate_Suppressed',
        'Set_Native_Recreate_Rule','Clear_Native_Recreate_Rules','Get_Region_State'}}}
}
files['tools/lua/return/V2_MarchOrders.lua'] = {
    globals = {'ServerTacticalStrategicScriptEvent_Handler','MainObjectiveTimerComplete',
               'Main_Load','GamePhaseStarted_Handler','CTrenchPauseTimer','V2_HeldGround_SetupState',
               'V2_HeldGround_OnCapture','V2_HeldGround_OnState',
               'V2_HeldGround_OnCompany','V2_HeldGround_OnWork','V2_HeldGround_OnBattleTick',
               'V2_March_OnSelect','V2_March_OnUnselect'},
    read_globals = {'require','print','Is_Player_Human','Register_Global_Signal','Unregister_Global_Signal',
        'Register_Object_Signal','Unregister_Object_Signal','Get_Is_Campaign','Get_Instance_Name', PG = {fields = {'IsLoad'}},
        'Create_Timer','Start_Timer','Stop_Timer','Is_Timer_Active','Get_Timer_Remaining_Time',
        'Faction1Control','Faction2Control',
        MapData = {fields = {'SideAInfo','SideBInfo','EnvironInfo','MainTimer'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02={fields={'Obj'}}}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden',
                          'GiveTacticalSupply','StartTacticalStrategicGameEvent'}},
        PGGame = {fields = {'Get_Object_By_ID','Get_Object_Classification','Get_Player_Currency',
                            'Get_Player_Supply','Collect_Objects_In_Range_Of_Point',
                            'Get_Capture_Point_Owning_Team','Get_Object_Name',
                            'Get_Terrain_Region_Bits_At_Location','Get_Terrain_Region_Name',
                            'Collect_Objects_By_Type','Get_Nearest_Passable_Point',
                            'Get_Trench_Occupation','Get_Trench_Max_Occupation',
                            'Is_Object_State_String_Valid'}},
        PGServer = {fields = {'Request_Create_Structure','Set_Capture_Point_Owning_Team',
                              'Set_Object_Attribute','Remove_Object_State','Add_Object_State',
                              'Set_Owner_Player','Order_Company_Garrison_Trench',
                              'Order_Company_With_Target_Position','Send_AI_Function_Call',
                              'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}},
        V2Engine = {fields = {'Get_Native_Recreate_Suppressed','Check_Structure_Placement',
                              'Clear_Work_Veto_Circles','Add_Work_Veto_Circle',
                              'Remove_Structure','Set_Object_Health'}}}
}
files['tools/lua/return/V2_ApproachOrders.lua'] = {
    read_globals = {'require'},
    globals = {InstanceInfo={fields={GetBaseInstance={read_only=true}, GetTxtTagInstance={read_only=true}}}}
}
files['tools/lua/return/V2_FirstField.lua'] = {
    globals = {'GamePhaseStarted_Handler','SetObjectiveText','CTrenchPauseTimer','FillTrenchDataByInstance','SpawnPlayerAssetsCount'},
    read_globals = {'print','require',
        'Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name','Is_Player_Human',PG = {fields = {'IsLoad'}},
        MapData = {fields = {SideAInfo={fields={'PlayerRef'}},SideBInfo={fields={'PlayerRef'}},
            InstanceName={read_only=false}, UsePLayerTenchData={read_only=false},
            TrenchDataNorth={read_only=false}, TrenchDataSouth={read_only=false},
            TrenchDataNorthPlayer={read_only=false}, TrenchDataSouthPlayer={read_only=false}}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}},
        PGGame = {fields = {'Is_Object_Valid','Get_Object_ID','Get_Player_Faction','Get_Object_By_Name',
                            'Is_Object_In_State','Get_Object_Owner_Player','Get_Object_X','Get_Object_Y',
                            'Get_Object_Facing','Get_Object_Type_Name','Create_ObjectSet','ObjectSet_Values',
                            'Collect_Objects_By_Classification'}},
        V2Engine = {fields = {'Log','KV_Get','KV_Set','KV_Del','On_Before_Cache_Tactical','Get_Object_Health',
                              'Get_Trench_Links','Get_Trench_Occupied'}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Commission.lua'] = {
    globals = {'Main','V2_StockMain','V2_Initialize','V2_Signal','V2_LoadRuntime',
               'V2_State','V2_Busy','V2_Construction'},
    read_globals = {'Register_Global_Signal','Unregister_Global_Signal', PG = {fields = {'IsLoad'}},
                    PGGame = {fields = {'Get_Campaign_Game_Round','Get_Instance_Name'}},
                    PGServer = {fields = {'Add_Strategic_Region_Effect','Remove_Strategic_Region_Effect'}}}
}
files['tools/lua/return/V2_Return.lua'] = {
    globals = {'Main','V2_ReturnStock','V2_ReturnArm','V2_ReturnPending','V2_ReturnFrame',
               'V2_ReturnOnce','V2_ReturnReconcile','V2_ReturnState','V2_ReturnRoute'},
    read_globals = {'print','require','PG_Import','Register_Global_Signal',
                    PG = {fields = {'IsLoad'}}, PGGame = {fields = {'Get_Instance_Name'}},
                    V2Engine = {fields = {'Log','Get_Info','KV_Get','KV_Set','KV_Del',
                                          'Is_Tactical_Return','Consume_Tactical_Return'}}}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Campaign.lua'] = {
    globals = {'Main','V2_StockMain','V2_Initialize','V2_Signal','V2_LoadRuntime',
               'V2_State','V2_Runtime','V2_Busy','V2_ShowReceipt','V2_DismissReceipt'},
    read_globals = {'Register_Global_Signal','Unregister_Global_Signal',
                    PG = {fields = {'IsLoad'}},
                    PGGame = {fields = {'Get_Campaign_Game_Round','Get_Instance_Name'}},
                    Misc = {fields = {'DialogBox_Display_Popup'}},
                    TGWStrategicEventManager = {fields = {CampaignInstances = {fields = {
                        'CAMPAIGN_STRATEGIC_ALLIES_01', V2_MEMORY_1916 = {read_only = false}
                    }}}}}
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Front.lua'] = {
    globals = {'SetObjectiveText'},
    read_globals = {'Get_Instance_Name', MapData = {fields = {'CurrentModeStringCheck'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Battle_Count',
                              'Get_Current_Front_Age'}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Add_Text','ListBoxText_Set_Hidden'}}}
}
-- The campaign handover can observe the garrison but never order it.
files['mod/Data/luaversions/current/lua/MapScripts/V2_Handover.lua'] = {
    globals = {'SetObjectiveText', 'GamePhaseStarted_Handler', 'MainObjectiveTimerComplete',
               'ServerTacticalStrategicScriptEvent_Handler', 'V2_HandoverTick'},
    read_globals = {
        'Get_Is_Campaign', 'Get_Is_Human_Attacker', 'Get_Instance_Name', 'Is_Player_Human',
        'Create_Timer', 'Start_Timer', 'Stop_Timer', 'Is_Timer_Active', PG = {fields = {'IsLoad'}},
        MapData = {fields = {'CurrentModeStringCheck', SideAInfo = {fields = {'PlayerRef', 'TeamRef', 'CTrenchObjRef',
            'FactionRef'}}, SideBInfo = {fields = {'PlayerRef', 'TeamRef', 'FactionRef'}}}},
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective, Bonus_02 = objective, MainObjective = objective}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region', 'Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}},
        Misc = {fields = {'ListBoxText_Set_Text', 'ListBoxText_Add_Text', 'ListBoxText_Set_Hidden'}},
        PGGame = {fields = {'Get_Object_By_Name', 'Get_Object_By_ID', 'Is_Object_Valid', 'Get_Object_ID',
            'Get_Object_Name', 'Get_Capture_Point_Owning_Team', 'Get_Object_Owner_Player', 'Get_Company_Health',
            'Is_Object_In_State', 'Get_Trench_Occupation', 'Get_Trench_Occupied_By_Company',
            'Get_Companies_Occupying_Trench', 'Create_ObjectSet', 'ObjectSet_Values'}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_Joints.lua'] = {
    read_globals = {PGGame = {fields = {'Get_Object_By_ID', 'Get_Object_Type_Name', 'Get_Object_ID',
        'Is_Object_Valid', 'Create_ObjectSet', 'ObjectSet_Values', 'Collect_Trench_Objects_Connected_To_Point'}}}
}
-- Private TEST entries, never gameplay privileges in mod/.
local test_map = {fields = {'CurrentModeStringCheck', 'SideAInfo', 'SideBInfo'}}
files['tools/lua/V2_TESTToken.lua'] = {
    globals = {'Main', 'V2_TESTOriginalMain', 'V2_TESTField', 'V2_TESTResult', 'V2_TESTRecord', 'V2_TESTCheckSave', 'V2_TESTSave'},
    read_globals = {'require', 'print', PG = {fields = {'IsLoad'}},
        V2Engine = {fields = {'Log','Ping','Get_Info','KV_Get','KV_Set','KV_Clear'}}}
}
files['tools/lua/V2_TESTCentral.lua'] = {read_globals = {'PG_Import'}}
files['tools/lua/V2_TESTPurchase.lua'] = {read_globals = {PGServer = {fields = {'Request_Create_Structure'}}}}
files['tools/lua/V2_TESTWatch.lua'] = {read_globals = {'PG_Import'}}
files['tools/lua/V2_TESTReturn.lua'] = {
    globals = {'Main', 'V2_TESTOriginalMain', 'V2_TESTReceive', 'V2_TESTReadReturn', 'V2_TESTSave',
               'V2_TESTBegin', 'V2_TESTDispatch', 'V2_TESTArm', 'V2_TESTWaiting', 'V2_TESTFrame', 'V2_TESTAfterLoad'},
    read_globals = {'require', 'PG_Import', PG = {fields = {'IsLoad'}},
        V2Engine = {fields = {'Log','Get_Info','KV_Get','KV_Set','KV_Clear','Is_Tactical_Return',
                              'Consume_Tactical_Return'}}}
}
files['tools/lua/V2_TESTAdvance.lua'] = {
    globals = {'Main', 'V2_TESTRequest'},
    read_globals = {'require','V2_TESTBegin', V2Engine = {fields = {'Set_Native_Recreate'}}}
}
files['tools/lua/V2_TESTSweep.lua'] = {
    read_globals = {MapData = {fields = {'Override_Victory','Override_Victory_Value', SideAInfo = {fields={'CPoints'}}, SideBInfo = {fields={'CPoints'}}}}}
}
files['tools/lua/V2_TESTLinks.lua'] = {
    read_globals = {V2Engine = {fields = {'Log','Get_Trench_Links'}}}
}
files['tools/lua/V2_TESTWound.lua'] = {
    read_globals = {V2Engine = {fields = {'Log','Get_Object_Health','Get_Trench_Occupied','Set_Object_Health'}}}
}
files['tools/lua/V2_TESTDeploy.lua'] = {
    globals = {'GamePhaseStarted_Handler','CTrenchPauseTimer'}
}
files['tools/lua/V2_TESTParapet.lua'] = {
    globals = {'GamePhaseStarted_Handler','ServerTacticalStrategicScriptEvent_Handler'},
    read_globals = {'require', Misc = {fields = {'StartTacticalStrategicGameEvent'}},
        PGGame = {fields = {'Get_Player_Currency'}}}
}
local breach_side = {fields = {'PlayerRef','FactionRef'}}
files['tools/lua/V2_TESTBreach.lua'] = {
    globals = {'FillTrenchDataByInstance','SetObjectiveText','CTrenchPauseTimer',
        'GamePhaseStarted_Handler','ServerTacticalStrategicScriptEvent_Handler'},
    read_globals = {'require','Get_Instance_Name','Get_Is_Campaign','Is_Player_Human',PG = {fields = {'IsLoad'}},
        MapData = {fields = {'UsePLayerTenchData','CurrentModeStringCheck',SideAInfo=breach_side,SideBInfo=breach_side}},
        PGGame = {fields = {'Is_Object_Valid','Get_Object_ID','Get_Player_Faction','Get_Player_Currency','Get_Player_Supply'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}}, V2Engine = {fields = {'Log'}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden'}}}
}
files['tools/lua/V2_TESTPivot.lua'] = {
    read_globals = {'require',PGServer = {fields = {'Request_Create_Structure'}},Misc = {fields = {'GiveTacticalSupply'}},
        PGGame = {fields = {'Get_Object_By_ID','Get_Object_ID','Is_Object_Valid','Is_Object_In_State'}},
        V2Engine = {fields = {'Remove_Structure','Get_Trench_Occupied'}}}
}
files['tools/lua/V2_TESTRampart.lua'] = {
    read_globals = {'require',V2Engine = {fields = {'Get_Trench_Occupied','Get_Object_Health'}},
        PGGame = {fields = {'Get_Object_By_ID','Get_Object_ID','Is_Object_Valid','Get_Object_Type_Name',
            'Get_Object_X','Get_Object_Y','Get_Object_Classification','Create_ObjectSet','Collect_Player_Objects','ObjectSet_Values'}}}
}
files['tools/lua/V2_TESTVolley.lua'] = {
    read_globals = {'require','Register_Global_Signal',V2Engine = {fields = {'Get_Trench_Occupied'}},
        PGServer = {fields = {'Is_Target_Within_Company_Firing_Range'}},
        PGGame = {fields = {'Get_Object_By_ID','Get_Object_ID','Is_Object_Valid','Get_Object_Type_Name',
            'Get_Object_Classification','Get_Object_Owner_Player','Get_Object_X','Get_Object_Y','Get_Object_Facing',
            'Get_Player_Supply','Create_ObjectSet','ObjectSet_Values','Get_Company_From_Object',
            'Get_Trench_Occupied_By_Company','Get_Companies_Occupying_Trench'}}}
}
files['tools/lua/V2_TESTOccupation.lua'] = {
    globals = {'CTrenchPauseTimer','GamePhaseStarted_Handler','ServerTacticalStrategicScriptEvent_Handler'},
    read_globals = {'require','Register_Global_Signal','Is_Player_Human',
        PGGame = {fields = {'Get_Object_By_ID','Get_Object_ID','Is_Object_Valid','Get_Object_Type_Name',
            'Get_Object_Classification','Get_Object_Owner_Player','Get_Object_X','Get_Object_Y','Get_Object_Facing',
            'Get_Player_Supply','Get_Player_Currency','Get_Player_Faction','Is_Object_In_State',
            'Create_ObjectSet','Collect_Objects_In_Range_Of_Point','ObjectSet_Values',
            'Get_Trench_Occupied_By_Company','Get_Companies_Occupying_Trench'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden','StartTacticalStrategicGameEvent'}}}
}
files['tools/lua/V2_TESTDrill.lua'] = {
    globals = {'CTrenchPauseTimer'},
    read_globals = {'Get_Is_Campaign','Get_Is_Human_Attacker','Is_Player_Human','Get_Instance_Name',
        PG = {fields = {'IsLoad'}}, MapData = {fields = {'CurrentModeStringCheck',
            SideAInfo = {fields = {'PlayerRef'}}, SideBInfo = {fields = {'PlayerRef'}}}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age','Get_Current_Front_Battle_Count'}},
        PGGame = {fields = {'Get_Player_Supply','Get_Player_Currency'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}
files['tools/lua/V2_TESTEntrench.lua'] = {
    read_globals = {'require', PGGame = {fields = {'Get_Player_Currency','Get_Player_Faction'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text','GiveTacticalSupply'}}}
}
files['tools/lua/V2_TESTBeach.lua'] = {
    read_globals = {'Get_Is_Campaign','Get_Is_Human_Attacker','Is_Player_Human','Get_Instance_Name',
        PG = {fields = {'IsLoad'}}, MapData = {fields = {SideAInfo={fields={'PlayerRef'}},SideBInfo={fields={'PlayerRef'}}}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age','Get_Current_Front_Battle_Count'}},
        PGGame = {fields = {'Get_Player_Supply','Get_Player_Faction'}}}
}
files['tools/lua/V2_TESTLanding.lua'] = {
    globals = {'FillTrenchDataByInstance'},
    read_globals = {'require',PGGame = {fields = {'Is_Object_Valid','Get_Object_ID'}},
        V2Engine = {fields = {'Log','KV_Get','KV_Del','Check_Structure_Placement'}}}
}
files['tools/lua/V2_TESTLine.lua'] = {
    read_globals = {'require','Get_Timer_Remaining_Time', MapData = {fields = {'MainTimer'}},
        PGServer = {fields = {'Request_Create_Structure'}},
        PGGame = {fields = {'Is_Object_Valid','Get_Object_ID','Get_Object_By_Name'}}}
}
files['tools/lua/V2_TESTPlace.lua'] = {
    globals = {'FillTrenchDataByInstance','SetObjectiveText'},
    read_globals = {'require',PGServer = {fields = {'Request_Create_Structure'}},
        PGGame = {fields = {'Is_Object_Valid','Get_Object_ID'}},
        V2Engine = {fields = {'Log','KV_Get','KV_Del','Get_Object_Health','Get_Trench_Occupied'}}}
}
files['tools/lua/V2_TESTRevisit.lua'] = {
    globals = {'Main', 'V2_TESTOriginalMain', 'V2_TESTRevisit'},
    read_globals = {'require', PG = {fields = {'IsLoad'}},
        V2Engine = {fields = {'Log','KV_Get','KV_Set','KV_Clear','Is_Tactical_Return',
                              'Consume_Tactical_Return','Set_Native_Recreate'}}}
}
files['tools/lua/V2_TESTEmpty.lua'] = {
    globals = {'FillTrenchDataByInstance', 'SetObjectiveText'},
    read_globals = {'Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name',
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}},
        V2Engine = {fields = {'Log','KV_Get','KV_Set'}}}
}
files['tools/lua/V2_TESTPaint.lua'] = {
    read_globals = {V2Engine = {fields = {'KV_Get','KV_Set'}}}
}
files['tools/lua/V2_TESTCarry.lua'] = {
    read_globals = {'require','Get_Instance_Name',
        V2Engine = {fields = {'Log','KV_Get','KV_Set','KV_Del','On_Before_Cache_Tactical',
                              'Get_Object_Health','Get_Trench_Occupied'}}}
}
files['tools/lua/V2_TESTMarch.lua'] = {
    read_globals = {'require', PG = {fields = {'IsLoad'}}, MapData = test_map,
        'Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name','Is_Player_Human',
        V2Engine = {fields = {'Log'}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}}}
}
local hg_test_side = {fields = {'PlayerRef','TeamRef','FactionRef'}}
files['tools/lua/V2_TESTHeavyReturn.lua'] = {
    read_globals = {'require', 'Get_Is_Campaign', 'Create_Timer', 'Start_Timer', 'Stop_Timer',
        PG = {fields = {'IsLoad'}}}
}
files['tools/lua/V2_TESTImpacts.lua'] = {
    globals = {'GamePhaseStarted_Handler'},
    read_globals = {'require', PG = {fields = {'IsLoad'}}, V2Engine = {fields = {'Log'}},
        'Get_Is_Campaign','Get_Instance_Name','Create_Timer','Start_Timer','Stop_Timer',
        PGGame = {fields = {'Create_ObjectSet','Collect_Objects_By_Classification','ObjectSet_Values',
            'Is_Object_Valid','Get_Object_ID','Get_Object_Type_Name','Get_Object_X','Get_Object_Y'}}}
}
files['tools/lua/V2_TESTScarsLook.lua'] = {
    globals = {'GamePhaseStarted_Handler'},
    read_globals = {'require',
        MapData = {fields = {SideAInfo = hg_test_side, SideBInfo = hg_test_side}},
        'Get_Is_Campaign','Get_Instance_Name','Get_Object_X','Get_Object_Y',
        'Register_Global_Signal','Create_Timer','Start_Timer','Stop_Timer','Is_Timer_Active',
        V2Engine = {fields = {'Log','On_Before_Cache_Tactical'}},
        PGGame = {fields = {'Get_Object_Type_Name'}},
        PGServer = {fields = {'Console_Log','Create_Object'}}}
}
files['tools/lua/V2_TESTBellicourtGrid.lua'] = {
    globals = {'GamePhaseStarted_Handler','ServerTacticalStrategicScriptEvent_Handler'},
    read_globals = {'require',
        MapData = {fields = {SideAInfo = hg_test_side, SideBInfo = hg_test_side}},
        'Get_Is_Campaign','Get_Instance_Name','Is_Player_Human','Get_Object_By_Name','Is_Object_Valid',
        'Get_Object_ID','Get_Object_Name','Get_Capture_Point_Owning_Team',
        'Get_Object_X','Get_Object_Y','Register_Global_Signal',
        'Create_Timer','Start_Timer','Stop_Timer','Is_Timer_Active',
        V2Engine = {fields = {'Log','Clear_Work_Veto_Circles','Add_Work_Veto_Circle',
                              'Check_Structure_Placement','On_Before_Cache_Tactical'}},
        PGGame = {fields = {'Get_Terrain_Region_Name','Get_Terrain_Region_Bits_At_Location',
                            'Get_Player_Currency','Get_Object_Type_Name','Is_Object_In_State',
                            'Get_Object_Owner_Player','Create_ObjectSet',
                            'Collect_Objects_By_Classification','ObjectSet_Values'}},
        PGServer = {fields = {'Add_Object_State','Remove_Object_State'}}}
}
files['tools/lua/V2_TESTHeldGround.lua'] = {
    globals = {'GamePhaseStarted_Handler','MainObjectiveTimerComplete','SetObjectiveText'},
    read_globals = {'require', PG = {fields = {'IsLoad'}},
        MapData = {fields = {'CurrentModeStringCheck', SideAInfo = hg_test_side, SideBInfo = hg_test_side}},
        Phase01_ObjectiveObjects = {fields = {MainObjective = {fields = {main_timer_count = {read_only = false}}}}},
        'Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name','Is_Player_Human',
        'Create_Timer','Start_Timer','Stop_Timer',
        V2Engine = {fields = {'Log', 'KV_Get', 'Check_Structure_Placement'}},
        PGGame = {fields = {'Get_Object_By_Name','Get_Capture_Point_Owning_Team',
            'Is_Object_Valid','Get_Object_ID','Get_Object_Type_Name','Get_Object_Owner_Player',
            'Get_Player_Faction','Get_Object_X','Get_Object_Y',
            'Get_Terrain_Region_Bits_At_Location','Get_Terrain_Region_Name',
            'Get_Trench_Max_Occupation','Get_Trench_Occupation'}},
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region',
            'Set_Capture_Point_Owning_Team','Request_Create_Structure'}}}
}
files['tools/lua/V2_TESTFinish.lua'] = {
    globals = {'GamePhaseStarted_Handler'},
    read_globals = {PG = {fields = {'IsLoad'}}, MapData = test_map,
        Phase01_ObjectiveObjects = {fields = {MainObjective = {fields = {main_timer_count = {read_only = false}}}}},
        'Get_Is_Campaign','Get_Is_Human_Attacker','Get_Instance_Name',
        'Is_Player_Human','Client_Set_Victory_Scale','Force_Team_Win','Force_Team_Loss',
        PGServer = {fields = {'Get_Current_Defender_Strategic_Region','Get_Current_Front_Age',
                              'Get_Current_Front_Battle_Count'}}}
}

files['tools/lua/V2_TESTVictory.lua'] = {
    read_globals = {'ServerTacticalStrategicScriptEvent_Handler',
        MapData = {fields = {'Override_Victory','Override_Victory_Value'}},
        Phase01_ObjectiveObjects = {fields = {MainObjective = {fields = {'main_timer_count'}}}}}
}
files['tools/lua/V2_TESTOffer.lua'] = {
    read_globals = {'Create_Timer','Start_Timer','AIEventTest',
        Phase01_ObjectiveObjects = {fields = {MainObjective = {fields = {'main_timer_count'}}}}}
}

files['tools/lua/V2_TESTCommand.lua'] = {
    read_globals = {'Get_Object_By_Name','Is_Object_Valid','Get_Object_Name','Get_Object_ID',
        'Get_Capture_Point_Owning_Team', PGServer = {fields = {'Kill_Object'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}

-- Isolate read-only TEST state getters from the shipping and result-request sandboxes.
files['tools/lua/V2_TESTState.lua'] = {
    globals = {'SetObjectiveText'},
    read_globals = {MapData = test_map, Phase01_ObjectiveObjects = {fields = {MainObjective = objective}},
        PGGame = {fields = {'Get_Campaign_Game_Round','Get_Campaign_Date_Year',
                            'Get_Campaign_Date_Month','Get_Player_Supply'}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}

-- Read-only, disjoint AI scopes. Only their shared TEST adapter can wrap initialization.
files['tools/lua/V2_TESTStrategic.lua'] = {
    globals = {'V2_EntryRead'},
    read_globals = {'require','InitializeAI', PGGame = {fields = {'Get_First_Player_Of_Faction'}},
        TGWStrategicAI = {fields = {'AIPlayer','CampaignNumber','StartingTurn','GameRound',
                                    'TutorialActive','Precipitation'}}}
}
files['tools/lua/V2_TESTWinterFog.lua'] = {
    globals = {'V2_TEST_SelectWinterWeather'},
    read_globals = {'require', math = {fields = {'random'}}, TGWStrategicAI = {fields = {
        'WEATHER_CHANCE_WINTER_FOG',
        SelectWeatherType = {read_only = false}
    }}}
}
files['tools/lua/V2_TESTTactical.lua'] = {
    globals = {'V2_EntryRead'},
    read_globals = {'require','InitializeAI', PGGame = {fields = {'Get_Is_Campaign','Get_Is_Human_Attacker'}},
        EventManager = {fields = {'GameplayData'}},
        AIData = {fields = {'AIPlayer','HumanPlayer','GameplayStarted','GamePhase','AllMyArtillery','TutorialActive'}}}
}
files['tools/lua/V2_TESTApproach.lua'] = {
    read_globals = {'require','InitializeAI', PG = {fields = {'IsLoad'}}, PGAI = {fields = {'Get_Local_Player'}},
        PGGame = {fields = {'Get_Is_Campaign'}}, PGServer = {fields = {'Console_Log'}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden'}},
        DefenseManager = {fields = {'SpawnDefenders','AllocateTrenches'}}, AIData = {fields = {'GamePhase'}}}
}
files['tools/lua/V2_TESTEntry.lua'] = {
    globals = {'InitializeAI','V2_EntryStock','V2_EntryCheck','V2_EntryFrame','V2_EntryFrames','V2_EntryAfter',
               'V2_EntryStop','V2_EntryArm','V2_EntryShow','V2_EntrySpent'},
    read_globals = {'V2_EntryRead','PG_Import', PG = {fields = {'IsLoad'}}, PGAI = {fields = {'Get_Local_Player'}},
        PGGame = {fields = {'Is_Object_Valid','Is_Player_Human','Get_Player_Faction'}}}
}

files['tools/lua/V2_TESTCompanies.lua'] = {
    read_globals = {PGGame = {fields = {'Create_ObjectSet','ObjectSet_Values',
        'Collect_Objects_By_Classification','Is_Object_Valid','Get_Object_Owner_Player'}}}
}

files['tools/lua/V2_TESTArrival.lua'] = {
    read_globals = {MapData = {fields = {SideBInfo = {fields = {'PlayerRef','FactionRef'}}}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}}}
}

files['tools/lua/V2_TESTRoute.lua'] = {
    globals = {'SetObjectiveText','GamePhaseStarted_Handler','CTrenchPauseTimer'},
    read_globals = {'Get_Instance_Name','Is_Player_Human','Get_Is_Campaign',
        MapData = {fields = {'CurrentModeStringCheck', SideAInfo = {fields = {'PlayerRef','FactionRef'}}}},
        PG = {fields = {'IsLoad'}}, Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden','SearchAllPlayerList'}},
        PGGame = {fields = {'Get_Object_X','Get_Object_Y','Get_Object_By_ID','Get_Object_ID',
            'Is_Object_Valid','Get_Object_Type_Name','Get_Object_Owner_Player','Get_Company_Health'}}}
}

files['tools/lua/V2_TESTWallet.lua'] = {
    globals = {'FillTrenchDataByInstance', 'SetObjectiveText', 'GamePhaseStarted_Handler'},
    read_globals = {'Get_Instance_Name', 'Is_Player_Human', 'Get_Player_Currency', 'Get_Is_Campaign', MapData = test_map,
        PGGame = {fields = {'Get_Object_Attribute_Value', 'Get_Player_Population'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective, Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text','ListBoxText_Set_Hidden'}}}
}

files['tools/lua/V2_TESTSurvey.lua'] = {
    globals = {'FillTrenchDataByInstance','SetObjectiveText','GamePhaseStarted_Handler','CTrenchPauseTimer'},
    read_globals = {'require','Get_Is_Campaign', MapData = {fields = {'CurrentModeStringCheck'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective, MainObjective = objective}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}

files['tools/lua/V2_TESTClaims.lua'] = {
    read_globals = {PGGame = {fields = {'Get_Terrain_Region_Bits_At_Location', 'Get_Terrain_Region_Name'}}}
}
files['tools/lua/V2_TESTBounds.lua'] = {
    read_globals = {PGGame = {fields = {'Get_Map_Playable_Boundary_Coordinates'}}}
}

files['tools/lua/V2_TESTDefault.lua'] = {
    read_globals = {PGServer = {fields = {'Switch_Instance'}}}
}
files['tools/lua/V2_TESTSwitch.lua'] = {
    globals = {'Main', 'SetObjectiveText'},
    read_globals = {'Get_Is_Campaign', 'Get_Instance_Name', PG = {fields = {'IsLoad'}},
        PGServer = {fields = {'Switch_Instance', 'Get_Current_Defender_Strategic_Region', 'Console_Log',
            'Server_Register_Bark_Started_Event', 'Server_Unregister_Cinematic_Event'}},
        ClientGUIUtils = {fields = {'Client_Start_Bark'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_02 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}
files['tools/lua/V2_TESTSalvage.lua'] = {
    globals = {'MainObjectiveTimerComplete'},
    read_globals = {'require', MapData = {fields = {'Override_Victory', 'Override_Victory_Value'}},
        PGServer = {fields = {'Set_Owner_Player', 'Console_Log'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}

files['tools/lua/V2_TESTOffset.lua'] = {
    globals = {'MainObjectiveTimerComplete', 'SetObjectiveText'},
    read_globals = {'require', MapData = {fields = {'Override_Victory', 'Override_Victory_Value'}},
        PGServer = {fields = {'Set_Object_Y', 'Console_Log'}},
        Phase01_ObjectiveObjects = {fields = {Bonus_01 = objective,
            MainObjective = {fields = {'main_timer_count'}}}},
        Misc = {fields = {'ListBoxText_Set_Text'}}}
}

local test_player = {fields = {'PlayerRef'}}
files['tools/lua/V2_TESTWork.lua'] = {
    read_globals = {MapData = {fields = {SideAInfo = test_player, SideBInfo = test_player}},
        PGGame = {fields = {'Create_ObjectSet', 'ObjectSet_Values', 'Collect_Objects_In_Range_Of_Point',
            'Get_Object_By_Name', 'Collect_Objects_By_Classification',
            'Is_Object_Valid', 'Get_Object_ID', 'Get_Object_Type_Name', 'Get_Object_Classification',
            'Get_Object_X', 'Get_Object_Y', 'Get_Object_Facing', 'Is_Object_In_State',
            'Get_Object_Owner_Player', 'Get_Player_Faction', 'Get_Trench_Occupation', 'Get_Trench_Max_Occupation'}}}
}

files['tools/lua/V2_TESTGround.lua'] = {
    globals = {'FillTrenchDataByInstance'},
    read_globals = {'Get_Instance_Name', MapData = {fields = {
        InstanceName = {read_only = false}, UsePLayerTenchData = {read_only = false},
        TrenchDataNorth = {read_only = false}, TrenchDataSouth = {read_only = false},
        TrenchDataNorthPlayer = {read_only = false}, TrenchDataSouthPlayer = {read_only = false}
    }}}
}

-- Game-loaded probes are NOT host harnesses, even when stored under tools/.
files['tools/maps/historical/bellicourt/V2_Bellicourt_Probe.lua'] = {
    globals = {'Main'}, read_globals = {'PG_Import', 'print', PG = {fields = {'IsLoad'}}}
}
files['tools/maps/studio/check_start.lua'] = {
    globals = {'Main_NoLoad', 'Start', 'GamePhaseStarted_Handler', 'DelayedAskAboutPlayerSkirmishTemplate',
               'ServerTacticalStrategicScriptEvent_Handler'},
    read_globals = {'print', 'Get_Player_Currency', 'Get_Object_By_Name', 'Is_Object_Valid', 'Get_Object_Name',
                    'Get_Object_X', 'Get_Object_Y', 'Get_Terrain_Region_Bits_At_Location',
                    'Get_Capture_Point_Owning_Team', PG = {fields = {'IsLoad'}},
                    MapData = {fields = {'SideAInfo', 'SideBInfo'}}}
}
local field = {
    globals = {'InstanceInfo', 'FillTrenchDataByInstance'},
    read_globals = {'require', 'Get_Is_Campaign', 'Get_Instance_Name', 'Get_Object_By_Name', 'Is_Object_Valid',
                    'Get_Object_ID', 'Get_Object_Name', 'Get_Capture_Point_Owning_Team',
                    'Faction1Control', 'Faction2Control', MapData = {fields = {
                        'SideAInfo', 'SideBInfo', InstanceName = {read_only = false},
                        TrenchDataNorth = {read_only = false}, TrenchDataSouth = {read_only = false},
                        TrenchDataNorthPlayer = {read_only = false}, TrenchDataSouthPlayer = {read_only = false},
                        UsePLayerTenchData = {read_only = false}
                    }}}
}
files['tools/maps/studio/V2_BELLICOURT_00.lua'] = field
files['tools/lua/local_field.lua'] = field
files['tools/lua/retired/V2_Relief.lua'] = {read_globals = {'Get_Timer_Remaining_Time'}}

-- Only named offline harnesses get host Lua. Extras are check.py VM inputs,
-- the observer's output, and the two LuaJIT fields the replay actually reads.
for _, path in ipairs({
    'maps/historical/bellicourt/test_probe', 'maps/historical/bellicourt_start/delivery', 'maps/historical/bellicourt_start/fixture', 'lint/selene-std',
    'lua/crises', 'lua/field_refs', 'lua/finish', 'lua/fort', 'lua/front', 'lua/front_memory', 'lua/ground',
    'lua/handover', 'lua/harness', 'lua/layouts', 'lua/lobby', 'lua/june', 'lua/march', 'lua/offset', 'lua/orders', 'lua/pilot', 'lua/preparation', 'lua/salvage', 'lua/starts', 'lua/test_state',
    'lua/block', 'lua/bounds', 'lua/survey', 'lua/test_ai_cheats', 'lua/test_battlecmd_attack', 'lua/test_battlecmd_defence', 'lua/test_battlecmd_entry', 'lua/test_battlecmd_shell', 'lua/test_battlecmd_support', 'lua/test_breach', 'lua/test_drill', 'lua/test_enemy_commander', 'lua/test_enemy_commander_prebattle', 'lua/test_enemy_commander_stage2', 'lua/test_enemy_commander_strategic', 'lua/test_general_personas', 'lua/test_trench_siting', 'lua/test_unit_traits', 'lua/test_ott_unit_traits', 'lua/test_winter_fog', 'lua/test_held_ground', 'lua/test_held_ground_runtime', 'lua/test_held_ground_kit', 'lua/test_bellicourt_grid_kit', 'lua/test_scars_look_kit', 'lua/test_scars', 'lua/test_scars_runtime', 'lua/test_impacts', 'lua/test_heavy_return', 'lua/test_mod_settings', 'lua/test_dll_mods', 'lua/test_star_recovery', 'lua/test_upkeep', 'lua/test_token', 'lua/test_switch', 'lua/test_entry', 'lua/test_route', 'lua/test_wallet', 'lua/test_verdun', 'lua/work'
}) do
    files['tools/' .. path .. '.lua'] = {std = 'lua51'}
end
local function replay(name, inputs, outputs)
    files['tools/lua/' .. name .. '.lua'] = {std = 'lua51', read_globals = inputs, globals = outputs}
end
replay('bridge', {'V2_SCRIPTS', 'FIELD_BANDS', 'CROSSING_TEMPLATES', 'SOLO_FIELD', 'FIELD_COORDS', 'FIELD_STEM'})
replay('champagne', {'D4_MODE'})
replay('crossings', {'FIELD_STEM', 'CROSSING_COUNT', 'FIELD_COORDS', 'V2_SCRIPTS', 'CROSSING_TEMPLATES',
                     'REHEARSE_DUTY', 'SOLO_FIELD', 'OBSERVE_START'})
replay('discovery', {'CROSSING_TEMPLATES', 'FIELD_STEM', 'FIELD_COORDS', 'SOLO_FIELD'})
replay('observe_start', {'OBSERVER_ANCHORS'}, {'OBSERVER_RUNS'})
replay('purchases', {'FIELD_COORDS', 'CROSSING_COUNT'})
replay('relief', {bit = {fields = {'band'}}})
replay('replay', {'V2_SCRIPTS', 'SOLO_FIELD', 'PAIRED_TRACES', jit = {fields = {'version'}}})
replay('switch_fields', {'FIELD_STEM', 'V2_SCRIPTS'})
replay('wood_duty', {'FIELD_STEM', 'V2_SCRIPTS'})

files['tools/lua/V2_TEST_June.lua'] = {
    globals = {'V2_TEST_OriginalRoute','V2_ReturnRoute'}, read_globals = {'require'}
}
files['tools/lua/V2_TEST_June_Frame.lua'] = {
    read_globals = {'require', V2Engine = {fields = {'Clear_Native_Recreate_Rules','Set_Native_Recreate_Rule'}}}
}
files['mod/Data/luaversions/current/lua/AI/V2_BestAI_Tactical.lua'] = {
    globals = {
        'LoadGameplayData', 'V2_BestAI_State', 'V2_BestAI_Rollback', 'V2_BestAI_NoOpSupplement',
        'V2_BestAI_LoadGameplayData', 'V2_BestAI_PurchaseTrenches', 'V2_BestAI_OffenseInit',
        'V2_BestAI_OffenseDirector', 'V2_BestAI_ScoutCheck', 'V2_BestAI_ReinforcementsAvailable',
        'V2_BestAI_OffenseAttack', 'V2_BestAI_CoordinateAttackers',
        'V2_BestAI_AllocateDefenses', 'V2_BestAI_AllocateTrenches', 'V2_BestAI_ObjectDamaged',
        'V2_BestAI_LaunchAirMission', 'V2_BestAI_RequestArtillery', 'V2_BestAI_SortArtilleryTargets',
        'V2_BestAI_CheckForDanger', 'V2_BestAI_ControlAreaIdleEnter',
        'V2_BestAI_DefenseTick',
        'V2_BestAI_DefenseInit', 'V2_BestAI_SpawnDefenders', 'V2_BestAI_AttachWitness',
        'V2_BestAI_AttachTrenchSiting', 'V2_BestAI_StoreRoot', 'V2_ModSetting_Tac',
        'V2_SetHeldGroundContext', 'V2_BestAI_GetHeldGroundContext', 'V2_RegisterUnitTraits',
        'V2_RegisterUnitTraitsHook'
    },
    read_globals = {
        'require', 'InitializeAI', 'ModCompanyData',
        AIData = {fields = {
            'AIPlayer', 'GamePhase', 'IsNotHistorical', 'TutorialActive',
            OffensiveMode = {read_only = false},
            MaxActiveTanks = {read_only = false},
            DefensePulse = {read_only = false},
        }},
        PreBattleManager = {fields = {PurchaseTrenches = {read_only = false}, Supplement = {read_only = false}}},
        OffenseManager = {fields = {
            Init = {read_only = false}, Director = {read_only = false},
            ScoutCheck = {read_only = false}, ReinforcementsAvailable = {read_only = false},
            Attack = {read_only = false}, CoordinateAttackers = {read_only = false}
        }},
        DefenseManager = {fields = {
            'GamePhaseStarted', 'TrenchManager', 'UpdateTimer', 'Assets', 'GameplayData',
            Init = {read_only = false}, SpawnDefenders = {read_only = false},
            AllocateDefenses = {read_only = false}, AllocateTrenches = {read_only = false},
            DefenseTick = {read_only = false}
        }},
        CompanyBehaviors = {fields = {'SetBehaviors', 'GetEngageCombat', 'GetControlArea'}},
        AbilityManager = {fields = {
            LaunchAirMission = {read_only = false}, RequestArtillery = {read_only = false},
            SortArtilleryTargets = {read_only = false}
        }},
        Misc = {fields = {'GetObjectsInRadius', 'IsObjectValid'}},
        PGGame = {fields = {
            'Get_Is_Campaign', 'Is_Object_Valid', 'Get_Object_ID', 'Get_Object_By_ID', 'Get_Object_Owner_Player',
            'Get_Player_Faction', 'Get_Object_Type_Name', 'Get_Object_Classification', 'Get_Object_X', 'Get_Object_Y',
            'Get_Player_Currency', 'Get_Player_Population', 'Get_Object_Attribute_Value', 'Get_Company_From_Object',
            'Get_Company_Health', 'Is_Object_In_State', 'Register_Object_Signal', 'Unregister_Object_Signal',
            'Create_ObjectSet', 'ObjectSet_Values',
            'Get_Companies_Occupying_Trench', 'Get_Trench_Occupied_By_Company',
            'Create_Timer', 'Start_Timer', 'Is_Timer_Active', 'Stop_Timer'
        }},
        PGServer = {fields = {
            'Get_Current_Front_Battle_Count', 'Can_See_Position',
            'Order_Company_Garrison_Trench', 'Order_Company_Ungarrison',
            'Order_Company_With_Target_Position',
            'Can_Ability_Target_Position', 'Use_Ability_Item_With_Target_Position',
            'Is_Target_Within_Company_Firing_Range'
        }}
    }
}
files['mod/Data/luaversions/current/lua/AI/Commander/V2_BattleCmd_Entry.lua'] = {
    globals = {
        'InitializeAI', 'V2_BestAI_PurchaseTrenches', 'V2_SetHeldGroundContext', 'V2_BattleCmd_State',
        'V2_BC_Dispatch', 'V2_BC_Tick', 'V2_BC_PhaseStarted',
        'V2_BC_OnObjectCreated', 'V2_BC_OnEnemyArtyFired',
        'V2_BC_PbmInit', 'V2_BC_PbmPurchase', 'V2_BC_PbmSupplement',
        'V2_BC_DmAlloc', 'V2_BC_DmInit', 'V2_BC_DmSpawn', 'V2_BC_DmSend',
        'V2_BC_DmTrenches', 'V2_BC_DmAdjust', 'V2_BC_OmInit', 'V2_BC_OmPhase', 'V2_BC_OmCoord',
        'V2_BC_OmDir', 'V2_BC_OmCf', 'V2_BC_OmScout', 'V2_BC_OmRally',
        'V2_BC_OmRallyDone', 'V2_BC_OmAtkRallied', 'V2_BC_OmAtk', 'V2_BC_OmSendAtk',
        'V2_BC_OmManual', 'V2_BC_OmRallyUnits', 'V2_BC_OmRetDef', 'V2_BC_OmContAtk',
        'V2_BC_OmUndermine', 'V2_BC_OmRedirect', 'V2_BC_OmRetAtk',
        'V2_BC_AmInit', 'V2_BC_AmPhase', 'V2_BC_AmObjCreated', 'V2_BC_AmCB', 'V2_BC_AmBalRaised',
        'V2_BC_AmReq',
        'V2_BC_AmFire', 'V2_BC_AmAir', 'V2_BC_AmBalloon', 'V2_BC_EmInit',
        'V2_BC_EmFns', 'V2_BC_EmFn', 'V2_BC_EmDelay', 'V2_BC_EmRep', 'V2_BC_EmWDelay',
        'V2_BC_TmEnter', 'V2_BC_CbCap', 'V2_BC_CbComb', 'V2_BC_CbCombState', 'V2_BC_CbCtrl',
        'V2_BC_CbArty', 'V2_BC_CbHelp',
        'V2_BC_RpcRetDef', 'V2_BC_RpcContAtk', 'V2_BC_RpcRally', 'V2_BC_RpcSendAtk',
        'V2_BC_RpcSetEvent', 'V2_BC_RpcSetPrio', 'V2_BC_RpcDisSurr', 'V2_BC_LoadGameplayData',
        'V2_BC_TgwaiInit', 'V2_BC_TgwaiPrebattle', 'V2_BC_PgsSetCurrency', 'V2_BC_PgsQueuePrebattleArty',
        'V2_BC_PgsOrderPos', 'V2_BC_PgsOrderObj', 'V2_BC_PgsGarrison',
        'V2_BC_PgsUngarrison', 'V2_BC_PgsRetreat',
        'AIReturnToDefense', 'AIContinueAttacking', 'AIRallyUnits', 'AISendAttack',
        'AISetEventEnabled', 'AISetTargetingPriorities', 'AIDisableSurrender', 'LoadGameplayData'
    },
    read_globals = {
        'require', 'Companies',
        'OffenseManager', 'AbilityManager', 'EventManager', 'TrenchManager',
        'ModCompanyData',
        TGWAI = {fields = {'Print'}},
        PreBattleManager = {fields = {'Print'}},
        DefenseManager = {fields = {'Print'}},
        CompanyBehaviors = {fields = {'SetBehaviors'}},
        AIData = {fields = {'AIPlayer', 'HumanPlayer', 'OffensiveMode', 'GamePhase', 'MyHQTrench', 'MyControlPoints'}},
        Misc = {fields = {'StartTacticalStrategicGameEvent'}},
        PGAI = {fields = {'Get_Local_Player'}},
        PGGame = {fields = {
            'Create_ObjectSet', 'Collect_Player_Objects', 'Collect_Objects_By_Type',
            'Collect_Objects_By_Classification', 'ObjectSet_Values',
            'Is_Object_Valid', 'Is_Object_In_State', 'Is_Object_State_String_Valid',
            'Get_Object_ID', 'Get_Object_By_ID',
            'Get_Object_Classification', 'Get_Object_Type_Name', 'Get_Object_X',
            'Get_Object_Y', 'Get_Object_Facing', 'Get_Capture_Point_Owning_Team',
            'Get_Company_Health', 'Get_Company_Max_Health', 'Get_Trench_Occupied_By_Company',
            'Get_Trench_Max_Occupation', 'Get_Trench_Occupation',
            'Get_First_Player_Of_Faction', 'Get_Players', 'Get_Player_Team_ID',
            'Get_Player_Currency', 'Get_Player_Population', 'Get_Player_Max_Population',
            'Get_Player_Faction', 'Get_Object_Attribute_Value', 'Get_Is_Campaign',
            'Get_Nearest_Passable_Point', 'Create_Timer', 'Start_Timer', 'Stop_Timer',
            'Register_Global_Signal'
        }},
        PGServer = {fields = {
            'Can_See_Position', 'Order_Company_Garrison_Trench', 'Order_Company_Ungarrison',
            'Order_Company_With_Target_Position', 'Order_Company_With_Target_Object',
            'Set_Company_Formation', 'Retreat_Company', 'Can_Ability_Target_Position',
            'Use_Ability_Item_With_Target_Position', 'Create_Reinforcement',
            'Get_Company_Reinforcement_Limit'
        }}
    }
}
files['tools/lua/V2_TESTAiStage1.lua'] = {
    read_globals = {
        PGServer = {fields = {'Console_Log'}}
    }
}
files['mod/Data/luaversions/current/lua/SetupEmptyUI.lua'] = {
    globals = {'Lazy', 'Load_User_UI_File', 'SaveLoad_Init', 'Main_NoLoad', 'Main_Load', 'Main_Common', 'Main'},
    read_globals = {
        'PG_Import', 'ScriptRootPath', 'loadfile', 'print', 'require',
        PG = {fields = {'IsLoad'}}
    }
}
files['mod/Data/luaversions/current/lua/ModSettings/ModStore.lua'] = {
    read_globals = {
        'require',
        TGWV2 = {fields = {
            'Settings_Read',
            'Settings_Write',
            'DLL_State_Read',
            'DLL_List_Write',
            'Request_Restart',
            'Core_Reset_Crash_Stop',
            'Mod_Call'
        }}
    }
}
files['mod/Data/luaversions/current/lua/ModSettings/Server.lua'] = {
    globals = {'ModSettingsServer'},
    read_globals = {
        'require', 'print',
        PGGame = {fields = {
            'Register_Network_Message_Handler',
            'Client_Send_Network_Message'
        }}
    }
}
files['mod/Data/luaversions/current/lua/ModSettings/Specs/Index.lua'] = {
    read_globals = {'require'}
}
files['tools/lua/V2_AICheatsKV.lua'] = {
    read_globals = {
        V2Engine = {fields = {'KV_Get', 'KV_Set', 'Is_Tactical_Return'}}
    }
}
files['mod/Data/luaversions/current/lua/ModSettings/AICheatsBridge.lua'] = {
    read_globals = {
        'require',
        Misc = {fields = {'GetDifficulty'}},
        PGGame = {fields = {'Get_Object_Attribute_Value', 'Get_Player_Currency'}},
        PGServer = {fields = {
            'Set_Object_Attribute',
            'Create_EffectApplicationStruct',
            'Activate_Effect_Generator',
            'Deactivate_Effect_Generator',
            'Modify_Player_Currency'
        }}
    }
}
files['mod/Data/luaversions/current/lua/ModSettings/MapRelay.lua'] = {
    read_globals = {
        'require',
        PGServer = {fields = {'Send_AI_Function_Call'}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_ModSettingsStratRelay.lua'] = {
    globals = {'Main_Common'},
    read_globals = {
        'require',
        PG = {fields = {'IsLoad'}},
        VictoryData = {fields = {'AlliedPlayer', 'GermanPlayer', 'AlliedPlayerIsAI', 'GermanPlayerIsAI'}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_ModSettingsTacRelay.lua'] = {
    read_globals = {
        'require',
        MapData = {fields = {SideBInfo = {fields = {'PlayerRef'}}}}
    }
}
files['mod/Data/luaversions/current/lua/MapScripts/V2_ModSettingsPaintedRelay.lua'] = {
    read_globals = {'require'}
}
files['tools/lua/V2_ModSettingsMarchRelay.lua'] = {
    read_globals = {'require'}
}
files['tools/lua/V2_ModSettingsApproachRelay.lua'] = {
    read_globals = {'require'}
}
files['tools/lua/V2_TESTAiCheats.lua'] = {
    read_globals = {
        V2Engine = {fields = {'Log'}}
    }
}
files['mod/Data/luaversions/current/lua/UI/V2_UiCommon.lua'] = {
    read_globals = {
        'Register_GUI_Event_Signal',
        'Client_Start_SFX_Event_2D'
    }
}
files['mod/Data/luaversions/current/lua/UI/V2_ModSettingsUI.lua'] = {
    globals = {'ModSettings', 'ModSettingsPending'},
    read_globals = {
        'require', 'print',
        PGGame = {fields = {
            'Register_Network_Message_Handler',
            'Server_Send_Network_Message'
        }}
    }
}
files['mod/Data/luaversions/current/lua/UI/V2_DllModsUI.lua'] = {
    read_globals = {
        'require', 'print',
        'GUI_Construct_Dialog_Params', 'GUI_Display_Dialog_Box'
    }
}
files['mod/Data/luaversions/current/lua/UI/V2_StarRecoveryUI.lua'] = {
    read_globals = {
        'require',
        PGGame = {fields = {
            'Register_Network_Message_Handler',
            'Server_Send_Network_Message',
            'Register_Global_Signal',
            'Get_Object_Type_Name',
            'Get_Campaign_Game_Round',
            'Localize'
        }}
    }
}
files['tools/lua/V2_TESTModSettingsProbeA.lua'] = {
    globals = {'ModSettingsPending'},
    read_globals = {
        ModSettings = {fields = {'Register', 'Set'}}
    }
}
files['tools/lua/V2_TESTModSettingsProbeB.lua'] = {
    globals = {'V2_TESTProbeBStockCommon', 'Main_Common'},
    read_globals = {'require'}
}
files['mod/Data/luaversions/current/lua/AI/V2_BestAI_Strategic.lua'] = {
    globals = {
        'InitializeAI', 'V2_BestAI_StratState',
        'V2_BestAI_Strat_AttachWitness', 'V2_BestAI_Strat_StoreRoot',
        'V2_BestAI_Strat_ConductEspionage', 'V2_BestAI_Strat_OnAIClearedToStart',
        'V2_BestAI_Strat_OnAIHeatMapFinished', 'V2_StarRecovery_Sync',
        'V2_BestAI_Strat_StrategicAttackFinished', 'V2_BestAI_Strat_OnBattleReturn',
        'V2_ModSetting_Strat',
        'V2_BestAI_Strat_EndTurn', 'V2_BestAI_Strat_ConvertCurrency',
        'V2_BestAI_Strat_Purchase', 'V2_BestAI_Strat_PurchaseUnits',
        'V2_BestAI_Strat_PlanAttacks', 'V2_BestAI_Strat_ConductMovement',
        'V2_BestAI_Strat_CanMoveCorps', 'V2_BestAI_Strat_BuildStructures'
    },
    read_globals = {
        'require',
        TGWStrategicAI = {fields = {
            'AIPlayer', 'TotalOwnedRegions', 'StrategicGoldBalance', 'StrategicSupplyBalance',
            'StrategicGoldToSupplyConversionAmount', 'Supply_PlannedAssaultMinimum',
            'Supply_DesiredMinimumBalance', 'Supply_DesiredMaximumBalance',
            'Gold_ConvertAbundantSupplyTotal', 'Defense_CorpsVersusEnemyRatio',
            'AttackPlanning_PrimaryAssaultScoreTarget', 'Behavior_MinimumAttackCorps',
            'NationalityFrench', 'TYPE_INFANTRY', 'TYPE_TANK', 'TYPE_ARTILLERY', 'TYPE_AIRCRAFT',
            'MOVEMENT_TYPE_AIRCRAFT', 'MOVEMENT_TYPE_ARTILLERY', 'MOVEMENT_TYPE_TANKS',
            'ESPIONAGE_TYPE_REGION_INTEL', 'ESPIONAGE_TYPE_ARMY_INTEL',
            'ESPIONAGE_TYPE_COUNTER_INTEL', 'ESPIONAGE_TYPE_THEFT', 'ESPIONAGE_TYPE_SABOTAGE',
            'OwnedRegions', 'AssaultsPlanned', 'HeatMap', 'HeatMapSize', 'GameRound',
            'CampaignNumber', 'FactionType',
            'CorpsShoppingList', 'CorpsShoppingListPrices', 'MovementOrders',
            'EnemyRegions', 'AssaultPause', 'PreviousPriorityTarget', 'Gold_PlannedAssaultMinimum',
            'ATTACK_TYPE_PLANNING', 'Get_Region_Fronts', 'CanConductAssault', 'RegionConnections',
            'UpdateCurrency', 'BuildCorpsShoppingList',
            Behavior_MinimumDefenseCorps = {read_only = false},
            Behavior_MaximumDefenseCorps = {read_only = false},
            Behavior_MaximumAttackCorps = {read_only = false},
            Behavior_MaximumAttacksPlanned = {read_only = false},
            Behavior_MaximumAttacksPerTurn = {read_only = false},
            AttackPlanning_MinimumWaitTime = {read_only = false},
            CorpsInfantryBuildCount = {read_only = false},
            MaxBuildTanks = {read_only = false},
            MaxBuildArtillery = {read_only = false},
            MaxBuildAircraft = {read_only = false},
            InitialHeatMapDone = {read_only = false},
            PriorityAssaultPlanned = {read_only = false},
            GameOver = {read_only = false},
            OnStrategicVictoryDetected = {read_only = false},
            OnAIClearedToStart = {read_only = false},
            OnAIHeatMapFinished = {read_only = false},
            StrategicAttackFinished = {read_only = false},
            EndTurn = {read_only = false},
            ConvertCurrencyToSupply = {read_only = false},
            Purchase = {read_only = false},
            PurchaseUnits = {read_only = false},
            PlanAttacks = {read_only = false},
            ConductMovement = {read_only = false},
            CanMoveCorps = {read_only = false},
            ConductEspionage = {read_only = false},
            BuildStructures = {read_only = false},
            EnforcedTechProgression = {read_only = false},
            UpdateSupply = {read_only = false},
            ProcessTechTree = {read_only = false},
            TechTreeBuildOrder = {read_only = false},
        }},
        PGGame = {fields = {
            'Get_Object_Attribute_Value', 'Char_Ptr_To_LuaString', 'Register_Global_Signal',
            'Client_Send_Network_Message', 'Get_Campaign_Game_Round',
            'Get_Campaign_Date_Year', 'Get_Campaign_Date_Month'
        }},
        PGAI = {fields = {
            'AIUtilStrategic_Get_Buildable_Object_List_Count',
            'AIUtilStrategic_Get_Buildable_Object_List',
            'AIUtilStrategic_Get_Region_Corps_Type_Count',
            'AIUtilStrategic_Get_Buildable_Structure_List',
            'AIUtilStrategic_Get_Buildable_Structure_List_Count',
            'AIUtilStrategic_Get_Region_Structures',
            'AIUtilStrategic_Get_Region_Structures_Count',
            'AIUtilStrategic_Get_Espionage_Mission_Resource_Cost',
            'AIUtilStrategic_Convert_Resources_To_Supply',
            'AIUtilStrategic_Build_Object',
        }},
    }
}
