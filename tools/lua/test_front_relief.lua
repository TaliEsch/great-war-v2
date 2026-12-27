-- Stock has already run. Use the real reader, Landing and Push throughout.
local function ports(t)
    local h, units, game = t.host, t.host.units, t.host.game
    for i = #units, 3, -1 do
        units[i] = nil
    end
    function game.Get_Object_By_ID(id)
        return units[id]
    end
    function game.Get_Object_Facing(ref)
        return ref.angle or 90
    end
    function game.Get_Player_Supply()
        return 75
    end
    function game.Is_Object_In_State(ref, key)
        return key == 'CanGarrison' and not ref.name:match('^Communication')
    end
    function h.link.Get_Object_Health(id)
        local hp = id <= 2 and 2000 or 800
        return hp, hp
    end
    function h.link.Get_Trench_Occupied(id)
        return units[id].occupied == true
    end
    function h.link.Get_Trench_Links(id)
        local other = units[id].peer
        local links = other and { { point = 0, id = other } } or {}
        return { { point = 0, links = links }, { point = 1, links = {} } }
    end
    function h.link.Log(level, text)
        assert(level == 'INFO' and #text <= 512, 'bad log')
        t.log = t.log .. text .. '\n'
        return true
    end
    function h.human(ref)
        return ref == t.player
    end
    function h.guard()
        return not t.closed
    end
    function h.locate()
        return t.field
    end
    function h.notice()
        error('unexpected notice')
    end
end

local function placement(t)
    local h, u = t.host, t.host.units
    function t.add(name, player, x, y, angle)
        local id = #u + 1
        local ref = { id = id, player = player, name = name, x = x, y = y, angle = angle }
        u[id] = ref
        return ref
    end
    function h.preview(name, id, x, y, angle)
        t.probes = t.probes + 1
        assert(name == t.name and id == t.player.id and angle == t.angle, 'wrong seat or pose')
        assert(t.north == (y > 0), 'wrong bank')
        if t.survey then
            local point = t.survey[(t.probes - 1) % #t.survey + 1]
            assert(x == point[1] and y == point[2], 'wrong surveyed centre')
        else
            assert(math.abs(x) < 5000, 'wrong flank')
        end
        if t.refuse and t.refuse(x, y, t.probes) then
            return false, 'No\nspace', 1
        end
        return true, 'Success', 0
    end
    function h.place(player, name, x, y, angle, charge, persist)
        assert(name == t.name and player == t.player and charge == false and persist == true, 'wrong placement')
        assert(angle == t.angle, 'wrong heading')
        t.writes = t.writes + 1
        local ref = t.add(name, player, x, y, angle)
        if not t.uncertain then
            return ref, ''
        end
    end
end

local function setup(env, make, german, region, depth, count, age)
    age = age or 18
    local map = assert(env.depth.field(env.depthData, region, depth, age, count))
    local t = { host = make(german, map), log = '', probes = 0, writes = 0, german = german }
    t.field = env.carry.battle(env.carryData, map, age, count, env.util)
    t.player, t.other = t.host.sides()
    -- The player's own surveyed command decides the bank, never the faction.
    t.north = (german and map.awayY or map.homeY) > 0
    t.angle = t.north and 269.97802734375 or 90.022003173828125
    t.name = 'FIRING_TRENCH_BASIC' .. (t.north and '' or '_03')
    ports(t)
    placement(t)
    t.adapter = assert(env.landing.bind(true, env, t.host, t.field, 'both'))
    t.army = german and 'GERMAN' or 'ALLIED'
    function t.plan()
        return env.relief.plan(true, env, t.host, t.field, t.army, t.adapter)
    end
    function t.push(report)
        return assert(env.push.back(true, env, t.adapter, t.field, report))
    end
    return t
end

local function land(confirm, t, count)
    local report = assert(t.plan())
    confirm(report.count == count + 2 and t.probes >= count and t.writes == 0, t.field.instance .. t.log)
    local step = t.push(report)
    confirm(step() == 'pending' and t.writes == count)
    confirm(step() == 'ready')
    for _ = 2, 10 do
        confirm(step() == 'audit')
    end
    local status, receipt = step()
    confirm(status == 'complete' and receipt.side == 'both' and not next(receipt.missing))
    local before = t.probes
    confirm(not t.plan() and t.probes == before and t.log:find('player line present', 1, true))
end

local function fields(confirm, fresh)
    for _, german in ipairs({ false, true }) do
        for _, field in ipairs({
            { 32, 1, 0 },
            { 32, 1, 9 },
            { 32, 2, 1 },
            { 32, 3, 5 },
            { 19, 2, 0 },
            { 19, 3, 1 },
        }) do
            local t = fresh(german, field[1], field[2], field[3])
            land(confirm, t, 2)
            confirm(t.log:find('count=' .. field[3], 1, true) and t.probes == 4)
        end
        -- A manned enemy firing trench with a reciprocal HQ joint is not
        -- ours to rebuild. Push filters that joint from its own projection.
        local t = fresh(german)
        local hq = t.host.units[german and 1 or 2]
        local enemy = t.add('Firing_Trench_Advanced', t.other, hq.x + 1920, hq.y)
        hq.peer, enemy.peer, enemy.occupied = enemy.id, hq.id, true
        t.add('Communication_Trench_Triangle_Test', t.player, -6200, 200)
        land(confirm, t, 2)
        confirm(hq.peer == enemy.id and enemy.peer == hq.id and enemy.occupied)
    end
end

local function copy(source)
    local result = {}
    for key, value in pairs(source) do
        result[key] = value
    end
    return result
end

-- The same surveyed fields, optionally with the French command on the north
-- bank, in a given frame.
local function variant(env, flip, frame)
    local data, sign = copy(env.depthData), flip and -1 or 1
    data.sites, data.routes = {}, {}
    for name, site in pairs(env.depthData.sites) do
        local s = copy(site)
        s.homeY, s.awayY = sign * site.homeY, sign * site.awayY
        data.sites[name] = s
    end
    for region, route in pairs(env.depthData.routes) do
        data.routes[region] = copy(route)
        data.routes[region].frame = frame
    end
    local e = copy(env)
    e.depthData = data
    return e
end

-- Either army on either bank, and the narrower frame: the rows follow the
-- player's own command and face the enemy across the river.
local function banks(confirm, env, make)
    for _, case in ipairs({ { true }, { true, 'compact' }, { false, 'compact' } }) do
        local e = variant(env, case[1], case[2])
        for _, german in ipairs({ false, true }) do
            for _, field in ipairs({ { 32, 1, 0 }, { 32, 3, 5 }, { 19, 2, 0 } }) do
                local t = setup(e, make, german, field[1], field[2], field[3])
                confirm(t.north == (case[1] ~= german) and t.field.frame == (case[2] or 'wide'))
                land(confirm, t, 2)
                local rear, front = t.north and 10820 or -9980, t.north and 9220 or -8380
                confirm(
                    t.log:find('try -3820,' .. rear .. '\n', 1, true)
                        and t.log:find('try 980,' .. front .. '\n', 1, true)
                )
                confirm(t.probes == 4 and t.writes == 2)
            end
        end
    end
end

local function alternatives(confirm, fresh)
    local t = fresh()
    t.add('TURRET_FORT_MACHINE_GUN_ALLIES', t.player, -3820, -9980)
    t.add('TURRET_FORT_CANNON_GERMAN', t.other, 6000, 9000)
    t.add('TURRET_FORT_CANNON_ALLIES', t.player, -5200, 7000)
    t.add('TURRET_FORT_MACHINE_GUN_GERMAN', t.other, 5400, 6100)
    t.refuse = function(x, y)
        return x == 980 and y == -8380
    end
    land(confirm, t, 2)
    confirm(t.probes == 5 and t.log:find('blocked %-3820,%-9980 building 3'))
    confirm(t.log:find('DF relief blocked 980,-8380 No space\n', 1, true))
    t = fresh()
    t.add('Firing_Trench_Basic', t.other, 2500, -8380).occupied = true
    t.add('Supply Dump', t.other, 980, -9980)
    land(confirm, t, 1)
    confirm(t.probes == 2 and t.log:find('planned=1', 1, true))
    local denied = fresh()
    denied.refuse = function()
        return true
    end
    local report, why, kept, blocked = denied.plan()
    confirm(not report and why == 'no clear sites' and not kept and blocked == true)
    confirm(denied.probes == 4 and denied.writes == 0)
    local _, n = denied.log:gsub('blocked', '')
    confirm(n == 4 and denied.log:find('no clear sites', 1, true))
end

local function refusals(confirm, fresh)
    for _, change in ipairs({
        function(t)
            t.closed = true
        end,
        function(t)
            t.army = 'F1'
        end,
        function(t)
            t.army = 'GERMAN'
        end,
        function(t)
            t.host.human = nil
        end,
        function(t)
            t.host.human = function()
                return true
            end
        end,
        function(t)
            t.adapter.guard = function(_, side)
                return side == 'F1'
            end
        end,
        function(t)
            t.field.instance = 'OTHER'
        end,
        function(t)
            t.field.region = 19
        end,
        function(t)
            t.field.ordinary = false
        end,
        function(t)
            t.host.units[2].player = t.player
        end,
        function(t)
            t.host.units[2].x = 0
        end,
        function(t)
            t.host.units[1].peer = 2
        end,
        function(t)
            t.host.units[1].peer, t.host.units[2].peer = 2, 1
        end,
        function(t)
            t.host.units[2] = nil
        end,
        function(t)
            t.adapter.read = function()
                return nil, false
            end
        end,
        function(t)
            t.adapter.commands = function()
                return 2, 1
            end
        end,
        function(t)
            t.add('Firing_Trench_Basic', t.player, 3500, 1000)
        end,
        function(t)
            t.add('Firing_Trench_Advanced_03', t.player, -1000, 0).occupied = true
        end,
        function(t)
            t.add('Firing_Trench_Unknown', t.other, 800, 3200)
        end,
        function(t)
            t.add('Supply Dump', t.other, nil, 100)
        end,
        function(t)
            t.host.link.Get_Object_Health = function()
                return nil
            end
        end,
        function(t)
            t.host.game.Collect_Objects_By_Classification = function()
                return false
            end
        end,
    }) do
        local t = fresh()
        change(t)
        local report, why, kept = t.plan()
        confirm(not report and why and t.probes == 0 and t.writes == 0)
        confirm((kept == true) == (why == 'player line present'))
        local stop = kept and 'DF relief player line present\n'
            or 'DF relief stop reason=relief need=valid got=' .. why .. '\n'
        confirm(t.log:sub(-#stop) == stop)
    end
end

-- A player trench can be enumerated before the command that lost custody.
local function outOfOrder(confirm, fresh, env)
    local t = fresh()
    t.add('Firing_Trench_Basic_03', t.player, 3500, 1000)
    local census = env.carry.census
    env.carry.census = function(...)
        local works = census(...)
        table.sort(works, function(a, b)
            return a.id > b.id
        end)
        return works
    end
    t.adapter.read = function()
        return nil, false
    end
    local report, why, kept = t.plan()
    env.carry.census = census
    confirm(not report and why == 'changed command' and not kept, why)
    confirm(t.probes == 0 and t.writes == 0)
end

local function changedDuringProbe(confirm, fresh)
    for _, change in ipairs({ 'phase', 'command' }) do
        local late = fresh()
        late.refuse = function(_, _, probe)
            if probe == 4 then
                if change == 'phase' then
                    late.closed = true
                else
                    late.host.units[1] = nil
                end
            end
            return true
        end
        local report, why, kept, blocked = late.plan()
        confirm(not report and why and not kept and not blocked and late.probes == 4 and late.writes == 0)
    end
end

local function uncertain(confirm, fresh)
    local t = fresh()
    t.adapter.preview = function()
        t.probes = t.probes + 1
        return nil, 'unknown'
    end
    confirm(not t.plan() and t.probes == 1 and t.log:find('uncertain preview', 1, true))
    t = fresh()
    t.host.preview = function()
        t.probes = t.probes + 1
        if t.probes == 1 then
            return true, 'Success', 0
        end
        return false, 'Success', 1
    end
    confirm(not t.plan() and t.probes == 2 and t.writes == 0)
    t = fresh()
    t.uncertain = true
    local step = t.push(assert(t.plan()))
    confirm(step() == 'stopped' and step() == 'stopped' and t.writes == 1)
    t = fresh()
    t.refuse = function(_, _, probe)
        return probe == 3
    end
    step = t.push(assert(t.plan()))
    confirm(step() == 'pending')
    local status, receipt = step()
    confirm(status == 'ready' and next(receipt.missing) and t.writes == 1 and t.probes == 4)
    confirm(not t.plan() and t.probes == 4)
end

-- Only the anchors are real. Use both lattice phases and distinct ordered
-- offers so wrong army, swapped axes and pilot reuse cannot pass by count.
local south = { { 3860, -6780 }, { -2380, -7580 }, { 20, -5180 } }
local north = { { -3340, 6820 }, { 2900, 7620 } }

local function delivered(confirm, t, expected)
    land(confirm, t, #expected)
    for i, pair in ipairs(expected) do
        local unit = t.host.units[i + 2]
        confirm(unit.x == pair[1] and unit.y == pair[2] and unit.player == t.player)
    end
end

local function unavailable(confirm, t)
    local report, why, kept = t.plan()
    confirm(not report and why and not kept and t.probes == 0 and t.writes == 0, t.log)
    confirm(t.log:find('stop reason=relief', 1, true), t.log)
end

local function damaged(confirm, fresh, site)
    for _, bad in ipairs({
        false,
        {},
        { F1 = south },
        { F1 = south, F2 = north, F3 = {} },
        { F1 = north, F2 = south },
        { F1 = south, F2 = { north[1], { 20, -5180 } } },
    }) do
        site.relief = bad
        unavailable(confirm, fresh())
    end
    for _, bad in ipairs({
        {},
        'missing',
        { [2] = south[1] },
        { south[1], south[2], south[3], { 20, -8380 } },
        { south[1], { 20, -5180, 0 } },
        { south[1], { 20 } },
        { south[1], { '20', -5180 } },
        { south[1], { 20, -5180.5 } },
        { south[1], { 20, -7580 } },
        { south[1], { 12500, -5180 } },
        { south[1], { 20, -14780 } },
        { south[1], north[1] },
        { south[1], south[1] },
    }) do
        site.relief = { F1 = bad, F2 = north }
        unavailable(confirm, fresh())
    end
end

local function surveyed(confirm, fresh, site)
    -- Explicit survey replaces even a pilot, including an empty side.
    local original = site.relief
    site.relief = { F1 = south, F2 = {} }
    unavailable(confirm, fresh(true))
    delivered(confirm, fresh(), south)
    site.relief.F2 = north
    delivered(confirm, fresh(true), north)
    local t = fresh()
    t.refuse = function(x)
        return x ~= south[2][1]
    end
    delivered(confirm, t, { south[2] })
    confirm(t.probes == 4)
    local denied = fresh(true)
    denied.refuse = function()
        return true
    end
    local report, why, kept, blocked = denied.plan()
    confirm(not report and why == 'no clear sites' and not kept and blocked == true)
    confirm(denied.probes == 2 and denied.writes == 0)
    t = fresh(true)
    t.add('Supply Dump', t.other, north[2][1], north[2][2])
    land(confirm, t, 1)
    confirm(t.probes == 2 and t.log:find('blocked 2900,7620 building 3', 1, true))
    t = fresh()
    t.field.chain.north = 90
    unavailable(confirm, t)
    t = fresh()
    t.uncertain = true
    local step = t.push(assert(t.plan()))
    confirm(step() == 'stopped' and step() == 'stopped' and t.writes == 1)
    damaged(confirm, fresh, site)
    site.relief = original
end

local function newFields(confirm, fresh, env)
    local route, sites = env.depthData.routes[19], env.depthData.sites
    local original, frame = route.sites[2], route.frame
    local site = env.util.copy(sites[original])
    local function visit(german)
        return fresh(german, 19, 2)
    end
    route.sites[2], sites.unfamiliar = 'unfamiliar', site
    unavailable(confirm, visit()) -- even the same leaf under another site key
    site.instance = 'V2_OTHER_FIELD'
    unavailable(confirm, visit(true))
    surveyed(confirm, visit, site)
    unavailable(confirm, visit())
    -- Étrépilly and Monthiers, with the Allied command on the north bank.
    for _, shape in ipairs({
        { 'standard', 7220, 11620, -9100, -10780, 'V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916' },
        { 'compact', -9580, 10820, 1460, -9180, 'V2_CHATEAU_THIERRY_D1_MONTHIERS_HILL193_1916' },
    }) do
        route.frame, site.homeX, site.homeY, site.awayX, site.awayY, site.instance = unpack(shape)
        site.relief = { F1 = north, F2 = south }
        local map = assert(env.depth.field(env.depthData, 19, 2))
        confirm(map.frame == shape[1])
        delivered(confirm, visit(), north)
        delivered(confirm, visit(true), south)
        -- Both centres lie inside the terrain; the first socket or
        -- second rear edge crosses the no-build strip on its frame.
        site.relief.F1 = map.frame == 'standard' and { { 10580, 7620 } } or { { 500, 13220 } }
        unavailable(confirm, visit())
        site.relief = nil
        unavailable(confirm, visit(true))
    end
    route.sites[2], route.frame, sites.unfamiliar = original, frame, nil
end

return function(confirm, fixture, source, make)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    rt.config.enabled = true
    local env = {
        rt = rt,
        util = rt.util,
        carry = carry,
        carryData = base,
        depth = lib('Mechanics/depth'),
        depthData = rt.util.copy(lib('Mechanics/depthData')),
        roster = lib('Roster'),
        landing = lib('Landing'),
        push = lib('Push'),
        frontier = lib('Frontier'),
        relief = lib('V2_Front_ReliefLine'),
    }
    local function fresh(german, region, depth, count)
        return setup(env, make, german or false, region or 32, depth or 2, count or 1)
    end
    confirm(not env.relief.plan(false))
    local t = fresh()
    rt.config.enabled = false
    confirm(not t.plan() and t.probes == 0)
    rt.config.enabled = true
    fields(confirm, fresh)
    banks(confirm, env, make)
    alternatives(confirm, fresh)
    refusals(confirm, fresh)
    outOfOrder(confirm, fresh, env)
    changedDuringProbe(confirm, fresh)
    uncertain(confirm, fresh)
    surveyed(confirm, fresh, env.depthData.sites.bezonvaux)
    newFields(confirm, fresh, env)
    local old = env.depthData
    env.depthData = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    for _, german in ipairs({ false, true }) do
        for _, age in ipairs({ 0, 18, 37 }) do
            local opening = setup(env, make, german, 32, 1, 0, age)
            confirm(opening.field.early == env.depthData.sites.opening.early)
            land(confirm, opening, 2)
        end
        local wrong = fresh(german, 32, 1, 0)
        wrong.field.early = 'UNKNOWN'
        unavailable(confirm, wrong)
    end
    for region, route in pairs(env.depthData.routes) do
        for level, name in pairs(route.sites) do
            if name ~= 'opening' and name ~= 'bezonvaux' and name ~= 'ornes' then
                local site = env.depthData.sites[name]
                for _, german in ipairs({ false, true }) do
                    local deployment = fresh(german, region, level)
                    deployment.survey = german and site.relief.F2 or site.relief.F1
                    delivered(confirm, deployment, deployment.survey)
                end
            end
        end
    end
    env.depthData = old
    env.reliefLine = env.relief
    return fresh, env
end
