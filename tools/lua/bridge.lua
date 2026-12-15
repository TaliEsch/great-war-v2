-- Exercise the bridge between shipped script subsystems, not just the user callbacks.
-- Only read the two explicit user modules and the stock map. Stub the native timer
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

local function fixture(source,load,job,seat,omit)
    local host=setmetatable({ScriptRootPath='root/'},{__index=_G})
    host._G=host
    local modules={}
    function host.require(key)
        local name=assert(key:match('^pglua%.(.+)$'))
        return assert(modules[name],name)
    end
    for _,stub in ipairs({'Init.SetupCEnv','Init.SetupCTypes','Init.SetupTypes','Init.SetupPGGlobals',
        'Libs.PGClient','Libs.PGServer','Libs.Client.ClientDialogBox','Libs.Client.ClientGUIUtils',
        'Design.Encounters','Design.Spawner','Design.Timer','Design.Events','Design.CompanyBehaviors',
        'Design.Companies','Design.InstanceInfo'}) do modules[stub]={} end
    modules['Libs.Logging']={Print=function(s)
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
    local api={
        Get_Instance_Name=function() return job end,
        Get_Object_By_Name=function(name) return refs[name] end,
        Get_Object_Name=function(ref) return ref.name end,
        Get_Capture_Point_Owning_Team=function(ref) return ref.team end,
        Register_Object_Signal=function(ref,signal,cb)
            assert(signal=='ObjectCaptureEvent' and not handlers[ref]); handlers[ref]=cb
        end,
        Tracked_Stats_Rebuild=noop, Tracked_Stats_Get_Total_For_Player=function() return 0 end,
        Localize=identity, Replace_Tokens=function(key,tokens) return key..':'..table.concat(tokens,'/') end,
        RPC_Widget_Call_Function=function(_,widget,method,index,column,id,value)
            if method=='Set_Hidden' then visibility[widget]=not column
            elseif method=='Add_Row' then
                assert(widget=='designerTextListBox' and not rows[index]); ids[#ids+1]=index
                rows[index]={}
            elseif method:match('^Set_Text_Data_') then
                assert(widget=='designerTextListBox' and column=='Column0' and rows[id])
                assert(type(value)=='string'); rows[id]={method=method,value=value}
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
    local stock='FAR_20x22_MAP_03'
    local prefix='mod/Data/luaversions/current/lua/MapScripts/'
    local files={V2_Field=prefix..'V2_Field.lua',[stock]=source..'lua/MapScripts/'..stock..'.lua'}
    local reads={}
    function host.ReadTextFile(path)
        local name=assert(path:match('^root/lua/MapScripts/([%w_]+)%.lua$'),path)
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
    local m=g.MapData
    m.CurrentModeStringCheck='SKIRMISH'
    m.EnvironInfo.TeamRef=2
    local players={}
    for i,control in ipairs({g.Faction1Control,g.Faction2Control}) do
        local side={TeamRef=i-1,FactionRef='Faction'..i,PlayerRef=i,PlayerVictoryTracker={VICTORYSCORE='0'},
                    CPoints={CPointsOwned=0,CPointsMax=6}}
        players[i]=side
        for _,list in ipairs({control.CommandTrenchIds,control.ControlPointsIds}) do
            g.Misc.UpdateCPointsOwned(list,side)
            g.Misc.RegisterCPMapData(list,g.VictoryCPCheck)
        end
        assert(side.CPoints.CPointsOwned==3)
    end
    m.SideAInfo,m.SideBInfo=players[seat],players[3-seat]
    if job==stock then g.InstanceInfo.GetTxtTagInstance=function() return 'stock' end end
    g.SetObjectiveText()
    assert(#ids==3 and visibility.designerTextGroup==(job~=stock) and visibility.gameTimerGroup==(job==stock))
    g.GamePhaseStarted_Handler{PhaseName='GAME_PHASE_TACTICAL_BATTLE'}
    local function send(faction,number,kind)
        local name='CAPTURE_POINT_'..(faction==1 and 'ALLIED' or 'GERMAN')..'_0'..number..'_000'
        local ref=assert(refs[name])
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
    local enemy=3-seat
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
    assert(advance(0.125)==2) -- only the ordinary battle clock and its visual tracker
    if job=='V2_CAMBRAI' then assert(bonus():find('offset')) end
    local final=bonus()
    send(enemy,1,'Captured'); assert(advance(1)==2 and bonus()==final)
    return before..':'..snapshot()
end

return function(source,load)
    for seat=1,2 do
        local control=fixture(source,load,'FAR_20x22_MAP_03',seat)
        for _,name in ipairs({'V2_BELLEAU','V2_CAMBRAI'}) do
            assert(fixture(source,load,name,seat)==control)
            fixture(source,load,name,seat,'V2_Field')
            fixture(source,load,name,seat,'FAR_20x22_MAP_03')
        end
    end
    print('Stock/assignment module, capture, HUD and timer traces: 6; missing imports: 8')
end
