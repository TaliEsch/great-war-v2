-- Private setup only. Load the entire player entry first, even on a return.
local armed = require('MapScripts.V2_MarchOrders')

local function fresh()
    assert(PG and not PG.IsLoad and Get_Is_Campaign() == true, 'not fresh campaign')
    assert(MapData.CurrentModeStringCheck == 'CAMPAIGN' and Get_Is_Human_Attacker() == true, 'not attacking')
    assert(Get_Instance_Name():upper() == 'FAR_20X25_MAP_02_000_ALLIED_1916', 'not stock opening')
    assert(PGServer.Get_Current_Defender_Strategic_Region() == 32, 'wrong region')
    assert(PGServer.Get_Current_Front_Age() == 17 and PGServer.Get_Current_Front_Battle_Count() == 0, 'not May')
    assert(type(armed) == 'function' and armed() == true, 'precache not armed')
end

local function seats()
    fresh()
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    assert(a.FactionRef == 'Faction1' and b.FactionRef == 'Faction2', 'wrong factions')
    assert(a.PlayerRef and b.PlayerRef and a.PlayerRef ~= b.PlayerRef, 'invalid players')
    assert(Is_Player_Human(a.PlayerRef) == true and Is_Player_Human(b.PlayerRef) == false, 'wrong seats')
    assert((a.TeamRef == 0 and b.TeamRef == 1) or (a.TeamRef == 1 and b.TeamRef == 0), 'wrong teams')
    return a, b
end

local function emit(text)
    assert(V2Engine.Log('INFO', 'March setup ' .. text) == true, 'log refused')
end

local function install()
    local victory = require('MapScripts.V2_TESTVictory')
    local sweep = require('MapScripts.V2_TESTSweep')
    assert(type(sweep) == 'function', 'missing result reader')
    local fire
    local function start()
        local one, two = seats()
        local human, enemy, team = one.PlayerRef, two.PlayerRef, one.TeamRef
        local accept, delivered = victory(function()
            local a, b = seats()
            assert(a.PlayerRef == human and b.PlayerRef == enemy and a.TeamRef == team, 'changed seats')
            return a, b
        end, sweep)
        emit('armed May points=3/3')
        fire = function()
            accept()
            emit('accept tick=60 points=3/3 sweep=' .. tostring(delivered()))
        end
    end
    local function check(phase)
        local action = fire
        fire = nil
        if phase == 'begin' then
            action = start
        end
        local ok, why = pcall(action)
        if not ok then
            local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'no action'
            pcall(emit, 'refused ' .. phase .. ' ' .. reason:sub(1, 64))
        end
        return ok
    end
    require('MapScripts.V2_TESTDeploy')(check, nil, 'setup')
end
if not pcall(install) then
    pcall(emit, 'refused installation')
end
