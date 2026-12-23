-- Dormant deployment order. Native operations are injected; no registration,
-- persistent consent or trust in a player's current selection after a sale.
local card = {
    card = 'V2_REVERSE_PARAPET',
    price = 1,
    turn = 'V2_REVERSE_TURN',
    confirmTurn = 'V2_REVERSE_TURN_CONFIRM',
    leave = 'V2_REVERSE_KEEP',
    confirmLeave = 'V2_REVERSE_KEEP_CONFIRM',
}
local south, north = 269.97802734375, 90.022003173828125
local names = { A = 'FIRING_TRENCH_ADVANCED', B = 'FIRING_TRENCH_BASIC' }
local factions = { F1 = 'Faction1', F2 = 'Faction2' }

-- Only the measured east-west footprint. Don't round an oblique angle or
-- assume that adding 180 gives the native orientation of the opposite work.
local function opposite(w, heading)
    if w.occupied ~= false or w.maximum ~= 800 or not (w.hp > 0 and w.hp <= 800) then
        return
    end
    local base = w.tag:match('^([AB])')
    if base and heading == 'north' and w.angle == south and w.tag == base then
        return base .. '03', north
    end
    if base and heading == 'south' and w.angle == north and w.tag == base .. '03' then
        return base, south
    end
end
local function typeName(tag)
    return names[tag:sub(1, 1)] .. (#tag == 1 and '' or '_03')
end
local function identity(t, ref)
    local g = t.host.game
    assert(ref and g.Is_Object_Valid(ref) == true, 'expired')
    local id = g.Get_Object_ID(ref)
    assert(t.util.integer(id, 1, 2147483647) and id ~= 32767 and g.Get_Object_By_ID(id) == ref, 'identity')
    return id
end
local function wallet(t, locked)
    local h, p = t.host, t.seat
    local g, ref = h.game, h.game.Get_Object_By_ID(p.player)
    assert(identity(t, ref) == p.player and h.human(ref) == true, 'player')
    assert(factions[p.side] and g.Get_Player_Faction(ref) == factions[p.side], 'nation')
    local n = g.Get_Player_Currency(ref)
    assert(t.util.integer(n, 0, 999999) and n == g.Get_Player_Supply(ref), 'wallet')
    assert(h.guard(locked) == true and not t.closed, 'deployment')
    return n, ref
end
local function guard(t, q)
    local n, ref = wallet(t, true)
    assert(n == q.funds, 'price changed')
    return ref
end
local function direct(t, w, ref, fresh)
    local g, e = t.host.game, t.host.engine
    assert(identity(t, ref) == w.id and g.Get_Object_Classification(ref):upper() == 'BUILDING', 'wrong work')
    assert(
        g.Get_Object_Type_Name(ref):upper() == typeName(w.tag) and g.Get_Object_Facing(ref) == w.angle,
        'pose'
    )
    assert(g.Get_Object_X(ref) == w.x and g.Get_Object_Y(ref) == w.rawY, 'centre')
    assert(identity(t, g.Get_Object_Owner_Player(ref)) == t.seat.player, 'owner')
    local hp, full = e.Get_Object_Health(w.id)
    assert(full == 800 and hp == (fresh and 800 or w.hp), 'health')
    assert(
        g.Is_Object_In_State(ref, 'Dead') == false and g.Is_Object_In_State(ref, 'CanGarrison') == true,
        'unusable'
    )
    assert(g.Is_Object_In_State(ref, 'Damaged') == (not fresh and w.flags == '011'), 'damage')
    assert(e.Get_Trench_Occupied(w.id) == false, 'occupied')
end
local function socket(t, x, y)
    local g = t.host.game
    local set = assert(g.Create_ObjectSet(), 'no local set')
    assert(g.Collect_Objects_In_Range_Of_Point(set, x, y, 80) == nil, 'local scan')
    local found, count = nil, 0
    for ref in g.ObjectSet_Values(set) do
        count = count + 1
        assert(count <= 128 and identity(t, ref), 'crowded end')
        if g.Get_Object_Classification(ref):upper() == 'BUILDING' then
            local u, v = g.Get_Object_X(ref), g.Get_Object_Y(ref)
            if (u - x) ^ 2 + (v - y) ^ 2 <= 6400 then
                assert(not found and math.abs(u - x) <= 1 and math.abs(v - y) <= 1, 'ambiguous end')
                assert(
                    g.Get_Object_Type_Name(ref):upper():match('^TRENCH_CONNECTOR_0[1-6][A-D]?_0[1-5]$'),
                    'not connector'
                )
                found = { x = u, y = v }
            end
        end
    end
    return assert(found, 'missing end')
end
local function sockets(t, q)
    for _, dx in ipairs({ -960, 960 }) do
        local now = socket(t, q.old.x + dx, q.old.rawY)
        local prev = q.ends[dx] or now
        assert(prev.x == now.x and prev.y == now.y, 'shifted end')
        q.ends[dx] = now
    end
end
local function same(a, b)
    for _, key in ipairs({ 'id', 'side', 'x', 'rawY', 'tag', 'angle', 'flags', 'hp', 'maximum', 'occupied' }) do
        assert(a[key] == b[key], 'changed ' .. key)
    end
end
local function links(t, w)
    local rows, why = t.host.engine.Get_Trench_Links(w.id)
    assert(rows and why == nil, 'unreadable links')
    return t.carry.ends(w.id, rows, t.util, w.tag):sub(2)
end
-- Normalise only the former centre ID and point order. All other branches
-- (including attachments on the far ends of the neighbours) stay fixed.
local function expected(q, w, gap)
    local out = {}
    for a, id, b in w.connections:gmatch('([01]):(%d+):([01])') do
        local other = tonumber(id)
        if other ~= q.old.id or not gap then
            if other == q.old.id then
                other = q.work.id
                if q.turned then
                    b = 1 - tonumber(b)
                end
            elseif w.id == q.old.id and q.turned then
                a = 1 - tonumber(a)
            end
            out[#out + 1] = a .. ':' .. other .. ':' .. b
        end
    end
    table.sort(out)
    return table.concat(out, ',')
end
local function verify(t, q, field)
    local w = q.work
    local actual = assert(field[w.id], 'missing work')
    same(w, actual)
    assert(actual.connections == expected(q, q.old) and links(t, w) == actual.connections, 'broken end')
    for id, peer in pairs(q.peers) do
        local live = assert(field[id], 'missing neighbour')
        same(peer, live)
        assert(live.connections == expected(q, peer) and links(t, live) == live.connections, 'broken joint')
    end
    sockets(t, q)
    direct(t, w, t.host.game.Get_Object_By_ID(w.id))
    return actual
end
local function vacant(t, q, old)
    local g = t.host.game
    local valid = g.Is_Object_Valid(old)
    assert(valid == false or valid == true and g.Is_Object_In_State(old, 'Dead') == true, 'uncertain sale')
    for _, peer in pairs(q.peers) do
        assert(links(t, peer) == expected(q, peer, true), 'still attached')
    end
end
local function place(t, q, old, tag, angle)
    local h, w = t.host, q.old
    local name = typeName(tag)
    local ok, why, code = h.engine.Check_Structure_Placement(name, t.seat.player, w.x, w.rawY, angle)
    assert(t.util.integer(code, 0, 4294967295) and type(why) == 'string' and why ~= '', 'preview')
    assert(ok == (code == 0) and ok == (why == 'Success'), 'ambiguous preview')
    vacant(t, q, old)
    local player = guard(t, q)
    if not ok then
        return false
    end
    local ref, reason = h.server.Request_Create_Structure(player, name, w.x, w.rawY, angle, false, true)
    if ref == nil and type(reason) == 'string' and reason ~= '' then
        return false
    end
    assert(ref and (reason == nil or reason == ''), 'ambiguous request')
    local id = identity(t, ref)
    assert(not q.before[id] and not t.used[id], 'reused ID')
    t.used[id] = true
    local new = {
        id = id,
        tag = tag,
        angle = angle,
        x = w.x,
        rawY = w.rawY,
        side = w.side,
        flags = w.flags,
        hp = w.hp,
        maximum = 800,
        occupied = false,
    }
    q.work = new
    direct(t, new, ref, true)
    if w.hp < 800 then
        guard(t, q)
        assert(h.engine.Get_Trench_Occupied(id) == false and not t.closed, 'unsafe damage')
        local changed, err = h.engine.Set_Object_Health(id, w.hp)
        assert(changed == true and err == nil, 'damage refused')
    end
    direct(t, new, ref)
    guard(t, q)
    return true
end
-- One callback, like Pivot: sell once, place or restore on a definite
-- refusal. Never retry an uncertain write. Payment is deliberately later.
local function replace(t, q)
    local h, w = t.host, q.old
    local old = h.game.Get_Object_By_ID(w.id)
    guard(t, q)
    direct(t, w, old)
    assert(not t.closed, 'interrupted')
    local ok, why = h.engine.Remove_Structure(w.id)
    assert(ok == true and why == nil, 'sale refused')
    guard(t, q)
    q.turned = place(t, q, old, q.tag, q.angle)
    if not q.turned then
        assert(place(t, q, old, w.tag, w.angle), 'restoration refused')
    end
    q.ticks = 0
end
local function tick(t)
    local q = t.order
    if not q or not q.ticks then
        return
    end
    guard(t, q)
    direct(t, q.work, t.host.game.Get_Object_By_ID(q.work.id))
    q.ticks = q.ticks + 1
    if q.ticks < 10 then
        return
    end
    local field = t.host.census()
    if field == nil and q.ticks < 30 then
        return
    end
    assert(field and not field[q.old.id], 'incomplete replacement')
    local actual = verify(t, q, field)
    local player = guard(t, q)
    if q.turned then
        assert(t.host.engine.Get_Trench_Occupied(actual.id) == false and not t.closed, 'unsafe payment')
        t.host.misc.GiveTacticalSupply(player, -card.price)
        q.funds = q.funds - card.price
        guard(t, q)
    end
    assert(t.host.changed(q.old.id, actual, q.turned) == true, 'custody')
    t.order = nil
end
local function step(t, q, event, button)
    q.state = t.parapet.step(q.state, {
        kind = button and 'answer' or 'offer',
        object_type = event,
        button = button,
        funds = q.funds,
        unchanged = true,
    }, card)
    assert(q.state.phase ~= 'closed', 'invalid choice')
    return q.state.phase
end
local function selectWork(t, player, id)
    if player ~= t.seat.player then
        return
    end
    assert(not t.order, 'selection changed')
    local w = t.seat.works[id]
    if not w or t.used[id] or w.side ~= t.seat.side then
        return
    end
    local tag, angle = opposite(w, t.seat.heading)
    if not tag then
        return
    end
    local n = wallet(t, false)
    if n < card.price or t.host.engine.Get_Trench_Occupied(id) ~= false then
        return
    end
    local field = assert(t.host.census(), 'short survey')
    local live = assert(field[id], 'missing capture')
    same(w, live)
    assert(id == w.id and (w.flags == '001' or w.flags == '011'), 'capture')
    local q = {
        old = live,
        work = live,
        before = field,
        peers = {},
        ends = {},
        state = {},
        funds = n,
        tag = tag,
        angle = angle,
    }
    for _, edge in ipairs(live.peers) do
        q.peers[edge.peer] = assert(field[edge.peer], 'absent peer')
    end
    verify(t, q, field)
    assert(step(t, q, card.card) == 'quoted' and not t.closed, 'quote')
    t.order = q
    t.host.misc.StartTacticalStrategicGameEvent(card.card)
end
local function answer(t, event, button)
    local q = t.order
    if not q then
        return
    end
    assert(not q.ticks and type(button) == 'string' and wallet(t, false) == q.funds, 'stale answer')
    verify(t, q, t.host.census())
    local phase = step(t, q, event, button)
    if phase == 'ordered' then
        t.used[q.old.id] = true
        replace(t, q)
    elseif phase == 'kept' then
        t.order = nil
    end
end
local function close(t)
    t.closed = true
    if t.order and t.order.ticks then
        error('interrupted settlement')
    end
end
local function unselect(t, player, id)
    if t.order and player == t.seat.player and id == t.order.old.id then
        close(t)
    end
end
local function callbacks(t)
    local function bind(fn)
        return function(...)
            if t.closed then
                return
            end
            if not t.busy then
                t.busy = true
                local ok, err = pcall(fn, t, ...)
                t.busy = false
                if ok then
                    return
                end
                t.closed = true
                t.host.stop(err)
            else
                t.closed = true
                t.host.stop('nested order')
            end
        end
    end
    return {
        select = bind(selectWork),
        unselect = bind(unselect),
        answer = bind(answer),
        tick = bind(tick),
        close = bind(close),
    }
end
---@param enabled boolean # No entry enables this pilot.
---@param host table # See README: exclusive guard and independent whole-network census required.
---@param handover {player:integer, side:string, heading:string, works:table<integer,V2CarryWork>}
---@param carry V2CarryRule
---@param parapet table
---@param util V2Util
---@return table?
local function open(enabled, host, handover, carry, parapet, util)
    if enabled == true then
        return callbacks({
            host = host,
            seat = handover,
            carry = carry,
            parapet = parapet,
            util = util,
            used = {},
        })
    end
end
return { open = open }
