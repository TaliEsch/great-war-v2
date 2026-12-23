-- Third depth only. No default seat for a German ticket.
return function(link, tag, side)
    if side then
        assert(side == 'GERMAN' and tag:match('^R19_[1-9]%d*$'), 'wrong attack')
        assert(link.Set_Native_Recreate(false, 19, 3, 'GERMAN') == true, 'Verdun refused')
        return
    end
    assert(link.Set_Native_Recreate(false, 32, 3) == true, 'Ornes refused')
    assert(link.Log('INFO', 'M3 requested Ornes ' .. tag) == true, 'missing request')
end
