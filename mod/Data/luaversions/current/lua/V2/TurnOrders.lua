-- One captured strip, after the final Push audit. Turn owns the card,
-- replacement and payment. No entry point or state survives deployment.
local orders = { module = 'TurnOrders' }
local armies = {
    F1 = { faction = 'Faction1', enemy = 'Faction2' },
    F2 = { faction = 'Faction2', enemy = 'Faction1' },
}

local function log(t, message)
    assert(t.landing.log('Orders ' .. message) == true, 'missing order log')
end
local function balances(t)
    local a, b = t.landing.balances()
    assert(t.util.integer(a, 0, 999999) and t.util.integer(b, 0, 999999), 'missing supply')
    return a, b
end
local function supplies(t, message)
    local a, b = balances(t)
    log(t, message .. ' F1=' .. a .. ' F2=' .. b)
end
local function validID(t, id)
    return t.util.integer(id, 1, 2147483647) and id ~= 32767
end
local function commanders(g, player, other)
    assert(player and g.Is_Object_Valid(player) == true, 'missing commander')
    assert(other and g.Is_Object_Valid(other) == true, 'missing opponent')
end
local function guard(t, locked)
    local h, g = t.host, t.host.game
    local player, other = h.sides()
    commanders(g, player, other)
    assert(player == t.player and other == t.other and h.human(player) == true, 'changed player')
    assert(
        g.Get_Player_Faction(player) == t.army.faction and g.Get_Player_Faction(other) == t.army.enemy,
        'wrong armies'
    )
    local first, second = t.landing.commands()
    assert(first == t.first and second == t.second, 'changed command')
    assert(
        t.landing.guard(t.field, t.side) == true and h.guard(locked) == true and not t.stopped,
        'lost deployment'
    )
    return true
end

local function omitted(t, works, out)
    -- A truncated scan can still contain both commands and no orphan.
    -- Only our side is locked. An enemy upgrade may retire an ID, and
    -- Roster may explicitly exclude an unreadable site. Turn still
    -- requires the replacement and every quoted neighbour in full.
    for id, work in pairs(t.before) do
        local expected = id == t.sold and t.new or id
        if work.side == t.side and not works[expected] and (expected == t.new or not out[expected]) then
            return expected
        end
    end
end
local function census(t)
    local e = t.env
    local ok, report, out = pcall(e.roster.read, e, t.host, t.field, 'orders')
    if not ok then
        -- A dead connector can truncate the Building iterator before a command
        -- or the far end of a joint. Never retry other reader failures.
        if
            t.sold
            and type(report) == 'string'
            and (report:match('commands omitted$') or report:match('unseen contact$'))
        then
            log(t, 'short settlement ' .. t.sold)
            return nil
        end
        error(report, 0)
    end
    local works = {}
    for _, w in ipairs(e.carry.census(report, t.field, t.util)) do
        works[w.id] = w
    end
    if t.sold then
        assert(not works[t.sold], 'retired work')
        local missing = omitted(t, works, out)
        if missing then
            log(t, 'short settlement missing ' .. missing)
            return nil
        end
    else
        t.before = works
    end
    return works
end

local function held(t, id)
    local line, bound = t.landing.read(id)
    assert(bound == true and type(line) == 'string', 'lost capture')
    return line
end
local function candidate(t, id)
    local w = assert(t.before[id], 'unreadable work')
    assert(w.side == t.side and held(t, id) == w.line, 'changed capture')
    if
        not w.occupied
        and (w.flags == '001' or w.flags == '011')
        and t.env.carry.opposite(w, t.heading, t.card)
    then
        return w
    end
