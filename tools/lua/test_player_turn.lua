-- Real rules and two simulated deployments. No field entry imports the order.
local function points(first, other, there)
    local rows = { { point = 0, links = {} }, { point = 1, links = {} } }
    if other then
        rows[first + 1].links[1] = { id = other, point = there }
    end
    return rows
end
local function digs(s, list, p, trench)
    if s.free then
        s.from, s.to = 'FIRING_TRENCH_BASIC_03', 'FIRING_TRENCH_BASIC'
        list[31].name, list[30].name = s.from, s.from
        list[31].x, list[31].y = 980, 14020
        list[30].x, list[30].y = -3820, 12420
        list[32] = trench(32, 'TRENCH_CONNECTOR_01', 20, 14020)
        list[33] = trench(33, 'TRENCH_CONNECTOR_01_03', 1940, 14020)
    end
    if s.replay then
        list[31].x = 980.02734375
        list[p.id], p.id, list[53] = nil, 53, p
        s.seat.player = p.id
        list[31].hp, list[31].id = 317.5, 79
        list[79], list[31] = list[31], nil
        s.funds = 1125
    end
    local east = list[s.replay and 79 or 31]
    s.east = east.x
end
local function field(s, fixture, reverse)
    local trench, g, _, one, two = fixture.work_fixture(0, 0)
    local p = reverse and two or one
    local list = { [p.id] = p }
    g.Get_Object_By_ID = function(id)
        return list[id]
    end
    s.player, s.game, s.trench, s.list = p, g, trench, list
    s.seat =
        { side = reverse and 'F2' or 'F1', heading = reverse and 'south' or 'north', player = p.id, works = {} }
    local base = reverse and 'FIRING_TRENCH_ADVANCED' or 'FIRING_TRENCH_BASIC'
    s.from = base .. (reverse and '_03' or '')
    s.to = base .. (reverse and '' or '_03')
    s.oldAngle, s.newAngle = 269.97802734375, 90.022003173828125
    if reverse then
        s.oldAngle, s.newAngle = s.newAngle, s.oldAngle
    end
    list[31] = trench(31, s.from, 100, 800)
    list[31].owner, list[31].facing, list[31].hp, list[31].Damaged = p, s.oldAngle, 401.5, true
    list[30] = trench(30, s.from, -1820, 800)
    list[30].owner, list[30].facing, list[30].hp = p, s.oldAngle, 800
    list[32] = trench(32, 'TRENCH_CONNECTOR_02C_02', -860, 800)
    list[33] = trench(33, 'TRENCH_CONNECTOR_01_02', 1060, 800)
    list[34] = trench(34, 'TRENCH_CONNECTOR_01_05', -2780, 800)
    digs(s, list, p, trench)
    g.Collect_Objects_In_Range_Of_Point = function(set, x)
        set.objects = { list[x > s.east and 33 or x < -2000 and 34 or 32] }
    end
    g.Get_Player_Currency = function()
        return s.funds
    end
    g.Get_Player_Supply = function()
        return s.funds
    end
