-- Dormant, single-owner campaign mailbox. Native return confirms transport,
-- not a battle result: no History settlement, hold, map choice or placement.
---@class V2SettlementLink
---@field Is_Tactical_Return fun():boolean?,string?
---@field Consume_Tactical_Return fun():boolean?,string?
---@field Get_Info fun():table?,string?
---@field KV_Get fun(key:string):string?,string?
---@field KV_Set fun(key:string, value:string):boolean?,string?
---@field KV_Del fun(key:string):boolean?,string?

---@class V2SettlementCarry: V2Rule
---@field battle fun(data:V2RuleData,map:table,age:integer,previous:integer,util:V2Util):V2RuleData
---@field stamps fun(state:V2RuleState,ticket:string,data:V2RuleData,util:V2Util):string,string
---@field decode fun(text:string,ticket:string,data:V2RuleData,util:V2Util):table
---@field encode fun(report:table,ticket:string,data:V2RuleData,util:V2Util):string

---@class V2SettlementEnv
---@field rt {config:V2Config,core:V2Core,store:V2Store,util:V2Util,log:V2Log}
---@field depth {field:fun(data:V2RuleData,region:integer,depth:integer):table?,string?}
---@field depthData V2RuleData
---@field carry V2SettlementCarry
---@field carryData V2RuleData

local settlement = {}
local inputs = { 'df.in', 'df.prior', 'df.oldBegin', 'df.oldEnd' }
local outputs = { 'df.field', 'df.begin', 'df.end' }

local function read(link, key)
    local value, err = link.KV_Get(key)
    assert(err == nil, 'unreadable mailbox')
    return value
end

local function empty(link, keys)
    for _, key in ipairs(keys) do
        assert(read(link, key) == nil, 'stale handoff')
    end
end

local function clear(link)
    -- Revoke the commit key first; try all seven even after an error. No
    -- global clear: another observer may own the rest of the RAM slots.
    local function remove(key)
        local deleted, reason = link.KV_Del(key)
        return reason == nil and type(deleted) == 'boolean' and read(link, key) == nil
    end
    local clean = true
    for _, group in ipairs({ inputs, outputs }) do
        for _, key in ipairs(group) do
            local ok, removed = pcall(remove, key)
            clean = ok and removed and clean
        end
    end
    assert(clean, 'cannot clear mailbox')
end

local function put(link, key, value)
    assert(link.KV_Set(key, value) == true and read(link, key) == value, 'lost handoff')
end

