-- CI: synthetic stock boundary. Private build: extracted V2 + shipped sandbox + stock Main.
local path,source = arg[1] or 'mod/Data/luaversions/current/lua/',arg[2]
local load,sandbox,restricted = assert(loadfile('tools/lua/harness.lua'))()(source)
local function noop() end
local function no() return false end
local function vm(options)
    local host = sandbox()
    local e = restricted and restricted:new():get_sandbox_env() or {
        type=type,tostring=tostring,string=string,math=math,assert=assert,ipairs=ipairs,pairs=pairs,
        pcall=pcall,next=next,error=error,table=table
    }
    local calls,markers,subscriptions,loaded = {},{},{},{}
    local round,stock_calls = 4,0
    e.PG = {IsLoad=false}
    e.PG_Import = host.PG_Import
    e.print = function(line) markers[#markers+1] = line end
    e.GetTime = function() return 1 end
    if restricted then assert(e.math.randomseed); e.math.randomseed = noop end
    local game,server = e.PG_Import('Libs.PGGame'),e.PG_Import('Libs.PGServer')
    game.Get_Instance_Name = function() return 'V2_MEMORY_1916' end
    game.Get_Campaign_Game_Round = function() return round end
    game.Is_Object_In_State = no
    local misc = e.PG_Import('Design.Misc')
    misc.IsTutorialCampaign = no
    misc.GetPlayers = function() stock_calls=stock_calls+1; return {1,2} end
    e.Is_Player_Human = function(id) return id==1 end
    e.Get_Player_Faction = function() return 'Faction1_Strategic' end
    e.Get_Player_Name = function() return 'AIPLAYER' end
    e.Set_Forwards_Barks = noop
    e.PG_Import('Design.AdvisorManager').RegisterSignals = noop
    function e.Register_Global_Signal(name,handler,params)
        if handler~=e.V2_Signal then return {} end
        if options.fail==params.kind then return nil end
        assert(not subscriptions[params.kind] and not e.PG.IsLoad)
        assert(debug.getupvalue(handler,1)==nil)
        subscriptions[params.kind] = {name=name,handler=handler,params=params}
        return params.kind
    end
    e.Unregister_Global_Signal = function(handle) subscriptions[handle]=nil end
    local function record(action,region,id)
        assert(id=='V2_front_memory_BrokenApproaches')
        calls[#calls+1] = action..':'..region
        if options.reply then return options.reply(action) end
        return true
    end
    server.Add_Strategic_Region_Effect = function(...) return record('add',...) end
    server.Remove_Strategic_Region_Effect = function(...) return record('remove',...) end
    function e.require(key)
        assert(not loaded[key],key)
        loaded[key] = true
        local file = key:gsub('%.','/')..'.lua'
        if key=='MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01' then
            if source then return load(source..'lua/'..file,e) end
            e.PGGame,e.PGServer=game,server
            e.TGWStrategicEventManager={CampaignInstances={CAMPAIGN_STRATEGIC_ALLIES_01=3}}
            e.Main=function() stock_calls=stock_calls+1 end
            return true
        end
        assert(key:match('^V2%.'))
        return load(path..file,e)
    end
    load(path..'MapScripts/V2_Campaign.lua',e)
    local rt=e.V2_Runtime
    for _,library in ipairs({rt.hooks,rt.core,rt.util,rt.store,rt.modules[1].rule,rt.log}) do
        for k,v in pairs(library) do
            if type(v)=='function' then assert(debug.getupvalue(v,1)==nil,k) end
        end
    end
    assert(rt.config.effects==false and rt.config.enabled==(arg[3]=='observer'))
    rt.config.enabled = not options.off
    rt.config.effects = options.writes==true
    e.Main()
    assert(stock_calls==1 and e.TGWStrategicEventManager.CampaignInstances.V2_MEMORY_1916==3)
    if source then assert(next(e.TGWStrategicEventManager.StrategicEventsList)) end
    if options.off or options.fail then
        assert(not e.V2_State and not next(subscriptions))
        return
    end
    assert(subscriptions.destroyed.name=='ServerStrategicTacticalObjectsDestroyed')
    local function send(kind,data)
        local sub = assert(subscriptions[kind])
        sub.handler(data,sub.params)
        assert(markers[#markers]~='V2 memory signal error')
    end
    local function advance(n)
        round=n or round+1
        send('round',{Round=round})
    end
    local function reload()
        e.PG.IsLoad=true
        local saved=e.V2_State
        e.Main()
        assert(e.V2_State and e.V2_State~=saved and e.V2_State.round==round)
    end
    return e,send,advance,reload,calls,markers
end

local a,b,c='STRATEGIC_REGION_19','STRATEGIC_REGION_20','STRATEGIC_REGION_32'
local trench,bunker='FIRING_TRENCH_BASIC_01','TRENCH_RESERVE_BUNKER'
local function report(from,to,n,name)
    return {Source=from,Dest=to,Count=n,ObjectType=name or trench}
end
vm{off=true}
vm{fail='destroyed'}
do
    local e,send,advance,_,calls,log=vm{}
    for _,r in ipairs({report(b,a,2),report(a,b,2),report(a,c,2)}) do send('destroyed',r) end
    advance()
    assert(#calls==0 and not next(e.V2_State.active))
    assert(log[#log-1]:match('candidate '..a) and log[#log]:match('candidate '..b))
end
do
    local e,send,advance,reload,calls=vm{writes=true}
    for _,r in ipairs({{},report(b,a,2,'UNKNOWN'),report(a,a,5),report(b,c,9),report(b,a,1.5),
        report(a,b,-1),report(a,b,0),report(a,b,0/0),report(c,a,math.huge),report('bad\n',a,2)}) do
        send('destroyed',r)
    end
    assert(not next(e.V2_State.slots.front_memory.data))
    send('captured',report(a,b,5,bunker))
    send('built',report(a,b,10))
    send('destroyed',report(b,a,1))
    reload()
    send('destroyed',report(b,a,1))
    send('destroyed',report(b,a,1,'FIRING_TRENCH_BASIC_02'))
    advance()
    advance() -- auto-resolve without reports
    assert(#calls==0)
    send('destroyed',report(a,b,2))
    send('destroyed',report(a,b,1))
    send('destroyed',report(c,a,1,bunker:lower()))
    send('destroyed',report(b,a,2))
    send('destroyed',report(a,c,2))
    reload()
    advance()
    reload()
    reload()
    advance(7)
    assert(#calls==2 and calls[1]=='add:'..a and calls[2]=='add:'..b)
    assert(e.V2_State.active[a].confirmed and not e.V2_State.active[c])
    send('destroyed',report(a,b,3))
    advance()
    assert(#calls==4 and calls[3]=='remove:'..a and calls[4]=='remove:'..b and not next(e.V2_State.active))
    send('destroyed',report(a,b,2))
    for _,side in ipairs({11,12,11}) do send('ownership',{RegionID=19,FactionType=side}) end
    send('destroyed',report(c,a,2))
    advance()
    send('destroyed',report(a,b,2))
    advance(12)
    assert(#calls==4)
end
for _,answer in ipairs({false,'unknown','throws'}) do
    local opts={writes=true,reply=function()
        if answer=='throws' then error('native error') end
        if answer=='unknown' then return nil end
        return answer
    end}
    local e,send,advance,reload,calls=vm(opts)
    send('destroyed',report(a,c,1,bunker))
    advance()
    assert(#calls==1)
    if answer==false then assert(not next(e.V2_State.active))
    else
        assert(e.V2_State.active[c].confirmed==false)
        reload()
        advance()
        assert(calls[2]=='remove:'..c and e.V2_State.active[c])
        opts.reply=nil
        advance()
        assert(calls[3]=='remove:'..c and not next(e.V2_State.active))
    end
end
do
    local e,send,advance,reload,calls=vm{writes=true}
    local rt=e.V2_Runtime
    local rule=rt.modules[1].rule
    local step=rule.step
    send('destroyed',report(a,b,2))
    advance()
    rule.step=function(state,event,cfg)
        cfg.regions[a],event.round,state.bad=nil,77,true
        error('failed module')
    end
    send('destroyed',report(b,a,2))
    rule.step=step
    assert(e.V2_State.slots.front_memory.disabled and rt.modules[1].data.regions[a]==19)
    advance()
    reload()
    assert(#calls==2 and calls[2]=='remove:'..b and not next(e.V2_State.active))
end
for _,damage in ipairs({function(s) s.round=1 end,function(s) s.version=99 end,
    function(s) s.slots.front_memory.version=3 end,function(s) s.slots.front_memory.data={round=4} end,
    function(s) s.bad=s end,function(s) s.bad=math.huge end,function(s) s.bad=noop end,
    function(s) s.bad=string.rep('x',129) end,function(s) s.active[a]={owner='unknown'} end}) do
    local e=vm{writes=true}
    damage(e.V2_State)
    e.PG.IsLoad=true
    e.Main()
    assert(e.V2_State==nil)
end
print('Front memory: offline reducer, callback and plain-state checks only')
