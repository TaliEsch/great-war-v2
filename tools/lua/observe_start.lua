-- Compare an independently loaded copy of the ordinary six-piece control
-- against the staged observer. The engine calls are still test doubles.
local function trial(make,run,seat,reply,mode)
    local t=make(reply)
    local messages, balance, exits = {}, {[seat]=900,[3-seat]=800}, {}
    local prefix='REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_00'
    for n=0,9 do
        local name=prefix..n
        exits[name]={name=name,easting=n<5 and -11920 or 11920,northing=({11760,8600,400,-9220,-12300})[1+n%5]}
    end
    if mode=='control' or mode=='controlEarly' then t.map='tools/editor/V2_BELLICOURT_00.lua' end
    local lookup,credit=t.lookup,t.credit
    function t.lookup(ref,name)
        if mode=='broken' and name==prefix..2 then error('private exception') end
        return exits[name] or lookup(ref,name)
    end
    function t.credit(api,id)
        credit(api,id)
        function api.Get_Player_Currency(player)
            if mode=='broken' and player==seat then error('no supply source') end
            return balance[player]
        end
        function api.Get_Terrain_Region_Bits_At_Location(x,y)
            if mode=='broken' and x<0 then return nil end
            return x<0 and 1 or 2
        end
        local state=api.Add_Object_State
        function api.Add_Object_State(id,key)
            assert(id,'early weather without player')
            state(id,key)
        end
    end
    local writes=0
    if mode=="load" then
        function t.handoff(g)
            g.PG.IsLoad=true
            g.ServerTacticalStrategicScriptEvent_Handler{ScriptString="HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue"}
            g.PG.IsLoad=false
        end
        function t.early() assert(writes==1) end
    end
    function t.log(s)
        if not s:find('[V2CHK] ',1,true) then return end
        writes=writes+1
        if mode=='mute' then error('no diagnostic sink') end
        messages[#messages+1]=s:sub(9)
        return true
    end
    if mode=="load" then run(t,seat,reply); assert(writes==1); return end
    if mode=='early' or mode=='controlEarly' then
        function t.early(signals)
            local ok,err=pcall(signals.GamePhaseStarted,{PhaseName='GAME_PHASE_TACTICAL_PRE_BATTLE'})
            assert(not ok and err:find('early weather without player',1,true))
        end
        run(t,seat,reply)
        if mode=='controlEarly' then assert(writes==0)
        else assert(writes==2 and messages[2]=='deployment early human=? ai=?') end
        return
    end
    function t.deployed() balance[3-seat]=850 end
    function t.battle(signals)
        assert(writes==(mode=="control" and 0 or 22),writes)
        signals.ServerTacticalStrategicScriptEvent{ScriptString="HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue"}
    end
    local trace
    function t.result(...) trace=table.concat({...},'|') end
    run(t,seat,reply)
    assert(trace and writes==(mode=='control' and 0 or 22),writes)
    if mode=='control' or mode=='mute' then assert(#messages==0); return trace end
    local human=mode=='broken' and '?' or '900'
    local function expect(n,s) assert(messages[n]==s,tostring(messages[n])..' expected '..s) end
    expect(1,'entry early human=? ai=?')
    expect(2,'start ready human='..human..' ai=800')
    expect(3,'human='..(seat==1 and 'allied' or 'german'))
    local west=mode=='broken' and '?' or '1'
    expect(4,'PLAYER_COMMAND_TRENCH x=-8620 y=-380 bits='..west..' team=0')
    expect(5,'GERMAN_COMMAND_TRNCH x=8180 y=420 bits=2 team=1')
    expect(6,'CAPTURE_POINT_ALLIED_01_000 x=-280 y=8600 bits='..west..' team=0')
    expect(7,'CAPTURE_POINT_GERMAN_01_000 x=320 y=400 bits=2 team=1')
    expect(8,'CAPTURE_POINT_GERMAN_02_000 x=0 y=-9220 bits=2 team=1')
    for n=0,9 do
        local obj=exits[prefix..n]
        local pos=' x='..obj.easting..' y='..obj.northing..' bits='..(n<5 and west or '2')
        expect(9+n,obj.name..(mode=='broken' and n==2 and ' ?' or pos))
    end
    expect(19,'deployment ready human='..human..' ai=800')
    expect(20,'offer ready human='..human..' ai=850')
    expect(21,(reply=='decline' and 'decline' or 'accept')..' ready human='..human..' ai=850')
    expect(22,'battle ready human='..human..' ai=850')
    return trace
end

return function(make,run)
    for seat=1,2 do
        trial(make,run,seat,"accept","load")
        trial(make,run,seat,'accept','controlEarly')
        trial(make,run,seat,'accept','early')
        for _,reply in ipairs({'accept','decline','refuse'}) do
            local control=trial(make,run,seat,reply,'control')
            for _,mode in ipairs({'normal','broken','mute'}) do assert(trial(make,run,seat,reply,mode)==control) end
        end
    end
    print('Bellicourt setup: 18 matched diagnostic paths; 2 early phase pairs')
end
