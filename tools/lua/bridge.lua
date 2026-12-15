-- Exercise the bridge between shipped script subsystems, not just the user callbacks.
-- Allowlist two user modules, the stock map and two indexes and one player template. Stub the native timer
-- queue; keep the shipped Lua registrations, callback protection and rescheduling.
local function noop() end
local function identity(x) return x end
local function timer_queue(host, modules)
    host.PG.TempCString={}
    host.PG_Verify_PG_Type=function(t,k) assert(t.PGType==k); return true end
    host.PG_Get_CObject=identity
    modules['Utils.PGType']={Create_CType=function(kind,_,init)
        return {new=function()
            local ref={PGType=kind}
            init(ref)
            return ref
        end}
    end}
    modules['Libs.PGGame.String']={CString_To_LuaString=function(s) return s.value end}
    local c, pending, now, order, untilTime, current = {}, {}, 0, 0, 0
    modules['Libs.C.CTimers']=c
    function c.LuaAPI_Create_Timer(_,id) return id end
    function c.LuaAPI_Start_Timer(timer,delay)
        assert(not pending[timer] and delay>0)
        order=order+1
        pending[timer]={at=now+delay,order=order}
    end
    function c.LuaAPI_Stop_Timer(timer) pending[timer]=nil end
    function c.LuaAPI_Is_Timer_Active(timer) return pending[timer] and pending[timer].at~=nil end
    function c.LuaAPI_Is_Timer_Paused(timer) return pending[timer] and pending[timer].paused~=nil end
    function c.LuaAPI_Pause_Timer(timer)
        local t=assert(pending[timer]); t.paused,t.at=t.at-now,nil
    end
    function c.LuaAPI_Resume_Timer(timer)
        local t=assert(pending[timer]); t.at,t.paused=t.paused+now,nil
    end
    function c.LuaAPI_Timeout_Timer_Now(timer)
        local t=assert(pending[timer]); t.at,t.paused=now,nil -- next scheduler update
    end
    function c.LuaAPI_Get_Timer_Remaining_Time(timer)
        local t=pending[timer]; if t then return t.paused or t.at-now end
    end
    function c.LuaAPI_Load_Next_Timer()
        local nextItem,best
        for timer,item in pairs(pending) do
            if item.at and item.at<=untilTime and (not best or item.at<best.at or
                (item.at==best.at and item.order<best.order)) then nextItem,best=timer,item end
        end
        if not best then return false end
        now,current,pending[nextItem]=best.at,nextItem.UniqueIDString,nil
        return true
    end
    function c.LuaAPI_Get_Loaded_Timer_Identifier(_,out) out.value=current end
    return function(dt)
        untilTime=now+dt
        local lib=modules['Libs.Timers']
        lib.Timer_Update_Handler()
        now=untilTime
        local count=0
        for _,entry in pairs(lib.Get_Registered_Timers()) do
            assert(entry.Active and pending[entry.TimerRef]); count=count+1
        end
        for ref in pairs(pending) do assert(lib.Get_Registered_Timers()[ref.UniqueIDString]) end
        return count
    end
end

