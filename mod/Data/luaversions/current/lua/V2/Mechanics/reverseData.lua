-- Player bundle for the shared Parapet reducer. Never include the control's buttons.
---@type ParapetData
return {
    card = 'V2_REVERSE_PARAPET',
    price = 1,
    turn = 'V2_REVERSE_TURN',
    confirmTurn = 'V2_REVERSE_TURN_CONFIRM',
    leave = 'V2_REVERSE_KEEP',
    confirmLeave = 'V2_REVERSE_KEEP_CONFIRM',
    -- Native snaps of the two proven east-west footprints, not exact opposites.
    south = 269.97802734375,
    north = 90.022003173828125,
}
