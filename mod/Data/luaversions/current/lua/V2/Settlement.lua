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

-- Keep the old visits separate. A full pair almost fills one plain-copy
-- budget. No missing field is a quiet month or authority to place works.
local function site(prior)
    return assert(prior.field:match('^(%d+:%d+):'), 'bad site')
end

local function verify(env, ticket, raw, key)
    local prior = env.rt.util.copy(raw)
    assert(type(prior) == 'table', 'invalid pair')
    size(prior, 4)
    local rt, data = battle(env, prior.field)
    assert(key == nil or site(prior) == key, 'changed site')
    prior.root = rt.store.start(rt, 0, prior.root, true)
    local first, last = env.carry.stamps(pair(prior.root), ticket, data, rt.util)
    assert(first == prior.first and last == prior.last, 'changed nomination')
    return prior
end

local function refusal(kind, why)
    local reason = type(why) == 'string' and why:match('([%a][%a ]*)$') or 'read failed'
    return kind .. ': ' .. reason:sub(1, 64)
end

-- One slot per mapped region:depth, including sparse routes that share art.
local function capacity(routes)
    local total = 0
    for _, route in pairs(routes) do
        for _ in pairs(route.sites) do
            total = total + 1
        end
    end
    return total
end

local function reopen(env, saved, watching, ignored)
    local serial = ticketSerial(saved.ticket, env.rt.util)
    assert(env.rt.util.integer(serial, 1, env.rt.config.max_round), 'invalid serial')
    assert(saved.prior == nil or serial > 1, 'invalid nomination')
    local n = saved.prior ~= nil and 3 or 2
    local prior
    if saved.prior ~= nil then
        local ok, item = pcall(verify, env, saved.ticket, saved.prior)
        if not ok then
            assert(watching, 'invalid nomination')
            ignored('latest field', item)
        else
            prior = item
        end
    end
    if saved.version == 1 then
        size(saved, n)
        return serial, prior, {}
    end
    size(saved, n + 1)
    assert(saved.version == 2 and type(saved.older) == 'table', 'unknown envelope')
    local older, count = {}, saved.prior ~= nil and 1 or 0
    local limit = capacity(env.depthData.routes)
    for key, raw in pairs(saved.older) do
        count = count + 1
        assert(count <= limit and count < serial and (not prior or site(prior) ~= key), 'unexpected archive')
        local ok, item = pcall(verify, env, saved.ticket, raw, key)
        if ok then
            older[key] = item
        else
            assert(watching, 'invalid archive')
            ignored('older field', item)
        end
    end
    return serial, prior, older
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
    local function sign(item)
        local rt, data = battle(env, item.field)
        item.first, item.last = env.carry.stamps(pair(item.root), ticket, data, rt.util)
    end
    for _, item in pairs(state.older) do
        sign(item)
    end
    if prior then
        sign(prior)
        request(env, ticket, prior, link, put)
    end
    put(link, 'df.in', ticket) -- Commit last; tactical drains the inputs even on a mismatch.
    return state
end

local function returnedPair(env, link, ticket, prior, watching, ignored)
    local pending = read(link, 'df.in')
    if pending == nil then
        if watching then
            empty(link, inputs)
            local ok, item = pcall(receive, env, link, ticket)
            if not ok then
                ignored('lost report', item)
                return nil, 'gap'
            end
            return item, 'return'
        end
        return receive(env, link, ticket), 'return'
    end
    -- This could also be a missed covered battle. Preserve only a nomination:
    -- Survey still requires the same field, native count +1 and a live match.
    assert(pending == ticket, 'unexpected request')
    empty(link, outputs)
    if not prior then
        assert(watching, 'missing nomination')
        for i = 2, #inputs do
            assert(read(link, inputs[i]) == nil, 'partial nomination')
        end
        return nil, 'unobserved'
    end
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

local function frame(env, link, saved, loading, watching, ignored)
    local cfg = env.rt.config
    assert(cfg.effects == false and cfg.receipt == false, 'observer only')
    local returned = returnedOnce(link)
    local phase = 'fresh'
    local serial, prior, older = 0, nil, {}
    if loading == true then
        serial, prior, older = reopen(env, saved, watching, ignored)
        if returned then
            local previous = prior
            prior, phase = returnedPair(env, link, saved.ticket, prior, watching, ignored)
            if previous and previous ~= prior then
                older[site(previous)] = previous
            end
            if prior then
                older[site(prior)] = nil
            end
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
    local state = publish(
        env,
        link,
        { version = 2, ticket = issue(link, serial + 1, env.rt.util), prior = prior, older = older }
    )
    return state, phase
end

-- Entry runs stock first. On the one safe frame take and nil the saved global
-- BEFORE calling; only store the returned plain value. Never retain this env.
---@param env V2SettlementEnv
---@param link V2SettlementLink
---@param saved table?
---@param loading boolean
---@param watching? boolean # Continue taking new observations after an unreported battle, never settle it.
---@return table?
---@return string?
---@return 'fresh'|'load'|'return'|'unanswered'|'gap'|'unobserved'|nil
---@return string? # Bounded refusal details for the campaign log.
function settlement.frame(env, link, saved, loading, watching)
    if env.rt.config.enabled ~= true then
        return nil, 'disabled'
    end
    local notes = {}
    local function ignored(kind, why)
        local note = refusal(kind, why)
        notes[#notes + 1] = note
        pcall(env.rt.log.ignored, env.rt.config, note, 0)
    end
    local ok, result, phase = pcall(frame, env, link, saved, loading, watching == true, ignored)
    if ok then
        return result, nil, phase, notes[1] and table.concat(notes, '; ')
    end
    pcall(clear, link)
    ignored('campaign handoff', result)
    return nil, 'unverified handoff', nil, table.concat(notes, '; ')
end

return settlement
