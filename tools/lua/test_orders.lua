-- Real Roster, Carry, Turn and Parapet; synthetic Landing and native calls.
local function board(s, field, reverse)
    local list, g = s.list, s.game
    local other = { id = 13, side = reverse and 'Faction1' or 'Faction2' }
    list[13] = other
    other.expired = s.fault == 'expired opponent'
    local faction = g.Get_Player_Faction
    function g.Get_Player_Faction(ref)
        if ref.expired then
            s.unsafe = true
        end
        return faction(ref)
    end
    function s.sides()
        return s.player, other
    end
    local function command(id, owner, x, y)
        local ref = s.trench(id, 'TRENCH_HQ_TRIANGLE', x, y)
        ref.owner, ref.hp = owner, 2000
        list[id] = ref
    end
    command(1, reverse and other or s.player, field.homeX, field.homeY)
    command(2, reverse and s.player or other, field.awayX, field.awayY)
    function g.Get_Object_By_Name(name)
        return list[name == 'PLAYER_COMMAND_TRENCH' and 1 or 2]
    end
    function g.Collect_Objects_By_Classification(set, class)
        assert(class == 'Building', 'wrong scan')
        local pending = s.sales > s.accepted
        local short = pending and (s.clock < 12 or s.fault == 'short')
        if pending then
            assert(s.clock >= 10, 'early settlement')
            s.scans = s.scans + 1
        end
        set.objects = { list[1] }
        if short and s.clock == 10 then
            return
        end
        set.objects[2], set.objects[3] = list[2], list[s.left]
        if not short or s.fault == 'short' then
            set.objects[4] = list[s.right]
        end
        if not short then
            set.objects[5] = list[55] or list[56]
        end
    end
    -- A third, detached work may be unreadable, or absent from a short
    -- settlement even though the pair being turned looks complete.
    list[55] = s.trench(55, s.from, 1140, 3820)
    list[55].facing, list[55].owner, list[55].hp = s.oldAngle, s.player, 800
    if s.fault == 'enemy' then
        list[55].owner = other
    end
    s.link = {
        Log = function()
            return true
        end,
    }
    function s.link.Get_Object_Health(id)
        if id < 3 then
            return 2000, 2000
        end
        if id == 55 and (s.fault == 'partial' or s.fault == 'allies north') then
            error('unreadable')
        end
        return s.health(id)
    end
    function s.link.Get_Trench_Links(id)
        if id < 3 or id == 55 or id == 56 then
            return { { point = 0, links = {} }, { point = 1, links = {} } }
        end
        return s.links(id)
    end
    function s.link.Get_Trench_Occupied(id)
        return id < 3 or s.manned or (s.fault == 'manned' and id == 31)
    end
