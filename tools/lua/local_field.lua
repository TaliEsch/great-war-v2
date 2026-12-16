-- OFFLINE probe, not a playable script. An assertion stops the callback, not
-- the match. Never register this in an instance. Only the sample on itself.
require('MapScripts.FAR_20x22_MAP_03')
local instance = 'PUB_20x25_MAP_01_00'
local tag = 'TEXT_NAME_PUB_20X25_MAP_01_00_CLN'
InstanceInfo = {
    GetTxtTagInstance = function()
        return tag
    end,
}

function FillTrenchDataByInstance()
    assert(not Get_Is_Campaign() and Get_Instance_Name() == instance, 'probe: instance')
    local human, ai = MapData.SideAInfo, MapData.SideBInfo
    assert(human.TeamRef and ai.TeamRef and human.TeamRef ~= ai.TeamRef, 'probe: teams')
    local sides = { [human.FactionRef] = human, [ai.FactionRef] = ai }
    local seen = {}
    local function check(group, name, team, command)
        local ref, now = group[name].obj_ref, Get_Object_By_Name(name)
        assert(ref and now and Is_Object_Valid(ref) and Is_Object_Valid(now), 'probe: absent')
        local id = Get_Object_ID(ref)
        assert(id and id == Get_Object_ID(now) and Get_Object_Name(now) == name, 'probe: changed')
        assert(not seen[id], 'probe: duplicate')
        seen[id] = true
        assert(Get_Capture_Point_Owning_Team(ref) == team, 'probe: owner')
        if command then
            assert(Get_Object_ID(command) == id, 'probe: command')
        end
    end
    local function side(s, group, direction, command, faction)
        assert(s and s.CTrenchObjRef and s.CTrenchMapLoc == direction, 'probe: start')
        check(group.CommandTrenchIds, command, s.TeamRef, s.CTrenchObjRef)
        local names = group.ControlPointsIds
        local prefix = 'CAPTURE_POINT_' .. faction .. '_0'
        for n = 1, 2 do
            check(names, prefix .. n .. '_000', s.TeamRef)
        end
        local third = prefix .. '3_000'
        assert(not names[third].obj_ref and not Get_Object_By_Name(third), 'probe: extra')
    end
    side(sides.Faction1, Faction1Control, 'SOUTH', 'PLAYER_COMMAND_TRENCH', 'ALLIED')
    side(sides.Faction2, Faction2Control, 'NORTH', 'GERMAN_COMMAND_TRNCH', 'GERMAN')
    MapData.InstanceName = instance
    local function templates(side_name)
        local ai_template = 'TrenchTemplates.' .. instance .. '_TMP_' .. side_name .. '_000'
        return ai_template, ai_template .. '_PLAYER'
    end
    MapData.TrenchDataNorth, MapData.TrenchDataNorthPlayer = templates('NORTH')
    MapData.TrenchDataSouth, MapData.TrenchDataSouthPlayer = templates('SOUTH')
    MapData.UsePLayerTenchData = true
end
