-- Arrival controls shared by the read-only and placement pilots.
local function players()
    assert(not PG.IsLoad and Get_Is_Campaign() == true and Get_Is_Human_Attacker() == true, 'not fresh')
    assert(Get_Instance_Name():upper() == 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916', 'wrong field')
    assert(
        PGServer.Get_Current_Defender_Strategic_Region() == 32
            and PGServer.Get_Current_Front_Battle_Count() == 1
            and PGServer.Get_Current_Front_Age() == 18,
        'wrong visit'
    )
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'bad players')
    assert(
        PGGame.Get_Player_Faction(a) == 'Faction1' and PGGame.Get_Player_Faction(b) == 'Faction2',
        'bad sides'
    )
    return a, b
end

local function balances()
    local a, b = players()
    local function amount(side)
        local n = PGGame.Get_Player_Supply(side)
        assert(type(n) == 'number' and n >= 0 and n <= 999999 and n == math.floor(n), 'unknown supply')
        return tostring(n)
    end
    return amount(a) .. '/' .. amount(b), a, b
end

local function empty(link, connectors, names, log, phase)
    phase = phase or 'early'
    log(link, phase .. ' hq=2 sockets=' .. connectors .. ' work=none')
    for name, total in pairs(names) do
        log(link, phase .. ' type ' .. name .. ' ' .. total)
        if name:find('TRENCH', 1, true) or name:find('WIRE', 1, true) or name:find('FORT_GUN', 1, true) then
            assert(name == 'TRENCH_CONNECTOR_01_02' or name == 'TRENCH_CONNECTOR_01_05', 'old work')
        end
    end
    assert(names.TRENCH_CONNECTOR_01_02 == 2 and names.TRENCH_CONNECTOR_01_05 == 2, 'not four HQ ends')
end

return { balances = balances, empty = empty }
