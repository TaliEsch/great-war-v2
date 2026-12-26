-- Dormant deployment order. Native operations are injected; no registration,
-- persistent consent or trust in a player's current selection after a sale.
---@class V2TurnHost
---@field game table # Read-only tactical queries, as in Picket.
---@field human fun(ref:userdata):boolean
---@field guard fun(locked:boolean):boolean
---@field census fun():table<integer,table>?
---@field stop fun(reason:string)
---@field changed fun(id:integer, replacement:table, turned:boolean):boolean
---@field health fun(id:integer):number?,number|string
---@field occupied fun(id:integer):boolean?
---@field links fun(id:integer):table?,string?
---@field show fun(card:string)
---@field kept? fun(id:integer) # Called only after a confirmed free Keep.
---@field declined? fun(reason:string,id:integer,phase:string) # Player refusal only; absent on strict controls.
---@field sell fun(id:integer):boolean?,string?
---@field preview fun(name:string, player:integer, x:number, y:number, angle:number):boolean?,string?,integer?
---@field place fun(player:userdata, name:string, x:number, y:number, angle:number):userdata?,string?
---@field wound fun(id:integer, hp:number):boolean?,string?
---@field debit fun(player:userdata, price:integer)
---@field editable? fun(x:number, y:number):boolean
local names = { A = 'FIRING_TRENCH_ADVANCED', B = 'FIRING_TRENCH_BASIC' }
local factions = { F1 = 'Faction1', F2 = 'Faction2' }

