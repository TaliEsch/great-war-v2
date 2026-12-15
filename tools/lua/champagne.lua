-- Baseline only: exercise the shipped historical phase callback, signal and
-- managers. No mod or game process involved. Engine calls are test doubles.
return function(source, load, sandbox, restricted)
    local stem = 'FAR_HSTY_1915_SCND_CHMPGN01'
    local general = 'Champgn01_AirSuperiority_Allied'
    local variants = {general, general..'_Anti_Harassment', general..'_Anti_Balloon'}
    local function noop() end
    local engine = sandbox()
    engine.PG_Print=noop
    local guard = engine.PG_Require('Utils.UniqueGuard')
    guard.Get_Stored_Value,guard.Store_Value=noop,noop
    local utils = load(source..'pglua/Utils/PGUtils.lua',engine)
    engine.PG_Require('Utils.PGUtils').Deep_Copy=utils.Deep_Copy
    local events=load(source..'pglua/AI/EventManager.lua',engine)
    local abilities=load(source..'pglua/AI/AbilityManager.lua',engine)
    local function public(lib)
        local result={}
        for _,name in ipairs(lib[1]) do result[name]=assert(lib[name]) end
        return result
    end
    local game,server=engine.PG_Require('Libs.PGGame'),engine.PG_Require('Libs.PGServer')
    local misc=engine.PG_Require('Design.Misc')
    function misc.TableContains(t,val)
        for _,item in pairs(t) do if val==item then return true end end
        return false
    end
    function misc.GetPosition(obj) return {x=obj,y=0} end
    function game.Get_Object_By_ID(id) return id end
    function game.Get_Object_By_Name(name) return name end
    function game.Get_Object_Owner_Player(obj) return obj.owner end
    function game.Get_Object_Type_Name(obj) return obj.kind end
    function game.Is_Object_Valid(obj) return obj~=nil end
    local function env()
        local g=restricted:new():get_sandbox_env()
        g.print=noop
        g.PG_Import=sandbox().PG_Import
        return g
    end
    local map, ai = env(),env()
    map.Get_Object_By_Name=game.Get_Object_By_Name
    function map.Get_Instance_Name() return 'FAR_HSTY_1915_Second_Champagne' end
    load(source..'lua/MapScripts/'..stem..'.lua',map)
    local import=ai.PG_Import
    function ai.PG_Import(name)
        if name=='AI.EventManager' then return public(events) end
        if name=='AI.AbilityManager' then return public(abilities) end
        return import(name)
    end
    function ai.require(name)
        if name=='AI.AICommon' or name=='AI.data.ModCompanyData' then return {} end
        assert(name=='AI.data.'..stem..'_data' or name=='AI.data.EVENT_LIBRARY')
        return load(source..'lua/'..name:gsub('%.','/')..'.lua',ai)
    end
    load(source..'lua/AI/TGWAI.lua',ai)
    ai.LoadGameplayData('AI.data.'..stem..'_data')
    local stock=ai.AIData
    -- Only the three events under test, not the unrelated mission scheduler.
    local selected={}
    for id,ev in pairs(stock.Events) do
        if misc.TableContains(variants,ev.Name) then selected[id]=ev end
    end
    stock.Events=selected
    local timer=engine.PG_Require('Design.Timer')
    -- Control chance and delay draws separately, including both endpoints.
    local roll, high=0,false
    engine.math={floor=math.floor,random=function(a,b)
        if not a then return roll end
        return high and b or a
    end}
    local function scenario(available)
        local now,queue,attempts,enables=0,{},{},{}
        local data=utils.Deep_Copy(stock)
        data.Managers={EventManager=ai.EventManager,AbilityManager=ai.AbilityManager}
        data.ArtilleryBlockedCompanies,data.ActiveEnemyAirMissions={},{}
        data.AIPlayer,data.Currency_AirSupportMinimum='ai',300
        function game.Get_Player_Currency() return available end
        function server.Create_Reinforcement(player,kind,target)
            assert(player=='ai' and kind=='COMPANY_AIRCRAFT_FRENCH_AIR_SUPERIORITY')
            assert(target==data.Allocations.PreBattle.SpawnTarget)
            attempts[#attempts+1]=now
            return true
        end
        function timer:Create(name)
            return {Start=function(_,repeated,delay,cb,arg)
                assert(not repeated)
                queue[#queue+1]={at=now+delay,cb=cb,arg=arg}
            end}
        end
        local function untilTime(t)
            assert(t>=now)
            while #queue>0 do
                table.sort(queue,function(a,b) return a.at<b.at end)
                if queue[1].at>t then break end
                local nextTimer=table.remove(queue,1)
                now=nextTimer.at
                nextTimer.cb(nextTimer.arg)
            end
            now=t
        end
        local creation
        function game.Register_Global_Signal(signal,cb,arg)
            if signal=='ServerObjectCreationEvent' then creation=function(obj) cb({ObjectID=obj},arg) end end
        end
        local em=ai.EventManager
        em:Init(data)
        ai.AbilityManager:Init(data)
        em.GamePhaseStarted({PhaseName='GAME_PHASE_TACTICAL_BATTLE'},{self=em})
        assert(#em.Events==3 and #em.Signals.AIR_MISSION_LAUNCHED==3)
        map.MapData.CurrentPhase=0
        map.MapData.SideBInfo.PlayerRef='ai'
        function map.Send_AI_Function_Call(player,cmd,arg)
            assert(player=='ai' and cmd=='AISetEventEnabled')
            if misc.TableContains(variants,arg.Event) then
                enables[#enables+1]={arg.Event,map.MapData.CurrentPhase}
                ai[cmd](arg)
            end
        end
        local function phases(first,last)
            for count=first,last do
                map.SBA_UpgradeList.CurrentSBACount=count
                map.SBAPhaseCheck()
            end
        end
        phases(0,5)
        assert(#enables==0 and map.MapData.CurrentPhase==2)
        local function finishPhases()
            phases(6,9)
            assert(#enables==1 and enables[1][1]==general and enables[1][2]==3)
        end
        local function signal(kind,owner)
            creation{kind='COMPANY_AIRCRAFT_GERMAN_'..kind,owner=owner or 'human'}
        end
        return finishPhases,signal,untilTime,attempts,em
    end
    local n=0
    for _,kind in ipairs({'HARASSMENT','BALLOON_BUSTING','AIR_SUPERIORITY','BOMBING_RUN'}) do
        for _,upper in ipairs({false,true}) do
            roll,high=0.5,upper
            local enable,signal,advance,attempts,em=scenario(300)
            enable(); signal(kind,'ai'); signal('NOT_A_MISSION'); advance(200); assert(#attempts==0)
            signal(kind)
            for _,event in ipairs(em.Events) do
                local ready=event.Triggers[2].ReadyStatus
                if event.Name==variants[2] then assert(ready)
                elseif event.Name==variants[3] then assert(ready==(kind=='BALLOON_BUSTING' or kind=='AIR_SUPERIORITY'))
                else assert(not ready) end
            end
            advance(400); assert(#attempts==1 and attempts[1]==200+(high and 46 or 31))
            n=n+1
        end
    end
    roll,high=0,false
    local enable,signal,advance,attempts=scenario(300)
    signal('HARASSMENT'); advance(120); assert(#attempts==0)
    enable(); advance(151); assert(#attempts==1 and attempts[1]==151)
    signal('BALLOON_BUSTING'); advance(330); assert(#attempts==1)
    advance(331); assert(#attempts==2 and attempts[2]==331)
    for _,case in ipairs({{299,0},{300,0.5001}}) do
        roll=case[2]
        enable,signal,advance,attempts=scenario(case[1])
        enable(); signal('HARASSMENT'); advance(400); assert(#attempts==0)
    end
    print('Champagne baseline: 3 listeners, 1 enabled; endpoint cases:',n,'plus latch, supply and probability controls')
end
