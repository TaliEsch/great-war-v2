-- Real packet validation, fake native scenery. No game hooks installed.
local function july(rule, data, util)
    local start = util.copy(data)
    start.ornes, start.recovery, start.roster, start.limit = true, true, true, 192
    start.shift, start.controlHP, start.nextY, start.northY = 22400, 401.5, -9980, 12420
    local cfg = rule.third(rule.second(start, util), util)
    local function packet(west, east, north)
        local rows = {}
        local function row(id, tag, side, x, y, hp)
            local flags = hp == 800 and '001' or '011'
            rows[#rows + 1] = rule.row(id, tag, side, flags, id == 1, x, y, 90, hp, 800) .. '#'
        end
        row(1, 'H', 'F1', 4820, -9980, 800)
        row(2, 'H', 'F2', 6740, 12420, 800)
        row(3, 'B03', 'F1', -3820, -9980, west)
        row(4, 'B03', 'F1', 980, -8380, east)
        row(5, 'A02', 'F2', -7180, 3620, north)
        row(6, 'B03', 'F2', 10100, 6820, north)
        return {
            instance = cfg.instance,
            age = 19,
            region = 32,
            depth = 3,
            previous = 2,
            count = #rows,
            rows = rows,
        }
    end
    return function(west, east, north)
        return { cfg = cfg, state = { opening = packet(800, 800, 700), report = packet(west, east, north) } }
    end
end

-- German May: east already wounded at Begin. Only later damage counts.
local function may(rule, data, util, closing)
    local cfg = util.copy(data)
    cfg.verdun, cfg.restart, cfg.roster, cfg.limit = true, true, true, 192
    cfg.region, cfg.route.region, cfg.depth, cfg.controlHP = 19, 19, 2, 317.5
    cfg.instance, cfg.route.start = data.route.next, data.route.next
    cfg.homeX, cfg.homeY, cfg.awayX = 4820, -9980, 6740
    cfg.nextY, cfg.northY, cfg.shift = -9980, 12420, 22400
    local function packet(side, east)
        local rows = {}
        local function add(tag, owner, pose, hp)
            local flags = hp == 800 and '001' or '011'
            rows[#rows + 1] = rule.row(
                #rows + 1,
                tag,
                owner,
                flags,
                false,
                pose.x,
                pose.y,
                pose.angle or 90,
                hp,
                800
            ) .. '#'
        end
        add('H', side, { x = cfg.homeX, y = cfg.homeY }, 800)
        add('H', 'F2', { x = cfg.awayX, y = cfg.awayY }, 800)
        add('B03', side, cfg.purchases[1], 800)
        add('B03', side, cfg.purchases[2], east)
        return {
            instance = cfg.instance,
            age = 17,
            region = 19,
            depth = 2,
            previous = 0,
            count = #rows,
            rows = rows,
        }
    end
    return { cfg = cfg, state = { opening = packet('F1', 317.5), report = packet('F2', closing) } }
end

local function field(leaf, fault)
    local game, server, made, env = {}, {}, {}, {}
    local host = { game = game, server = server }
    function host.fresh()
        return fault ~= 'load' and not (fault == 'late' and #made == 1)
    end
    function game.Get_Instance_Name()
        return leaf:lower()
    end
    function game.Get_Is_Campaign()
        return fault ~= 'skirmish'
    end
    function game.Get_Is_Human_Attacker()
        return true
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
        return fault == 'reuse' and 1 or ref.id
    end
    function game.Get_Object_By_ID(id)
        if fault ~= 'stale' then
            return made[id]
        end
    end
    function game.Get_Object_Owner_Player()
        return env
    end
    function game.Get_Object_Classification()
        return fault == 'class' and 'Building' or 'Decoration'
    end
    function game.Get_Object_Type_Name(ref)
        return ref.name:upper()
    end
    function game.Get_Object_X(ref)
        return ref.x
    end
    function game.Get_Object_Y(ref)
        return fault == 'snap' and 0 or ref.y
    end
    return host, made
end

return function(confirm, fixture, source)
    local rule, data, rt, lib = fixture.mechanic('carry', source)
    local craters, battle = lib('Craters'), july(rule, data, rt.util)
    local south, north = data.route.finish, data.route.next
    local function visit(leaf, fault, expected, ...)
        local host, made = field(leaf, fault)
        local place = craters(host, rule, rt.util)
        local ok, result = place(...)
        confirm(ok == (expected >= 0), result)
        confirm(not ok or result == expected)
        confirm(not place(...) and #made == math.abs(expected), fault)
        return made
    end
    local hits = battle(699, 317.5, 600)
    local other = battle(800, 121, 700)
    visit(south, nil, 0)
    visit(north, nil, 0, battle(800, 317.5, 700))
    local a = visit(south, nil, 6, hits, other, hits)
    local b = visit(north, nil, 9, other, hits)
    confirm(a[1].x == -3489 and a[1].y == 10302 and a[4].x == 2649)
    for i, item in ipairs(a) do
        local peer = b[i]
        confirm(
            peer.name == item.name
                and peer.angle == item.angle
                and item.x == peer.x
                and item.y - peer.y == 22400
        )
    end
    confirm(b[7].x == -5391 and b[7].y == 4422)
    visit(south, 'reverse', 0, may(rule, data, rt.util, 317.5))
    local june = visit(south, 'reverse', 3, may(rule, data, rt.util, 300))
    confirm(june[1].x == a[4].x and june[1].y == a[4].y)
    visit(south, 'blocked', 3, hits, other)
    visit(south, 'reuse', -2, hits)
    visit(south, 'lost', -3, hits)
    for _, fault in ipairs({ 'late', 'throw', 'nil', 'class', 'snap', 'stale' }) do
        visit(south, fault, -1, hits, other)
    end
    local function reject(leaf, fault, ...)
        local host, made = field(leaf, fault)
        confirm(not craters(host, rule, rt.util)(...) and #made == 0, fault)
    end
    for _, fault in ipairs({ 'reverse', 'same', 'first', 'skirmish', 'load' }) do
        reject(south, fault, hits)
    end
    reject('elsewhere', nil, hits)
    reject(north, nil, hits, nil, other)
    local bad = battle(699, 317.5, 700)
    bad.state.report.rows[2] = 'partial'
    reject(south, nil, hits, bad)
    local moved = battle(800, 317.5, 600)
    moved.state.report.rows[5] = moved.state.report.rows[5]:gsub('7180', '7181')
    visit(north, nil, 0, moved)
    local nested, made = field(south)
    local once = craters(nested, rule, rt.util)
    local calls = 0
    nested.fresh = function()
        calls = calls + 1
        confirm(not once(hits))
        return true
    end
    confirm(once(hits) and #made == 3 and calls == 4)
    confirm(hits.state.opening.rows[4]:match('|800|800#$'))
end
