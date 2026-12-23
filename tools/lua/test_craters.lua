local function field(leaf, fault)
    local game, server, made, env = {}, {}, {}, {}
    local host = { game = game, server = server }
    function host.fresh()
        return fault ~= 'load'
            and not (fault == 'late' and #made == 1)
            and not (fault == 'ended' and host.settled)
    end
    function game.Get_Instance_Name()
        return leaf:lower()
    end
    function game.Get_Is_Campaign()
        return fault ~= 'skirmish'
    end
    function game.Get_Is_Human_Attacker()
        return fault ~= 'defence'
    end
    function server.Get_Current_Defender_Strategic_Region()
        return fault == 'reverse' and 19 or 32
    end
    function server.Get_Current_Front_Age()
        return fault == 'reverse' and 18 or fault == 'same' and 19 or 21
    end
    function server.Get_Current_Front_Battle_Count()
        return fault == 'reverse' and 1 or fault == 'first' and 0 or 3
    end
    function game.Get_Environment_Player()
        return env
    end
    function game.Create_ObjectSet()
        return {}
    end
    function game.Collect_Objects_In_Range_Of_Point(set, x, y, r)
        assert(r == 1350, 'small survey')
        if fault == 'survey' then
            return false
        end
        if fault == 'exception' then
            error('survey')
        end
        set.blocker = fault == 'blocked' and x == -3240 and y == 10440 and {} or nil
    end
    function game.ObjectSet_Values(set)
        return function()
            return set.blocker
        end
    end
    function server.Create_Object(owner, name, x, y, angle, population)
        assert(owner == env and population == false, 'not neutral')
        local ref = { id = #made + 1, name = name, x = x, y = y, angle = angle }
        made[#made + 1] = ref
        if fault == 'throw' then
            error('unknown')
        end
        if fault == 'nil' then
            return nil
        end
        return ref
    end
    function game.Is_Object_Valid(ref)
        return ref == env or (ref == made[ref.id] and not (fault == 'lost' and ref.id == 1 and #made > 1))
    end
    function game.Get_Object_ID(ref)
        if fault == 'absent' then
            return nil
        end
        if fault == 'sentinel' then
            return 32767
        end
        return fault == 'reuse' and 1 or ref.id
    end
    function game.Get_Object_By_ID(id)
        if fault ~= 'stale' then
            return made[id]
        end
    end
    function game.Get_Object_Owner_Player()
        if fault ~= 'owner' or not host.settled then
            return env
        end
    end
    function game.Get_Object_Classification()
        return host.settled and fault == 'class' and 'Building' or 'Decoration'
    end
    function game.Get_Object_Type_Name(ref)
        return host.settled and fault == 'mesh' and 'OTHER' or ref.name:upper()
    end
    function game.Get_Object_X(ref)
        if host.settled and fault ~= 'no X' then
            return ref.x
        end
    end
    function game.Get_Object_Y(ref)
        if host.settled then
            return fault == 'snap' and 0 or ref.y
        end
    end
    function game.Get_Object_Facing(ref)
        if host.settled then
            return fault == 'rotation' and ref.angle + 1 or ref.angle
        end
    end
    return host, made
end

-- Synthetic pairs, independent of any campaign's packet format. Before is
-- the real start of combat, after any artificial wound in a TEST caller.
local south = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
local north = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916'
local other = 'FAR_20X25_MAP_02_000_ALLIED_1916'
local function result(instance, x, y, before, after, tag)
    return {
        instance = instance,
        region = 32,
        age = 19,
        x = x,
        y = y,
        before = before,
        after = after,
        tag = tag or 'B03',
    }
end

local function history()
    return {
        result(south, -2860, 4420, 800, 799),
        result(south, 2900, 4420, 800, 710),
        result(north, -3820, -9980, 800, 699),
        result(north, 980, -8380, 317.5, 121),
        result(north, -11500, -3580, 800, 420, 'A'),
        result(north, -7180, 3620, 700, 600, 'A02'),
    }
end

local function returns(confirm, visit)
    local rows = history()
    local a = visit(south, nil, 12, rows)
    local b = visit(north, 'defence', 12, rows)
    confirm(a[1].x == -3729 and a[1].y == 2298 and a[4].x == 1089 and a[4].y == 3942)
    confirm(b[1].x == -3489 and b[1].y == -12098 and b[4].x == 2649)
    confirm(b[7].x == -9849 and b[7].y == -4782 and b[10].x == -5391 and b[10].y == 4422)
    for i = 1, 6 do
        local item, peer = a[i + 6], b[i]
        confirm(
            peer.name == item.name
                and peer.angle == item.angle
                and item.x == peer.x
                and item.y - peer.y == 22400
        )
    end
    local hits = { rows[3], rows[4], rows[3] }
    visit(south, 'blocked', 3, hits)
    local repeated = visit(south, nil, 6, hits)
    confirm(repeated[1].x == a[7].x and repeated[4].x == a[10].x)
    -- Both approaches can see a scar from the other side of the same physical front.
    local east = result(north, 980, -8380, 317.5, 300)
    east.age = 17
    local june = visit(south, 'reverse', 3, { east })
    confirm(june[1].x == a[10].x and june[1].y == a[10].y)
    east.region = 19
    visit(south, nil, 3, { east })
    visit(south, 'reverse', 3, { east })
    east.after = 317.5
    visit(south, 'reverse', 0, { east })
    visit(north, nil, 3, { result(north, 980, -8380, 800, 700) })
    confirm(rows[4].before == 317.5)
end

local function refusals(confirm, visit, bind)
    local hits = { history()[3] }
    visit(south, nil, 0, {})
    visit(north, nil, 0, { result(north, 10100, 6820, 800, 0) })
    for _, tag in ipairs({ 'H', 'C', 'M', 'O', 'A99', 'Building' }) do
        visit(north, nil, 0, { result(north, 980, -8380, 800, 0, tag) })
    end
    visit(south, 'reuse', -2, hits)
    for _, fault in ipairs({ 'lost', 'class', 'snap', 'rotation', 'owner', 'mesh', 'ended', 'no X' }) do
        visit(south, fault, -3, hits)
    end
    for _, fault in ipairs({
        'late',
        'throw',
        'nil',
        'stale',
        'absent',
        'sentinel',
    }) do
        visit(south, fault, -1, hits)
    end
    local function reject(leaf, fault, facts)
        local once, made = bind(leaf, fault)
        confirm(not once(facts) and not once(hits) and #made == 0, fault)
    end
    for _, fault in ipairs({ 'reverse', 'same', 'first', 'skirmish', 'load', 'survey', 'exception' }) do
        reject(south, fault, hits)
    end
    reject('elsewhere', nil, hits)
    reject(other, nil, hits)
    reject(north, nil, { hits[1], nil, hits[1] })
    reject(south, nil, { hits[1], result(other, 980, -8380, 317.5, 0) })
    local bad = history()[4]
    bad.after = nil
    reject(south, nil, { hits[1], bad })
    local once, made, host = bind(south)
    local calls = 0
    host.fresh = function()
        calls = calls + 1
        confirm(not once(hits))
        return true
    end
    confirm(once(hits) and #made == 3 and calls == 4)
end

return function(confirm, fixture, source, load, restricted, dir)
    local rule, cfg, rt, _, _, sandbox = fixture.mechanic('craters', source)
    rt.modules = { { rule = rule, data = cfg } }
    local function bind(leaf, fault)
        local host, made = field(leaf, fault)
        local env = restricted and restricted:new():get_sandbox_env() or sandbox()
        env.PGGame, env.PGServer = host.game, host.server
        local bridge = load(dir .. 'MapScripts/V2_Craters.lua', env)
        return bridge(rt, function()
            return host.fresh()
        end), made, host
    end
    local function visit(leaf, fault, expected, rows)
        local once, made, host = bind(leaf, fault)
        local ok, n = once(rows)
        if expected > 0 or expected == -3 then
            confirm(ok and type(n) == 'function' and #made == math.abs(expected), fault)
            confirm(not once(rows))
            local verify = n
            host.settled = true
            ok, n = pcall(verify)
            confirm(not pcall(verify), 'receipt reused')
        end
        confirm(ok == (expected >= 0), n)
        confirm(not ok or n == expected, n)
        confirm(not once(rows) and #made == math.abs(expected), fault)
        return made
    end
    confirm(not rt.config.enabled and not rt.config.effects)
    local off, made = bind(south)
    confirm(not off(history()) and #made == 0)
    rt.config.enabled = true
    confirm(not rule.valid({ [7] = true }, cfg, 0, rt.util))
    confirm(not rule.valid({ [1] = false }, cfg, 0, rt.util))
    returns(confirm, visit)
    refusals(confirm, visit, bind)
end
