local function boards(map, reverse)
    local blue, red = { id = 31, side = 'Faction1' }, { id = 33, side = 'Faction2' }
    local units = {}
    local function site(name, player, x, y)
        local i = #units + 1
        units[i] = { id = i, player = player, name = name, x = x or i * 960, y = y or 0, alive = true }
    end
    site('Trench_HQ_Triangle', blue, map.homeX, map.homeY)
    site('Trench_HQ_Triangle', red, map.awayX, map.awayY)
    site('Firing_Trench_Basic_03', blue)
    site('Firing_Trench_Advanced', red)
    site('Communication_Trench_Triangle_Test', red)
    site('Trench_Spur_MG_Vickers_04', blue)
    site('Trench_Spur_Mortar_German', red)
    site('Trench_Spur_Obs_Balloon_Allies', blue)
    site('Trench_Connector_01', red)
    site('Supply Dump', red)
    local function sides()
        if reverse then
            return red, blue
        end
        return blue, red
    end
    return { units = units, sides = sides, blue = blue, link = {}, game = {} }
end

local function bindings(host)
    local g, units, link = host.game, host.units, host.link
    function g.Get_Object_By_Name(name)
        return units[({ PLAYER_COMMAND_TRENCH = 1, GERMAN_COMMAND_TRNCH = 2 })[name]]
    end
    function g.Is_Object_Valid(ref)
        return ref.alive ~= false
    end
    function g.Get_Object_ID(ref)
        return ref.id
    end
    function g.Get_Player_Faction(ref)
        return ref.side
    end
    function g.Get_Object_Type_Name(ref)
        return ref.name
    end
    function g.Get_Object_Owner_Player(ref)
        return ref.player
    end
    function g.Get_Object_X(ref)
        return ref.x
    end
    function g.Get_Object_Y(ref)
        return ref.y
    end
    function g.Get_Object_Facing()
        return 90
    end
    function g.Is_Object_In_State(ref, key)
        return key == 'CanGarrison' and (ref.id < 3 or ref.name:find('Firing_Trench', 1, true) == 1)
            or key == 'Damaged' and ref.id == 4
    end
    function g.Create_ObjectSet()
        return units
    end
    function g.Collect_Objects_By_Classification(set, name)
        assert(set == units and name == 'Building', 'expected all field buildings')
    end
    function g.ObjectSet_Values(set)
        local i = 0
        return function()
            i = i + 1
            return set[i]
        end
    end
    function link.Get_Trench_Occupied(id)
        return id == 2 or id == 4
    end
    function link.Get_Object_Health(id)
        if id < 3 then
            return 2000, 2000
        elseif id == 5 then
            return 600, 600
        end
        return id == 4 and 317.5 or 800, 800
    end
    function link.Get_Trench_Links(id)
        assert(id < 8, 'not a trench')
        local result = { { point = 0, links = {} } }
        if id < 6 then
            result[2] = { point = 1, links = {} }
        end
        if id == 3 then
            result[1].links[1] = { point = 1, id = 4 }
        end
        if id == 4 then
            result[2].links[1] = { point = 0, id = 3 }
        end
        return result
    end
end

local function failures(confirm, make, read)
    for _, bad in ipairs({
        function(h)
            h.units[2].name = 'Trench_Connector_02'
        end,
        function(h)
            h.units[2].x = 0
        end,
        function(h)
            h.units[1].alive = false
        end,
        function(h)
            h.units[4].name = 'Firing_Trench_Basic_06'
        end,
        function(h)
            h.units[7].name = 'Trench_Reserve_Bunker' -- one socket, not the required two
        end,
        function(h)
            h.units[7].name = 'Trench_Spur_Mine'
        end,
        function(h)
            h.units[5].name = 'Communication_Trench_Triangle'
        end,
        function(h)
            h.units[1].player = { id = h.blue.id }
        end,
        function(h)
            h.units[6].id = 3
        end,
        function(h)
            h.units[4].id = 32767
        end,
        function(h)
            h.link.Get_Trench_Links = function()
                return {}, 'ERR'
            end
        end,
        function(h)
            h.game.Is_Object_In_State = function()
                return 1
            end
        end,
    }) do
        local host = make()
        bad(host)
        confirm(not pcall(read, host))
    end
end

local function ammo_dumps(confirm, make, read, roster, env, field, rule, rt)
    local h = make()
    for _, army in ipairs({ 'German', 'Allies' }) do
        h.units[7].name = 'Trench_Spur_AmmoDump_' .. army .. '_01'
        confirm(read(h)[7].tag == 'U01')
        h.units[7].name = 'Trench_Spur_AmmoDump_' .. army
        local rep_u, out_u = roster.read(env, h, field, 'begin')
        confirm(rep_u.count == 8 and out_u[7] == nil and rule.fieldworks(rep_u, field, rt.util)[7].tag == 'U')
    end
