-- Private skirmish smoke candidate. Base map rules; no historical setup.
require('MapScripts.FAR_20x22_MAP_03')
local instance = 'V2_BELLICOURT_00'
InstanceInfo = {
    GetTxtTagInstance = function()
        return 'TEXT_V2_BELLICOURT_00'
    end,
}

function FillTrenchDataByInstance()
    assert(not Get_Is_Campaign() and Get_Instance_Name() == instance, 'Bellicourt: instance')
    local human, ai = MapData.SideAInfo, MapData.SideBInfo
    assert(human.TeamRef and ai.TeamRef and human.TeamRef ~= ai.TeamRef, 'Bellicourt: teams')
    local sides = { [human.FactionRef] = human, [ai.FactionRef] = ai }
    local seen = {}
    local function bind(group, name, team, command)
        local slot, now = group[name], Get_Object_By_Name(name)
        assert(now and Is_Object_Valid(now), 'Bellicourt: absent ' .. name)
        local id = Get_Object_ID(now)
        assert(id and not seen[id] and Get_Object_Name(now) == name, 'Bellicourt: identity ' .. name)
        assert(Get_Capture_Point_Owning_Team(now) == team, 'Bellicourt: owner ' .. name)
        if command then
            assert(Get_Object_ID(command) == id, 'Bellicourt: command')
        end
        -- A spawner may have fired between script load and Start. Bind once,
        -- before the normal count and signal registration. Never swap an ID.
        if slot.obj_ref then
            assert(
                Is_Object_Valid(slot.obj_ref) and Get_Object_ID(slot.obj_ref) == id,
                'Bellicourt: changed ' .. name
            )
        end
        slot.obj_ref, seen[id] = now, true
    end
    local function side(s, group, direction, command, faction, count)
        assert(s and s.CTrenchObjRef and s.CTrenchMapLoc == direction, 'Bellicourt: start')
        bind(group.CommandTrenchIds, command, s.TeamRef, s.CTrenchObjRef)
        for n = 1, 3 do
            local name = 'CAPTURE_POINT_' .. faction .. '_0' .. n .. '_000'
            if n <= count then
                bind(group.ControlPointsIds, name, s.TeamRef)
            else
                assert(
                    not group.ControlPointsIds[name].obj_ref and not Get_Object_By_Name(name),
                    'Bellicourt: extra'
                )
                -- Surrender iterates every slot, unlike normal registration.
                -- Keep only the claims this fixed field actually supplies.
                group.ControlPointsIds[name] = nil
            end
        end
    end
    side(sides.Faction1, Faction1Control, 'SOUTH', 'PLAYER_COMMAND_TRENCH', 'ALLIED', 1)
    side(sides.Faction2, Faction2Control, 'NORTH', 'GERMAN_COMMAND_TRNCH', 'GERMAN', 2)
    MapData.InstanceName = instance
    local prefix = 'TrenchTemplates.' .. instance .. '_TMP_'
    MapData.TrenchDataNorth = prefix .. 'NORTH_000'
    MapData.TrenchDataSouth = prefix .. 'SOUTH_000'
    MapData.TrenchDataNorthPlayer = MapData.TrenchDataNorth .. '_PLAYER'
    MapData.TrenchDataSouthPlayer = MapData.TrenchDataSouth .. '_PLAYER'
    MapData.UsePLayerTenchData = true
end
