-- V2_TEST: the two-sided skirmish alone needs the second objective and opponent.
return function()
    local other = MapData.SideBInfo
    assert(Phase01_ObjectiveObjects.Bonus_02.Obj == 'designerTextListBoxrow2', 'missing row')
    assert(other.FactionRef == 'Faction2', 'wrong side')
    return other.PlayerRef
end