end

-- Actual Prototype_Test object names, including mobile company wrappers
-- returned by Building. Unreadable works are not wrecks or whole-field losses.
local function names(confirm, make, read)
    for _, name in ipairs({ 'Trench_HQ_Triangle', 'Structure_Faction1_HQ_00_Spawn_Object' }) do
        local extra = make()
        extra.units[9].name = name
        confirm(not pcall(read, extra, 'end') and extra.trace:find('extra command', 1, true))
    end
    local duplicate = make()
    duplicate.units[4].x = duplicate.units[3].x
    confirm(not pcall(read, duplicate, 'deployment') and duplicate.trace == 'Field deployment doubled 3 4')
    local close = make()
    close.units[4].x = close.units[3].x + 1e-11
    confirm(#read(close, 'deployment') == 8 and not close.trace)
    local orphan = make()
    local sockets = orphan.link.Get_Trench_Links
    function orphan.link.Get_Trench_Links(id)
        local links = sockets(id)
        if id == 3 then
            links[1].links[1].id = 93
        end
        return links
    end
    local ok, why = pcall(read, orphan, 'end')
    confirm(not ok and why:find('unseen contact', 1, true))
    local h = make()
    h.units[1].name = 'Structure_Faction1_HQ_00_Spawn_Object'
    h.units[2].name = 'Structure_Faction2_HQ_00_Spawn_Object'
    h.units[5].name = 'Trench_Reserve_Bunker_02'
    for _, army in ipairs({ 'German', 'Allies' }) do
        h.units[6].name = 'Trench_Spur_MG_Concrete_' .. army .. '_02'
        h.units[7].name = 'Trench_Spur_Mortar_Concrete_' .. army
        local a = read(h)
        confirm(a[5].tag == 'R02' and a[6].tag == 'K02' and a[7].tag == 'L')
        h.units[7].name = 'Trench_Spur_AntiAir_' .. army .. '_05'
        confirm(read(h)[7].tag == 'D05')
    end
    h.units[1].name = h.units[2].name
    confirm(
        not pcall(read, h, 'begin')
            and h.trace:find('STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT 1 unidentified command', 1, true)
    )
    for _, gun in ipairs({
        'ARTILLERY_COMPANY_GERMAN_00',
        'ARTILLERY_COMPANY_BRITISH_00',
        'ARTILLERY_COMPANY_FRENCH_75_00',
        'LIGHT_FIELD_GUN_COMPANY_GERMAN_00',
    }) do
        h = make()
        h.units[4].name = 'TRENCH_' .. gun
        local works = read(h, 'end')
        confirm(#works == 7 and works[3].connections == '' and h.trace == 'Field end companies outside 1')
    end
    h = make()
    local health = h.link.Get_Object_Health
    function h.link.Get_Object_Health(id)
        if id ~= 4 then
            return health(id)
        end
    end
    local works = read(h, 'deployment')
    confirm(
        #works == 7
            and works[3].connections == ''
            and h.trace:find('partial FIRING_TRENCH_ADVANCED 4 unknown measurement', 1, true)
    )
    h.units[3].id = 32767
    confirm(not pcall(read, h, 'begin'))
end

local function test(confirm, fixture, source)
    local rule, base, rt, lib = fixture.mechanic('carry', source)
    local roster = lib('Roster')
    local env = { carry = rule, rt = rt }
    local map = lib('Mechanics/depth').field(lib('Mechanics/depthData'), 19, 2)
    local field = rule.battle(base, map, 18, 0, rt.util)
    local function make(reverse, field_map)
        local host = boards(field_map or map, reverse)
        bindings(host)
        function host.link.Log(level, line)
            confirm(level == 'INFO' and #line <= 512)
            host.trace = line
            return true
        end
        return host
    end
    local function read(host, phase)
        local report = roster.read(env, host, field, phase)
        return rule.fieldworks(report, field, rt.util)
    end
    for _, reverse in ipairs({ false, true }) do
        local host = make(reverse)
        local first = read(host)
        host.units[2].player = host.blue
        local closing = read(host)
        confirm(#first == 8 and first[2].side == 'F2' and closing[2].side == 'F1' and closing[2].occupied)
        confirm(first[3].tag == 'B03' and first[3].connections == '0:4:1' and first[4].connections == '1:3:0')
        confirm(first[4].occupied and first[4].hp == 317.5 and first[4].flags == '011')
        confirm(first[6].tag == 'M04' and first[7].tag == 'T' and first[8].tag == 'O')
    end
    names(confirm, make, read)
    ammo_dumps(confirm, make, read, roster, env, field, rule, rt)
    failures(confirm, make, read)
    return make
end

return test, boards, bindings