end
local function captures(t, receipt)
    local home = t.side == 'F1' and t.first or t.second
    local seen, works = {}, {}
    for label, id in pairs(receipt.ids) do
        assert(validID(t, id) and not seen[id] and not receipt.missing[label], 'bad transfer')
        seen[id] = true
        if id ~= home then
            assert(id ~= t.first and id ~= t.second, 'foreign command')
            local ok, w = pcall(candidate, t, id)
            if not ok then
                log(t, 'excluded ' .. id .. ' unreadable or changed')
            elseif w then
                works[id] = w
                log(t, 'eligible ' .. w.line)
            end
        end
    end
    assert(seen[home] and t.before[home].tag == 'H' and t.before[home].side == t.side, 'missing command')
    return works
end

-- Restorations are new objects outside Landing. Keep only the exact returned
-- reference after Turn proves the free restoration, never adopt a lookup.
local function current(t, id, ref)
    local game = t.host.game
    return ref and game.Is_Object_Valid(ref) == true and game.Get_Object_By_ID(id) == ref
end
local function bound(t, id)
    if t.restored[id] then
        assert(current(t, id, t.restored[id]), 'lost restoration')
    else
        return held(t, id)
    end
end
local function replacement(t, id)
    assert(id == t.new and current(t, id, t.ref), 'lost replacement')
    assert(t.host.link.Get_Trench_Occupied(id) == false, 'occupied replacement')
end
-- The opponent can spend between callbacks. Check both wallets across each
-- synchronous operation, even if it raised after changing the field.
local function invoke(t, name, cost, ...)
    guard(t, name ~= 'show')
    local a, b = balances(t)
    -- A guard may itself dispatch signals. Recheck the actual target last.
    if name == 'sell' then
        local line = bound(t, t.sold)
        if line then
            assert(line == t.before[t.sold].line, 'changed before sale')
        else
            assert(t.host.link.Get_Trench_Occupied(t.sold) == false, 'occupied restoration')
        end
    elseif name == 'wound' or name == 'debit' then
        replacement(t, name == 'wound' and (...) or t.new)
    end
    assert(not t.stopped, 'interrupted')
    local ok, value, reason, code = pcall(t.host[name], ...)
    local x, y = balances(t)
    assert(
        a - x == (t.side == 'F1' and cost or 0) and b - y == (t.side == 'F2' and cost or 0),
        'supply changed during ' .. name
    )
    assert(ok, value)
    guard(t, name ~= 'show' and name ~= 'changed')
    return value, reason, code
end

local function sell(t, id)
    supplies(t, 'sell ' .. id)
    t.sold = id
    return invoke(t, 'sell', 0, id)
end
local function place(t, ...)
    local ref, why = invoke(t, 'place', 0, ...)
    if ref then
        assert(t.host.game.Is_Object_Valid(ref) == true, 'invalid placement')
        t.ref, t.new = ref, t.host.game.Get_Object_ID(ref)
    end
    return ref, why
end
local function changed(t, old, work, turned)
    assert(old == t.sold and work.id == t.new, 'unexpected replacement')
    local result = turned and 'turned ' or 'restored '
    supplies(t, result .. old .. ' -> ' .. work.line)
    t.restored[old] = nil
    if not turned then
        t.restored[work.id] = t.ref
    end
    t.ref, t.sold, t.new = nil, nil, nil
    return invoke(t, 'changed', 0, old, work, turned)
