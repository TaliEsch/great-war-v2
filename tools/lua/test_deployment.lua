-- Real callback router, simulated engine and isolated landing/order protocols.
local function players(t)
    local a, b, x = { id = 10 }, { id = 20 }, { id = 30 }
    t.player, t.other, t.work = a, b, x
    return {
        Is_Object_Valid = function(ref)
            return not ref.expired
        end,
        Get_Object_ID = function(ref)
            assert(not ref.expired, 'expired reference')
            return ref.id
        end,
        Get_Object_By_ID = function(id)
            return ({ [10] = a, [20] = b, [30] = x })[id]
        end,
    }
end
local function fixtureHost(s)
    return {
        game = players(s),
        sides = function()
            return s.player, s.other
        end,
        guard = function()
            return not s.closed
        end,
        link = {
            Log = function(level, line)
                assert(level == 'INFO', 'level')
                s.last = line
                return true
            end,
        },
        notice = function(line)
            assert(#line <= 38, 'HUD overflow')
            s.hud = line
            return true
        end,
        show = function()
            s.shown = true
        end,
        sell = function(id)
            assert(id == 30, 'wrong sale')
            s.work.expired = true
            s.controller.selection({ Player = s.player, Object = s.other, IsSelected = false }, false)
            s.controller.selection({ Player = s.player, Object = s.work, IsSelected = false }, false)
            return true
        end,
    }
end
local function adapter(s, h, target, owner)
    return {
        guard = function(field, side)
            return field == target and owner == side and h.guard()
        end,
        run = function()
            s.step = s.step + 1
            if not h.guard() then
                return 'stopped', 'lost receipt'
            end
            if s.step == 1 then
                return 'pending'
            end
            if s.step == 2 then
                return 'ready', { side = owner }
            end
            if s.step == 12 then
                local trenches = { F1 = 17, F2 = 9 }
                local gaps = { [s.gap or 'F1'] = s.partial }
                return s.partial and 'partial' or 'complete', { side = owner, trenches = trenches, gaps = gaps }
            end
            return 'audit'
        end,
    }
end
local function orders(s, h, receipt)
    assert(s.step == 12 and receipt.side ~= 'both' and h.guard(false) and not h.guard(true), 'receipt or lock')
    s.available = true
    return {
        available = true,
        select = function(player, id)
            assert(player == 10 and id == 30, 'wrong choice')
            h.show('card')
        end,
        unselect = function()
            error('sold ID re-read')
        end,
        answer = function(event, button)
            assert(event == 'card' and button == 'ok' and h.guard(true) and h.sell(30), 'wrong answer')
            s.changed = h.changed(30, { line = '31|B03', hp = 800, maximum = 800 }, true)
        end,
        close = function()
            s.closed = true
        end,
        tick = function()
            s.tick = true
        end,
    }
end
local function setup(rt, back, fault)
    local s = { step = 0, partial = fault == 'partial' }
    local pass = {
        target = {},
        visit = {},
        audited = function(receipt)
            assert(not back and not s.landed and s.step == 12 and receipt.side == 'F1', 'bad audit')
            s.landed = true
            return true
        end,
        field = {},
        report = back and {} or nil,
        guard = function()
            return not s.lost
        end,
    }
    local function bind(enabled, _, host, field, side)
        assert(enabled and field == pass.target and side == (back and 'both' or 'F1'), 'unexpected bind')
        return adapter(s, host, field, side)
    end
    local function land(enabled, _, h, a, b, c)
        assert(
            enabled
                and (
                    back and a == pass.target and b == pass.report
                    or not back and a == pass.field and b == pass.visit and c == pass.target
                ),
            'wrong landing'
        )
        return h.run
    end
    local e = {
        rt = rt,
        landing = { bind = bind },
        push = { open = land, back = land },
        crossing = {
            arrive = function()
                if fault ~= 'refused' then
                    return pass
                end
                return nil, 'denied'
            end,
        },
        orders = {
            bind = function(_, _, h, _, _, receipt)
                return orders(s, h, receipt)
            end,
        },
    }
    return s, e, fixtureHost(s)
end

local function choose(confirm, s, ctrl, fault)
    confirm(s.available and not s.tick and s.landed)
    confirm(s.hud == (s.partial and 'Gaps - select empty captured trench' or 'Select an empty captured trench'))
    ctrl.selection({ Player = s.player, IsSelected = false }, false)
    ctrl.selection({ Player = s.player, Object = { expired = true }, IsSelected = false }, false)
    ctrl.tick()
    ctrl.selection({ Player = s.other, Object = s.work, IsSelected = true }, true)
    ctrl.answer({ StrategicEvent = 'card', ScriptString = 'ok' })
    confirm(s.tick and not s.shown and not s.changed)
    if fault == 'stale' then
        s.work.expired = true
    end
    ctrl.selection({ Player = s.player, Object = s.work, IsSelected = true }, true)
    if fault == 'stale' then
        confirm(s.closed and not s.shown and s.last:match('expired'))
        confirm(s.hud == 'Line check stopped - orders closed')
        return
    end
    confirm(s.shown)
    ctrl.answer({ StrategicEvent = 'card', ScriptString = 'ok' })
    confirm(s.changed and s.hud:match('1 Supply'))
    ctrl.close()
    s.tick = false
    ctrl.tick()
    confirm(s.closed and not s.tick)
end

local function stopped(confirm, s, fault, ctrl)
    local message = s.last
    local expected = fault == 'early' and 'phase need=audit got=closed'
        or 'deployment need=valid got=lost receipt'
    confirm(message == 'DF deployment stop reason=' .. expected, message)
    ctrl.close()
    confirm(s.step < 3 and not s.available and message == s.last)
end

local function advance(confirm, s, ctrl, fault)
    confirm(s.step == 1 and not s.available)
    if fault == 'lost' then
        s.lost = true
    elseif fault == 'early' then
        ctrl.close()
    end
    for _ = 1, 10 do
        ctrl.tick()
    end
    confirm(not s.available)
    ctrl.tick()
end

local function restored(confirm, s, reverse)
    local expected = s.partial and 'Gaps - your trenches restored: ' or 'Your trenches restored: '
    confirm(not s.available and s.hud == expected .. (reverse and '9' or '17'), s.hud)
end

local function scenario(confirm, rt, lib, back, fault, reverse)
    local s, e, host = setup(rt, back, fault)
    s.gap = reverse and 'F2' or 'F1'
    local open = lib('Deployment').open
    confirm(not open(false, e, host, {}, 'ALLIED') and not open(true, e, host, nil, 'ALLIED'))
    local ctrl, why = open(true, e, host, {}, reverse and 'GERMAN' or 'ALLIED')
    if fault == 'refused' then
        confirm(not ctrl and s.step == 0 and s.last:match('denied'))
        return
    end
    s.controller = confirm(ctrl, why)
    advance(confirm, s, ctrl, fault)
    if fault == 'lost' or fault == 'early' then
        stopped(confirm, s, fault, ctrl)
        return
    end
    confirm(s.step == 12)
    if back then
        restored(confirm, s, reverse)
        return
    end
    choose(confirm, s, ctrl, fault)
end

local function freeRestoration(confirm, make, deploy)
    for _, fault in ipairs({ 'blocked', 'refuse' }) do
        local s = make(false, 'deploy', deploy)
        s.fault = fault
        s.select()
        s.buy()
        s.wait(12)
        local trench = assert(s.list[s.right], 'missing restored trench')
        confirm(s.right ~= 31 and trench.hp == 401.5 and trench.facing == s.oldAngle)
        confirm(trench.name == s.from and s.wounds == 1)
        confirm(s.sales == 1 and s.bills == 0 and s.funds == 2)
        confirm(s.hud == 'Facing restored - free - 50% HP', s.hud)
        s.actions.close()
    end
end

local function protectedTrenches(confirm, make, deploy)
    -- The only damaged trench is protected. With its neighbour also
    -- protected there is no order to advertise, even on a full landing.
    for _, both in ipairs({ false, true }) do
        local protected = make(false, 'deploy', function(state, env, field, bound, receipt)
            state.editable = function(x, y)
                local kept = state.list[31]
                return not both and (x ~= kept.x or y ~= kept.y)
            end
            return deploy(state, env, field, bound, receipt)
        end)
        local prompt = both and 'Held flags block trench turns' or 'Select an empty captured trench'
        confirm(protected.hud == prompt, protected.hud)
        protected.select(31)
        confirm(protected.hud == 'Cannot edit trenches near a held flag' and protected.offers == 0)
        protected.actions.close()
    end
    -- One refused site and one protected survivor. Neither can be turned,
    -- but the player still needs to know that the line has a gap.
    local gap = make(false, 'deploy', function(state, env, field, bound, receipt)
        receipt.ids[90], receipt.missing[90] = nil, 'obstructed'
        state.editable = function()
            return false
        end
        return deploy(state, env, field, bound, receipt)
    end)
    confirm(gap.hud == 'Gaps - held flags block turns', gap.hud)
    gap.select(31)
    confirm(gap.hud == 'Cannot edit trenches near a held flag' and gap.offers == 0 and gap.sales == 0)
    gap.actions.close()
    -- No surviving candidate is not a refusal by a held flag.
    local absent = make(false, 'deploy', function(state, env, field, bound, receipt)
        receipt.ids[90], receipt.missing[90] = nil, 'obstructed'
        receipt.ids[91], receipt.missing[91] = nil, 'obstructed'
        return deploy(state, env, field, bound, receipt)
    end)
    confirm(absent.hud == 'Gaps - no trench ready to turn', absent.hud)
    absent.actions.close()
end

local function interruptions(confirm, make, deploy)
    local intact = make(false, 'deploy', function(state, env, field, bound, receipt)
        receipt.ids[91] = nil -- damaged, but not part of this capture
        return deploy(state, env, field, bound, receipt)
    end)
    confirm(intact.hud == 'Select an empty captured trench', intact.hud)
    intact.select(30)
    intact.choose('KEEP')
    intact.choose('KEEP_CONFIRM')
    confirm(intact.hud == 'Facing kept - free' and intact.sales == 0, intact.hud)
    intact.actions.close()
    -- A surviving half point must not look like a destroyed trench.
    local critical = make(false, 'deploy', function(state, env, field, bound, receipt)
        state.list[31].hp = 0.5
        return deploy(state, env, field, bound, receipt)
    end)
    critical.select()
    critical.choose('KEEP')
    critical.choose('KEEP_CONFIRM')
    confirm(critical.hud == 'Facing kept - free - <1% HP' and critical.sales == 0, critical.hud)
    critical.actions.close()
    local interrupted = make(false, 'deploy', deploy)
    -- P218b June, vm10: the live bridge accepted this receipt before selection.
    confirm(
        interrupted.signals[1] == 'DF deployment complete F1'
            and interrupted.hud == 'Select captured trench (1 damaged)'
    )
    interrupted.select()
    interrupted.buy()
    interrupted.wait(10)
    confirm(interrupted.hud == 'Checking trench - wait to deploy' and interrupted.bills == 0, interrupted.hud)
    local before = #interrupted.signals
    interrupted.actions.close()
    interrupted.actions.close()
    interrupted.wait(30)
    confirm(interrupted.bills == 0 and interrupted.sales == 1 and #interrupted.signals == before + 1)
    confirm(interrupted.signals[before + 1]:match('stop reason=phase need=settlement got=closed id=31'))
    local silent = make(false, 'deploy', deploy)
    silent.select()
    silent.failPending = true
    silent.buy()
    silent.wait(12)
    confirm(silent.missed and silent.sales == 1 and silent.bills == 1)
    confirm(silent.hud == 'Trench turned - 1 Supply - 50% HP', silent.hud)
    silent.actions.close()
    local none = make(false, 'deploy', function(state, env, field, bound, receipt)
        receipt.ids = { [80] = 1, [95] = 55 }
        return deploy(state, env, field, bound, receipt)
    end)
    none.select()
    confirm(none.hud == 'No captured trench ready to turn' and none.offers == 0 and none.sales == 0, none.hud)
    confirm(table.concat(none.notes):match('no eligible captured trench'))
    none.actions.close()
end

local function controls(s, driver)
    return {
        select = function(_, id)
            driver.selection({ Player = s.player, Object = s.list[id], IsSelected = true }, true)
        end,
        answer = function(event, button)
            driver.answer({ StrategicEvent = event, ScriptString = button })
        end,
        tick = driver.tick,
        close = driver.close,
    }
end

-- Keep the landing result fixed here; use real Orders, Turn, Roster and Parapet.
-- The mixed receipt also names the other command and one of our own rear
-- works. Neither belongs in the captured strip the card may operate on.
local function mixed(make, lib, confirm, reverse, defending, receiptType, gap)
    local routes = lib('Mechanics/depthData')
    if receiptType then
        routes = lib('Mechanics/V2_CampaignFields')(routes)
    end
    local seat, army = reverse and 'GERMAN' or 'ALLIED', reverse and 'F2' or 'F1'
    local function deploy(s, env, field, bound, receipt)
        env.depthData, env.orders, env.depth = routes, lib('TurnOrders'), lib('Mechanics/depth')
        local allowed = bound.guard
        bound.guard = function(target, owner)
            return allowed(target, owner == 'both' and army or owner)
        end
        env.landing = {
            bind = function()
                return bound
            end,
        }
        env.standing = {
            plan = function()
                local labels = { [80] = army, [91] = army, [99] = reverse and 'F1' or 'F2' }
                return { report = {}, count = 3, captured = labels }
            end,
        }
        receipt.side, receipt.ids[99] = 'both', reverse and 1 or 2
        receipt.gaps = { [gap or army] = gap ~= nil }
        env.push = {
            back = function()
                return function()
                    return gap and 'partial' or 'complete', receipt
                end
            end,
        }
        s.link.Log = function()
            return true
        end
        s.notice = function(text)
            s.hud = text
            return true
        end
        local wrong, opposite = true, true
        local name = receiptType == 'native' and field.instance or nil
        local attack = field.region == 19 and 'GERMAN' or 'ALLIED'
        -- At Thionville and Metz a German attack means the
        -- player has recaptured the region. The command banks do not move.
        if receiptType and reverse ~= defending then
            field.holder = routes.routes[field.region].attacker
            attack = 'GERMAN'
        end
        s.link.suppressed = function()
            return true,
                field.region,
                field.depth,
                opposite and (attack == 'GERMAN' and 'ALLIED' or 'GERMAN') or attack,
                nil,
                wrong and 'FOREIGN' or name
        end
        local offer = { standing = true, target = field }
        local open = lib('Deployment').open
        confirm(not open(true, env, s, offer, seat))
        opposite = false
        confirm(not open(true, env, s, offer, seat))
        wrong = false
        if receiptType then
            local site = routes.sites[routes.routes[field.region].sites[1]]
            confirm(field.instance == site.late)
            if receiptType == 'alias' then
                -- Same dated map, but a non-nil native name is not proof of substitution.
                confirm(field.region == 20 and not site.stock)
                name = field.instance
                confirm(not open(true, env, s, offer, seat))
                name = nil
            end
            field.previous = 1 -- middle band: neither a matching name nor an override suffices
            confirm(not open(true, env, s, offer, seat))
            field.previous = 2
        end
        confirm(not open(true, env, s, offer, reverse and 'ALLIED' or 'GERMAN'))
        local driver = assert(open(true, env, s, offer, seat))
        return controls(s, driver)
    end
    local s = make(reverse, 'deploy', deploy, defending, receiptType and routes, receiptType == 'alias' and 20)
    local normal = 'Select captured trench (1 damaged)'
    confirm(s.hud == (gap == army and 'Gaps - select empty captured trench' or normal), s.hud)
    s.select(30)
    confirm(s.offers == 0 and s.sales == 0)
    s.select(31)
    confirm(s.offers == 1 and s.sales == 0)
    s.buy()
    s.wait(11)
    confirm(s.sales == 1 and s.bills == 0, s.hud)
    s.wait(1)
    confirm(s.bills == 1 and s.funds == 1 and s.hud == 'Trench turned - 1 Supply - 50% HP', s.hud)
    s.actions.close()
end

local function cards(confirm, lib, make)
    local function deploy(s, env, field, bound, receipt)
        local function yes()
            return true
        end
        local pass = { target = field, guard = yes, audited = yes }
        env.crossing = {
            arrive = function()
                return pass
            end,
        }
        env.orders = lib('TurnOrders')
        env.landing = {
            bind = function()
                return bound
            end,
        }
        env.push = {
            open = function(_, rules)
                assert(rules.util == env.rt.util, 'wrong push runtime')
                return function()
                    return next(receipt.missing) and 'partial' or 'complete', receipt
                end
            end,
        }
        s.signals = {}
        s.link.Log = function(level, message)
            assert(level == 'INFO', 'order log severity')
            s.signals[#s.signals + 1] = message
            return true
        end
        s.notice = function(message)
            assert(#message <= 38, message)
            if s.failPending and message == 'Checking trench - wait to deploy' then
                s.missed = true
                error('HUD closed')
            end
            s.hud = message
            return true
        end
        local driver = assert(lib('Deployment').open(true, env, s, {}, 'ALLIED'))
        return controls(s, driver)
    end
    freeRestoration(confirm, make, deploy)
    protectedTrenches(confirm, make, deploy)
    interruptions(confirm, make, deploy)
    local s = make(false, 'deploy', deploy)
    local occupied = s.link.Get_Trench_Occupied
    s.link.Get_Trench_Occupied = function()
        return nil
    end
    s.select()
    confirm(s.hud == 'Trench not verified - no charge' and s.offers == 0 and s.sales == 0, s.hud)
    confirm(table.concat(s.notes):match('declined quote 31 unknown garrison'))
    s.link.Get_Trench_Occupied = occupied
    s.funds = 0
    s.select()
    confirm(s.hud == 'Need 1 Supply to turn this trench' and s.offers == 0, s.hud)
    s.funds, s.manned = 2, true
    s.select()
    confirm(s.hud == 'Empty this trench before turning it' and s.sales == 0 and s.offers == 0, s.hud)
    local messages = table.concat(s.notes, '|')
    confirm(
        messages:match('declined quote 31 occupied trench')
            and messages:match('declined quote 31 insufficient supply')
    )
    s.manned = false
    s.select()
    s.choose('KEEP')
    s.choose('KEEP_CONFIRM')
    confirm(s.hud == 'Facing kept - free - 50% HP' and s.sales == 0, s.hud)
    s.buy()
    s.select()
    s.choose('TURN')
    s.manned = true
    s.choose('TURN_CONFIRM')
    confirm(s.hud == 'Order declined - no charge' and s.sales == 0 and s.bills == 0, s.hud)
    s.manned = false
    s.select()
    s.buy()
    confirm(s.hud == 'Checking trench - wait to deploy' and s.bills == 0, s.hud)
    s.wait(12)
    confirm(
        s.offers == 3 and s.sales == 1 and s.bills == 1 and s.hud == 'Trench turned - 1 Supply - 50% HP',
        s.hud
    )
    s.actions.close()
    confirm(not table.concat(s.signals):match('need=settlement'))
end

local function reserveReceipt(confirm, t, notices, mode)
    if mode == 'denied' then
        confirm(#notices == 1 and notices[1] == 'Reserve blocked - dig elsewhere', t.log)
        confirm(t.probes == 4 and t.writes == 0 and t.log:find('DF deployment no reserve site', 1, true))
    elseif mode == 'stock' then
        confirm(#notices == 1 and notices[1] == 'Existing trenches kept' and t.writes == 0 and t.probes == 0)
        confirm(t.log:find('DF deployment stock line kept', 1, true))
    else
        local expected = { complete = 2, partial = 1, blocked = 0 }
        confirm(t.writes == expected[mode] and t.probes == 4, t.log)
        local prefix = mode == 'complete' and 'Reserve' or 'Gaps - reserve'
        confirm(notices[#notices] == prefix .. ' trenches built: ' .. t.writes, t.log)
    end
    confirm(not t.log:find('stop reason=', 1, true))
end

-- Use the real relief census, adapter and Push audit through Deployment.
local function fallback(confirm, lib, fresh, env, german, mode)
    local t = fresh(german, 32, 1, 2)
    local notices = {}
    function t.host.notice(text)
        notices[#notices + 1] = text
        return true
    end
    function t.host.link.suppressed()
        return true, 32, 1, 'ALLIED', nil, t.field.instance
    end
    if mode == 'stock' then
        t.add(t.name, t.player, -3820, german and 10820 or -9980, t.angle)
    elseif mode == 'denied' then
        t.refuse = function()
            return true
        end
    elseif mode == 'partial' or mode == 'blocked' then
        -- Both sites passed planning. One or both now fail before writing.
        t.refuse = function(_, _, probe)
            return probe == 3 or mode == 'blocked' and probe == 4
        end
    end
    local offer = { target = t.field, standing = true, relief = true }
    local driver = assert(lib('Deployment').open(true, env, t.host, offer, t.army))
    for _ = 1, 11 do
        driver.tick()
    end
    confirm(driver.restored(), t.log)
    driver.close()
    confirm(not driver.restored())
    reserveReceipt(confirm, t, notices, mode)
end

return function(confirm, fixture, source, make, fresh, relief)
    local _, _, rt, lib = fixture.mechanic('carry', source)
    rt.config.enabled = true
    for _, mode in ipairs({ 'stock', 'partial', 'complete', 'blocked', 'denied' }) do
        fallback(confirm, lib, fresh, relief, true, mode)
        fallback(confirm, lib, fresh, relief, false, mode)
    end
    cards(confirm, lib, make)
    mixed(make, lib, confirm, false)
    mixed(make, lib, confirm, true)
    mixed(make, lib, confirm, false, true)
    mixed(make, lib, confirm, true, true)
    for _, gap in ipairs({ 'F1', 'F2' }) do
        mixed(make, lib, confirm, true, true, nil, gap)
        mixed(make, lib, confirm, false, false, nil, gap)
    end
    for _, receiptType in ipairs({ 'native', 'substitute', 'alias' }) do
        mixed(make, lib, confirm, false, false, receiptType)
        mixed(make, lib, confirm, true, true, receiptType)
        mixed(make, lib, confirm, false, true, receiptType)
        mixed(make, lib, confirm, true, false, receiptType)
    end
    scenario(confirm, rt, lib, true, 'normal', true)
    scenario(confirm, rt, lib, true, 'partial', true)
    for _, back in ipairs({ false, true }) do
        for _, fault in ipairs({ 'normal', 'partial', 'refused', 'stale', 'early', 'lost' }) do
            scenario(confirm, rt, lib, back, fault)
        end
    end
end
