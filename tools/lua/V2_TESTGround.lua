-- Private campaign leaves only. Stock Start selects by the AI's command Y, not by seat or team ID.
-- Northward pilot: visit order is the reverse of geometry generation.
local leaves = {
    VALE = 'V2_THIONVILLE_ALLIED_1916',
    RIDGE = 'V2_THIONVILLE_ALLIED_1918',
    ORNES = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916',
    ADVANCE = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916',
}
return function(window)
    assert(type(FillTrenchDataByInstance) == 'function', 'load V2_Front before Ground')
    local leaf = assert(leaves[window], 'unknown Thionville window')
    local stem = (window == 'ADVANCE' or window == 'ORNES') and leaf or 'V2_THIONVILLE_' .. window
    local prefix = 'TrenchTemplates.' .. stem .. '_TMP_'
    -- Do not chain the original: it can create forts before the age/count check in PRE_BATTLE.
    function FillTrenchDataByInstance()
        local id = Get_Instance_Name()
        assert(type(id) == 'string' and id:upper() == leaf, 'wrong Thionville window for this leaf')
        MapData.InstanceName = id
        MapData.TrenchDataNorth = prefix .. 'NORTH_000'
        MapData.TrenchDataSouth = prefix .. 'SOUTH_000'
        MapData.UsePLayerTenchData = false
        MapData.TrenchDataNorthPlayer = nil
        MapData.TrenchDataSouthPlayer = nil
    end
end
