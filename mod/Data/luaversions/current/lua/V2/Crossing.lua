-- Disabled player bridge. A launch request is not a result. Landing needs a
-- positive live suppression receipt AND the actual adjacent field, not a preview.
local crossing = {}

local function accepted(ok, why)
    assert(ok == true and why == nil, why or 'native request refused')
end

-- Reset even when there's no offer (including a failed frame). A request is
-- one-shot, but the player can leave a campaign before starting a battle.
local function reset(link)
    accepted(link.recreate(true))
end

-- Prefer the earlier layer when both visits survive. The hypothetical age
-- below is only a lower bound for planning, never a result or map selection.
local function back(env, field, pair, earlier, current)
    local route = env.depthData.routes[field.region]
    local side =
        assert(({ Faction1_Strategic = 'ALLIED', Faction2_Strategic = 'GERMAN' })[route.attacker], 'wrong army')
    local depth, previous = field.depth - 1, field.previous + 1
    local map = assert(
        env.depth.field(env.depthData, field.region, depth, current and current.age or field.age, previous)
    )
    local target = current or env.carry.battle(env.carryData, map, field.age, previous, env.rt.util)
    assert(
        target.region == field.region
            and target.depth == depth
            and target.instance == map.instance
            and target.previous == previous
            and target.age >= field.age,
        'wrong return'
    )
    local report = assert(
        env.recover.back(
            env,
            earlier.field,
            earlier.pair,
            field,
            pair,
            target,
            assert(earlier.missing, 'no landing proof')
        )
    )
    local rules = { carry = env.carry, frontier = env.frontier, util = env.rt.util }
    local count = assert(env.push.check(rules, target, report))
    assert(count > 0, 'empty return')
    local aim = { region = target.region, depth = depth, previous = previous, side = side, count = count }
    if depth == 1 then
        assert(env.depthData.sites[route.sites[depth]].stock == true, 'unconfirmed stock leaf')
        aim.leaf = map.instance
    end
    return aim, report
end

local function verified(env)
    local rule, book = env.history, env.book
    assert(
        type(rule) == 'table' and rule.id == 'history' and type(rule.step) == 'function',
        'wrong history rule'
    )
    assert(
        type(book) == 'table' and type(book.open) == 'function' and type(book.advance) == 'function',
        'wrong field ledger'
    )
end

local function scope(env, field, pair, earlier, player, current)
    verified(env)
    local aim, report
    -- There is one native scope. Prefer a verified return at nomination;
    -- missing proof never grants a return or blocks a separate forward offer.
    local returning = current and current.depth == field.depth - 1
    if returning or not current and earlier and earlier.missing then
        assert(earlier and earlier.missing, 'unverified landing')
        aim, report = back(env, field, pair, earlier, current)
    else
        assert(not current or current.depth == field.depth + 1, 'unrelated depth')
        aim = assert(env.frontier.forecast(env, field, pair))
    end
    assert(aim.side == player, 'not player attack')
    return aim, report
end

local function arm(env, link, state, player)
    reset(link)
    assert(type(link.suppressed) == 'function', 'missing receipt API')
    assert(state, 'missing campaign')
    local field, pair, earlier = env.settlement.offer(env, link, state)
    local aim = scope(env, field, pair, earlier, player)
    if aim.leaf then
        accepted(link.recreate(false, aim.region, aim.depth, aim.side, aim.previous, aim.leaf))
    else
        accepted(link.recreate(false, aim.region, aim.depth, aim.side, aim.previous))
    end
    return aim
end

---@param enabled boolean
---@param env table
---@param link table
---@param state table? # Previously committed by Settlement.frame in this VM.
---@param player string # Strategic campaign, never derived from the ticket.
---@return table?,string?
function crossing.request(enabled, env, link, state, player)
    if enabled ~= true or env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    local ok, aim = pcall(arm, env, link, state, player)
    if not ok then
        local clean, why = pcall(reset, link)
        if not clean then
            return nil, 'reset failed: ' .. tostring(why)
        end
        return nil, tostring(aim)
    end
    return aim
end

local function address(f)
    return table.concat({ f.region, f.depth, f.age, f.previous }, ':')
end

local function omissions(env, plan, receipt)
    local missing, seen = {}, {}
    for key, reason in pairs(receipt.missing) do
        assert(
            plan.selected[key] and key ~= plan.sites.command and type(reason) == 'string' and reason ~= '',
            'invalid omission'
        )
        missing[key] = true
    end
    for key, id in pairs(receipt.ids) do
        assert(
            plan.selected[key]
                and not missing[key]
                and not seen[id]
                and env.rt.util.integer(id, 1, 2147483647)
                and id ~= 32767,
            'unknown work'
        )
        seen[id] = true
    end
    for key in pairs(plan.selected) do
        assert(missing[key] or receipt.ids[key], 'unreported omission')
    end
    return missing
end

-- No completion receipt until the last audit. A partial line identifies
-- exactly which original labels were skipped; never infer gaps later.
local function audited(env, link, offer, plan, guard)
    local spent = false
    return function(receipt)
        assert(not spent and guard() and receipt.side == plan.side, 'expired landing')
        spent = true
        local missing = omissions(env, plan, receipt)
        local text =
            env.carry.gaps(offer.ticket, address(offer.field), address(offer.target), missing, env.rt.util)
        local function checked()
            local previous, why = link.KV_Get('df.skipped')
            assert(why == nil, 'unreadable landing')
            return previous
        end
        assert(checked() == nil and guard(), 'duplicate landing')
        local function store()
            local ok, why = link.KV_Set('df.skipped', text)
            return ok == true and not why and checked() == text
        end
        local ok, complete = pcall(store)
        if not ok or not complete then
            pcall(link.KV_Del, 'df.skipped')
            error('lost landing')
        end
        return true
    end
end

local function arrive(env, link, offer, player)
    local field, pair, target = offer.field, offer.pair, offer.target
    local aim, report = scope(env, field, pair, offer.earlier, player, target)
    local function guard()
        local live, region, depth, side, previous, leaf = link.suppressed()
        return live == true
            and region == aim.region
            and depth == aim.depth
            and side == aim.side
            and previous == aim.previous
            and leaf == aim.leaf
    end
    assert(guard(), 'no matching suppression')
    if report then
        return { guard = guard, target = target, report = report }
    end
    local ledger = assert(env.book.open(env, offer.ticket, nil, false))
    local visit = assert(env.book.advance(env, ledger, 1, field, pair, target))
    local plan = assert(env.frontier.cross(env.carry, field, visit, target, env.rt.util))
    assert(#plan.order == aim.count and guard(), 'changed landing')
    for _, w in ipairs(plan.withdrawn) do
        assert(
            link.Log('INFO', 'Push destroyed on capture ' .. w.id .. ' ' .. w.tag) == true,
            'lost withdrawal'
        )
    end
    return {
        guard = guard,
        field = field,
        visit = visit,
        target = target,
        audited = audited(env, link, offer, plan, guard),
    }
end

-- Call only with Survey's consumed nomination, before orders. The placement
-- host must still recheck guard() together with its own custody on every use.
---@param enabled boolean
---@param env table
---@param link table
---@param offer table?
---@param player string
---@return table?,string?
function crossing.arrive(enabled, env, link, offer, player)
    if enabled ~= true or env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    if not offer then
        return nil, 'no change of field'
    end
    local ok, landing = pcall(arrive, env, link, offer, player)
    if not ok then
        return nil, tostring(landing)
    end
    return landing
end

return crossing