-- One launch ticket per VM resume. A restart can recycle a VM id, not
-- the serial in this saved line; never depend on RAM surviving a reload.
-- VM identifiers are positive DWORDs in the current bridge; never accept a
-- malformed restored ticket just because its serial looks usable.
local function ticketSerial(ticket, util)
    assert(type(ticket) == 'string' and #ticket <= 32, 'invalid ticket')
    local vm, serial = ticket:match('^DF_([1-9]%d*)_([1-9]%d*)$')
    assert(util.integer(tonumber(vm), 1, 4294967295), 'unknown VM')
    return tonumber(serial)
end

local function issue(link, serial, util)
    local info = assert(link.Get_Info(), 'missing VM')
    assert(type(info.vm_id) == 'number', 'invalid VM')
    local ticket = 'DF_' .. tostring(info.vm_id) .. '_' .. tostring(serial)
    assert(ticketSerial(ticket, util) == serial, 'invalid ticket')
    return ticket
end

local function size(item, n)
    for _ in pairs(item) do
        n = n - 1
    end
    assert(n == 0, 'changed envelope')
end

-- The four decimal components are identifiers, not instructions to load a map.
local function battle(env, field)
    assert(type(field) == 'string' and #field <= 32, 'missing field')
    local r, d, a, p = field:match('^(%d+):(%d+):(%d+):(%d+)$')
    local region, depth, age, previous = tonumber(r), tonumber(d), tonumber(a), tonumber(p)
    assert(previous and table.concat({ region, depth, age, previous }, ':') == field, 'bad field')
    local map = assert(env.depth.field(env.depthData, region, depth))
    local base = env.rt
    local data = env.carry.battle(env.carryData, map, age, previous, base.util)
    return {
        core = base.core,
        util = base.util,
        store = base.store,
        config = base.config,
        log = base.log,
        modules = { { rule = env.carry, data = data } },
    },
        data
end

local function pair(root)
    size(root, 4)
    size(root.active, 0)
    local slot = root.slots.carry
    size(slot, 2)
    assert(not slot.disabled and slot.data.report, 'invalid returned works')
    return slot.data
end

local function reopen(env, saved)
    local state = env.rt.util.copy(saved)
    size(state, state.prior and 3 or 2)
    assert(state.version == 1, 'unknown envelope')
    local serial = ticketSerial(state.ticket, env.rt.util)
    assert(env.rt.util.integer(serial, 1, env.rt.config.max_round), 'invalid serial')
    local prior = state.prior
    assert(prior == nil or type(prior) == 'table' and serial > 1, 'invalid nomination')
    if prior then
        size(prior, 4)
        local rt, data = battle(env, prior.field)
        prior.root = rt.store.start(rt, 0, prior.root, true)
        local first, last = env.carry.stamps(pair(prior.root), state.ticket, data, rt.util)
        assert(first == prior.first and last == prior.last, 'changed nomination')
    end
    return serial, prior
end

local function receive(env, link, ticket)
    empty(link, inputs)
    local field = read(link, 'df.field')
    local rt, data = battle(env, field)
    local function decode(key)
        return env.carry.decode(read(link, key), ticket, data, rt.util)
    end
    local root = rt.store.start(rt, 0)
    rt.core.dispatch(rt, root, {
        kind = 'carry_return',
        round = 0,
        confirmed = true,
        opening = decode('df.begin'),
        payload = decode('df.end'),
    })
    pair(root)
    return { field = field, root = root }
end

-- Use one wire representation for both the outgoing offer and the check
-- that it came back untouched. Re-encode against the *saved* ticket first.
local function request(env, ticket, prior, link, visit)
    local rt, data = battle(env, prior.field)
    local raw = pair(prior.root)
    visit(link, 'df.prior', prior.field)
    visit(link, 'df.oldBegin', env.carry.encode(raw.opening, ticket, data, rt.util))
    visit(link, 'df.oldEnd', env.carry.encode(raw.report, ticket, data, rt.util))
end

local function publish(env, link, state)
    local ticket, prior = state.ticket, state.prior
    if prior then
        local rt, data = battle(env, prior.field)
        prior.first, prior.last = env.carry.stamps(pair(prior.root), ticket, data, rt.util)
        request(env, ticket, prior, link, put)
    end
    local copy = env.rt.util.copy(state)
    put(link, 'df.in', ticket) -- Commit last; tactical drains the inputs even on a mismatch.
    return copy
end

local function returnedPair(env, link, ticket, prior)
    local pending = read(link, 'df.in')
    if pending == nil then
        return receive(env, link, ticket), 'return'
    end
    -- This could also be a missed covered battle. Preserve only a nomination:
    -- Survey still requires the same field, native count +1 and a live match.
    assert(prior and pending == ticket, 'unexpected request')
    empty(link, outputs)
    request(env, ticket, prior, link, function(box, key, expected)
        assert(read(box, key) == expected, 'changed request')
    end)
    return prior, 'unanswered'
end

local function returnedOnce(link)
    local returned, reason = link.Is_Tactical_Return()
    assert(reason == nil and type(returned) == 'boolean', 'unknown return')
    if returned then
        local consumed, err = link.Consume_Tactical_Return()
        assert(consumed == true and err == nil, 'unconfirmed return')
        local pending, why = link.Is_Tactical_Return()
        assert(pending == false and why == nil, 'ambiguous return')
    end
    return returned
end

local function frame(env, link, saved, loading)
    local cfg = env.rt.config
    assert(cfg.effects == false and cfg.receipt == false, 'observer only')
    local returned = returnedOnce(link)
    local phase = 'fresh'
    local serial, prior = 0, nil
    if loading == true then
        serial, prior = reopen(env, saved)
        if returned then
            prior, phase = returnedPair(env, link, saved.ticket, prior)
        else
            phase = 'load'
            -- Expect a clean manual load. Refuse any residual request or echo.
            empty(link, inputs)
            empty(link, outputs)
        end
    else
        assert(loading == false and saved == nil and not returned, 'unexpected save')
    end
    clear(link)
    assert(serial < cfg.max_round, 'handoff limit')
    local state =
        publish(env, link, { version = 1, ticket = issue(link, serial + 1, env.rt.util), prior = prior })
    return state, phase
end

-- Entry runs stock first. On the one safe frame take and nil the saved global
-- BEFORE calling; only store the returned plain value. Never retain this env.
---@param env V2SettlementEnv
---@param link V2SettlementLink
---@param saved table?
---@param loading boolean
---@return table?
---@return string?
---@return 'fresh'|'load'|'return'|'unanswered'|nil
function settlement.frame(env, link, saved, loading)
    if env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    local ok, result, phase = pcall(frame, env, link, saved, loading)
    if ok then
        return result, nil, phase
    end
    pcall(clear, link)
    pcall(env.rt.log.ignored, env.rt.config, 'campaign handoff', 0)
    return nil, 'unverified handoff'
end

return settlement