end
local function landing(s, field, reverse)
    local side = reverse and 'F2' or 'F1'
    local refs = { [30] = s.list[30], [31] = s.list[31], [55] = s.list[55] }
    local adapter = {}
    s.notes, s.foreign, s.wallets = {}, 300, 0
    function adapter.balances()
        s.wallets = s.wallets + 1
        if reverse then
            return s.foreign, s.funds
        end
        return s.funds, s.foreign
    end
    function adapter.log(text)
        s.notes[#s.notes + 1] = text
        return true
    end
    function adapter.commands()
        return 1, 2
    end
    function adapter.guard(target, army)
        return target.instance == field.instance and army == side
    end
    function adapter.read(id)
        if id == s.lost or refs[id] ~= s.list[id] then
            return nil, false
        end
        if id == 55 then
            error('lost site')
        end
        local w = s.work(id)
        if s.fault == 'manned' and id == 31 then
            return s.carry.row(id, w.tag, side, w.flags, true, w.x, w.rawY, w.angle, w.hp, w.maximum)
                .. '#'
                .. w.connections,
                true
        end
        return w.line, true
    end
    local ids = { [91] = 31, [90] = 30, [95] = 55, [80] = reverse and 2 or 1 }
    return adapter, { ids = ids, missing = {}, side = side }
end
local function both(confirm, make, reverse)
    local s = make(reverse, 'partial')
    s.select(55)
    confirm(s.offers == 0)
    s.select()
    s.actions.unselect(s.player.id, 31)
    s.select(30)
    s.choose('KEEP')
    s.choose('KEEP_CONFIRM')
    confirm(s.offers == 1 and s.sales == 0 and s.stops == 0)
    confirm(s.releasedCard == 'keep')
    s.select()
    s.buy()
    s.wait(11)
    confirm(s.scans == 2 and s.bills == 0 and s.sales == 1 and s.stops == 0, s.reason)
    s.foreign = 144
    s.wait(1)
    confirm(s.accepted == 1 and s.bills == 1 and s.wounds == 1 and s.funds == 1, s.reason)
    s.select(s.right)
    s.select(30)
    s.buy()
    s.wait(10)
    confirm(s.accepted == 2 and s.offers == 3 and s.funds == 0 and s.stops == 0, s.reason)
    local log = table.concat(s.notes, '\n')
    confirm(log:match('eligible 31|') and log:match('card 31 V2_REVERSE_PARAPET'))
    confirm(log:match('sell 31 F1=%d+ F2=%d+') and log:match('turned 31 %-> 41|'))
    confirm(log:match('excluded 55') and not log:match('eligible 55'))
    s.actions.close()
end
local function confirmation(confirm, make)
    local s = make(false)
    local locked = false
    s.guard = function(required)
        return not required or locked
    end
    s.select()
    s.choose('KEEP')
    s.choose('KEEP_CONFIRM')
    s.select()
    s.choose('TURN')
    confirm(s.stops == 0 and s.offers == 2 and s.sales == 0)
    locked = true
    s.choose('TURN_CONFIRM')
    s.wait(12)
    confirm(s.accepted == 1 and s.bills == 1 and s.stops == 0, s.reason)
end
local function eligibility(confirm, make)
    local s = make(true, 'manned')
    local log = table.concat(s.notes, '\n')
    confirm(log:match('eligible 30|') and not log:match('eligible 31|') and not log:match('excluded 31'))
    s.fault = nil
    s.select(31)
    confirm(s.offers == 0 and s.stops == 0)
    local expired = make(false, 'expired opponent')
    confirm(not expired.actions and not expired.unsafe and expired.why:match('missing opponent'))
    local lost = make(true)
    lost.list[13].expired = true
    lost.select()
    confirm(not lost.unsafe and lost.offers == 0 and table.concat(lost.notes):match('missing opponent'))
end
local function recovery(confirm, make)
    local s = make(true, 'blocked')
    s.select()
    s.buy()
    s.wait(12)
    confirm(s.accepted == 1 and not s.turned and s.bills == 0 and s.funds == 2, s.reason)
    confirm(table.concat(s.notes, '\n'):match('declined restored 31 blocked'))
    s.fault = nil
    s.select(31)
    s.select(s.right)
    s.buy()
    s.wait(10)
    confirm(s.accepted == 2 and s.bills == 1 and s.turned and s.funds == 1, s.reason)
end
local function independent(confirm, make)
    for _, fault in ipairs({ 'enemy', 'unreadable' }) do
        local s = make(false, fault)
        s.select()
        s.buy()
        s.wait(11)
        if fault == 'enemy' then
            local old = s.list[55]
            local upgrade = s.trench(56, 'FIRING_TRENCH_ADVANCED', old.x, old.y)
            upgrade.owner, upgrade.facing, upgrade.hp = old.owner, old.facing, old.hp
            old.expired, s.list[55], s.list[56] = true, nil, upgrade
        else
            s.fault = 'partial'
        end
        s.wait(1)
        confirm(s.stops == 0 and s.bills == 1 and s.accepted == 1, fault)
    end
end
local function protected(confirm, make)
    local s = make(false, 'blocked')
    s.select()
    s.buy()
    s.wait(12)
    confirm(s.accepted == 1 and not s.turned)
    s.fault = nil
    s.select(s.right)
    s.guard = function()
        if s.notes[#s.notes]:match('Orders sell ') then
            s.manned = true
        end
        return true
    end
    s.buy()
    confirm(s.sales == 1 and s.bills == 0 and s.reason:match('occupied restoration'))
end
local function loss(confirm, make)
    local s = make(false)
    s.select()
    s.lost = 31
    s.buy()
    confirm(s.sales == 0 and s.stops == 0 and table.concat(s.notes, '\n'):match('declined pre%-sale 31'))
    s.select(30)
    s.buy()
    s.wait(12)
    confirm(s.accepted == 1 and s.bills == 1, s.reason)
    local stale = make(true)
    local clone = {}
    for key, value in pairs(stale.list[31]) do
        clone[key] = value
    end
    stale.list[31] = clone
    stale.select()
    confirm(stale.offers == 0 and stale.sales == 0 and stale.stops == 0)
end
local function interrupted(confirm, make)
    local s = make(true)
    s.select()
    s.list[30].x = s.list[30].x + 1
    s.buy()
    confirm(s.sales == 0 and s.stops == 0 and s.bills == 0)
    local stale = make(false)
    stale.select()
    stale.guard = function()
        if stale.notes[#stale.notes]:match('Orders sell ') then
            stale.lost = 31
        end
        return true
    end
    stale.buy()
    confirm(stale.sales == 0 and stale.stops == 1 and stale.bills == 0)
    local closing = make(false)
    closing.select()
    closing.buy()
    closing.wait(10)
    closing.actions.close()
    closing.wait(20)
    confirm(closing.sales == 1 and closing.stops == 1 and closing.bills == 0)
    local moved = make(true)
    moved.select()
    moved.buy()
    moved.list[30].x = moved.list[30].x + 1
    moved.wait(12)
    confirm(moved.stops == 1 and moved.bills == 0 and moved.requests == 1)
end
local function faults(confirm, make)
    for _, fault in ipairs({ 'short', 'occupied', 'lost link', 'refund', 'nested' }) do
        local s = make(false, fault)
        s.select()
        s.buy()
        s.wait(31)
        confirm(s.stops == 1 and s.bills == 0 and s.sales == 1 and s.accepted == 0, fault)
        if fault == 'short' then
            confirm(s.scans == 21 and s.requests == 1 and s.wounds == 1)
        end
    end
end
local function money(confirm, make)
    for _, op in ipairs({ 'sell', 'place', 'wound', 'debit', 'changed' }) do
        local s = make(true)
        local write, at = s[op], nil
        s[op] = function(...)
            local value = write(...)
            at, s.foreign = s.wallets, s.foreign + 1
            if op == 'place' then
                error('raised after write')
            end
            return value
        end
        s.select()
        s.buy()
        s.wait(31)
        confirm(at and s.wallets > at and s.stops == 1 and s.reason:match('supply changed'), op)
        confirm(s.sales == 1 and s.accepted == (op == 'changed' and 1 or 0))
        confirm(s.bills == ((op == 'debit' or op == 'changed') and 1 or 0))
    end
end
return function(confirm, fixture, source, player)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    local rule, _, order = fixture.mechanic('parapet', source)
    order.modules = { { rule = rule, data = lib('Mechanics/reverseData') } }
    order.config.enabled = true
    local orders, depth, routes = lib('TurnOrders'), lib('Mechanics/depth'), lib('Mechanics/depthData')
    local env = { rt = rt, carry = carry, roster = lib('Roster'), turn = lib('Turn'), orderRuntime = order }
    confirm(not orders.bind(false) and not orders.bind(true, env))
    rt.config.enabled = true
    local function make(reverse, fault, deploy, defending, opening, region)
        return player(reverse, fault, function(s)
            local map = depth.field(routes, (reverse ~= (defending == true)) and 19 or 32, 2)
            if opening then
                map = assert(depth.field(opening, region or 32, 1, 18, 2))
            end
            if fault == 'allies north' then
                map.frame = 'compact'
                map.homeX, map.homeY, map.awayX, map.awayY = 6260, 10020, -6700, -8380
                s.oldAngle, s.newAngle = s.newAngle, s.oldAngle
                s.from, s.to = s.to, s.from
                for _, id in ipairs({ 30, 31 }) do
                    s.list[id].name, s.list[id].facing = s.from, s.oldAngle
                end
            end
            local field = carry.battle(base, map, 18, opening and 2 or 0, rt.util)
            board(s, field, reverse)
            local adapter, receipt = landing(s, field, reverse)
            if fault == 'enemy' then
                receipt.ids[95] = nil
            elseif fault == 'reserved' then
                receipt.ids[95] = 32767
            elseif fault == 'expired' then
                s.player.expired = true
                s.game.Get_Object_ID = function()
                    s.unsafe = true
                end
            elseif fault == 'wrong side' then
                receipt.side = 'F1'
            elseif fault == 'trial' then
                field.occupation = true
            elseif fault == 'missing command' then
                receipt.ids[80] = nil
            end
            function s.released(kept)
                s.releasedCard = kept and 'keep' or 'decline'
            end
            if fault == 'deploy' then
                return deploy(s, env, field, adapter, receipt)
            end
            local actions, why = orders.bind(true, env, s, field, adapter, receipt)
            s.why = why
            return actions
        end)
    end
    for _, fault in ipairs({ 'ai', 'wrong side', 'trial', 'missing command', 'reserved', 'expired' }) do
        local s = make(true, fault)
        confirm(not s.actions and s.why and s.sales == 0 and not s.unsafe, fault)
    end
    both(confirm, make, false)
    both(confirm, make, true)
    for _, reverse in ipairs({ true, false }) do
        local s = make(reverse, 'allies north')
        s.select()
        s.buy()
        s.wait(12)
        confirm(s.accepted == 1 and s.bills == 1 and s.wounds == 1 and s.stops == 0, s.reason)
        confirm(s.list[41].facing == (reverse and 90.022003173828125 or 269.97802734375))
        s.actions.close()
    end
    confirmation(confirm, make)
    eligibility(confirm, make)
    recovery(confirm, make)
    independent(confirm, make)
    protected(confirm, make)
    loss(confirm, make)
    interrupted(confirm, make)
    faults(confirm, make)
    money(confirm, make)
    return make
end