end
local function network(s)
    local function link(id)
        local a, b = s.left, s.right
        if s.free or not a or not b then
            return points()
        end
        local function point(n)
            local north = s.list[n].facing < 180
            if n == a then
                return north and 1 or 0
            end
            return north and 0 or 1
        end
        local other = id == a and b or a
        if s.fault == 'lost link' and s.sales > 0 and id == a then
            return points()
        end
        return points(point(id), other, point(other))
    end
    s.links = link
    local function work(id)
        local ref = s.list[id]
        local tag = ref.name:match('ADVANCED') and 'A' or 'B'
        if ref.facing < 180 then
            tag = tag .. '03'
        end
        local rows = link(id)
        local peers = {}
        for _, endPt in ipairs(rows) do
            for _, edge in ipairs(endPt.links) do
                peers[#peers + 1] = { peer = edge.id }
            end
        end
        local w = {
            id = id,
            tag = tag,
            side = s.seat.side,
            flags = ref.Damaged and '011' or '001',
            occupied = false,
            x = ref.x,
            rawY = ref.y,
            angle = ref.facing,
            hp = ref.hp,
            maximum = 800,
            connections = s.carry.ends(id, rows, s.util, tag):sub(2),
            peers = peers,
        }
        w.line = s.carry.row(id, tag, w.side, w.flags, false, w.x, w.rawY, w.angle, w.hp, 800)
            .. '#'
            .. w.connections
        return w
    end
    s.work = work
    s.left, s.right = 30, s.replay and 79 or 31
    s.census = function()
        if s.sales > s.accepted then
            s.scans = s.scans + 1
            if s.clock < 10 then
                error('early scan')
            end
            if s.clock < 12 or s.fault == 'short' then
                return
            end
        end
        local result = { [s.left] = work(s.left), [s.right] = work(s.right) }
        if s.fault == 'moved' and s.sales > 0 then
            result[s.right].rawY = 799
        elseif s.fault == 'stale receipt' and s.sales > 0 then
            result[s.right].line = s.seat.works[31].line
        end
        return result
    end
    s.seat.works = s.census()
end
local function writes(s, confirm)
    local list = s.list
    s.health = function(id)
        return list[id].hp, 800
    end
    s.occupied = function()
        return s.manned
    end
    s.sell = function(id)
        confirm(id == s.right or id == s.left)
        s.retired = list[id]
        list[id].expired = true
        list[id] = nil
        if id == s.right then
            s.right = nil
        else
            s.left = nil
        end
        s.sales = s.sales + 1
        if s.fault == 'nested' then
            s.select(30)
        elseif s.fault == 'deselected' then
            s.actions.unselect(s.player.id, id)
        end
        if s.fault == 'refund' then
            s.funds = s.funds + 1
        end
        return true
    end
    s.preview = function(name, player)
        confirm(player == s.player.id)
        if s.fault == 'blocked' and name == s.to then
            return false, 'blocked', 7
        end
        return true, 'Success', 0
    end
    s.place = function(player, name, x, y, angle)
        confirm(player == s.player and y == s.retired.y)
        s.requests = s.requests + 1
        if s.fault == 'refuse' and name == s.to then
            return nil, 'declined'
        end
        if s.fault == 'unclear' then
            return nil
        end
        confirm((name == s.to and angle == s.newAngle) or (name == s.from and angle == s.oldAngle))
        local id = (s.replay and 2397 or 40) + s.requests
        local ref = s.trench(id, name, x, y)
        ref.y = y - (s.fault == 'offset' and 0.05 or 0.0234375)
        ref.facing, ref.owner, ref.hp = angle, player, 800
        list[id] = ref
        if x == s.east then
            s.right = id
        else
            s.left = id
        end
        if s.fault == 'occupied' then
            s.manned = true
        end
        return ref
    end
    s.wound = function(id, hp)
        s.wounds = s.wounds + 1
        confirm(list[id].hp == 800 and hp == s.retired.hp)
        list[id].hp, list[id].Damaged = hp, true
        return true
    end
    s.debit = function(player, amount)
        confirm(player == s.player and amount == 1 and s.clock >= 12)
        s.bills = s.bills + 1
        if s.fault ~= 'debit' then
            s.funds = s.funds - amount
        end
    end
end
local function setup(t, reverse, fault, ordinary, bind)
    local s = {
        carry = t.carry,
        util = t.util,
        funds = 2,
        clock = 0,
        stops = 0,
        offers = 0,
        manned = false,
        accepted = 0,
        sales = 0,
        requests = 0,
        wounds = 0,
        bills = 0,
        scans = 0,
        fault = fault,
        free = fault == 'unlinked' or fault == 'release',
        replay = fault == 'release',
    }
    field(s, t.fixture, reverse)
    network(s)
    writes(s, t.confirm)
    s.human = function(player)
        return player == s.player and fault ~= 'ai'
    end
    s.stop = function(reason)
        s.stops, s.reason = s.stops + 1, reason
    end
    s.guard = function(locked)
        return not (locked and fault == 'unlocked')
    end
    s.show = function(card)
        s.offers = s.offers + 1
        s.card = card
    end
    s.changed = function(id, w, turned)
        t.confirm(id == s.retired.id and s.retired.expired)
        t.confirm(w.id == s.left or w.id == s.right)
        t.confirm(w.rawY == s.retired.y - 0.0234375)
        s.accepted, s.turned = s.accepted + 1, turned
        return true
    end
    if ordinary then
        s.refusals = 0
        s.declined = function(why, id, phase)
            s.phase, s.declinedID, s.why = phase, id, why
            s.refusals = s.refusals + 1
        end
    end
    local actions
    if bind then
        actions = bind(s)
    else
        actions = t.turn.open(true, s, s.seat, s.carry, t.rt)
    end
    s.actions = actions
    s.select = function(id)
        actions.select(s.player.id, id or 31)
    end
    s.choose = function(button)
        actions.answer(s.card, 'V2_REVERSE_' .. button)
    end
    s.buy = function()
        s.choose('TURN')
        s.choose('TURN_CONFIRM')
    end
    s.wait = function(n)
        for _ = 1, n do
            s.clock = s.clock + 1
            actions.tick()
        end
    end
    return s
end
-- P211a: a second map click released East without either card answer.
-- Replay it before trying P211b's one confirmed turn and delayed payment.
local function release(t, confirm)
    local s = setup(t, true, 'release', true)
    s.actions.select(53, 79)
    s.actions.unselect(53, 79)
    confirm(s.offers == 1 and s.stops == 0 and s.sales == 0 and s.funds == 1125, 'lost East on release')
    s.select(30)
    s.choose('TURN_CONFIRM')
    s.actions.answer('V2_TURN_AT_X', 'V2_REVERSE_TURN')
    s.choose('TURN')
    s.actions.unselect(53, 79)
    s.choose('KEEP_CONFIRM')
    confirm(s.offers == 1 and s.stops == 0 and s.sales == 0 and s.bills == 0)
    return s
end
local function paid(t, confirm)
    local s = release(t, confirm)
    s.choose('TURN_CONFIRM')
    s.select(30)
    s.wait(9)
    s.actions.answer('V2_TURN_AT_X', 'V2_REVERSE_TURN_CONFIRM')
    confirm(s.sales == 1 and not s.list[79] and s.left == 30 and s.bills == 0)
    s.wait(2) -- The first two settlement reads are short; the order still owns its card.
    s.select(2398)
    s.actions.answer('V2_TURN_AT_X', 'V2_REVERSE_TURN')
    s.wait(1)
    confirm(s.offers == 1 and s.sales == 1)
    local east = s.census()[2398]
    confirm(east.hp == 317.5 and east.tag == 'B' and east.side == 'F2' and east.connections == '')
    confirm(s.bills == 1 and s.funds == 1124 and s.accepted == 1)
    confirm(s.stops == 0 and s.refusals == 0)
end
local function keep(t, s)
    s.select(99)
    s.actions.select(333, 31)
    s.manned = true
    s.select()
    s.manned = false
    t.confirm(s.offers == 0 and s.stops == 0)
    s.select()
    s.choose('KEEP')
    s.choose('KEEP_CONFIRM')
    s.choose('TURN_CONFIRM')
    t.confirm(s.sales == 0 and s.offers == 1 and s.card == 'V2_REVERSE_PARAPET')
end
local function orders(t, reverse, ordinary)
    local s = setup(t, reverse, nil, ordinary)
    keep(t, s)
    s.select()
    s.buy()
    s.wait(9)
    t.confirm(s.sales == 1 and s.wounds == 1)
    t.confirm(s.bills == 0 and s.scans == 0)
    s.wait(2)
    t.confirm(s.scans == 2 and s.bills == 0)
    s.wait(1)
    t.confirm(s.accepted == 1 and s.turned and s.bills == 1 and s.funds == 1)
    s.clock = 0
    s.select(30)
    if ordinary then
        s.choose('TURN_CONFIRM')
        t.confirm(s.sales == 1 and s.bills == 1)
    end
    s.buy()
    s.wait(12)
    s.select(31)
    s.select(s.right)
    t.confirm(s.offers == 3 and s.sales == 2 and s.wounds == 1)
    t.confirm(s.bills == 2 and s.accepted == 2 and s.stops == 0)
end
-- No site or purchase-count assumptions: six isolated captures in one deployment.
local function several(t, confirm)
    local s = setup(t, true, 'unlinked', true)
    local sites, scan = {}, s.census
    s.census = function()
        if scan() then
            local result = {}
            for _, id in pairs(sites) do
                local live = s.list[id] and id or s.right
                result[live] = s.work(live)
            end
            return result
        end
    end
    s.game.Collect_Objects_In_Range_Of_Point = function(set, x, y)
        local id = 2 * math.floor(y + 0.5) + (x > s.east and 1 or 0)
        s.list[id] = s.list[id] or s.trench(id, 'TRENCH_CONNECTOR_01', x, y)
        set.objects = { s.list[id] }
    end
    local wounds = { 0.5, 751.125, 800, 80, 444.5, 131.25 }
    s.funds = #wounds
    for i, hp in ipairs(wounds) do
        local id, y = 300 + i, 1800 * i
        local ref = s.trench(id, s.from, s.east, y)
        ref.owner, ref.facing, ref.hp, ref.Damaged = s.player, s.oldAngle, hp, hp < 800
        sites[y], s.list[id] = id, ref
    end
    for _, id in pairs(sites) do
        s.seat.works[id] = s.work(id)
    end
    for i, hp in ipairs(wounds) do
        s.clock, s.right = 0, 300 + i
        s.select(s.right)
        s.buy()
        s.wait(12)
        confirm(s.accepted == i and s.bills == i and s.list[s.right].hp == hp, s.reason or tostring(i))
        sites[1800 * i] = s.right
    end
    confirm(s.stops == 0 and s.funds == 0 and s.wounds == 5)
end
local function restoration(t, confirm)
    for _, fault in ipairs({ 'blocked', 'refuse' }) do
        local s = setup(t, true, fault)
        s.select()
        s.buy()
        s.wait(30)
        confirm(s.sales == 1 and s.wounds == 1 and s.accepted == 1 and s.turned == false and s.bills == 0)
        confirm(s.requests == (fault == 'refuse' and 2 or 1) and s.list[s.right].name == s.from)
    end
end
-- Only a fully observed free replacement can take another order. Neither
-- the old ID nor an old Continue can apply to the restored work.
local function restore(t, confirm)
    for _, fault in ipairs({ 'blocked', 'refuse' }) do
        local s = setup(t, false, fault, true)
        s.select()
        s.buy()
        s.wait(12)
        local restored = s.right
        confirm(
            s.phase == 'restored'
                and s.declinedID == 31
                and s.why == (fault == 'blocked' and 'blocked' or 'declined')
        )
        confirm(restored ~= 31 and s.refusals == 1 and s.turned == false and s.bills == 0)
        s.select(31)
        confirm(s.offers == 1 and s.list[restored].hp == 401.5)
        s.fault, s.clock = nil, 0
        s.select(restored)
        s.choose('TURN_CONFIRM')
        confirm(s.offers == 2 and s.sales == 1)
        s.buy()
        s.wait(12)
        confirm(s.accepted == 2 and s.turned and s.stops == 0)
        confirm(s.bills == 1 and s.refusals == 1 and s.right ~= restored)
    end
end
local function invalid(s, reason)
    local ref = s.list[31]
    if reason == 'funds' then
        s.funds = 3 -- still affordable, but not the quoted wallet
    elseif reason == 'manned' then
        s.manned = true
    elseif reason == 'owner' then
        ref.owner = s.list[30]
    elseif reason == 'reused' then
        local copy = {}
        for k, v in pairs(ref) do
            copy[k] = v
        end
        s.list[31] = copy
    elseif reason == 'lost' then
        ref.expired = true
    elseif reason == 'hp' then
        ref.hp = 399.25
    elseif reason == 'joint' then
        s.list[32].x = -859.875
    elseif reason == 'custody' then
        s.seat.works[31] = nil
    elseif reason == 'guard' then
        s.guard = function()
            return false
        end
    else
        s.census = function() end
    end
end
local function expired(t, confirm)
    local reasons = { 'funds', 'manned', 'owner', 'reused', 'lost', 'hp', 'joint', 'custody', 'guard', 'short' }
    for _, reason in ipairs(reasons) do
        local s = setup(t, true, nil, true)
        s.select()
        s.choose('TURN')
        local ref, work, census, guard = s.list[31], s.seat.works[31], s.census, s.guard
        invalid(s, reason)
        s.choose('TURN_CONFIRM')
        s.buy()
        confirm(s.refusals == 1 and s.stops == 0 and s.sales == 0 and s.bills == 0, reason)
        confirm(s.phase == 'pre-sale' and s.declinedID == 31 and #s.why > 0 and #s.why <= 80)
        if reason == 'funds' then
            confirm(s.why == 'price changed')
        end
        s.list[31], s.seat.works[31], s.census, s.guard = ref, work, census, guard
        ref.owner, ref.expired, ref.hp, s.list[32].x, s.manned = s.player, false, 401.5, -860, false
        s.select()
        s.buy()
        s.wait(12)
        confirm(s.offers == 2 and s.sales == 1 and s.bills == 1 and s.stops == 0, reason)
    end
end
local function interrupted(t, confirm)
    for _, choice in ipairs({ 'KEEP', 'TURN', false }) do
        local s = setup(t, true, nil, true)
        s.select()
        if choice then
            s.choose(choice)
        end
        s.actions.close()
        s.choose('TURN_CONFIRM')
        s.choose('KEEP_CONFIRM')
        s.select(30)
        s.buy()
        s.wait(12)
        confirm(s.offers == 1 and s.stops == 0 and s.sales == 0 and s.bills == 0)
    end
    local s = setup(t, false, nil, true)
    local scan = s.census
    s.census = function()
        if s.refusals == 1 then
            error('no\nsurvey ' .. ('!'):rep(100))
        end
    end
    s.select()
    confirm(s.refusals == 1 and s.offers == 0 and s.stops == 0)
    confirm(s.phase == 'quote' and s.declinedID == 31 and s.why == 'short survey')
    s.select()
    confirm(s.why == 'no survey ' .. ('!'):rep(70) and s.refusals == 2)
    s.census = scan
    s.select()
    confirm(s.offers == 1 and s.sales == 0)
end
local function uncertain(t, confirm)
    for _, fault in ipairs({
        'unclear',
        'blocked',
        'debit',
        'short',
        'nested',
        'close',
        'revived',
        'custody',
        'recycled',
    }) do
        local s = setup(t, false, fault, true)
        if fault == 'blocked' then
            s.place = function()
                return nil, 'restoration refused'
            end
        elseif fault == 'custody' then
            s.changed = function()
                return false
            end
        end
        s.select()
        s.buy()
        if fault == 'close' then
            s.actions.close()
        elseif fault == 'revived' then
            s.retired.expired = false
        elseif fault == 'recycled' then
            s.list[31] = { id = 31, Dead = true }
        end
        s.wait(31)
        s.select(30)
        s.buy()
        confirm(s.stops == 1 and s.refusals == 0 and s.offers == 1 and s.sales == 1, fault)
        confirm(s.bills == ((fault == 'debit' or fault == 'custody') and 1 or 0), fault)
    end
end
local function faults(t, confirm)
    for _, fault in ipairs({
        'ai',
        'unlocked',
        'occupied',
        'unclear',
        'short',
        'lost link',
        'moved',
        'offset',
        'stale receipt',
        'refund',
        'nested',
        'debit',
    }) do
        local s = setup(t, false, fault)
        s.select()
        s.buy()
        s.wait(35)
        confirm(s.stops == 1 and s.accepted == 0 and s.bills == (fault == 'debit' and 1 or 0))
        if fault == 'nested' then
            confirm(s.sales == 1 and s.requests == 0 and s.reason == 'nested order')
        end
        if fault == 'unclear' or fault == 'occupied' then
            confirm(s.requests == 1 and s.wounds == 0)
        end
    end
end
local function cancels(t, confirm)
    for _, interrupt in ipairs({ 'survey', 'unselect', 'check', 'switch', 'close', 'spend', 'manned', 'order' }) do
        local s = setup(t, false)
        s.select()
        if interrupt == 'survey' then
            s.census = function()
                return nil
            end
        elseif interrupt == 'unselect' then
            s.actions.unselect(s.player.id, 31)
        elseif interrupt == 'check' then
            s.choose('TURN_CONFIRM')
        elseif interrupt == 'switch' then
            s.select(30)
        elseif interrupt == 'close' then
            s.actions.close()
        elseif interrupt == 'spend' then
            s.funds = 3
        elseif interrupt == 'manned' then
            s.manned = true
        else
            s.choose('KEEP')
        end
        s.buy()
        s.wait(35)
        confirm(s.sales == 0 and s.bills == 0)
        if interrupt == 'unselect' or interrupt == 'survey' then
            confirm(s.stops == 1 and s.reason:find(interrupt == 'survey' and 'short survey' or 'unselected'))
        end
    end
end
local function unlinked(t, confirm)
    local s = setup(t, true, 'unlinked')
    local west = s.seat.works[30].line
    confirm(s.seat.works[31].tag == 'B03' and s.seat.works[31].connections == '')
    s.select()
    s.buy()
    s.wait(12)
    confirm(s.turned and s.bills == 1 and s.accepted == 1 and s.stops == 0)
    local result = s.census()
    local east = result[s.right]
    confirm(not result[31] and result[30].line == west)
    confirm(east.tag == 'B' and east.angle == s.newAngle and east.hp == 401.5)
    confirm(east.connections == '' and #east.peers == 0 and east.line:sub(-1) == '#')
end
local function settlement(t, confirm)
    for tick = 0, 9 do
        local s = setup(t, false, 'deselected')
        s.select()
        s.buy()
        s.wait(tick)
        s.actions.unselect(s.player.id, 31)
        s.wait(15)
        confirm(s.stops == 0 and s.bills == 1 and s.accepted == 1)
        s = setup(t, false)
        s.select()
        s.buy()
        s.wait(tick)
        s.actions.close()
        s.wait(15)
        confirm(s.stops == 1 and s.reason:find('interrupted settlement') and s.bills == 0 and s.accepted == 0)
    end
end
local function stock(t, confirm)
    local s = setup(t, true)
    -- Both registered tiers override MaxHealth to 800. Never infer a new tier from a modded cap.
    s.seat.works[31].maximum = 1000
    s.select()
    confirm(s.offers == 0 and s.sales == 0 and s.stops == 0)
    s = setup(t, true)
    s.list[32].name = 'TRENCH_CONNECTOR_06'
    s.list[33].name = 'TRENCH_CONNECTOR_01'
    local scan = s.game.Collect_Objects_In_Range_Of_Point
    s.game.Collect_Objects_In_Range_Of_Point = function(set, x)
        scan(set, x)
        set.objects[2] = s.player -- No building classification.
    end
    s.select()
    s.buy()
    s.wait(12)
    confirm(s.accepted == 1 and s.stops == 0)
    for _, suffix in ipairs({ '01_00', '06_01', '03C_02', '02D', '04C_03', 'TRIANGLE_TEST' }) do
        s = setup(t, false)
        s.list[32].name = 'TRENCH_CONNECTOR_' .. suffix
        s.select()
        confirm(s.stops == 1 and s.reason:find('not connector') and s.offers == 0)
    end
end
-- A pose that would qualify must still be refused if custody says no.
local function veto(t, player)
    local carry, calls = t.carry, 0
    t.carry = {
        row = carry.row,
        ends = carry.ends,
        opposite = function(work, heading, card)
            calls = calls + 1
            t.confirm(card == player and heading == 'south' and carry.opposite(work, heading, card) == 'B')
            return nil
        end,
    }
    local s = setup(t, true, 'unlinked')
    t.carry = carry
    s.select()
    t.confirm(calls == 1 and s.offers == 0 and s.stops == 0 and s.sales == 0)
end
local function bundles(t, rule, player, control)
    local rt, confirm = t.rt, t.confirm
    confirm(rule.valid({}, player, 0, rt.util))
    for key, value in pairs(player) do
        local hybrid = rt.util.copy(player)
        hybrid[key] = nil
        confirm(not rule.valid({}, hybrid, 0, rt.util))
        if control[key] ~= value then
            hybrid[key] = control[key]
            confirm(not rule.valid({}, hybrid, 0, rt.util))
            local other = rt.util.copy(control)
            other[key] = value
            confirm(not rule.valid({}, other, 0, rt.util))
        end
    end
    local item = rt.modules[1]
    item.data = control
    confirm(not pcall(setup, t, false))
    item.data = rt.util.copy(player)
    item.data.confirmTurn = control.confirmTurn
    local s = setup(t, false)
    s.select()
    confirm(s.stops == 1 and s.offers == 0 and s.sales == 0)
    item.data = player
end
return function(confirm, fixture, source)
    local carry, _, rt, lib = fixture.mechanic('carry', source)
    local rule, player = lib('Mechanics/parapet'), lib('Mechanics/reverseData')
    rt.modules = { { rule = rule, data = player } }
    rt.config.enabled = true
    local t = {
        confirm = confirm,
        fixture = fixture,
        carry = carry,
        util = rt.util,
        rt = rt,
        turn = lib('Turn'),
    }
    confirm(not t.turn.open(false) and not t.turn.open(nil))
    paid(t, confirm)
    bundles(t, rule, player, lib('Mechanics/parapetData'))
    veto(t, player)
    orders(t, false)
    orders(t, true)
    orders(t, false, true)
    orders(t, true, true)
    several(t, confirm)
    restoration(t, confirm)
    restore(t, confirm)
    expired(t, confirm)
    interrupted(t, confirm)
    uncertain(t, confirm)
    faults(t, confirm)
    cancels(t, confirm)
    unlinked(t, confirm)
    settlement(t, confirm)
    stock(t, confirm)
    return function(reverse, fault, bind)
        return setup(t, reverse, fault, false, bind)
    end
end
