-- Read only. No stored callbacks or player handles on a strategic save.
return function(saved, german)
    local game = PG_Import('Libs.PGGame')
    -- 11 is FACTION1_STRATEGIC in the stock Allied campaign.
    local player = german or assert(game.Get_First_Player_Of_Faction(11), 'no player')
    assert(game.Is_Player_Human(player) == true, 'missing campaign seat')
    local function count(entry)
        local data = entry and entry.root.slots.carry.data
        return data and data.report and #data.report.rows or 0
    end
    local july = saved.july and '/' .. count(saved.july) or ''
    return string.format(
        'M3 watch %s T%d Y%d M%d supply=%g gold=%g rows=%d/%d%s',
        saved.ticket,
        game.Get_Campaign_Game_Round(),
        game.Get_Campaign_Date_Year(),
        game.Get_Campaign_Date_Month(),
        assert(game.Get_Player_Currency(player), 'no supply'),
        assert(game.Get_Player_Strategic_Currency(player), 'no gold'),
        count(saved),
        count(saved.june),
        july
    )
end
