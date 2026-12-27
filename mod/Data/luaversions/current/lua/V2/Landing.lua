-- Deployment-only adapter for Push. Caller binds this closure to one arrival
-- and releases it on phase change. No engine handles enter a campaign save.
local landing = { module = 'Landing' }
local names =
    { A = 'FIRING_TRENCH_ADVANCED', B = 'FIRING_TRENCH_BASIC', C = 'COMMUNICATION_TRENCH_TRIANGLE_TEST' }
local function typename(tag)
    assert(tag:match('^[ABC]$') or tag:match('^[ABC]0[1-5]$'), 'unknown placement')
    return names[tag:sub(1, 1)] .. (#tag == 1 and '' or '_' .. tag:sub(2))
end

local function matching(a, b)
    return type(a) == 'table'
        and a.ordinary == true
        and a.instance == b.instance
        and a.region == b.region
        and a.depth == b.depth
        and a.defender == b.defender
        and a.holder == b.holder
        and a.previous == b.previous
        and a.age == b.age
end

local function custody(env, host, target)
    local refs, seats, ids, game = {}, {}, {}, host.game
    local function bind(id, ref)
        assert(not refs[id] or refs[id] == ref, 'reused handle')
        refs[id] = ref
    end
    local function commands(check)
        local read, a, b, players = env.roster.direct(env, host, target, check)
        for ref, side in pairs(players) do
            local id = game.Get_Object_ID(ref)
            assert(not seats[side] or (seats[side] == ref and ids[side] == id), 'changed player')
            seats[side], ids[side] = ref, id
        end
        return a, b, read
    end
    local first, second, read = commands(bind)
    local function work(id)
        local ref = refs[id]
        if ref and game.Is_Object_Valid(ref) == true and game.Get_Object_By_ID(id) == ref then
            local item = read(ref)
            assert(item.id == id, 'changed id')
            return item
        end
    end
    local function anchors()
        local a, b = commands(function(id, ref)
            assert(refs[id] == ref, 'changed commands')
        end)
        assert(a == first and b == second, 'changed commands')
        return a, b
    end
    return seats, refs, work, anchors
end

local function fit(check, seat, name, x, y, angle)
    local ok, why, code = check(name, seat, x, y, angle)
    assert(
        type(ok) == 'boolean'
            and type(why) == 'string'
            and why ~= ''
            and type(code) == 'number'
            and code >= 0
            and code < 2 ^ 32
            and code == math.floor(code)
            and ok == (code == 0)
            and ok == (why == 'Success'),
        'unknown placement result'
    )
    if not ok then
        return false, why
    end
    return true
end

local function open(env, host, target, side)
    assert(env.carry.ordinary(target, env.rt.util), 'invalid field')
    assert(type(host.notice) == 'function', 'missing notice')
    local game, link = host.game, host.link
    local seats, refs, work, commands = custody(env, host, target)
    local function guard(field, owner)
        return (owner == side or side == 'both' and seats[owner] ~= nil)
            and matching(field, target)
            and matching(host.locate(), target)
            and host.guard() == true
    end
    local function ready(owner)
        commands()
        assert(guard(target, owner), 'lost deployment')
        return assert(seats[owner], 'unknown seat')
    end
    -- A return audit can observe the opponent's orders, never adopt them.
    local function snapshot()
        assert(side == 'both', 'not a return')
        local player, other = host.sides()
        local enemy = seats.F1 == other and 'F1' or 'F2'
        assert(ready(enemy) == other and host.human(player) == true and host.human(other) == false, 'not AI')
        local report = env.roster.read(env, host, target)
        return report, enemy
    end
    local function balances()
        return game.Get_Player_Supply(seats.F1), game.Get_Player_Supply(seats.F2)
    end
    local pending, placed = nil, {}
    local function preview(owner, tag, x, y, angle)
        pending = nil
        local seat = game.Get_Object_ID(ready(owner))
        local ok, why = fit(host.preview, seat, typename(tag), x, y, angle)
        if ok then
            pending = { owner = owner, tag = tag, x = x, y = y, angle = angle }
        end
        return ok, why
    end
    local function create(owner, tag, x, y, angle)
        local request = pending
        pending = nil
        assert(
            request
                and request.owner == owner
                and request.tag == tag
                and request.x == x
                and request.y == y
                and request.angle == angle,
            'stale preview'
        )
        local player = ready(owner)
        local ref, why = host.place(player, typename(tag), x, y, angle, false, true)
        -- A missing return is not evidence that no object was created.
        assert(ref and game.Is_Object_Valid(ref) == true and (why == nil or why == ''), 'unconfirmed creation')
        local id = game.Get_Object_ID(ref)
        assert(env.rt.util.integer(id, 1, 2147483647) and id ~= 32767 and not refs[id], 'bad creation ID')
        refs[id], placed[id] = ref, owner
        return id
    end
    local wounded = {}
    local function wound(id, hp, before)
        local owner = assert(placed[id], 'unplaced work')
        ready(owner)
        local w = assert(work(id), 'missing patient')
        assert(
            not wounded[id]
                and w.line == before
                and w.tag ~= 'H'
                and w.side == owner
                and w.flags:sub(1, 2) == '00'
                and not w.occupied
                and w.hp == w.maximum
                and hp > 0
                and hp < w.hp,
            'unsafe wound'
        )
        wounded[id] = true
        return host.wound(id, hp)
    end
    local function read(id)
        if not refs[id] then
            return nil, nil
        end
        local w = work(id)
        if not w then
            return nil, false
        end
        return w.line, true
    end
    local function log(message)
        return link.Log('INFO', message)
    end
    assert(guard(target, side) and (side == 'both' or seats[side]), 'wrong landing')
    return {
        guard = guard,
        commands = commands,
        read = read,
        snapshot = snapshot,
        balances = balances,
        preview = preview,
        create = create,
        wound = wound,
        notice = host.notice,
        log = log,
    }
end

---@param enabled boolean
---@param env table
---@param host table # guard proves live receipt, deployment and before-orders custody. locate rechecks the actual leaf.
---@param target table
---@param side string
---@return table?,string?
function landing.bind(enabled, env, host, target, side)
    if enabled ~= true or env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    local ok, result = pcall(function()
        return open(env, host, env.rt.util.copy(target), side)
    end)
    if ok then
        return result
    end
    return nil, tostring(result)
end
return landing
