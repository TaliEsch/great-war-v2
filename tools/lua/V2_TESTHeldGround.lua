-- Private Held Ground TEST setup only. Loads the full player V2_MarchOrders entry first.
-- Acts ONLY on Battle 1 (previous == 0) of Verdun 19:2 (V2_VERDUN_D1_BOIS_DES_CAURES_1916):
-- shortens Battle 1 clock 1800 -> 45 s and flips A1 -> F2 and G1 -> F1 (exact 3-3 draw, HQs intact)
-- so Battle 2 returns cleanly to Verdun 19:2 under pure unmodified player code.
local armed = require('MapScripts.V2_MarchOrders')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'

local function emit(text)
    if type(V2Engine) == 'table' and type(V2Engine.Log) == 'function' then
        pcall(V2Engine.Log, 'INFO', 'HG TEST ' .. text)
    end
end

local function stop(reason, need, got)
    emit('stop reason=' .. reason .. ' need=' .. need .. ' got=' .. tostring(got):sub(1, 64))
end

local function battle1_eligible()
    if not PG or PG.IsLoad or Get_Is_Campaign() ~= true then
        return false
    end
    if MapData.CurrentModeStringCheck ~= 'CAMPAIGN' or Get_Is_Human_Attacker() ~= true then
        return false
    end
    if Get_Instance_Name():upper() ~= VERDUN_D1 then
        return false
    end
    return PGServer.Get_Current_Defender_Strategic_Region() == 19
        and PGServer.Get_Current_Front_Battle_Count() == 0
end

local function resolve_factions()
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    if type(a) ~= 'table' or type(b) ~= 'table' or not a.PlayerRef or not b.PlayerRef then
        return nil, nil
    end
    local allied, german
    if a.FactionRef == 'Faction1' and b.FactionRef == 'Faction2' then
        allied, german = a, b
    elseif a.FactionRef == 'Faction2' and b.FactionRef == 'Faction1' then
        allied, german = b, a
    else
        return nil, nil
    end
    if Is_Player_Human(german.PlayerRef) ~= true or Is_Player_Human(allied.PlayerRef) ~= false then
        return nil, nil
    end
    return allied, german
end

local function shorten_timer()
    if not battle1_eligible() then
        return false
    end
    if not resolve_factions() then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return false
    end
    local obj = Phase01_ObjectiveObjects and Phase01_ObjectiveObjects.MainObjective or nil
    if type(obj) ~= 'table' or obj.main_timer_count ~= 1800 then
        stop('timer', '1800', type(obj) == 'table' and obj.main_timer_count or type(obj))
        return false
    end
    obj.main_timer_count = 45
    emit('battle1 timer=45')
    return true
end

local function arm_state()
    return type(armed) == 'function' and tostring(armed()) or type(armed)
end

local function flip_flank_cps()
    if not battle1_eligible() then
        stop('ineligible', 'verdun_d1_battle1', Get_Instance_Name())
        return false
    end
    if type(armed) ~= 'function' or armed() ~= true then
        stop('unarmed', 'precache_armed', arm_state())
        return false
    end
    local allied, german = resolve_factions()
    if not allied or not german then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return false
    end
    local cp_a1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_ALLIED_01_000')
    local cp_g1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_GERMAN_01_000')
    if not cp_a1 or not cp_g1 then
        stop('missing_cp', 'a1_and_g1', (cp_a1 and 'a1' or 'nil') .. ',' .. (cp_g1 and 'g1' or 'nil'))
        return false
    end
    PGServer.Set_Capture_Point_Owning_Team(cp_a1, german.PlayerRef)
    PGServer.Set_Capture_Point_Owning_Team(cp_g1, allied.PlayerRef)
    emit('battle1 flip A1=F2 G1=F1 timer=45')
    return true
end

local function install()
    local stock = GamePhaseStarted_Handler
    if type(stock) ~= 'function' then
        stop('handler', 'GamePhaseStarted_Handler', type(stock))
        return
    end
    local shortened, flipped = false, false
    local function after(data, ...)
        if type(data) == 'table' then
            if data.PhaseName == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not shortened then
                local ok, done = pcall(shorten_timer)
                if not ok then
                    stop('timer_error', 'ok', done)
                end
                shortened = ok and done == true
            elseif data.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' and shortened and not flipped then
                flipped = true
                local ok, err = pcall(flip_flank_cps)
                if not ok then
                    stop('flip_error', 'ok', err)
                end
            end
        end
        return ...
    end
    function GamePhaseStarted_Handler(data, ...)
        return after(data, stock(data, ...))
    end
end

if not pcall(install) then
    stop('install_error', 'ok', 'failed')
end