end
local function adapter(t)
    local h = t.host
    return {
        game = h.game,
        human = h.human,
        editable = h.editable,
        links = h.link.Get_Trench_Links,
        health = h.link.Get_Object_Health,
        guard = function(locked)
            return guard(t, locked)
        end,
        census = function()
            return census(t)
        end,
        occupied = function(id)
            -- Turn checks this at quote and again on the approved preimage.
            -- Losing a binding here declines only that order, before sale.
            if not t.sold then
                bound(t, id)
                t.selected = id
            end
            return h.link.Get_Trench_Occupied(id)
        end,
        show = function(card)
            supplies(t, 'card ' .. t.selected .. ' ' .. card)
            invoke(t, 'show', 0, card)
        end,
        declined = function(why, id, phase)
            log(t, 'declined ' .. phase .. ' ' .. id .. ' ' .. why)
            if phase == 'pre-sale' then
                h.released(false)
            elseif phase == 'quote' and h.unavailable then
                h.unavailable(why)
            end
        end,
        kept = function(id, work)
            log(t, 'kept ' .. id)
            h.released(true, work)
        end,
        sell = function(id)
            return sell(t, id)
        end,
        preview = function(...)
            return invoke(t, 'preview', 0, ...)
        end,
        place = function(...)
            return place(t, ...)
        end,
        wound = function(id, hp)
            return invoke(t, 'wound', 0, id, hp)
        end,
        debit = function(player, price)
            invoke(t, 'debit', price, player, price)
        end,
        changed = function(old, work, turned)
            return changed(t, old, work, turned)
        end,
        stop = function(why)
            t.stopped = true
            h.stop(why)
        end,
    }
end
local function invitation(t, driver, works)
    -- A held flag blocks orders even on empty captured trenches. Keep
    -- the binding so selection can explain the refusal; never count it
    -- in the invitation to turn. Turn checks again before any write.
    local damaged, available = 0, false
    for _, work in pairs(works) do
        if not t.host.editable or t.host.editable(work.x, work.rawY) == true then
            available = true
            if work.hp < work.maximum then
                damaged = damaged + 1
            end
        end
    end
    driver.damaged = damaged
    driver.available = available
    driver.protected = not available and next(works) ~= nil
    if not driver.available then
        log(t, 'no eligible captured trench')
    end
end
local function prepare(t, receipt)
    local e, g = t.env, t.host.game
    for _, name in ipairs({
        'show',
        'preview',
        'sell',
        'place',
        'wound',
        'debit',
        'stop',
        'changed',
        'released',
    }) do
        assert(type(t.host[name]) == 'function', 'missing ' .. name)
    end
    t.field = t.util.copy(t.field)
    local rt = e.orderRuntime
    assert(rt.config.enabled == true, 'disabled orders')
    t.card = rt.modules[1].data
    t.side = receipt.side
    t.army = assert(armies[t.side], 'not a forward landing')
    local enemyY = t.side == 'F1' and t.field.awayY or t.field.homeY
    t.heading = enemyY > 0 and 'north' or 'south'
    -- Only Deployment's filtered mixed receipt can return the defender's own
    -- strip. Ordinary one-sided landings still belong to the attacking army.
    local defender = receipt.recaptured == true and t.army.faction or t.army.enemy
    local holder = t.field.holder or t.field.defender
    assert(t.field.ordinary == true and holder == defender .. '_Strategic', 'wrong front')
    t.player, t.other = t.host.sides()
    commanders(g, t.player, t.other)
    local id = g.Get_Object_ID(t.player)
    assert(validID(t, id) and g.Get_Object_By_ID(id) == t.player, 'invalid commander')
    t.first, t.second = t.landing.commands()
    guard(t, false)
    census(t)
    local works = captures(t, receipt)
    supplies(t, 'ready ' .. t.side .. ' ' .. t.heading)
    guard(t, false)
    local seat = { player = id, side = t.side, heading = t.heading, works = works }
    local driver = assert(e.turn.open(true, adapter(t), seat, e.carry, rt), 'missing orders')
    invitation(t, driver, works)
    return driver
end
---@param enabled boolean
---@param env table
---@param host table
---@param field table
---@param landing table
---@param receipt table
---@return table?,string?
function orders.bind(enabled, env, host, field, landing, receipt)
    if enabled ~= true or not env or not env.rt or not env.rt.config or env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    local ok, value = pcall(prepare, {
        host = host,
        env = env,
        util = env.rt.util,
        field = field,
        landing = landing,
        restored = {},
    }, receipt)
    if ok then
        return value
    end
    return nil, tostring(value)
end
return orders
