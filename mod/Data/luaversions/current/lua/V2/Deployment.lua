-- One live tactical deployment, never saved. The opening census at Begin is
-- independent of placement, so one failed landing cannot cancel the survey.
local deployment = { module = 'Deployment' }
local players = { ALLIED = 'F1', GERMAN = 'F2' }
local function note(t, text)
    assert(t.link.Log('INFO', 'DF deployment ' .. text:sub(1, 490)) == true, 'lost deployment log')
end
local function dispose(t)
    t.closed = true
    local orders = t.orders
    t.step, t.orders, t.adapter, t.retired, t.audited = nil, nil, nil, nil, nil
    t.locked = false
    if orders then
        pcall(orders.close)
    end
end
local function stop(t, why)
    if not t.closed then
        dispose(t)
        local reason = type(why) == 'string' and why:gsub('^.-:%d+: ', ''):gsub('%c', ' ') or 'unavailable'
        pcall(note, t, 'stop reason=deployment need=valid got=' .. reason:sub(-440))
        pcall(t.host.notice, 'Line check stopped - orders closed')
    end
end
local function identity(t, ref)
    local game = t.host.game
    assert(ref and game.Is_Object_Valid(ref) == true, 'expired selection')
    local id = game.Get_Object_ID(ref)
    assert(
        t.env.rt.util.integer(id, 1, 2147483647) and id ~= 32767 and game.Get_Object_By_ID(id) == ref,
        'stale selection'
    )
    return id
end
local function selected(t, data, active)
    if not t.orders then
        return
    end
    local player = t.host.sides()
    if data.Player ~= player then
        return
    end
    local who = identity(t, player)
    assert(data.IsSelected == active, 'ambiguous selection')
    -- A sale may release several objects synchronously, including live
    -- neighbours. No deselection changes the pinned order or its payment.
    if not active and (t.retired or not data.Object or t.host.game.Is_Object_Valid(data.Object) ~= true) then
        return
    end
    local id = identity(t, data.Object)
    if active then
        note(t, 'select ' .. who .. ' ' .. id)
        t.orders.select(who, id)
    else
        t.orders.unselect(who, id)
    end
end
local prompts = {
    ['insufficient supply'] = 'Need 1 Supply to turn this trench',
    ['occupied trench'] = 'Empty this trench before turning it',
    ['held ground'] = 'Cannot edit trenches near a held flag',
}
local function condition(text, work)
    if not work or work.hp == work.maximum then
        return text
    end
    local percent = math.floor(100 * work.hp / work.maximum)
    return text .. ' - ' .. (percent == 0 and '<1' or percent) .. '% HP'
end
local function orderHost(t)
    local host, game = t.host, t.host.game
    local function guard(locked)
        return not t.closed and (not locked or t.locked == true) and t.adapter.guard(t.target, t.side)
    end
    local function sell(id)
        local ref = game.Get_Object_By_ID(id)
        assert(not t.retired and identity(t, ref) == id and guard(true), 'uncertain sale')
        t.retired = id
        return host.sell(id)
    end
    local function show(card)
        assert(guard(false) and not t.retired, 'lost card')
        t.locked = true
        assert(host.notice('Answer the order before deploying') == true, 'no card notice')
        host.show(card)
    end
    local function changed(old, work, turned)
        assert(t.retired == old and guard(true), 'lost replacement')
        t.retired, t.locked = nil, false
        note(t, 'changed ' .. old .. ' -> ' .. work.line)
        local text = turned and 'Trench turned - 1 Supply' or 'Original facing restored - free'
        if not turned and work.hp < work.maximum then
            text = 'Facing restored - free'
        end
        pcall(host.notice, condition(text, work))
        return true
    end
    return {
        game = game,
        link = t.link,
        sides = host.sides,
        human = host.human,
        editable = host.editable,
        guard = guard,
        sell = sell,
        show = show,
        unavailable = function(why)
            if guard(false) and not t.locked then
                host.notice(prompts[why] or 'Trench not verified - no charge')
            end
        end,
        released = function(kept, work)
            assert(t.locked and not t.retired, 'wrong card release')
            t.locked = false
            local text = kept and 'Facing kept - free' or 'Order declined - no charge'
            assert(host.notice(condition(text, work)) == true, 'no release notice')
        end,
        changed = changed,
        preview = host.preview,
        wound = host.wound,
        debit = host.debit,
        place = function(player, name, x, y, angle)
            return host.place(player, name, x, y, angle, false, true)
        end,
        notice = host.notice,
        stop = function(why)
            stop(t, why)
        end,
    }
