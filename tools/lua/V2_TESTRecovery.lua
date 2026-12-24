-- TEST June control, then one replay after real campaign recovery. The old
-- player and object IDs are never handles on the receiving field.

local function receipt(link, text)
    assert(link.Log('INFO', 'M3 ' .. text) == true, 'missing history')
end

local function field(t)
    local amount, a, b = t.beach.balances(t.again, t.visit)
    local function side(team, player, faction)
        assert(team.PlayerRef == player and team.FactionRef == faction, 'wrong seat')
        local points = team.CPoints
        assert(points.CPointsMax == 6 and points.CPointsOwned >= 0 and points.CPointsOwned <= 6, 'points')
        return points.CPointsOwned
    end
    local one, two = t.sides()
    local left, right = side(one, a, 'Faction1'), side(two, b, 'Faction2')
    return assert(tonumber(amount:match('^%d+'))), left, right
end

-- Stock calls CTrenchPauseTimer every second, even if MainTimer is held.
-- At defended sites continue through changes of flag and watch at least
-- 120 seconds after the first stationary clock reading.
local function elapsed(t, commit, left, right)
    local first, crossing, previous, ticks = nil, nil, nil, 0
    local pause, falling, resumed
    local lower, upper = t.visit and 1440 or 1650, t.visit and 1800 or 1745
    local function finish(label, seconds)
        receipt(t.link, label .. ' ' .. seconds .. ' points=' .. left .. '/' .. right .. ' ticks=' .. ticks)
        if commit then
            commit()
            t.offer()
        end
    end
    local function contest(seconds)
        if seconds == previous and not pause then
            pause = ticks
            receipt(t.link, 'pause ' .. seconds .. ' ticks=' .. ticks)
        elseif pause and not resumed and seconds < previous then
            resumed = true
            receipt(t.link, 'resumed ' .. seconds .. ' ticks=' .. ticks)
        end
        if ticks % 10 == 0 then
            receipt(t.link, 'time ' .. seconds .. ' ticks=' .. ticks .. ' points=' .. left .. '/' .. right)
        end
    end
    local function observed()
        return ticks >= (pause or 0) + 120 and (not t.visit or not crossing or ticks >= crossing + 6)
    end
    local function observe()
        local seconds = t.seconds()
        assert(seconds > lower and seconds <= (previous or upper), 'unexpected time')
        if t.visit then
            contest(seconds)
        elseif left ~= 3 or right ~= 3 then
            return finish('flag', seconds)
        end
        previous = seconds
        if seconds < 1739 then
            if not first then
                first, crossing = seconds, ticks
                receipt(t.link, 'running ' .. seconds)
            elseif not falling and first - seconds >= 6 then
                falling = true
                if not pause then
                    return finish('later', seconds)
                end
                receipt(t.link, 'later ' .. seconds)
            end
        end
        if observed() then
            return finish(falling and 'observed' or 'held', seconds)
        end
        return true
    end
    local function watch()
        ticks = ticks + 1
        local _, a, b = field(t)
        left, right = a, b
        if observe() then
            return watch
        end
    end
    if observe() then
        return watch
    end
end

local function arm(t, read, cfg, first)
    local link = t.link
    local spent = false
    local function observe()
        if spent then
            return
        end
        spent = true
        if not pcall(t.collect, link, read, t.runtime, cfg, first.ticket, first) then
            pcall(link.KV_Del, 'c2.out')
            pcall(link.Log, 'INFO', 'M3 closing failed')
        end
    end
    assert(link.On_Before_Cache_Tactical(observe) == true, 'no second settlement')
    receipt(link, 'armed ' .. first.ticket)
    assert(not spent, 'premature settlement')
end

local function may(t, read)
    local first, cfg, runtime = t.may, t.cfg, t.runtime
    local rule, util = runtime.modules[1].rule, runtime.util
    local function sides()
        local funds, a, b = t.beach.balances(false, 3, true)
        local one, two = t.sides()
        assert(
            one.PlayerRef == a
                and two.PlayerRef == b
                and one.FactionRef == 'Faction2'
                and two.FactionRef == 'Faction1',
            'changed seats'
        )
        receipt(t.link, 'Ornes German/French ' .. funds)
        return one, two
    end
    local function record(phase)
        sides()
        local report, text = t.capture(t.link, read, runtime, cfg, first.ticket, first.links, first.baseline)
        receipt(t.link, 'May ' .. phase .. ' ' .. text:match('^[^\n]+'))
        return report, text
    end
    local function check(phase, wounded)
        local report, text = record(phase)
        local digs = rule.southern(report, cfg, util, wounded, wounded)
        assert(digs[1].id == t.west and digs[2].id == t.dig, 'different purchases')
        return report, text
    end
    return function(phase)
        if phase == 'restore' then
            check('ready', false)
            t.wound('restore', t.dig, cfg.controlHP, { [t.dig] = cfg.controlHP })
            check('immediate', true)
        elseif phase == 'begin' then
            first.report, first.text = check(phase, true)
            first.accept, first.swept = t.victory(sides, t.swept)
        elseif phase == 'battle' then
            rule.southward(first.report, record(phase), cfg, util, true)
            arm(t, read, cfg, first)
            first.accept()
            receipt(t.link, 'May accept tick=60 points=3/3')
        else
            check(phase, phase == 'settled')
        end
    end
