-- V2_TEST: one read-only skirmish census. No inferred side from a name.
return function(player, visit)
    local set = assert(PGGame.Create_ObjectSet(), 'company set')
    PGGame.Collect_Objects_By_Classification(set, 'Company')
    for ref in PGGame.ObjectSet_Values(set) do
        if PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_Owner_Player(ref) == player then
            visit(ref)
        end
    end
end
