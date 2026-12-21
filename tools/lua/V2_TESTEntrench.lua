-- Installed on B only. Place consumes the campaign ticket and proves bare ground,
-- identity, both commands, balances and the transferred wound before calling us.
local used = false
return function(read, log)
    assert(not used, 'spent')
    used = true
    local group = 'designerTextListBox'
    local row = Phase01_ObjectiveObjects.Bonus_02.Obj
    assert(row == group .. 'row2' and type(Misc.ListBoxText_Set_Text) == 'function', 'no receipt row')
    local rt, root = require('MapScripts.V2_TESTSettlement').start(require, 'entrench')
    local before, a, b = read()
    local own, funds = PGGame.Get_Player_Currency(a), PGGame.Get_Player_Currency(b)
    assert(before == '1125/1050' and own == 1125 and funds == 1050, 'unexpected funds')
    rt.core.dispatch(rt, root, {
        kind = 'new_ground',
        round = 0,
        displaced = true,
        bare = true,
        attacker = PGGame.Get_Player_Faction(a),
        defender = PGGame.Get_Player_Faction(b),
        funds = funds,
    })
    local slot = root.slots.entrench
    assert(not slot.disabled and slot.data.allowance == 24, 'no allowance')
    log('reserve before ' .. before .. ' B +24')
    Misc.GiveTacticalSupply(b, 24)
    local after, first, second = read()
    log('reserve after ' .. after)
    assert(
        first == a
            and second == b
            and after == '1125/1074'
            and PGGame.Get_Player_Currency(a) == own
            and PGGame.Get_Player_Currency(b) == funds + 24,
        'unconfirmed change'
    )
    Misc.ListBoxText_Set_Text(group, row, 'New ground: defender +24 Supply', false)
    return after
end
