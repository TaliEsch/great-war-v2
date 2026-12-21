-- The first May battlefield has no captured trench. Exercise the card alone.
local function atX()
    return not PG.IsLoad
        and Get_Is_Campaign() == true
        and Get_Is_Human_Attacker() == true
        and MapData.CurrentModeStringCheck == 'CAMPAIGN'
        and Get_Instance_Name():upper() == 'FAR_20X25_MAP_02_000_ALLIED_1916'
        and PGServer.Get_Current_Defender_Strategic_Region() == 32
        and PGServer.Get_Current_Front_Age() == 17
        and PGServer.Get_Current_Front_Battle_Count() == 0
end

local function show(text)
    local group = 'designerTextListBox'
    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
    assert(row == group .. 'row2' and #text <= 38, 'unexpected order row')
    Misc.ListBoxText_Set_Text(group, row, text, false)
end

-- Supply and currency are distinct stock getters. Preserve the failed comparison
-- through the refusal instead of replacing it with a generic status in the same tick.
local difference
local function compare(side, supply, funds)
    if supply ~= funds then
        local known = type(funds) == 'number' and funds >= 0 and funds <= 999999 and funds == math.floor(funds)
        difference = side .. ' ' .. tostring(supply) .. '/' .. (known and tostring(funds) or '?')
        error('currency mismatch')
    end
end

local function balances()
    assert(atX(), 'wrong field')
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'wrong teams')
    local own, other = PGGame.Get_Player_Supply(a), PGGame.Get_Player_Supply(b)
    assert(
        type(other) == 'number' and other >= 0 and other <= 999999 and other == math.floor(other),
        'bad balance'
    )
    assert(own == 1253, 'unexpected supply')
    compare('A', own, PGGame.Get_Player_Currency(a))
    compare('B', other, PGGame.Get_Player_Currency(b))
    return own, a
end

return function(install)
    local function log(tag)
        show('Drill ' .. tag .. (difference and ' ' .. difference or ''))
    end
    local prompt = install(function(check, _, price)
        local supply = check()
        assert(price == 1, 'wrong price')
        show('Drill TURN + OK / ' .. supply .. ' / paid 0')
    end, log)
    -- Follow the stock skirmish question's five-second delay, in completed ticks.
    local tick, count = CTrenchPauseTimer, 0
    local function after(...)
        if count < 5 then
            count = count + 1
            if count == 5 then
                pcall(prompt, balances)
            end
        end
        return ...
    end
    function CTrenchPauseTimer(...)
        return after(tick(...))
    end
end
