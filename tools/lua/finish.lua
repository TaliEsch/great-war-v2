-- Replay one private completion request; never run the game or infer a result.
local dir,source,selected,tier=arg[1],arg[2],arg[3],tonumber(arg[4])
local load,_,restricted=assert(loadfile('tools/lua/harness.lua'))()(source)
local function trial(winner,scale,variant,swap)
    local env=restricted and restricted:new():get_sandbox_env() or setmetatable({},{__index=_G})
    local log,phases={},0
    local a,b=swap and 1 or 0,swap and 0 or 1
    env.PG={IsLoad=variant=='load'}
    env.MapData={CurrentModeStringCheck='CAMPAIGN',
        SideAInfo={PlayerRef='A',TeamRef=a,FactionRef='Faction1'},
        SideBInfo={PlayerRef='B',TeamRef=b,FactionRef='Faction2'}}
    env.Get_Is_Campaign=function() return variant~='skirmish' end
    env.Get_Is_Human_Attacker=function() return variant~='defending' end
    env.Is_Player_Human=function(p) return p=='A' or variant=='two humans' end
    env.Get_Instance_Name=function() return variant=='leaf' and 'FAR_MAP_I_NORMAL_SIDE_A'
            or 'FAR_20x25_MAP_02_000_ALLIED_1916' end
    env.PGServer={Get_Current_Defender_Strategic_Region=function() return variant=='metz' and 20 or 32 end,
        Get_Current_Front_Battle_Count=function() return variant=='repeat' and 1 or 0 end,
        Get_Current_Front_Age=function() if variant=='unknown' then error('missing') end
            return variant=='june' and 18 or 17 end}
    if variant=='team' then env.MapData.SideBInfo.TeamRef=a end
    if variant=='role' then env.MapData.SideAInfo.FactionRef='Faction2' end
    local function record(name)
        return function(target,value)
            log[#log+1]=table.concat({phases,name,target,value},':')
            if variant=='fault' then error('interrupted') end
        end
    end
    env.Force_Team_Win,env.Force_Team_Loss=record('win'),record('loss')
    env.Client_Set_Victory_Scale=record('ui')
    if variant=='missing' then env.Force_Team_Loss=nil end
    env.GamePhaseStarted_Handler=function(_,extra)
        assert(extra=='forwarded')
        phases=phases+1
        return phases,nil,15
    end
    if dir then
        env.require=function(key)
            if key=='MapScripts.FAR_20x22_MAP_03' then return true end
            assert(key=='MapScripts.V2_Front' or key=='MapScripts.V2_TESTFinish')
            return load(dir..key:gsub('%.','/')..'.lua',env)
        end
        load(dir..'MapScripts/V2_Front'..(variant=='B' and 'B' or 'A')..'.lua',env)
    else
        load('tools/lua/V2_TESTFinish.lua',env)(winner,scale)
    end
    local function fire(phase)
        local n,x,y=env.GamePhaseStarted_Handler({PhaseName='GAME_PHASE_TACTICAL_'..phase},'forwarded')
        assert(n==phases and x==nil and y==15)
    end
    if variant~='early' then fire('PRE_BATTLE') end
    assert(#log==0)
    fire('BATTLE'); fire('PRE_BATTLE'); fire('BATTLE')
    if variant=='fault' then assert(#log==1); return end
    if variant then assert(#log==0,variant); return end
    local win,lose='A','B'
    if winner=='defender' then win,lose=lose,win; a,b=b,a end
    assert(table.concat(log,',')==('2:ui:%s:%d,2:ui:%s:%d,2:win:%d:%d,2:loss:%d:%d'):format(
        win,scale,lose,-scale,a,scale,b,-scale))
end
if dir then
    trial(selected,tier); trial(selected,tier,'B')
else
    for _,winner in ipairs({'attacker','defender'}) do
        for scale=1,2 do trial(winner,scale); trial(winner,scale,nil,true) end
    end
    trial('other',1,'winner'); trial('attacker',3,'tier')
end
for _,fault in ipairs({'load','skirmish','defending','two humans','leaf','metz','repeat','unknown','june',
                       'team','role','missing','early','fault'}) do
    trial(selected or 'attacker',tier or 1,fault)
end
print('TEST only: private finish requests, stock forwarding, refusals and one attempt (offline)')
