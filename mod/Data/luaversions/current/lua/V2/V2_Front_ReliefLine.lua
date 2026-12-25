-- Last resort after stock fill, never evidence for the campaign ledger.
local relief = {}
local armies = {
    ALLIED = { side = 'F1', faction = 'Faction1' },
    GERMAN = { side = 'F2', faction = 'Faction2' },
}
-- Either army may hold either bank. The surveyed commands decide, never the
-- faction: P132b grid rows per bank, facing the enemy across the river.
local banks = {
    south = { tag = 'B03', heading = 'north', rear = -9980, front = -8380 },
    north = { tag = 'B', heading = 'south', rear = 10820, front = 9220 },
}

local function bank(f, side)
    local own, enemy = f.homeY, f.awayY
    if side == 'F2' then
        own, enemy = enemy, own
    end
    assert(type(own) == 'number' and type(enemy) == 'number' and own * enemy < 0, 'unknown bank')
    local b = banks[own > 0 and 'north' or 'south']
    local limit = math.abs(f.clearY)
    assert(math.abs(b.rear) < limit and math.abs(b.front) < limit, 'rows outside field')
    return b
end

local function log(t, text)
    assert(t.adapter.log('DF relief ' .. text) == true, 'missing relief log')
end

local function guard(t)
    local h, a, f = t.host, t.adapter, t.field
    assert(a.guard(f, 'F1') == true and a.guard(f, 'F2') == true, 'lost deployment')
    local player, other = h.sides()
    assert(h.game.Get_Player_Faction(player) == t.army.faction, 'wrong player')
    assert(h.human(player) == true and h.human(other) == false, 'unknown roles')
    assert(not t.player or (player == t.player and other == t.other), 'changed players')
    t.player, t.other = player, other
end

local function field(env, f)
    assert(env.rt.config.enabled == true and env.carry.ordinary(f, env.util), 'disabled or trial')
    local map = assert(env.depth.field(env.depthData, f.region, f.depth, f.age, f.previous))
    for key, value in pairs(map) do
        assert(f[key] == value, 'wrong field ' .. key)
    end
end

-- Observe the same Building enumeration as strict Roster.read. Even fort
-- turrets, connectors and company wrappers outside Carry occupy space.
local function snapshot(t)
    local host, game = t.host, {}
    for key, value in pairs(host.game) do
        game[key] = value
    end
    function game.Get_Object_Type_Name(ref)
        local id = game.Get_Object_ID(ref)
        assert(game.Get_Object_By_ID(id) == ref, 'stale building')
        local x, y = game.Get_Object_X(ref), game.Get_Object_Y(ref)
        assert(type(x) == 'number' and type(y) == 'number', 'unknown building site')
        assert(math.abs(x) < math.huge and math.abs(y) < math.huge, 'invalid building site')
        t.occupied[id] = { x = x, y = y }
        return host.game.Get_Object_Type_Name(ref)
    end
    local h = { game = game, sides = host.sides, link = host.link }
    local report = t.env.roster.read(t.env, h, t.field)
    return report, t.env.carry.census(report, t.field, t.env.util)
end

local function anchors(t, works)
    local first, second = t.adapter.commands()
    local ids = { F1 = first, F2 = second }
    local tracked = { [first] = first, [second] = second }
    local rows, present = {}, false
    for _, w in ipairs(works) do
        local site = t.occupied[w.id]
        assert(site and site.x == w.x and site.y == w.rawY, 'unconfirmed work')
        if w.side == t.army.side and w.tag:match('^[AB]') then
            present = true
        end
        if w.tag == 'H' then
            assert(w.id == ids[w.side], 'wrong command')
            local row, held = t.adapter.read(w.id)
            assert(held == true and row == w.line, 'changed command')
            -- Push tracks only its own subgraph. Leave existing links in place.
            assert(t.env.carry.present(w, tracked) == '', 'linked commands')
            rows[#rows + 1] = w.line:match('^.-#')
        end
    end
    assert(#rows == 2, 'missing command')
    if not present then
        return rows
    end
end

local function blocked(t, x, y)
    -- Includes sockets, oblique neighbours and rounding. This is only a
    -- veto: a clear centre cannot substitute for a native placement check.
    for id, site in pairs(t.occupied) do
        if math.abs(x - site.x) <= 2000 and math.abs(y - site.y) <= 1200 then
            return 'building ' .. id
        end
    end
    local ok, why = t.adapter.preview(t.army.side, t.army.tag, x, y, t.angle)
    if ok == false and type(why) == 'string' and why ~= '' then
        return why:gsub('%c', ' '):sub(1, 80)
    end
    assert(ok == true and why == nil, 'uncertain preview')
end

local function flank(t, rows, x, preferred, alternate)
    for _, y in ipairs({ preferred, alternate }) do
        guard(t)
        local here = x .. ',' .. y
        log(t, 'try ' .. here)
        local why = blocked(t, x, y)
        if not why then
            local id = 1
            while t.occupied[id] do
                id = id + 1
            end
            t.occupied[id] = { x = x, y = y }
            local a = t.army
            rows[#rows + 1] = t.env.carry.row(id, a.tag, a.side, '001', false, x, y, t.angle, 800, 800) .. '#'
            return
        end
        log(t, 'blocked ' .. here .. ' ' .. why)
    end
end

local function plan(t, player)
    local f, env = t.field, t.env
    field(env, f)
    local army = assert(armies[player], 'unknown army')
    local b = bank(f, army.side)
    t.army = {
        side = army.side,
        faction = army.faction,
        tag = b.tag,
        heading = b.heading,
        rear = b.rear,
        front = b.front,
    }
    t.angle = f.chain[t.army.heading]
    guard(t)
    log(t, f.instance .. ' count=' .. f.previous .. ' after stock ' .. player)
    local report, works = snapshot(t)
    local rows = anchors(t, works)
    if not rows then
        guard(t)
        log(t, 'player line present')
        return nil
    end
    -- Two detached Basics, starting at the P132b grid columns, away from
    -- Map 02 fort groups. Try the other rank only on a definite veto.
    flank(t, rows, -3820, t.army.rear, t.army.front)
    flank(t, rows, 980, t.army.front, t.army.rear)
    assert(#rows > 2, 'no clear sites')
    assert(#works + #rows - 2 <= f.limit, 'field full')
    report.rows, report.count = rows, #rows
    local n, why = env.push.check(env, f, report)
    assert(n == #rows - 2, why or 'incomplete plan')
    log(t, player .. ' planned=' .. n)
    guard(t)
    return report
end

---@param enabled boolean # Caller has established last resort and no uncertain write.
---@param env table # Survey rules plus util, frontier and push.
---@param host table # Strict roster ports, human first, human(ref) and direct ID lookup.
---@param target table # Confirmed ordinary campaign field.
---@param player string # ALLIED or GERMAN, independent of attack/defence.
---@param adapter V2PushHost # Both leases on this deployment.
---@return table?,string?,boolean? # Push.back input or reason. True only for a verified existing line.
function relief.plan(enabled, env, host, target, player, adapter)
    if enabled ~= true then
        return nil, 'disabled'
    end
    local t = { env = env, host = host, field = target, adapter = adapter, occupied = {} }
    local ok, result = pcall(plan, t, player)
    if ok then
        if not result then
            return nil, 'player line present', true
        end
        return result
    end
    local reason = tostring(result):gsub('^.-:%d+: ', ''):gsub('%c', ' '):sub(1, 120)
    pcall(log, t, 'stop reason=relief need=valid got=' .. reason)
    return nil, reason
end

return relief
