-- TEST June control, then one replay after real campaign recovery. The old
-- player and object IDs are never handles on the receiving field.

local function receipt(link, text)
    assert(link.Log('INFO', 'M3 ' .. text) == true, 'missing history')
end

local function field(t)
    local amount, a, b = t.beach.balances(t.again)
    local function side(team, player, faction)
        assert(team.PlayerRef == player and team.FactionRef == faction, 'wrong seat')
        assert(team.CPoints.CPointsMax == 6 and team.CPoints.CPointsOwned == 3, 'lost point')
    end
    local one, two = t.sides()
    side(one, a, 'Faction1')
    side(two, b, 'Faction2')
    return assert(tonumber(amount:match('^%d+')))
end

-- Read after the sixtieth tick and allow a pause, never change the clock.
-- No offer in August or if a flag has fallen in the meantime.
local function elapsed(t, commit)
    local first, previous
    local function watch()
        field(t)
        local seconds = t.seconds()
        assert(seconds > 1650 and seconds <= (previous or 1745), 'unexpected time')
        previous = seconds
        if seconds < 1739 then
            if not first then
                first = seconds
                receipt(t.link, 'running ' .. seconds)
            elseif first - seconds >= 6 then
                receipt(t.link, 'later ' .. seconds)
                if commit then
                    commit()
                    t.offer()
                end
                return
            end
        end
        return watch
    end
    return watch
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
end

return function(t, read, links, baseline, keys)
    local runtime, link = t.runtime, t.link
    local rule, util = runtime.modules[1].rule, runtime.util
    local cfg = t.again and t.cfg or rule.second(t.cfg, util)
    local ticket = t.again and t.ticket or t.ticket .. '_B'
    local first = { ticket = ticket, swept = t.swept, baseline = baseline, links = links }
    local deployment
    return function(phase)
        local funds = field(t)
        local report, text = t.capture(link, read, runtime, cfg, ticket, links, baseline)
        receipt(link, phase .. ' ' .. text:match('^[^\n]+'))
        if phase == 'settled' then
            deployment = report
            return
        end
        local defender = false
        for _, item in ipairs(rule.census(report, cfg, util)) do
            if item.side == 'F1' and item.occupied then
                assert(not defender and keys[item.id], 'unexpected occupation')
                defender = true
            end
        end
        assert(defender, 'no French garrison')
        if phase == 'begin' then
            local cost = t.again and 3 or 5
            local initial = assert(tonumber(t.before:match('^%d+')))
            assert(funds == initial - cost or funds == initial - cost + 375, 'wrong payment')
            if not t.again then
                t.offer = t.offerFactory(nil, nil, t.sides)
                local paid = rule.dug(deployment, report, cfg, util)
                receipt(link, 'dug ' .. paid.line)
                t.dig = paid.id
            end
            first.report, first.text = report, text
            return
        end
        assert(phase == 'battle' and first.text, 'missing orders')
        if t.again then
            return elapsed(t)
        end
        assert(rule.dug(deployment, report, cfg, util).id == t.dig, 'lost dig')
        return elapsed(t, function()
            arm(t, read, cfg, first)
        end)
    end
end
