-- Real rules and two simulated deployments. No field entry imports the order.
local function points(first, other, there)
    local rows = { { point = 0, links = {} }, { point = 1, links = {} } }
    if other then
        rows[first + 1].links[1] = { id = other, point = there }
    end
    return rows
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
    if s.free then
        s.from, s.to = 'FIRING_TRENCH_BASIC_03', 'FIRING_TRENCH_BASIC'
        list[31].name, list[30].name = s.from, s.from
        list[31].x, list[31].y = 980, 14020
        list[30].x, list[30].y = -3820, 12420
        list[32] = trench(32, 'TRENCH_CONNECTOR_01', 20, 14020)
        list[33] = trench(33, 'TRENCH_CONNECTOR_01_03', 1940, 14020)
    end
    s.east, s.row = list[31].x, list[31].y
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
    s.left, s.right = 30, 31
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
        confirm(player == s.player and y == s.row)
        s.requests = s.requests + 1
        if s.fault == 'refuse' and name == s.to then
            return nil, 'declined'
        end
        if s.fault == 'unclear' then
            return nil
        end
        confirm((name == s.to and angle == s.newAngle) or (name == s.from and angle == s.oldAngle))
        local id = 40 + s.requests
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
        confirm(list[id].hp == 800 and hp == 401.5)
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
local function setup(t, reverse, fault)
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
        free = fault == 'unlinked',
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
        t.confirm((id == 30 or id == 31) and (w.id == s.left or w.id == s.right))
        t.confirm(w.rawY == s.row - 0.0234375)
        s.accepted, s.turned = s.accepted + 1, turned
        return true
    end
    local actions = t.turn.open(true, s, s.seat, s.carry, t.rt)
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
local function orders(t, reverse)
    local s = setup(t, reverse)
    s.select(99)
    s.actions.select(333, 31)
    s.manned = true
    s.select()
    s.manned = false
    t.confirm(s.offers == 0 and s.stops == 0)
    s.select()
    s.choose('KEEP')
    s.choose('KEEP_CONFIRM')
    t.confirm(s.sales == 0 and s.offers == 1 and s.card == 'V2_REVERSE_PARAPET')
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
    s.buy()
    s.wait(12)
    s.select(31)
    s.select(s.right)
    t.confirm(
        s.offers == 3 and s.sales == 2 and s.wounds == 1 and s.bills == 2 and s.accepted == 2 and s.stops == 0
    )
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
    bundles(t, rule, player, lib('Mechanics/parapetData'))
    veto(t, player)
    orders(t, false)
    orders(t, true)
    restoration(t, confirm)
    faults(t, confirm)
    cancels(t, confirm)
    unlinked(t, confirm)
    settlement(t, confirm)
    stock(t, confirm)
end
