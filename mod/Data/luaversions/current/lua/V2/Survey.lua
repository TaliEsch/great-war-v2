-- A single, read-only visit. No campaign receipt, placement, tactical outcome,
-- native recreation switch or save hook is available through this adapter.
local survey = {}

local function get(link, key)
    local value, reason = link.KV_Get(key)
    assert(reason == nil, 'mailbox unreadable')
    return value
end

local function take(link, key)
    local value = get(link, key)
    if value ~= nil then
        assert(link.KV_Del(key) == true and get(link, key) == nil, 'input not consumed')
    end
    return value
end

local function send(link, key, value, staged)
    assert(get(link, key) == nil, 'duplicate output')
    staged[key] = true
    assert(link.KV_Set(key, value) == true and get(link, key) == value, 'short write')
end

local function address(field)
    return table.concat({ field.region, field.depth, field.age, field.previous }, ':')
end

-- The same ground can be reached from different neighbours. No source
-- inferred from the leaf, and no permission to place or suppress anything.
local function locate(env, host)
    local facts = host.field()
    assert(facts.fresh == true and facts.campaign == true and facts.confirmed == true, 'unknown ground')
    local map = assert(env.depth.field(env.depthData, facts.region, facts.depth))
    local route = env.depthData.routes[facts.region]
    assert(map.instance == facts.instance and route.year == facts.year, 'wrong field')
    assert(facts.attacker == route.attacker and facts.defender == route.defender, 'wrong armies')
    return env.carry.battle(env.carryData, map, facts.age, facts.previous, env.rt.util)
end

-- Validate the offer even on a different field. A sound but unrelated
-- pair never proves a match, and must not prevent that field reporting.
local function nomination(env, prior)
    local a, b, c, d = prior.name:match('^(%d+):(%d+):(%d+):(%d+)$')
    local map = assert(env.depth.field(env.depthData, tonumber(a), tonumber(b)), 'wrong prior')
    local util = env.rt.util
    local old = env.carry.battle(env.carryData, map, tonumber(c), tonumber(d), util)
    assert(address(old) == prior.name, 'wrong prior')
    local function decode(text)
        return env.carry.decode(text, prior.ticket, old, util)
    end
    local pair = { opening = decode(prior.first), report = decode(prior.last) }
    assert(env.carry.valid(pair, old, 0, util), 'invalid nomination')
    return pair, old
end