end
-- A mixed return contains both armies. Only the player's captured strip
-- (including that command) can authorize orders, never the recovered rear.
local function transferred(t, receipt)
    if not t.captured then
        return
    end
    local ids, missing = {}, {}
    for label, side in pairs(t.captured) do
        if side == t.player then
            ids[label], missing[label] = receipt.ids[label], receipt.missing[label]
        end
    end
    if next(ids) then
        return { ids = ids, missing = missing, side = t.player, recaptured = t.defending }
    end
end
local function prompt(t, status)
    if t.orders.protected then
        local gap = 'Gaps - held flags block turns'
        t.host.notice(status == 'partial' and gap or 'Held flags block trench turns')
    elseif not t.orders.available then
        local gap = 'Gaps - no trench ready to turn'
        t.host.notice(status == 'partial' and gap or 'No captured trench ready to turn')
    elseif status == 'partial' then
        t.host.notice('Gaps - select empty captured trench')
    elseif t.orders.damaged and t.orders.damaged > 0 then
        t.host.notice('Select captured trench (' .. t.orders.damaged .. ' damaged)')
    else
        t.host.notice('Select an empty captured trench')
    end
end
local function release(t, status, receipt)
    assert(receipt.side == t.side and not t.closed, 'unexpected army')
    note(t, status .. ' ' .. t.side)
    if t.relief then
        local prefix = status == 'partial' and 'Gaps - reserve' or 'Reserve'
        t.host.notice(prefix .. ' trenches built: ' .. receipt.trenches[t.player])
        return
    end
    -- A mixed audit can be partial because of the other army alone,
    -- or because emplacements were deliberately withdrawn on capture.
    if t.back and status == 'partial' and not receipt.gaps[t.player] then
        status = 'complete'
    end
    local orders = transferred(t, receipt)
    if t.back and not orders then
        -- Both commands are required, not two trench lines.
        local prefix = status == 'partial' and 'Gaps - your' or 'Your'
        t.host.notice(prefix .. ' trenches restored: ' .. receipt.trenches[t.player])
        return
    end
    assert(t.adapter.guard(t.target, t.side), 'lost deployment')
    if not t.back then
        assert(t.audited(receipt), 'lost landing audit')
    end
    t.audited = nil
    local host = orderHost(t)
    t.orders = assert(t.env.orders.bind(true, t.env, host, t.target, t.adapter, orders or receipt))
    prompt(t, status)
end
local function tick(t)
    if t.step then
        local status, result = t.step()
        assert(not t.closed, 'interrupted crossing')
        if status == 'complete' or status == 'partial' then
            t.step = nil
            release(t, status, result)
        elseif status == 'ready' then
            t.host.notice('Checking the line - wait to deploy')
        else
            assert(status == 'pending' or status == 'audit', result or 'unknown crossing')
        end
    elseif t.orders then
        t.orders.tick()
    end
end
local function answer(t, data)
    if t.orders and t.locked then
        local before = t.retired
        t.orders.answer(data.StrategicEvent, data.ScriptString)
        -- The card has gone, but the new work and both balances are not yet
        -- settled. A failed HUD update must not interrupt that check.
        if not before and t.retired and not t.closed then
            pcall(t.host.notice, 'Checking trench - wait to deploy')
        end
    end
end
local function callbacks(t)
    local function call(fn, ...)
        if not t.closed then
            local ok, why = pcall(fn, t, ...)
            if not ok then
                stop(t, why)
            end
        end
    end
    local function close()
        local pending, retired = t.step, t.retired
        dispose(t)
        if pending then
            pcall(note, t, 'stop reason=phase need=audit got=closed')
        elseif retired then
            pcall(note, t, 'stop reason=phase need=settlement got=closed id=' .. retired)
        end
    end
    return {
        tick = function()
            call(tick)
        end,
        restored = function()
            return not t.closed and t.step == nil
        end,
        selection = function(data, active)
            call(selected, data, active)
        end,
        answer = function(data)
            call(answer, data)
        end,
        close = close,
    }
