-- Last resort after stock fill, never evidence for the campaign ledger.
local relief = {}
local armies = {
    ALLIED = { side = 'F1', faction = 'Faction1' },
    GERMAN = { side = 'F2', faction = 'Faction2' },
}
local pilots = {
    FAR_20X25_MAP_02_000_ALLIED = 'opening',
    FAR_20X25_MAP_02_000_ALLIED_1916 = 'opening',
    FAR_20X25_MAP_02_000_ALLIED_1918 = 'opening',
    V2_THIONVILLE_EXT_SLICE2_ALLIED_1916 = 'bezonvaux',
    V2_THIONVILLE_EXT_SLICE3_ALLIED_1916 = 'ornes',
}
-- Either army may hold either bank. The surveyed commands decide, never the
-- faction: P132b grid rows per bank, facing the enemy across the river.
local banks = {
    south = { tag = 'B03', heading = 'north', angle = 90.022003173828125, rear = -9980, front = -8380 },
    north = { tag = 'B', heading = 'south', angle = 269.97802734375, rear = 10820, front = 9220 },
}

local function bank(command)
    return banks[command > 0 and 'north' or 'south']
end

local function facing(f, side)
    local own, enemy = f.homeY, f.awayY
    if side == 'F2' then
        own, enemy = enemy, own
    end
    assert(type(own) == 'number' and type(enemy) == 'number' and own * enemy < 0, 'unknown bank')
    local b = bank(own)
    assert(f.chain[b.heading] == b.angle, 'wrong relief heading')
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
    assert(f.frame == (map.frame or 'wide'), 'wrong field frame')
    for key, value in pairs(map) do
        assert(f[key] == value, 'wrong field ' .. key)
    end
    local name = env.depthData.routes[f.region].sites[f.depth]
    return name, env.depthData.sites[name].relief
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
    local ok, why = t.adapter.preview(t.army.side, t.pose.tag, x, y, t.pose.angle)
    if ok == false and type(why) == 'string' and why ~= '' then
        return why:gsub('%c', ' '):sub(1, 80)
    end
    assert(ok == true and why == nil, 'uncertain preview')
end

local function offer(t, rows, x, y)
    guard(t)
    local here = x .. ',' .. y
    log(t, 'try ' .. here)
    local why = blocked(t, x, y)
    if why then
        log(t, 'blocked ' .. here .. ' ' .. why)
        return false
    end
    local id = 1
    while t.occupied[id] do
        id = id + 1
    end
    t.occupied[id] = { x = x, y = y }
    local row = t.env.carry.row(id, t.pose.tag, t.army.side, '001', false, x, y, t.pose.angle, 800, 800)
    rows[#rows + 1] = row .. '#'
    return true
end

local function pilot(t, rows, name)
    local f = t.field
    assert(pilots[f.instance] == name, 'no relief survey')
    -- P132b columns. Only the original fields have an alternate rank.
    local rear, front, limit = t.pose.rear, t.pose.front, math.abs(f.clearY)
    assert(math.abs(rear) < limit and math.abs(front) < limit, 'rows outside field')
    if not offer(t, rows, -3820, rear) then
        offer(t, rows, -3820, front)
    end
    if not offer(t, rows, 980, front) then
        offer(t, rows, 980, rear)
    end
end

local function length(list, limit, integer)
    assert(type(list) == 'table', 'missing relief list')
    local count = 0
    for key in pairs(list) do
        assert(integer(key, 1, limit), 'bad relief index')
        count = count + 1
    end
    for i = 1, count do
        assert(list[i] ~= nil, 'sparse relief list')
    end
    return count
end

-- Validate every pair before the first preview. Use the two ordinary grid
-- phases (tools/maps/fort_grid.py) and keep the entire Basic on its own bank.
local function checked(t, list, command)
    local f, integer = t.field, t.env.util.integer
    local bounds = { shift = 0, clearX = f.clearX, clearY = 0, height = -f.clearY }
    local pose = bank(command)
    local points = {}
    for i = 1, length(list, 3, integer) do
        local pair = list[i]
        assert(length(pair, 2, integer) == 2, 'bad relief pair')
        local x, y = pair[1], pair[2]
        assert(integer(x, -f.width, f.width) and integer(y, -f.height, f.height), 'bad relief centre')
        local u, v = x % 960, y % 1600
        assert((u == 500 and v == 420) or (u == 20 and v == 1220), 'off-grid relief')
        local work = { x = x, rawY = y, tag = pose.tag, angle = pose.angle }
        assert(t.env.frontier.shared(work, bounds, command > 0 and 1 or -1), 'wrong relief bank')
        for _, prior in ipairs(points) do
            assert(x ~= prior.x or y ~= prior.rawY, 'duplicate relief centre')
        end
        points[i] = work
    end
    return points
end

local function surveyed(t, rows, survey)
    assert(type(survey) == 'table', 'bad relief survey')
    for side in pairs(survey) do
        assert(side == 'F1' or side == 'F2', 'bad relief army')
    end
    local lines = { F1 = checked(t, survey.F1, t.field.homeY), F2 = checked(t, survey.F2, t.field.awayY) }
    local points = lines[t.army.side]
    assert(#points > 0, 'no relief sites')
    for _, point in ipairs(points) do
        offer(t, rows, point.x, point.rawY)
    end
end

local function plan(t, player)
    local f, env = t.field, t.env
    local name, survey = field(env, f)
    t.army = assert(armies[player], 'unknown army')
    guard(t)
    log(t, f.instance .. ' count=' .. f.previous .. ' after stock ' .. player)
    local report, works = snapshot(t)
    local rows = anchors(t, works)
    if not rows then
        guard(t)
        log(t, 'player line present')
        return nil
    end
    t.pose = facing(f, t.army.side)
    if survey == nil then
        pilot(t, rows, name)
    else
        surveyed(t, rows, survey)
    end
    if #rows == 2 then
        -- Both commands and no offer. A verified refusal ends restoration;
        -- an uncertain preview, lost lease or failed write must never do so.
        t.adapter.commands()
        guard(t)
        log(t, 'no clear sites')
        guard(t)
        return nil, true
    end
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
---@return table?,string?,boolean?,boolean? # Report, reason, existing line, all reserve sites refused.
function relief.plan(enabled, env, host, target, player, adapter)
    if enabled ~= true then
        return nil, 'disabled'
    end
    local t = { env = env, host = host, field = target, adapter = adapter, occupied = {} }
    local ok, result, noSites = pcall(plan, t, player)
    if ok then
        if noSites then
            return nil, 'no clear sites', false, true
        end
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