local function consume(env, link)
    local ticket = take(link, 'df.in')
    local name, first, last = take(link, 'df.prior'), take(link, 'df.oldBegin'), take(link, 'df.oldEnd')
    assert(type(ticket) == 'string' and #ticket <= 32, 'missing ticket')
    local vm, n = ticket:match('^DF_([1-9]%d*)_([1-9]%d*)$')
    local integer = env.rt.util.integer
    assert(
        integer(tonumber(vm), 1, 4294967295) and integer(tonumber(n), 1, env.rt.config.max_round),
        'unknown ticket'
    )
    assert(
        get(link, 'df.begin') == nil and get(link, 'df.end') == nil and get(link, 'df.field') == nil,
        'stale mailbox'
    )
    if name ~= nil or first ~= nil or last ~= nil then
        assert(type(name) == 'string' and #name <= 32 and first and last, 'partial prior')
        return { ticket = ticket, name = name, first = first, last = last }
    end
    return { ticket = ticket }
end

local function emit(link, message)
    assert(link.Log('INFO', 'Field ' .. message) == true, 'missing observation')
end

local function refusal(link, phase, why)
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'read failed'
    pcall(link.Log, 'INFO', 'Field skipped ' .. phase .. ': ' .. reason:sub(1, 64))
end

local function packet(env, field, prior, host, phase)
    local report, out = host.census(env.rt.util.copy(field), phase)
    local text = env.carry.encode(report, prior.ticket, field, env.rt.util)
    emit(host.link, phase .. ' ' .. text:match('^[^\n]+'))
    for i, row in ipairs(report.rows) do
        emit(host.link, phase .. ' ' .. i .. ' ' .. row)
    end
    return text, report, out
end

local function publish(env, field, prior, host, first, staged)
    local last, _, out = packet(env, field, prior, host, 'end')
    local function read(text)
        return env.carry.decode(text, prior.ticket, field, env.rt.util)
    end
    local pair = { opening = read(first), report = read(last) }
    if host.trim then
        host.trim(pair.opening, field, out)
        host.trim(pair.report, field, prior.out)
        local function retained(report, previous, phase)
            local text = env.carry.encode(report, prior.ticket, field, env.rt.util)
            if text ~= previous then
                emit(host.link, 'retained ' .. phase .. ' ' .. text:match('^[^\n]+'))
            end
            return text
        end
        first = retained(pair.opening, first, 'begin')
        last = retained(pair.report, last, 'end')
    end
    assert(env.carry.valid(pair, field, 0, env.rt.util), 'incomplete pair')
    local link = host.link
    assert(get(link, 'df.in') == nil, 'new visit')
    send(link, 'df.begin', first, staged)
    send(link, 'df.end', last, staged)
    send(link, 'df.field', address(field), staged)
    emit(link, 'reported ' .. prior.ticket .. ' ' .. address(field))
end

local function arm(env, field, prior, host)
    local first, _, out = packet(env, field, prior, host, 'begin')
    local link = host.link
    prior.out = out
    local ready, spent = false, false
    local function observe()
        if spent then
            return
        end
        spent = true
        local staged = {}
        if not ready then
            refusal(link, 'closing', 'early callback')
            return
        end
        local ok, why = pcall(publish, env, field, prior, host, first, staged)
        if not ok then
            for key in pairs(staged) do
                local got, read = pcall(get, link, key)
                if got and read ~= nil then
                    pcall(link.KV_Del, key)
                end
            end
            refusal(link, 'closing', why)
        end
    end
    assert(link.On_Before_Cache_Tactical(observe) == true and not spent, 'no closing observer')
    ready = true
end

local function compare(env, field, prior, host)
    local pair, old = nomination(env, prior)
    if old.region ~= field.region or old.depth ~= field.depth then
        emit(host.link, 'not compared ' .. prior.name .. ' different field')
    else
        assert(field.previous == old.previous + 1 and field.age >= old.age, 'unrelated visit')
        local _, current = packet(env, field, prior, host, 'deployment')
        local audit = env.carry.audit(pair, old, current, env.rt.util)
        for _, note in ipairs(audit.notes) do
            emit(host.link, note)
        end
        emit(host.link, 'native ' .. prior.ticket .. ' matched ' .. audit.matched .. ' healed ' .. audit.healed)
        assert(audit.matched == audit.expected, 'changed survivor')
    end
end

local function start(env, host)
    assert(env.rt.config.effects == false and env.rt.config.receipt == false, 'observer only')
    local prior = consume(env, host.link)
    local field = locate(env, host)
    emit(
        host.link,
        'visit ' .. prior.ticket .. ' ' .. address(field) .. ' ' .. field.instance .. ' ' .. field.defender
    )
    if prior.name then
        compare(env, field, prior, host)
    end
    prior.first, prior.last = nil, nil
    local spent = false
    return function()
        if spent then
            return false
        end
        spent = true
        local ok, why = pcall(arm, env, field, prior, host)
        if not ok then
            refusal(host.link, 'Begin', why)
        end
        return ok
    end
end

-- Call on settled deployment before orders. Invoke the result once at Begin.
---@param env table # Pure rules and a private runtime.
---@param host table # Verified field, complete census and read-only bridge plus mailbox.
---@return function?
function survey.open(env, host)
    if env.rt.config.enabled ~= true then
        return nil
    end
    local ok, begin = pcall(start, env, host)
    if not ok then
        refusal(host.link, 'deployment', begin)
        return nil
    end
    return begin
end

return survey
