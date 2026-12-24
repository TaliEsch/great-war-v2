-- Ornes only. Two paid Basic 03 orders, not persistence restoration.
return function(player, x, y, angle)
    return PGServer.Request_Create_Structure(player, 'FIRING_TRENCH_BASIC_03', x, y, angle, false, false)
end
