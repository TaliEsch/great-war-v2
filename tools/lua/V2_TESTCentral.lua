-- Strategic seat 12 only. Don't fall back to the Allies on a failed read.
return function()
    return assert(PG_Import('Libs.PGGame').Get_First_Player_Of_Faction(12), 'missing German seat')
end
