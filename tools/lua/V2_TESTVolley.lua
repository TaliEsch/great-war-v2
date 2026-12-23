-- A hit is a lead for the live observer. A target in range, an anonymous
-- projectile, or a company that used to be in X is not firing evidence.
local companies = require('MapScripts.V2_TESTCompanies')
local function id(ref)
    assert(ref and PGGame.Is_Object_Valid(ref), 'missing object')
    local n = PGGame.Get_Object_ID(ref)
    assert(n and n >= 1 and n < 2 ^ 31 and n == math.floor(n) and n ~= 32767, 'bad ID')
    assert(PGGame.Get_Object_By_ID(n) == ref, 'stale ID')
    return n
end
local function occupant(t, ref)
    local w = t.sites[2]
    local x = assert(PGGame.Get_Object_By_ID(w.id), 'no trench')
    assert(id(x) == w.id and PGGame.Get_Object_Owner_Player(x) == t.a, 'lost trench')
    assert(
        PGGame.Get_Object_Type_Name(x):upper() == 'FIRING_TRENCH_BASIC_03'
            and PGGame.Get_Object_Facing(x) == w.angle,
        'not north'
    )
    assert(
        PGGame.Get_Object_Type_Name(ref):upper() == 'COMPANY_INFANTRY_FRENCH'
            and PGGame.Get_Object_Owner_Player(ref) == t.a,
        'not rifles'
    )
    assert(
        PGGame.Get_Trench_Occupied_By_Company(ref) == x and V2Engine.Get_Trench_Occupied(w.id) == true,
        'not in X'
    )
    local set = assert(PGGame.Create_ObjectSet(), 'occupants')
    PGGame.Get_Companies_Occupying_Trench(x, set)
    local count = 0
    for other in PGGame.ObjectSet_Values(set) do
        assert(other == ref, 'second occupant')
        count = count + 1
    end
    assert(count == 1, 'unconfirmed occupant')
    return id(ref)
end
local function company(ref)
    if PGGame.Get_Object_Classification(ref):upper() == 'COMPANY' then
        return ref
    end
    return PGGame.Get_Company_From_Object(ref)
end
local function source(t, data)
    local a, b = data.Attacker, data.Object
    if
        not a
        or not b
        or not (data.NewHealth >= 0 and data.OldHealth > data.NewHealth and data.OldHealth < math.huge)
    then
        return
    end
    if PGGame.Get_Object_Owner_Player(a) ~= t.a or PGGame.Get_Object_Owner_Player(b) ~= t.b then
        return
    end
    local shooter, target = company(a), company(b)
    if not shooter or not target or id(shooter) ~= t.rifle or PGGame.Get_Object_Owner_Player(target) ~= t.b then
        return
    end
    -- Build 17044257 Company_Objects.xml: all 75 French Infantry members are Unit_INF_French_00.
    if a ~= shooter and PGGame.Get_Object_Type_Name(a):upper() ~= 'UNIT_INF_FRENCH_00' then
        return
    end
    return shooter, target
end
local function loss(t, data)
    local shooter, target = source(t, data)
    if not shooter or not target then
        return
    end
    local a, b = data.Attacker, data.Object
    local x, y = PGGame.Get_Object_X(b), PGGame.Get_Object_Y(b)
    local north = PGGame.Get_Object_Y(target)
    assert(
        x
            and math.abs(x) <= 20000
            and y > t.sites[2].v + 500
            and y <= 20000
            and north > t.sites[2].v
            and north <= 20000,
        'not north'
    )
    if PGServer.Is_Target_Within_Company_Firing_Range(shooter, b) ~= true then
        return
    end
    assert(occupant(t, shooter) == t.rifle, 'moved')
    local victim = id(b)
    t.log(
        string.format(
            'loss tick=%d X=%d rifle=%d source=%d company=%d victim=%d at %.17g,%.17g %.17g->%.17g',
            t.clock,
            t.sites[2].id,
            t.rifle,
            id(a),
            id(target),
            victim,
            x,
            y,
            data.OldHealth,
            data.NewHealth
        )
    )
    t.show('X hit #' .. victim .. ' / check view')
    t.hit = true
end
local function begin(t)
    local only
    companies(t.a, function(ref)
        assert(not only, 'extra company')
        only = occupant(t, ref)
    end)
    assert(only, 'missing rifle')
    t.log('Begin X=' .. t.sites[2].id .. ' rifle=' .. only .. ' supply=' .. PGGame.Get_Player_Supply(t.a))
    t.show('X rifle #' .. only .. ' / watching')
    t.rifle, t.clock = only, 0
end
return function(t)
    local function changed(data)
        if t.stage == 'battle' and t.rifle and not t.hit then
            pcall(loss, t, data)
        end
    end
    assert(Register_Global_Signal('ObjectHealthChanged', changed), 'no health signal')
    return begin
end