local function typeName(tag)
    return names[tag:sub(1, 1)] .. (#tag == 1 and '' or '_03')
end
local function identity(t, ref)
    local g = t.host.game
    assert(ref and g.Is_Object_Valid(ref) == true, 'expired')
    -- SetupPGGlobals reserves 32767 even within the signed handle range.
    local id = g.Get_Object_ID(ref)
    assert(t.util.integer(id, 1, 2147483647) and id ~= 32767 and g.Get_Object_By_ID(id) == ref, 'identity')
    return id
end
local function wallet(t, locked)
    local h, p = t.host, t.seat
    local g, ref = h.game, h.game.Get_Object_By_ID(p.player)
    assert(identity(t, ref) == p.player and h.human(ref) == true, 'player')
    assert(factions[p.side] and g.Get_Player_Faction(ref) == factions[p.side], 'nation')
    -- Use the same bounded integer quote as the Parapet reducer.
    local n = g.Get_Player_Currency(ref)
    assert(t.util.integer(n, 0, 999999) and n == g.Get_Player_Supply(ref), 'wallet')
    assert(h.guard(locked) == true and not t.closed, 'deployment')
    return n, ref
end
local function guard(t, q)
    local n, ref = wallet(t, true)
    assert(n == q.funds, 'price changed')
    assert(ref == q.commander, 'changed commander')
    return ref
end
local function direct(t, w, ref, fresh)
    local g, e = t.host.game, t.host
    assert(identity(t, ref) == w.id and g.Get_Object_Classification(ref):upper() == 'BUILDING', 'wrong work')
    assert(
        g.Get_Object_Type_Name(ref):upper() == typeName(w.tag) and g.Get_Object_Facing(ref) == w.angle,
        'pose'
    )
    local x, y = g.Get_Object_X(ref), g.Get_Object_Y(ref)
    if fresh then
        -- A native build can snap once by one grid increment. Never rebase a later reading.
        assert(math.abs(x - w.x) <= 0.04 and math.abs(y - w.rawY) <= 0.04, 'placement offset')
        w.x, w.rawY = x, y
    else
        assert(x == w.x and y == w.rawY, 'centre')
    end
    assert(identity(t, g.Get_Object_Owner_Player(ref)) == t.seat.player, 'owner')
    local hp, full = e.health(w.id)
    assert(full == w.maximum and hp == (fresh and w.maximum or w.hp), 'health')
    assert(
        g.Is_Object_In_State(ref, 'Dead') == false and g.Is_Object_In_State(ref, 'CanGarrison') == true,
        'unusable'
    )
    assert(g.Is_Object_In_State(ref, 'Damaged') == (not fresh and w.flags == '011'), 'damage')
    assert(e.occupied(w.id) == false, 'occupied')
end
-- Trench_Connectors.xml (17044257): rotation zero is the bare name.
-- Symmetric joints have fewer rotations; the six-way has only its base.
local rotations = {
    ['01'] = 5,
    ['02A'] = 5,
    ['02B'] = 5,
    ['02C'] = 2,
    ['03A'] = 5,
    ['03B'] = 5,
    ['03C'] = 1,
    ['03D'] = 5,
    ['04A'] = 5,
    ['04B'] = 5,
    ['04C'] = 2,
    ['05'] = 5,
    ['06'] = 0,
}
local function connector(name)
    local key, suffix = name:upper():match('^TRENCH_CONNECTOR_(0%d[A-D]?)(.*)$')
    local limit = rotations[key]
    if not limit or suffix == '' then
        return limit ~= nil
    end
    local rotation = suffix:match('^_0([1-5])$')
    return rotation and assert(tonumber(rotation)) <= limit
end
local function socket(t, x, y)
    local g = t.host.game
    -- Use a small local survey, not the truncated post-sale field enumeration.
    -- 80 catches both sides of the native snap; only one centre within 1 is admissible.
    local set = assert(g.Create_ObjectSet(), 'no local set')
    assert(g.Collect_Objects_In_Range_Of_Point(set, x, y, 80) == nil, 'local scan')
    local found, count = nil, 0
    for ref in g.ObjectSet_Values(set) do
        count = count + 1
        -- Bound corrupt iterators; even the busiest measured joint has only eight links.
        assert(count <= 128 and identity(t, ref), 'crowded end')
        local class = g.Get_Object_Classification(ref)
        if type(class) == 'string' and class:upper() == 'BUILDING' then
            local u, v = g.Get_Object_X(ref), g.Get_Object_Y(ref)
            if (u - x) ^ 2 + (v - y) ^ 2 <= 80 ^ 2 then
                assert(not found and math.abs(u - x) <= 1 and math.abs(v - y) <= 1, 'ambiguous end')
                assert(connector(g.Get_Object_Type_Name(ref)), 'not connector')
                found = { x = u, y = v }
            end
        end
    end
    return assert(found, 'missing end')
end
local function sockets(t, q)
    -- Both supported tiers have a 1920-wide footprint.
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
    local rows, why = t.host.links(w.id)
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
-- Custody consumes the encoded row. A valid graph with a stale cached row
-- must not get through to the debit before the custodian notices.
local function receipt(t, w)
    local row = t.carry.row(w.id, w.tag, w.side, w.flags, w.occupied, w.x, w.rawY, w.angle, w.hp, w.maximum)
    assert(w.line == row .. '#' .. w.connections, 'stale receipt')
end
local function verify(t, q, field)
    for id in pairs(field) do
        assert(not t.retired[id], 'retired ID in use')
    end
    local w = q.work
    local actual = assert(field[w.id], 'missing work')
    same(w, actual)
    receipt(t, actual)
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
local function sold(t, old)
    local g = t.host.game
    local valid = g.Is_Object_Valid(old)
    assert(valid == false or valid == true and g.Is_Object_In_State(old, 'Dead') == true, 'uncertain sale')
end
local function vacant(t, q, old)
    sold(t, old)
    for _, peer in pairs(q.peers) do
        assert(links(t, peer) == expected(q, peer, true), 'still attached')
    end
end
local function freshID(t, q, ref)
    local id = identity(t, ref)
    assert(not q.before[id] and not t.seat.works[id], 'existing work')
    assert(not t.retired[id] and not t.receipts[id], 'reused ID')
    return id
end
local function place(t, q, old, tag, angle)
    local h, w = t.host, q.old
    local name = typeName(tag)
    local ok, why, code = h.preview(name, t.seat.player, w.x, w.rawY, angle)
    -- Native placement returns an unsigned 32-bit status as well as a label.
    assert(t.util.integer(code, 0, 4294967295) and type(why) == 'string' and why ~= '', 'preview')
    assert(ok == (code == 0) and ok == (why == 'Success'), 'ambiguous preview')
    vacant(t, q, old)
    local player = guard(t, q)
    if not ok then
        return false, why
    end
    local ref, reason = h.place(player, name, w.x, w.rawY, angle)
    if ref == nil and type(reason) == 'string' and reason ~= '' then
        return false, reason
    end
    assert(ref and (reason == nil or reason == ''), 'ambiguous request')
    local id = freshID(t, q, ref)
    local new = {
        id = id,
        tag = tag,
        angle = angle,
        x = w.x,
        rawY = w.rawY,
        side = w.side,
        flags = w.flags,
        hp = w.hp,
        maximum = w.maximum,
        occupied = false,
    }
    q.work, q.replacement = new, ref
    direct(t, new, ref, true)
    if w.hp < w.maximum then
        guard(t, q)
        assert(h.occupied(id) == false and not t.closed, 'unsafe damage')
        local changed, err = h.wound(id, w.hp)
        assert(changed == true and err == nil, 'damage refused')
    end
    direct(t, new, ref)
    guard(t, q)
    return true
end
-- One callback, like Pivot: sell once, place or restore on a definite
-- refusal. Never retry an uncertain write. Payment is deliberately later.
local function replace(t, q, old)
    local h, w = t.host, q.old
    t.retired[w.id] = true
    t.receipts[w.id] = nil
    -- Destruction can synchronously deselect this very ID or notify a few ticks later.
    q.selling = true
    local ok, why = h.sell(w.id)
    assert(ok == true and why == nil, 'sale refused')
    guard(t, q)
    q.turned, q.reason = place(t, q, old, q.tag, q.angle)
    if not q.turned then
        assert(place(t, q, old, w.tag, w.angle), 'restoration refused')
    end
    q.ticks = 0
end
local function settled(t, q)
    local g = t.host.game
    assert(g.Get_Object_By_ID(q.work.id) == q.replacement, 'replacement reused')
    local ref = g.Get_Object_By_ID(q.old.id)
    if ref then
        assert(ref == q.original or g.Is_Object_Valid(ref) == false, 'retired ID reused')
    end
    sold(t, q.original)
end
-- Keep phase and original ID separate from the bounded native label.
local function refused(t, reason, id, phase)
    local text = type(reason) == 'string' and reason or 'unreadable'
    text = text:gsub('^.-:%d+: ', ''):gsub('%c', ' '):sub(1, 80)
    t.declined(text ~= '' and text or 'unknown', id, phase)
end
local function tick(t)
    local q = t.order
    if not q or not q.ticks then
        return
    end
    guard(t, q)
    direct(t, q.work, t.host.game.Get_Object_By_ID(q.work.id))
    q.ticks = q.ticks + 1
    -- Dead sockets can truncate global scans: skip nine ticks, bound the wait at thirty.
    if q.ticks < 10 then
        return
    end
    local field = t.host.census()
    if field == nil and q.ticks < 30 then
        return
    end
    assert(field and not field[q.old.id], 'incomplete replacement')
    local actual = verify(t, q, field)
    if t.declined then
        settled(t, q)
    end
    local player = guard(t, q)
    if q.turned then
        assert(t.host.occupied(actual.id) == false and not t.closed, 'unsafe payment')
        assert(not t.host.editable or t.host.editable(actual.x, actual.rawY) == true, 'held ground')
        t.host.debit(player, t.card.price)
        q.funds = q.funds - t.card.price
        guard(t, q)
    end
    assert(t.host.changed(q.old.id, actual, q.turned) == true and not t.closed, 'custody')
    t.order = nil
    -- Every accepted ID is reserved. Only a measured restoration can
    -- return to the candidate list, and only under its new ID.
    if not q.turned and t.declined then
        t.receipts[actual.id] = { work = actual, ref = q.replacement }
        refused(t, q.reason, q.old.id, 'restored')
    else
        t.receipts[actual.id] = true
    end
end
local function step(t, q, event, button)
    t.rt.core.dispatch(t.rt, q.root, {
        round = 0,
        kind = button and 'answer' or 'offer',
        object_type = event,
        button = button,
        funds = q.funds,
        unchanged = true,
    })
    local slot = q.root.slots.parapet
    assert(not slot.disabled and slot.data.phase ~= 'closed', 'invalid choice')
    return slot.data.phase
end
local function capture(t, id)
    if t.retired[id] then
        return
    end
    local seen = t.receipts[id]
    if not seen then
        return t.seat.works[id]
    end
    if type(seen) == 'table' then
        assert(t.host.game.Get_Object_By_ID(id) == seen.ref, 'restoration reused')
        return seen.work
    end
end
local function quote(t, player, id)
    if player ~= t.seat.player then
        return
    end
    assert(not t.order, 'selection changed')
    local w = capture(t, id)
    if not w or w.side ~= t.seat.side then
        return
    end
    local tag, angle = t.carry.opposite(w, t.seat.heading, t.card)
    if not tag then
        return
    end
    if t.host.editable and t.host.editable(w.x, w.rawY) ~= true then
        return nil, 'held ground'
    end
    local n, commander = wallet(t, false)
    if n < t.card.price then
        return nil, 'insufficient supply'
    end
    local occupied = t.host.occupied(id)
    if occupied ~= false then
        return nil, occupied == true and 'occupied trench' or 'unknown garrison'
    end
    local ref = t.host.game.Get_Object_By_ID(id)
    assert(identity(t, ref) == id, 'missing selection')
    local field = assert(t.host.census(), 'short survey')
    local live = assert(field[id], 'missing capture')
    same(w, live)
    assert(id == w.id and (w.flags == '001' or w.flags == '011'), 'capture')
    local q = {
        original = ref,
        commander = commander,
        old = live,
        work = live,
        before = field,
        peers = {},
        ends = {},
        root = t.rt.store.start(t.rt, 0),
        funds = n,
        tag = tag,
        angle = angle,
    }
    for a, other, b in live.connections:gmatch('([01]):(%d+):([01])') do
        local key = assert(tonumber(other), 'bad peer ID')
        local peer = assert(field[key], 'absent peer')
        local reverse = ',' .. b .. ':' .. id .. ':' .. a .. ','
        assert(peer.id == key and (',' .. peer.connections .. ','):find(reverse, 1, true), 'one-way joint')
        q.peers[key] = peer
    end
    verify(t, q, field)
    assert(step(t, q, t.card.card) == 'quoted' and not t.closed, 'quote')
    return q
end
-- Only read failures are recoverable. A card whose display raised may still
-- be visible. Never open a second one behind it.
local function decline(t, reason, id, phase)
    if not t.declined or t.order and t.order.selling then
        -- Preserve the original call site. A second location crowds the reason
        -- out of the strict observer’s bounded stop receipt.
        error(reason, 0)
    end
    if not t.closed then
        t.order = nil
        refused(t, reason, id, phase)
    end
end
local function selectWork(t, player, id)
    -- A later map click cannot cancel a pending payment or open another
    -- card. Nested clicks inside a write still hit bind's busy guard.
    if t.declined and t.order and t.order.selling then
        return
    end
    local ok, q, why = pcall(quote, t, player, id)
    if not ok then
        decline(t, q, id, 'quote')
    elseif why and t.declined then
        decline(t, why, id, 'quote')
    elseif q then
        t.order = q
        t.host.show(t.card.card)
    end
end
local function ready(t, q)
    local w = q.old
    local approved = assert(capture(t, w.id), 'no longer captured')
    same(w, approved)
    local tag, angle = t.carry.opposite(approved, t.seat.heading, t.card)
    assert(tag == q.tag and angle == q.angle and w.side == t.seat.side, 'no longer eligible')
    assert(not t.host.editable or t.host.editable(w.x, w.rawY) == true, 'held ground')
    if t.declined then
        verify(t, q, assert(t.host.census(), 'short survey'))
    end
    local old = t.host.game.Get_Object_By_ID(w.id)
    assert(old == q.original, 'recycled trench')
    guard(t, q)
    direct(t, w, old)
    assert(not t.closed, 'interrupted')
    return old
end
-- Filter stale pane notifications before dispatch. Only Parapet, not this
-- filter, can grant the order. A lone Continue belongs to no new quote.
local function matches(card, phase, event, button)
    if event ~= card.card then
        return false
    end
    if phase == 'quoted' then
        return button == card.turn or button == card.leave
    end
    return phase == 'turn' and button == card.confirmTurn or phase == 'keep' and button == card.confirmLeave
end
local function answer(t, event, button)
    local q = t.order
    if not q or t.declined and event ~= t.card.card then
        return
    end
    assert(not q.selling, 'answer during settlement')
    if t.declined then
        if not matches(t.card, q.root.slots.parapet.data.phase, event, button) then
            return
        end
    else
        assert(type(button) == 'string' and wallet(t, false) == q.funds, 'stale answer')
        verify(t, q, assert(t.host.census(), 'short survey'))
    end
    local phase = step(t, q, event, button)
    if phase == 'ordered' then
        local ok, old = pcall(ready, t, q)
        if ok then
            replace(t, q, old)
        else
            decline(t, old, q.old.id, 'pre-sale')
        end
    elseif phase == 'kept' then
        t.order = nil
        if t.host.kept then
            t.host.kept(q.old.id)
        end
    end
end
local function close(t)
    t.closed = true
    if t.order and t.order.ticks then
        error('interrupted settlement')
    end
    t.order, t.receipts = nil, {}
end
local function unselect(t, player, id)
    if t.order and player == t.seat.player and id == t.order.old.id then
        error('unselected')
    end
end
local function callbacks(t)
    -- A nested signal can interrupt a native write. Latch before telling the host;
    -- the suspended outer call must neither continue nor report the failure twice.
    local function stop(reason)
        t.closed = true
        if not t.notified then
            t.notified = true
            t.host.stop(reason)
        end
    end
    local function bind(fn)
        return function(...)
            if t.closed then
                return
            end
            -- Stock offers have no close API. Pin one work until the card
            -- is answered, including when the map click just releases it.
            if t.declined and t.order and not t.order.selling and (fn == selectWork or fn == unselect) then
                return
            end
            -- Ignore only the sold work's own deselection, including inside sell().
            if fn == unselect and t.order and t.order.selling then
                local player, id = ...
                if player == t.seat.player and id == t.order.old.id then
                    return
                end
            end
            if not t.busy then
                t.busy = true
                local ok, err = pcall(fn, t, ...)
                t.busy = false
                if ok then
                    return
                end
                stop(err)
            else
                stop('nested order')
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
---@param host V2TurnHost
---@param handover {player:integer, side:string, heading:string, works:table<integer,table>}
---@param carry table # Public opposite, ends and row helpers only, never its state.
---@param runtime V2Runtime
---@return table?
local function open(enabled, host, handover, carry, runtime)
    if enabled ~= true then
        return
    end
    assert(host.declined == nil or type(host.declined) == 'function', 'invalid refusal callback')
    local item = runtime.modules[1]
    assert(#runtime.modules == 1 and item.rule.id == 'parapet', 'not a parapet runtime')
    ---@type table
    local card = item.data
    assert(card.card == 'V2_REVERSE_PARAPET' and runtime.config.effects == false, 'not a player order')
    return callbacks({
        host = host,
        seat = handover,
        carry = carry,
        rt = runtime,
        card = card,
        util = runtime.util,
        retired = {},
        receipts = {},
        declined = host.declined,
    })
end
-- Read the identified company itself, not the trench damage component.
---@param game table
---@param id integer
---@return number
local function strength(game, id)
    local ref = game.Get_Object_By_ID(id)
    assert(ref and game.Is_Object_Valid(ref) and game.Get_Object_ID(ref) == id, 'lost garrison')
    local hp = game.Get_Company_Health(ref)
    assert(type(hp) == 'number' and hp > 0 and hp < math.huge, 'unfit garrison')
    return hp
end
return { open = open, strength = strength }
