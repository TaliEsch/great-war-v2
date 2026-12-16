-- Pure diagnostic proposal. No registration, globals, timers or fallback.
-- Caller supplies pristine, independently authenticated stock tables, not module names.
local function copy(value)
    if type(value) ~= 'table' then
        return value
    end
    local result = {}
    for k, v in pairs(value) do
        result[k] = copy(v)
    end
    return result
end

local west, east = 'PLAYER_COMMAND_TRENCH', 'GERMAN_COMMAND_TRNCH'
local claims = { 'CAPTURE_POINT_ALLIED_01_000', 'CAPTURE_POINT_GERMAN_01_000', 'CAPTURE_POINT_GERMAN_02_000' }

return function(ctx, stock, allied)
    local g, ai, human = ctx.game, ctx.ai, ctx.human
    assert(ctx.stage == 'after_default_before_initialize' and ctx.fresh == true and not ctx.layout, 'ordering')
    assert(g.Get_Instance_Name() == 'V2_BELLICOURT_PROBE' and g.Get_Is_Campaign() == false, 'instance')
    local players, count = g.Create_ObjectSet(), 0
    g.Get_Players(players)
    local seen = {}
    for p in g.ObjectSet_Values(players) do
        assert((p == ai or p == human) and not seen[p], 'unexpected player')
        seen[p], count = true, count + 1
    end
    assert(count == 2, 'player count')
    assert(
        g.Get_Player_Faction(ai) == 'Faction1'
            and g.Is_Player_Human(ai) == false
            and g.Get_Player_Team_ID(ai) == 1
            and g.Get_Player_Faction(human) == 'Faction2'
            and g.Is_Player_Human(human)
            and g.Get_Player_Team_ID(human) == 0,
        'seat'
    )
    local function check_defaults()
        assert(
            stock.DisableOffense
                and stock.DisableAttack
                and stock.DisableDefense
                and not stock.Managers
                and not stock.AIPlayer
                and not next(stock.Events)
                and stock.AttackTargets.HQTrench == west
                and #stock.AttackTargets.Targets == 6
                and stock.Allocations.PreBattle.SpawnTarget == east,
            'expected pristine default'
        )
        assert(
            allied.AttackTargets.HQTrench == east
                and allied.Allocations.PreBattle.SpawnTarget == west
                and allied.Allocations.PreBattle.DefensiveUnits.COMPANY_INFANTRY_BRITISH,
            'wrong faction data'
        )
    end
    check_defaults()

    local ids = {}
    local function resolve(kind, name, owner, x, y, claim)
        local set = g.Create_ObjectSet()
        g.Collect_Objects_By_Type(set, kind)
        local found
        for obj in g.ObjectSet_Values(set) do
            assert(
                not found
                    and g.Is_Object_Valid(obj)
                    and g.Get_Object_Type_Name(obj):upper() == kind
                    and g.Get_Object_Name(obj) == name
                    and g.Get_Object_Owner_Player(obj) == owner
                    and g.Get_Object_X(obj) == x
                    and g.Get_Object_Y(obj) == y,
                'role: ' .. name
            )
            if claim then
                assert(g.Get_Capture_Point_Owning_Team(obj) == g.Get_Player_Team_ID(owner), 'claim team')
            end
            found = obj
        end
        local lookup = g.Get_Object_By_Name(name)
        assert(found and lookup and g.Is_Object_Valid(lookup), 'missing: ' .. name)
        local id = g.Get_Object_ID(found)
        assert(id and not ids[id] and id == g.Get_Object_ID(lookup), 'ambiguous: ' .. name)
        ids[id] = true
        return lookup
    end
    local own = resolve('STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT', west, ai, -8620, -380)
    resolve('STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT', east, human, 8660, -380)
    resolve('CAPTURE_POINT_ALLIED_01', claims[1], ai, -280, 8600, true)
    resolve('CAPTURE_POINT_GERMAN_01', claims[2], human, 320, 400, true)
    resolve('CAPTURE_POINT_GERMAN_02', claims[3], human, 0, -9220, true)

    local data = copy(stock)
    data.AttackTargets.HQTrench = east
    data.AttackTargets.MyHQTrench = own
    data.AttackTargets.Targets = copy(claims)
    -- Stock faction dictionaries only; leave disable flags, events and phase budget alone.
    data.Allocations.PreBattle = copy(allied.Allocations.PreBattle)
    data.AttackTargeting = copy(allied.AttackTargeting)
    data.AirMissions = copy(allied.AirMissions)
    return data
end