local function fixture(source,load,field,seat,alliedNorth,seed,control,omit,reply)
    local stock='FAR_20x22_MAP_03'
    local job=control and stock or field
    local base=field=='V2_BELLEAU' and 'FAR_20X22_MAP_04' or 'FAR_20X22_MAP_05'
    local dated=base..(field=='V2_BELLEAU' and '_1917' or '_1918')
    local host=setmetatable({print=noop,ScriptRootPath='root/'},{__index=_G})
    host._G=host
    local modules={}
    function host.require(key)
        local name=assert(key:match('^pglua%.(.+)$'))
        return assert(modules[name],name)
    end
    for _,stub in ipairs({'Init.SetupCEnv','Init.SetupCTypes','Init.SetupTypes','Init.SetupPGGlobals',
        'Libs.PGClient','Libs.PGServer','Libs.Client.ClientDialogBox','Libs.Client.ClientGUIUtils',
        'Design.Encounters','Design.Spawner','Utils.PGUtils','Design.Events','Design.CompanyBehaviors',
        'Design.Companies'}) do modules[stub]={} end
    local rejections=0
    modules['Libs.Logging']={Print=function(s)
        if reply=='refuse' and s:match('^Unable to construct [%w_]+, provided error: fixture rejection$') then
            rejections=rejections+1; return
        end
        if s:lower():match('error') then error(s) end
    end}
    local function provide(name)
        local lib=load(source..'pglua/'..name:gsub('%.','/')..'.lua',host)
        modules[name]=lib
        return lib
    end
    provide('Init.Setup')
    modules['Utils.SaveLoad.Functions']={Blacklist_Function=noop}
    modules['Utils.PGTypeManager']={Is_PG_Type=function() return false end}
    modules['Utils.UniqueGuard']={Get_Stored_Value=noop, Store_Value=noop}
    modules['Utils.TypeChecker']={Register_Type_Validation=noop}
    modules['Utils.SaveLoad.StringIDFunctions']={Register_String_ID_Function=noop}
    modules['Utils.SaveLoad.Modules']={Register_Saved_Module=noop}
    local advance=timer_queue(host,modules)
    provide('Libs.Timers')
    local rows,ids,visibility,refs,handlers={},{},{},{},{}
    for i,faction in ipairs({'ALLIED','GERMAN'}) do
        local function point(name) refs[name]={name=name,team=i-1} end
        point(i==1 and 'PLAYER_COMMAND_TRENCH' or 'GERMAN_COMMAND_TRNCH')
        for j=1,2 do point('CAPTURE_POINT_'..faction..'_0'..j..'_000') end
    end
    -- ObjectSet storage isn't part of the table iterated by Misc.GetPlayers.
    local contents,signals,requests,pops,asked={},{},{},{},0
    local enemy=3-seat
    local commands={refs.PLAYER_COMMAND_TRENCH,refs.GERMAN_COMMAND_TRNCH}
    local direction=alliedNorth and 1 or -1
    commands[1].northing,commands[2].northing=direction*8000,-direction*8000
    local lobby={[seat]='Tester',[enemy]='TEXT_AI_NAME_01',[3]='ENVIRONMENTPLAYER'}
    host.GetTime=function() return seed end
    local server=modules['Libs.PGServer']
    local attempts={}
    server[1]={'Request_Instance_Setting_Int','Request_Create_Structure'}
    server.Request_Create_Structure=function(id,kind,x,y,facing,pop,persist)
        assert(id==seat and pop==false and persist==false)
        assert(kind:find('^FIRING_TRENCH_BASIC') or kind:find('^COMMUNICATION_TRENCH_TRIANGLE_TEST'))
        attempts[#attempts+1]=table.concat({kind,x,y,facing},',')
        if reply=='refuse' then return nil,'fixture rejection' end
        return {},''
    end
    server.Request_Instance_Setting_Int=function(key)
        return assert(({match_time_minutes=15,map_weather_index=1})[key],key)
    end
    local outcome={}
    local function record(method)
        return function(id,scale) outcome[#outcome+1]=table.concat({method,id,scale},':') end
    end
    function server.Send_AI_Function_Call(id,key)
        assert(id==enemy and key=='AIDisableSurrender' and not requests[key]); requests[key]=true
    end
    local raw,viaID='Set_Text_Data_Via_Raw_String','Set_Text_Data_Via_Text_ID'
    local countTrace,clockTrace={},{}
    local scores={[seat]=100,[enemy]=100}
    local api={
        Get_Instance_Name=function() return control and dated or field end,
        Set_Forwards_Barks=assert, Set_Game_Victory_Mode_None=noop,
        Register_Global_Signal=function(key,fn)
            assert(not signals[key]); signals[key]=fn; return true
        end,
        Create_ObjectSet=function() return {} end,
        Get_Players=function(set) contents[set]={3,2,1} end,
        Collect_Player_Objects=function(set,id) contents[set]={assert(commands[id])} end,
        ObjectSet_Values=function(set)
            local i=0
            return function() i=i+1; return contents[set][i] end
        end,
        Is_Object_In_State=function(id,key)
            assert(id==seat and key=='TutorialAIModifier'); return false
        end,
        Get_Object_ID=identity, Is_Player_Human=function(id) return id==seat end,
        Get_Player_Name=function(id) return lobby[id] end,
        Get_Player_Faction=function(id) return id==3 and 'Invalid' or 'Faction'..id end,
        Get_Player_Team_ID=function(id) return id-1 end,
        Get_Object_X=function() return 0 end,
        Get_Object_Y=function(obj) return obj.northing or 100 end,
        Get_Terrain_Region_Name=function() return "FIXTURE" end,
        Get_Terrain_Region_Bits_At_Location_Table=function() return {1} end,
        Get_Trench_Occupation=function() return 0 end,
        Get_Is_Campaign=function() return false end,
        Set_Object_Attribute=function(id,key,n)
            assert(key=='MaxPopulation' and not pops[id]); pops[id]=n
        end,
        Send_AI_Function_Call=function(id,key,name)
            assert(id==enemy and not requests[key]); requests[key]=assert(name)
        end,
        Set_Map_Environment=function(weather,season) assert(weather=='standard' and season=='summer') end,
        Add_Object_State=function(id,state) assert(id~=3 and state=='StrategicWeatherSeasonSummer') end,
        Get_Object_By_Name=function(name) return refs[name] end,
        Get_Object_Name=function(ref) return ref.name end,
        Get_Capture_Point_Owning_Team=function(ref) return ref.team end,
        Register_Object_Signal=function(ref,signal,cb)
            assert(signal=='ObjectCaptureEvent' and not handlers[ref]); handlers[ref]=cb
        end,
        Tracked_Stats_Rebuild=noop, Tracked_Stats_Get_Total_For_Player=function(id) return assert(scores[id]) end,
        Client_Set_Victory_Scale=record('scale'), Force_Team_Win=record('win'), Force_Team_Loss=record('loss'),
        Localize=identity, Replace_Tokens=function(key,tokens) return key..':'..table.concat(tokens,'/') end,
        RPC_Widget_Call_Function=function(_,widget,method,index,column,id,value)
            if method=='Start_Event' then
                assert(widget=='TacticalEventsRPCWidget' and column=='HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01')
                asked=asked+1
            elseif method=='Set_Hidden' then visibility[widget]=not column
            elseif method=='Add_Row' then
                assert(widget=='designerTextListBox' and not rows[index]); ids[#ids+1]=index
                rows[index]={}
            elseif method:match('^Set_Text_Data_') then
                assert(widget=='designerTextListBox' and column=='Column0' and rows[id])
                assert(type(value)=='string'); rows[id]={method=method,value=value}
                if not control then assert(method==raw,value) end
                if id==ids[1] then
                    if control then assert(method==viaID) end
                elseif id==ids[2] then
                    assert(method==(control and #countTrace>0 and viaID or raw))
                    countTrace[#countTrace+1]=value
                elseif id==ids[3] then
                    local closing=value:find('LABEL_01')
                    assert(method==(control and closing and viaID or raw))
                    -- Ignore only the stock debug name in the running clock.
                    if control and not closing then
                        local prefix=dated..' - '
                        assert(value:sub(1,#prefix)==prefix); value=value:sub(#prefix+1)
                    end
                    clockTrace[#clockTrace+1]=value
                else error('Extra HUD row') end
            end
        end
    }
    local public={}
    for key,fn in pairs(api) do public[#public+1]=key; host[key]=fn end
    api[1]=public
    host.PG_Merge_Lib_Tables(api,modules['Libs.Timers'])
    modules['Libs.PGGame']=api
    for _,name in ipairs(modules['Libs.Timers'][1]) do host[name]=api[name] end
    provide('Utils.LazyAPI')
    provide('Design.Misc')
    provide('Design.Timer')
    provide('Design.InstanceInfo')
    local prefix=assert(V2_SCRIPTS)
    local files={V2_Field=prefix..'V2_Field.lua',[stock]=source..'lua/MapScripts/'..stock..'.lua'}
    for _,name in ipairs({'INSTANCE_TRENCH_LIST','DESTROYABLE_PROPS_LIST'}) do
        files[name]=source..'lua/TrenchTemplates/'..name..'.lua'
    end
    local north=(seat==1)==alliedNorth
    local playerTemplate=base:gsub('X','x')..'_TMP_'..(north and 'NORTH' or 'SOUTH')..'_000_PLAYER'
    files[playerTemplate]=source..'lua/TrenchTemplates/'..playerTemplate..'.lua'
    local reads={}
    function host.ReadTextFile(path)
        local name=assert(path:match('^root/lua/MapScripts/([%w_]+)%.lua$') or
                          path:match('^root/lua/TrenchTemplates/([%w_]+)%.lua$'),path)
        if name==omit then return nil end
        local file=assert(io.open(assert(files[name])))
        local data=file:read('*a'); file:close()
        reads[#reads+1]=name
        return data
    end
    local vm=provide('Utils.Sandbox').Sandbox:new()
    local ok,msg=vm:run_file(job==stock and files[stock] or prefix..job..'.lua')
    local g=vm:get_sandbox_env()
    if omit then assert(not ok and not g.VictoryCPCheck); return end
    assert(ok,msg)
    assert(not g.io and not g.os and not g.Get_Registered_Timers)
    assert(table.concat(reads,':')==(job==stock and '' or 'V2_Field:'..stock))
    local original=g.PG_Import('Design.Misc')
    assert((original==g.Misc)==control)
    assert(original.ListBoxText_Set_Text==modules['Design.Misc'].ListBoxText_Set_Text)
    assert(original.ListBoxText_Add_Text==modules['Design.Misc'].ListBoxText_Add_Text)
    local m=g.MapData
    g.Main()
    assert(signals.GamePhaseStarted==g.GamePhaseStarted_Handler)
    assert(advance(1)==0)
    assert(m.CurrentModeStringCheck=='SKIRMISH' and m.MainTimerValue==900 and m.InstanceName==base)
    assert(reads[#reads-1]=='DESTROYABLE_PROPS_LIST' and reads[#reads]=='INSTANCE_TRENCH_LIST')
    assert(m.EnvironInfo.TeamRef==2 and m.SideAInfo.PlayerRef==seat and m.SideBInfo.PlayerRef==enemy)
    for _,side in ipairs({m.SideAInfo,m.SideBInfo}) do
        assert(pops[side.PlayerRef]==30 and side.TeamRef==side.PlayerRef-1)
        assert(side.CPoints.CPointsOwned==3 and side.CPoints.CPointsMax==6)
        assert(side.CTrenchObjRef==commands[side.PlayerRef])
    end
    assert(requests.LoadGameplayData==(enemy==1 and 'AI.data.ATTACK_ALLIES' or 'AI.data.ATTACK'))
    local where=((enemy==1)==alliedNorth) and 'NORTH' or 'SOUTH'
    local template=requests.LoadTrenchData:upper()
    assert(template=='TRENCHTEMPLATES.'..base..'_TMP_'..where..'_00'..g.what_ai_template)
    assert(m.UsePLayerTenchData and m.TrenchDataNorthPlayer and m.TrenchDataSouthPlayer)
    signals.GamePhaseStarted{PhaseName='GAME_PHASE_TACTICAL_PRE_BATTLE'}
    assert(signals.ServerTacticalStrategicScriptEvent==g.ServerTacticalStrategicScriptEvent_Handler)
    assert(advance(1)==2)
    assert(#ids==3 and visibility.designerTextGroup==not control and visibility.gameTimerGroup==control)
    assert(asked==0 and advance(4)==1 and asked==1)
    local choice=reply=='decline' and '02' or '01'
    local prior=#reads
    signals.ServerTacticalStrategicScriptEvent{
        ScriptString='HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_'..choice..'_Continue'}
    if reply=='decline' then
        assert(#reads==prior and #attempts==0)
    else
        assert(#reads==prior+1 and reads[#reads]==playerTemplate)
        local expected=field=='V2_BELLEAU' and (north and 40 or 53) or (north and 55 or 46)
        assert(#attempts==expected)
    end
    assert(rejections==(reply=='refuse' and #attempts or 0))
    signals.GamePhaseStarted{PhaseName='GAME_PHASE_TACTICAL_BATTLE'}
    assert(g.Get_Timer_Remaining_Time(m.MainTimer)==900)
    local function send(faction,number,kind)
        local name='CAPTURE_POINT_'..(faction==1 and 'ALLIED' or 'GERMAN')..'_0'..number..'_000'
        local ref=number==0 and commands[faction] or assert(refs[name])
        local team=1-ref.team
        if kind=='Captured' then ref.team=team end
        assert(handlers[ref]==g.VictoryCPCheck)
        handlers[ref]({Object=ref,OwningTeamID=ref.team,TeamID=team,CaptureEventType=kind})
    end
    local function bonus()
        local row=rows[ids[1]]
        if job~=stock then assert(row.method=='Set_Text_Data_Via_Raw_String') end
        return row.value
    end
    local function snapshot()
        return table.concat({m.SideAInfo.CPoints.CPointsOwned,m.SideBInfo.CPoints.CPointsOwned,
            rows[ids[2]].value,g.Get_Timer_Remaining_Time(m.MainTimer),m.SideAInfo.PlayerVictoryScore},'|')
    end
    send(enemy,1,'Captured'); advance(0.375); send(enemy,1,'Captured'); advance(0.125)
    send(enemy,1,'Captured'); send(seat,1,'Attacking')
    advance(59.875)
    assert(g.Is_Timer_Paused(m.MainTimer) and rows[ids[3]].value:find('LABEL_03'))
    if job=='V2_BELLEAU' then assert(bonus():find('59/60')) end
    advance(0.125)
    if job=='V2_BELLEAU' then assert(bonus():find('complete')) end
    send(seat,1,'Captured')
    assert(g.Is_Timer_Active(m.MainTimer))
    local before=snapshot()
    advance(119.375)
    if job=='V2_CAMBRAI' then assert(bonus():find('1s') and bonus():find('Total 2/2')) end
    assert(advance(0.125)==3) -- battle clock, visual tracker and command occupation check
    if job=='V2_CAMBRAI' then assert(bonus():find('offset')) end
    local final=bonus()
    send(enemy,1,'Captured'); assert(advance(1)==3 and bonus()==final)
    local after=snapshot()
    assert(#countTrace==6 and countTrace[1]:find('6/3$') and countTrace[6]:find('6/2$'))
    if reply=='accept' then
        -- Recapture our lost point and take both enemy points plus command.
        scores[seat]=400
        send(seat,1,'Captured'); send(enemy,1,'Captured'); send(enemy,2,'Captured'); send(enemy,0,'Captured')
        assert(#countTrace==11 and countTrace[11]:find('6/6TEXT_NAME_MISSIONS_OBJ_LABEL_01$'))
        assert(#outcome==0); advance(0)
    elseif reply=='decline' then
        scores[enemy]=200
        send(seat,2,'Attacking'); assert(g.Is_Timer_Paused(m.MainTimer))
        signals.ServerTacticalStrategicScriptEvent{ScriptString='HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue'}
        assert(#outcome==0); advance(0)
    else
        -- Natural expiry includes the late stock AI notification.
        advance(g.Get_Timer_Remaining_Time(m.MainTimer))
    end
    assert((requests.AIDisableSurrender or false)==(reply=='refuse'))
    assert(not g.Phase01_ObjectiveObjects.MainObjective.continue_faketimer)
    assert(rows[ids[3]].value:find('00:00TEXT_NAME_MISSIONS_OBJ_LABEL_01$') and bonus()==final)
    local winner,loser=seat,enemy
    if reply=='decline' then winner,loser=enemy,seat end
    local scale=({accept=2,decline=1,refuse=0})[reply]
    local override=({decline=6,refuse=3})[reply]
    assert(#outcome==4 and outcome[1]=='scale:'..winner..':'..(override or scale),reply..' '..table.concat(outcome,','))
    assert(outcome[2]=='scale:'..loser..':'..(override or 0-scale))
    assert(outcome[3]=='win:'..(winner-1)..':'..scale and outcome[4]=='loss:'..(loser-1)..':'..(0-scale))
    return table.concat({template,table.concat(attempts,';'),before,after,table.concat(countTrace,','),
        table.concat(clockTrace,','),table.concat(outcome,',')},'|'),g.what_ai_template
end

return function(source,load)
    local seeds={}
    for n=1,100 do
        math.randomseed(n)
        local choice=math.random(0,2)
        seeds[choice]=n
        if seeds[0] and seeds[1] and seeds[2] then break end
    end
    for seat=1,2 do
        for _,field in ipairs({'V2_BELLEAU','V2_CAMBRAI'}) do
            for _,north in ipairs({false,true}) do
                for choice=0,2 do
                    local seed=assert(seeds[choice])
                    for _,reply in ipairs({'accept','decline','refuse'}) do
                        local reference,selected=fixture(source,load,field,seat,north,seed,true,nil,reply)
                        assert(selected==choice)
                        assert(fixture(source,load,field,seat,north,seed,false,nil,reply)==reference)
                    end
                end
            end
            for _,omit in ipairs({'V2_Field','FAR_20x22_MAP_03'}) do
                fixture(source,load,field,seat,true,1,false,omit)
            end
        end
    end
    print('Stock/V2 paired startup, template, capture, HUD, timer and resolution traces: 72 pairs; missing imports: 8')
end
