-- TEST June control, then one replay after real campaign recovery. The old
-- player and object IDs are never handles on the receiving field.

local function receipt(link, text)
    assert(link.Log('INFO', 'M3 ' .. text) == true, 'missing history')
end

local function field(t)
    local amount, a, b = t.beach.balances(t.again)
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
-- A lost flag or 120 such ticks without proof fails CLOCK, not the archive.
local function elapsed(t, commit, left, right)
    local first, previous, ticks = nil, nil, 0
    local function finish(label, seconds)
        receipt(t.link, label .. ' ' .. seconds .. ' points=' .. left .. '/' .. right .. ' ticks=' .. ticks)
        if commit then
            commit()
            t.offer()
        end
    end
    local function observe()
        local seconds = t.seconds()
        assert(seconds > 1650 and seconds <= (previous or 1745), 'unexpected time')
        previous = seconds
        if left ~= 3 or right ~= 3 then
            return finish('flag', seconds)
        end
        if seconds < 1739 then
            if not first then
                first = seconds
                receipt(t.link, 'running ' .. seconds)
            elseif first - seconds >= 6 then
                return finish('later', seconds)
            end
        end
        if ticks == 120 then
            return finish('held', seconds)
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
end

return function(t, read, links, baseline, keys)
    local runtime, link = t.runtime, t.link
    local rule, util = runtime.modules[1].rule, runtime.util
    local cfg = t.again and t.cfg or rule.second(t.cfg, util)
    local ticket = t.again and t.ticket or t.ticket .. '_B'
    local first = { ticket = ticket, swept = t.swept, baseline = baseline, links = links }
    local deployment
    return function(phase)
        local funds, left, right = field(t)
        assert(phase == 'battle' or left == 3 and right == 3, 'lost point')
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
            return elapsed(t, nil, left, right)
        end
        assert(rule.dug(deployment, report, cfg, util).id == t.dig, 'lost dig')
        return elapsed(t, function()
            arm(t, read, cfg, first)
        end, left, right)
    end
end
