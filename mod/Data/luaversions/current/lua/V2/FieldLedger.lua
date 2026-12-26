-- Offline composition only. No native handles, launch permission or persistence hooks.
-- The core sees only the public ports of the injected pure rules.
---@class V2HistoryDepth: V2Rule
---@field for_region fun(data:V2RuleData,region:integer,util:V2Util):V2RuleData
---@field field fun(data:V2RuleData,region:integer,depth:integer,age?:integer,previous?:integer):table?,string?

---@class V2HistoryCarry: V2Rule
---@field battle fun(data:V2RuleData,map:table,age:integer,previous:integer,util:V2Util):V2RuleData
---@field stamps fun(state:V2RuleState,ticket:string,data:V2RuleData,util:V2Util):string,string

---@class V2HistoryLedger: V2Rule
---@field key fun(region:integer,depth?:integer):string
---@field battle fun(entry:table):table?

---@class V2HistoryEnv
---@field rt V2Runtime
---@field depth V2HistoryDepth
---@field depthData V2RuleData
---@field carry V2HistoryCarry
---@field carryData V2RuleData
---@field history V2HistoryLedger
---@field historyData V2RuleData

---@class V2HistorySave
---@field index V2Root
---@field fields table<string,V2Root>

---@class V2HistorySession
---@field record fun(seq:integer, age:integer, previous:integer?, facts:table, pair?:V2RuleState):boolean?,string?
---@field read fun(region:integer, depth?:integer):table?,string?
---@field save fun():V2HistorySave?,string?

local history = {}

local function shape(value, expected)
    assert(type(value) == 'table', 'missing record')
    for _ in pairs(value) do
        expected = expected - 1
        assert(expected >= 0, 'extra record data')
    end
    assert(expected == 0, 'short record')
end

-- A complete raw pair can nearly fill one copy budget. Never nest all fields in an event or slot.
local function single(env, rule, cfg)
    local base = env.rt
    return {
        core = base.core,
        store = base.store,
        util = base.util,
        config = base.config,
        log = base.log,
        modules = { { rule = rule, data = cfg } },
    }
end

local function state(rt, root)
    local id = rt.modules[1].rule.id
    local slot = root.slots[id]
    assert(not slot.disabled, 'rejected ' .. id .. ' record')
    shape(root, 4)
    shape(root.active, 0)
    shape(slot, 2)
    return slot.data
end

local function dispatch(rt, root, event)
    rt.core.dispatch(rt, root, event)
    return state(rt, root)
end

-- Resolve *settlement*, never order. The final native flip has a region but no new playable field.
local function resolve(env, item)
    local route = env.depth.for_region(env.depthData, item.before.dest, env.rt.util)
    local rt = single(env, env.depth, route)
    local root = rt.store.start(rt, 0)
    local data =
        dispatch(rt, root, { kind = 'depth_progress', round = 0, result = item.result, payload = item })
    local p = assert(data.progress, 'missing progress')
    assert(p.region and p.holder, p.reason or 'not a settlement')
    local map
    if p.depth then
        map = assert(env.depth.field(route, p.region, p.depth))
    end
    return env.history.key(p.region, p.depth), p.holder, map
end

local function carry(env, map, battle)
    -- A quiet settlement may postdate this archive. Date each pair by
    -- the battle that wrote it, not by the latest strategic observation.
    local original = assert(env.depth.field(env.depthData, map.region, map.depth, battle.age, battle.previous))
    local field = env.carry.battle(env.carryData, original, battle.age, battle.previous, env.rt.util)
    return single(env, env.carry, field)
end

local function stamps(env, rt, pair, ticket)
    return env.carry.stamps(pair, ticket, rt.modules[1].data, rt.util)
end

local function restore(env, key, entry, saved)
    local name, holder, map = resolve(env, entry.latest)
    assert(key == name and holder == entry.latest.holder, 'wrong settlement')
    local battle = env.history.battle(entry)
    if entry.older then
        local prior, side = resolve(env, entry.older)
        assert(prior == key and side == entry.older.holder, 'unrelated prior battle')
    end
    if not (map and battle) then
        assert(entry.first == nil and saved == nil, 'unexpected archive')
        return nil
    end
    local rt = carry(env, map, battle)
    local root = rt.store.start(rt, 0, saved, true)
    local first, last = stamps(env, rt, state(rt, root), battle.ticket)
    assert(first == entry.first and last == entry.last, 'changed archive')
    return root
end

local function start(env, rt, saved, loading)
    local fields = {}
    if loading == false then
        assert(saved == nil, 'unexpected prior history')
        local root = rt.store.start(rt, 0)
        dispatch(rt, root, { kind = 'history_start', round = 0 })
        return root, fields
    end
    assert(loading == true, 'unknown load state')
    shape(saved, 2)
    local root = rt.store.start(rt, 0, saved.index, true)
    local entries = assert(state(rt, root).entries, 'uninitialized history')
    local n = 0
    for key, entry in pairs(entries) do
        fields[key] = restore(env, key, entry, saved.fields[key])
        if fields[key] then
            n = n + 1
        end
    end
    shape(saved.fields, n)
    return root, fields