end

return function(t, read, links, baseline, keys)
    if t.may then
        return may(t, read)
    end
    local runtime, link = t.runtime, t.link
    local rule, util = runtime.modules[1].rule, runtime.util
    local july = t.visit == 3
    local cfg = (t.again or july) and t.cfg or rule.second(t.cfg, util)
    local ticket = t.again and t.ticket or t.ticket .. '_B'
    if july then
        ticket = t.ticket:gsub('_B$', '_C')
    end
    local first = { ticket = ticket, swept = t.swept, baseline = baseline, links = links }
    local deployment
    local entered = false
    local function orders(initial, funds)
        local paid = initial - funds
        if paid < 0 then
            paid = paid + 375
        end
        local companies = (paid - (july and 4 or t.again and 0 or 2)) / 3
        assert(
            july and companies == 2
                or not july and (companies >= 5 and companies <= 10 and companies == math.floor(companies)),
            'wrong orders'
        )
        t.cost = paid
        receipt(link, 'paid ' .. paid .. ' companies=' .. companies)
    end
    local function payment(phase)
        local funds, left, right = field(t)
        assert(phase == 'battle' or left == 3 and right == 3, 'lost point')
        if phase == 'begin' then
            local initial = assert(tonumber(t.before:match('^%d+')))
            if t.visit then
                orders(initial, funds)
            end
            local expected = initial - (t.cost or (t.again and 3 or 5))
            assert(funds == expected or funds == expected + 375, 'wrong payment')
            entered = true
        elseif phase == 'battle' then
            assert(entered, 'missing orders')
        end
        return left, right
    end
    local function guard(report)
        local defender = false
        for _, item in ipairs(rule.census(report, cfg, util)) do
            if item.side == 'F1' and item.occupied then
                assert((not defender or t.visit) and keys[item.id], 'unexpected occupation')
                defender = true
            end
        end
        assert(defender, 'no French garrison')
    end
    return function(phase)
        local left, right = payment(phase)
        -- The return has no outgoing packet. Line already inventoried the
        -- restored works, garrison and new German orders (including wire).
        if t.again then
            receipt(link, phase .. ' revisit')
            if phase == 'battle' then
                return elapsed(t, nil, left, right)
            end
            return
        end
        local report, text = t.capture(link, read, runtime, cfg, ticket, links, baseline)
        receipt(link, phase .. ' ' .. text:match('^[^\n]+'))
        if phase == 'settled' then
            deployment = report
            return
        end
        guard(report)
        if phase == 'begin' then
            if july then
                local west, east = rule.purchases(report, cfg, util)
                for _, item in ipairs(rule.census(deployment, cfg, util)) do
                    assert(item.side ~= 'F1' or item.tag == 'H', 'pre-existing dig')
                end
                receipt(link, 'west ' .. west.line)
                receipt(link, 'east ' .. east.line)
                first.report, first.text = report, text
                t.west, t.dig = west.id, east.id
                t.wound('begin', east.id, 317.5, { [east.id] = 317.5 })
                return
            end
            if t.visit == 1 then
                local function sides()
                    field(t)
                    return t.sides()
                end
                first.accept, first.swept = t.victory(sides, t.swept)
            else
                t.offer = t.offerFactory(nil, nil, t.sides)
            end
            local paid = rule.dug(deployment, report, cfg, util)
            receipt(link, 'dug ' .. paid.line)
            t.dig = paid.id
            first.report, first.text = report, text
            return
        end
        assert(phase == 'battle' and first.text, 'missing orders')
        if july then
            local survivors = rule.defence(first.report, report, cfg, util)
            receipt(link, 'live ' .. #survivors)
            return arm(t, read, cfg, first)
        end
        assert(rule.dug(deployment, report, cfg, util).id == t.dig, 'lost dig')
        if t.visit == 1 then
            assert(left == 3 and right == 3, 'lost point')
            arm(t, read, cfg, first)
            first.accept()
            return receipt(link, 'accept tick=60 points=3/3')
        end
        return elapsed(t, function()
            arm(t, read, cfg, first)
        end, left, right)
    end
end
