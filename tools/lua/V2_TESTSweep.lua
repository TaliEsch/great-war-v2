-- A completed German surrender on this map awards six points, not just a win.
return function()
    local home, away = MapData.SideAInfo.CPoints, MapData.SideBInfo.CPoints
    return MapData.Override_Victory == true
        and MapData.Override_Victory_Value == 7
        and home.CPointsMax == 6
        and away.CPointsMax == 6
        and home.CPointsOwned == 6
        and away.CPointsOwned == 0
end