end

local function archive(env, map, item, pair)
    if item.result ~= 'battle' or not map then
        assert(pair == nil, 'unmatched works')
        return nil
    end
    shape(pair, 2)
    local rt = carry(env, map, item)
    local root = rt.store.start(rt, 0)
    local data = dispatch(rt, root, {
        kind = 'carry_return',
        round = 0,
        confirmed = true,
        opening = pair.opening,
        payload = pair.report,
    })
    return root, stamps(env, rt, data, item.ticket)
end

local function session(env, campaign, saved, loading)
    local cfg = env.rt.config
    assert(cfg.effects == false and cfg.receipt == false, 'history needs an observer')
    local copy = env.rt.util.copy
    local data = copy(env.historyData)
    data.campaign = campaign
    local rt = single(env, env.history, data)
    local root, fields = start(env, rt, saved, loading)
    local index = state(rt, root)
    local failed
    local function record(seq, age, previous, facts, pair)
        local item = copy(facts)
        shape(item, 6)
        local key, holder, map = resolve(env, item)
        item.seq, item.age, item.previous = seq, age, previous
        item.ticket, item.holder = campaign .. '_' .. seq, holder
        local field, first, last = archive(env, map, item, pair)
        index = dispatch(rt, root, {
            kind = 'history_settle',
            round = 0,
            key = key,
            item = item,
            first = first,
            last = last,
        })
        assert(index.seq == seq, 'unrecorded settlement')
        if field then
            fields[key] = field
        end
    end
    return {
        record = function(...)
            if not failed then
                local ok, why = pcall(record, ...)
                if ok then
                    return true
                end
                failed = tostring(why)
                rt.log.ignored(cfg, 'history settlement', 0)
            end
            return nil, failed
        end,
        save = function()
            if failed then
                return nil, failed
            end
            local out = { index = copy(root), fields = {} }
            for key, field in pairs(fields) do
                out.fields[key] = copy(field)
            end
            return out
        end,
        read = function(region, depth)
            if failed then
                return nil, failed
            end
            if not rt.util.integer(region, 1, 999) or (depth ~= nil and not rt.util.integer(depth, 1, 5)) then
                return nil, 'unknown field'
            end
            local key = env.history.key(region, depth)
            local entry = index.entries[key]
            if not entry then
                return nil, 'no settlement'
            end
            local field = fields[key]
            local battle = env.history.battle(entry)
            return {
                latest = copy(entry.latest),
                battle = battle and copy(battle),
                pair = field and copy(field.slots.carry.data),
            }
        end,
    }
end

---@param env V2HistoryEnv
---@param campaign string
---@param saved V2HistorySave?
---@param loading boolean
---@return V2HistorySession?
---@return string?
function history.open(env, campaign, saved, loading)
    local ok, result = pcall(session, env, campaign, saved, loading)
    if ok then
        return result
    end
    env.rt.log.ignored(env.rt.config, 'history startup', 0)
    return nil, tostring(result)
end

-- A movement is observed at the next deployment, never on the result screen.
-- No origin town, inferred win, stock suppression or saved campaign callbacks.
local function view(env, field)
    local map = assert(env.depth.field(env.depthData, field.region, field.depth, field.age, field.previous))
    local route = env.depthData.routes[field.region]
    assert(
        field.defender == route.defender and field.instance == map.instance and field.maximum == map.maximum,
        'wrong leaf'
    )
    return {
        instance = field.instance,
        dest = field.region,
        attacker = route.attacker,
        defender = route.defender,
        age = field.age,
        previous = field.previous,
        stars = map.maximum - field.depth + 1,
        maximum = map.maximum,
    }
end

-- Both fields have passed Survey's role and location checks. The earlier
-- reports come from the same committed handoff, never caller-selected rows.
local function advance(env, ledger, seq, field, pair, current)
    assert(
        field.ordinary == true and current.ordinary == true and field.region == current.region,
        'other front'
    )
    local before = view(env, field)
    local facts = {
        result = 'battle',
        confirmed = true,
        continuous = true,
        year = env.depthData.routes[field.region].year,
        before = before,
        settled = view(env, current),
    }
    assert(ledger.record(seq, field.age, field.previous, facts, pair))
    return assert(ledger.read(field.region, field.depth))
end

---@param env V2HistoryEnv
---@param ledger V2HistorySession
---@param seq integer
---@param field V2RuleData
---@param pair V2RuleState
---@param current V2RuleData
---@return table?,string?
function history.advance(env, ledger, seq, field, pair, current)
    local ok, visit = pcall(advance, env, ledger, seq, field, pair, current)
    if not ok then
        return nil, tostring(visit)
    end
    return visit
end
return history