end
-- Engine rules identify the attacking faction. The human can be defending.
local function standing(t, offer, player)
    local e, field = t.env, offer.target
    local route = e.depthData.routes[field.region]
    local site = e.depthData.sites[route.sites[field.depth]]
    local reversed = field.holder ~= nil
    if reversed then
        assert(e.depthData.fixedBanks == true and field.holder == route.attacker, 'unknown defender')
    end
    local army = e.depth.army
    local attacker = assert(army(reversed and route.defender or route.attacker), 'unknown front')
    local defender = assert(army(field.holder or route.defender), 'unknown holder')
    t.defending = attacker ~= player
    local human, other = t.host.sides()
    local function custody()
        local a, b = t.host.sides()
        local game = t.host.game
        if a ~= human or b ~= other or game.Is_Object_Valid(a) ~= true or game.Is_Object_Valid(b) ~= true then
            return false
        end
        return t.host.human(a) == true
            and t.host.human(b) == false
            and army(game.Get_Player_Faction(a) .. '_Strategic') == player
            and army(game.Get_Player_Faction(b) .. '_Strategic') == (t.defending and attacker or defender)
    end
    local function receipt(leaf)
        if site.early then
            local map = e.depth.field(e.depthData, field.region, field.depth, field.age, field.previous)
            return map
                and map.instance == field.instance
                and (leaf == nil or site.stock and leaf == map.instance)
        end
        return leaf == (site.stock and field.instance or nil)
    end
    local function guard()
        local live, region, depth, side, _, leaf = t.link.suppressed()
        return live == true
            and region == field.region
            and depth == field.depth
            and side == attacker
            and custody()
            and receipt(leaf)
    end
    assert(guard(), 'no standing receipt')
    local pass = { guard = guard, target = field, mixed = true }
    if not offer.relief then
        local plan = e.standing.plan(e, t.link, offer.ticket, field)
        note(
            t,
            'history '
                .. field.region
                .. ':'
                .. field.depth
                .. ' count='
                .. field.previous
                .. ' works='
                .. plan.count
        )
        pass.report, t.captured = plan.report, plan.captured
    end
    return pass
end
local function prepare(t, offer, player)
    local h, e = t.host, t.env
    t.player = assert(players[player], 'unknown player')
    local pass = offer.standing and standing(t, offer, player)
        or assert(e.crossing.arrive(true, e, t.link, offer, player))
    t.target, t.back, t.audited = pass.target, pass.mixed or pass.report ~= nil, pass.audited
    t.side = t.back and 'both' or t.player
    local function guard()
        return not t.closed and h.guard() == true and pass.guard() == true
    end
    local bound = {
        game = h.game,
        link = t.link,
        sides = h.sides,
        human = h.human,
        guard = guard,
        locate = h.locate,
        notice = h.notice,
        preview = h.preview,
        place = h.place,
        wound = h.wound,
    }
    t.adapter = assert(e.landing.bind(true, e, bound, t.target, t.side))
    if offer.relief then
        local report, why, kept, blocked = e.reliefLine.plan(true, e, h, t.target, player, t.adapter)
        if kept or blocked then
            note(t, kept and 'stock line kept' or 'no reserve site')
            h.notice(kept and 'Existing trenches kept' or 'Reserve blocked - dig elsewhere')
            return callbacks(t)
        end
        pass.report, t.relief = assert(report, why), true
    end
    local rules = { carry = e.carry, frontier = e.frontier, util = e.rt.util }
    if t.back then
        t.step = assert(e.push.back(true, rules, t.adapter, t.target, pass.report))
    else
        t.step = assert(e.push.open(true, rules, t.adapter, pass.field, pass.visit, t.target))
    end
    assert(h.notice('Rebuilding the line - please wait') == true, 'no deployment notice')
    tick(t)
    return callbacks(t)
end
---@param enabled boolean
---@param env table
---@param host table
---@param offer table? # Consumed nomination; nil on the first visit or hold.
---@param player string
---@return table?,string?
function deployment.open(enabled, env, host, offer, player)
    if enabled ~= true or env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    if not offer then
        return nil, 'no crossing'
    end
    local t = { host = host, env = env, link = host.link }
    local ok, value = pcall(prepare, t, offer, player)
    if not ok then
        stop(t, value)
        return nil, tostring(value)
    end
    return value
end
return deployment
