-- Private campaign leaves only. Stock Start selects by the AI's command Y, not by seat or team ID.
return function(window)
    assert(window == 'RIDGE' or window == 'VALE', 'unknown Thionville window')
    local prefix = 'TrenchTemplates.V2_THIONVILLE_' .. window .. '_TMP_'
    -- Do not chain the original: it can create forts before the age/count check in PRE_BATTLE.
    function FillTrenchDataByInstance()
        MapData.InstanceName = Get_Instance_Name()
        MapData.TrenchDataNorth = prefix .. 'NORTH_000'
        MapData.TrenchDataSouth = prefix .. 'SOUTH_000'
        MapData.UsePLayerTenchData = false
        MapData.TrenchDataNorthPlayer = nil
        MapData.TrenchDataSouthPlayer = nil
    end
end
