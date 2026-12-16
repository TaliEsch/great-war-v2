-- Control: the documented new skirmish, not a substitute layout for any field.
-- Distinguish the sample map's explicit credits from native build expenses.
local sample='PUB_20x25_MAP_01_00'
local folder='work/game/SampleMods/SkirmishTestMap/Data/luaversions/current/lua/'
local unknown='V2_UNLISTED_FIXTURE'
local function probe(base,late,flat)
    local t={base=base,period='',late=late,flat=flat,errors=0}
    if base==sample then
        t.map=folder..'MapScripts/'..base..'.lua'
        t.templates=folder..'TrenchTemplates/'
    else
        assert(base==unknown)
        function t.log(s)
            if s:find('^ERROR: Look into since Instance%.Get') or s:find('^ERROR: After Using InstanceInfo%.')
                or s:find('^ERROR: Resetting by Using Get_Instance_Name') then
                t.errors=t.errors+1; return true
            end
        end
    end
    -- Object names appear at t=0 or after module evaluation but before Start.
    function t.lookup(ref,name)
        if name:match('^CAPTURE_POINT_') and t.late and not t.ready then return nil end
        return ref
    end
    function t.handoff(g,seat,refs,handlers,requests)
        t.ready=true
        t.finish=function(advance,signals,asked,reads,rows,ids,attempts,rejections)
            local m=g.MapData
            assert(m.InstanceName==base and m.MainTimerValue==900)
            for _,s in ipairs({m.SideAInfo,m.SideBInfo}) do
                local own=late and 1 or 3
                assert(s.CPoints.CPointsOwned==own and s.CPoints.CPointsMax==2*own)
                assert(handlers[s.CTrenchObjRef]==g.VictoryCPCheck)
            end
            for key,r in pairs(refs) do
                if key:find('^CAPTURE_POINT_') then
                    assert(g.Get_Object_By_Name(key)==r and (handlers[r]~=nil)==not late)
                end
            end
            local loc=m.SideBInfo.CTrenchMapLoc
            local ai=requests.LoadTrenchData
            if flat then assert(not loc and not ai)
            else
                assert(loc==(seat==1 and 'NORTH' or 'SOUTH'))
                local stem=base==sample and sample or 'FAR_20x22_MAP_03'
                assert(ai=='TrenchTemplates.'..stem..'_TMP_'..loc..'_000')
            end
            assert(#reads==0)
            signals.GamePhaseStarted{PhaseName='GAME_PHASE_TACTICAL_PRE_BATTLE'}
            assert(asked()==0); advance(5)
            if base==unknown then
                assert(#reads==0 and not m.UsePLayerTenchData and asked()==0)
                assert(m.TrenchDataNorth==m.TrenchDataNorthPlayer and m.TrenchDataSouth==m.TrenchDataSouthPlayer)
                assert(t.errors==4 and rows[ids[1]].value:find('ERR See InstanceInfo.lua',1,true))
                return
            end
            assert(m.UsePlayerTrenchData and asked()==1)
            local n=seat==1 and 160 or 172
            local choice=t.reply=='decline' and '02' or '01'
            signals.ServerTacticalStrategicScriptEvent{ScriptString='HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_'..choice..'_Continue'}
            if choice=='02' then assert(#reads==0 and #attempts==0 and t.writes==0); return end
            assert(#reads==1 and reads[1]==sample..'_TMP_'..(seat==1 and 'SOUTH' or 'NORTH')..'_000_PLAYER')
            local failed=t.reply=='refuse' and n or 0
            assert(#attempts==n and rejections()==failed and t.writes==n+failed and t.balance==n-failed)
        end
    end
    function t.credit(api,seat,reply)
        t.reply,t.balance,t.writes=reply,0,0
        api.Get_Default_Attribute_Value=function(_,key) assert(key=='TACTICALPRICE'); return 1 end
        api.Get_Player_Currency=function(id) assert(id==seat); return t.balance end
        api.Set_Player_Currency=function(id,value)
            assert(id==seat and math.abs(value-t.balance)==1)
            t.balance,t.writes=value,t.writes+1
        end
    end
    return t
end
return function(fixture,source,load,seeds)
    for seat=1,2 do
        local function run(p,reply)
            fixture(source,load,p.base,seat,false,seeds[1],true,nil,reply,p)
        end
        for _,base in ipairs({sample,unknown}) do
            run(probe(base,true),'decline')
            run(probe(base,false,true),'decline')
            run(probe(base,false),'decline')
        end
        for _,side in ipairs({'NORTH','SOUTH'}) do
            local file=folder..'TrenchTemplates/'..sample..'_TMP_'..side..'_000'
            local function bytes(suffix)
                local f=assert(io.open(file..suffix..'.lua','rb')); local v=f:read('*a'); f:close(); return v
            end
            assert(bytes('')==bytes('_PLAYER'))
        end
        for _,reply in ipairs({'accept','refuse'}) do run(probe(sample,false),reply) end
    end
    print('New-field controls: 10 sample + 6 unlisted; late controls and Y=0 omitted; sample credits 160/172')
end
