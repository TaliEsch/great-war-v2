-- Last settlement per field, plus the original receipt if an older battle still supplies the works.
---@class V2HistoryRule: V2Rule
local rule = { id = 'history', version = 1, events = { history_start = true, history_settle = true } }

---@class V2HistoryReceipt: V2DepthHistory
---@field settled V2DepthSnapshot
---@field result string
---@field seq integer
---@field age integer
---@field previous? integer
---@field lower? integer|false
---@field ticket string
---@field holder string

---@class V2HistoryEntry
---@field latest V2HistoryReceipt
---@field older? V2HistoryReceipt
---@field first? string
---@field last? string

---@class V2HistoryIndex: V2RuleState
---@field campaign string
---@field seq integer
---@field size integer
---@field entries table<string,V2HistoryEntry>

---@class V2HistoryEvent: V2Event
---@field kind 'history_start'|'history_settle'
---@field key string
---@field item V2HistoryReceipt
---@field first? string
---@field last? string

---@param region integer
---@param depth? integer
---@return string
function rule.key(region, depth)
    if depth == nil then
        return 'R' .. region .. 'C'
    end
    return 'R' .. region .. 'D' .. depth
end

---@param entry V2HistoryEntry
---@return V2HistoryReceipt?
function rule.battle(entry)
    if entry.latest.result == 'battle' then
        return entry.latest
    end
    return entry.older
end

local function count(t)
    local n = 0
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end

-- Auto and quiet have no tactical VM. Carry only the last proven lower bound.
local function bound(r)
    if r.result == 'battle' then
        return r.previous + 1
    end
    return r.lower
end

local function follows(a, b)
    if a.age > b.age or a.seq >= b.seq then
        return false
    end
    if a.before.dest ~= b.before.dest then
        return true
    end
    if a.before.instance ~= nil and not (type(a.settled.age) == 'number' and b.age >= a.settled.age) then
        return false
    end
    local n, m = bound(a), b.previous or b.lower
    if a.seq + 1 == b.seq and (a.settled.stars ~= b.before.stars or n and n ~= m) then
        return false
    end
    return a.before.defender == a.settled.defender and (not n or m and n <= m)
end

local function chronological(r, seen)
    for seq, other in pairs(seen) do
        local a, b = other, r
        if seq > r.seq then
            a, b = r, other
        end
        if not follows(a, b) then
            return false
        end
    end
    seen[r.seq] = r
    return true
end

local function snapshots(r, util)
    return type(r.before) == 'table'
        and type(r.settled) == 'table'
        and count(r.before) == 8
        and count(r.settled) == 8
        and util.integer(r.before.dest, 1, 999)
        and (r.before.instance == nil or (r.before.previous == r.previous and r.before.age == r.age))
end

-- Depth replays the two complete native frames on load; this binds their place in the index.
local function receipt(r, state, seen, util)
    if type(r) ~= 'table' or count(r) ~= 11 or not snapshots(r, util) then
        return false
    end
    if
        not util.integer(r.seq, 1, state.seq)
        or not util.integer(r.age, 1, 999)
        or r.ticket ~= state.campaign .. '_' .. r.seq
    then
        return false
    end
    if r.result == 'battle' then
        if not util.integer(r.previous, 0, 9999) or r.lower ~= nil then
            return false
        end
    elseif r.previous ~= nil or not (r.lower == false or util.integer(r.lower, 1, 10000)) then
        return false
    end
    return chronological(r, seen)
end

local function header(text)
    return type(text) == 'string' and #text > 0 and #text < 128
end

local function valid_entry(entry, state, seen, util)
    if type(entry) ~= 'table' or not receipt(entry.latest, state, seen, util) then
        return false
    end
    if not entry.first then
        return count(entry) == 1
    end
    if not header(entry.first) or not header(entry.last) then
        return false
    end
    if entry.latest.result == 'battle' then
        return count(entry) == 3 and entry.older == nil
    end
    local old = entry.older
    return count(entry) == 4
        and receipt(old, state, seen, util)
        and old.result == 'battle'
        and old.seq < entry.latest.seq
end

-- A receipt on a different front does not break continuity. A superseded one might.
local function continuous(prior, r)
    if prior and prior.settled.stars ~= r.before.stars then
        return false
    end
    local expected = prior and bound(prior) or false
    if r.result == 'battle' then
        return not expected or expected == r.previous
    end
    return expected == r.lower
end

local function bounds(seen)
    local order, latest, played = {}, {}, {}
    for seq in pairs(seen) do
        order[#order + 1] = seq
    end
    table.sort(order) -- At most two surviving receipts per field, not a scan to the campaign sequence.
    local gap, last = 0, 0
    for _, seq in ipairs(order) do
        if last + 1 < seq then
            gap = seq - 1
        end
        last = seq
        local r = seen[seq]
        local region = r.before.dest
        local prior = latest[region]
        if (prior and prior.seq or 0) >= gap and not continuous(prior, r) then
            return false
        end
        latest[region] = r
        if r.result == 'battle' then
            played[region] = r
        end
    end
    for region, r in pairs(latest) do
        local battle = played[region]
        if bound(r) ~= (battle and bound(battle) or false) then
            return false
        end
    end
    return true
end

local function configured(cfg, util)
    -- Leave space within Carry's 32-character ticket for '_' and the sequence.
    local token = cfg.campaign
    return type(token) == 'string'
        and #token <= 24
        and token:match('^[A-Za-z0-9_]+$') ~= nil
        and util.integer(cfg.limit, 1, 8)
end

local function receipts(state, util)
    local seen = {}
    for _, entry in pairs(state.entries) do
        if not valid_entry(entry, state, seen, util) then
            return false
        end
    end
    return state.seq == 0 and state.size == 0 or seen[state.seq] ~= nil and bounds(seen)
end

---@param state V2HistoryIndex
---@param cfg V2HistoryData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if round ~= 0 or type(state) ~= 'table' or not configured(cfg, util) then
        return false
    end
    if not next(state) then
        return true
    end
    if
        count(state) ~= 4
        or state.campaign ~= cfg.campaign
        or not util.integer(state.seq, 0, 9999999)
        or type(state.entries) ~= 'table'
        or count(state.entries) ~= state.size
        or state.size > cfg.limit
    then
        return false
    end
    return receipts(state, util)
end

---@param state V2HistoryIndex
---@param event V2HistoryEvent
---@param cfg V2HistoryData
---@return V2HistoryIndex
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if event.kind == 'history_start' then
        assert(not next(state), 'already initialized')
        local campaign = assert(cfg.campaign, 'missing campaign')
        return { campaign = campaign, seq = 0, size = 0, entries = {} }, {}
    end
    local item, old = event.item, state.entries[event.key]
    assert(item.seq == state.seq + 1, 'settlement gap')
    local prior
    for _, entry in pairs(state.entries) do
        local r = entry.latest
        if r.before.dest == item.before.dest and (not prior or r.seq > prior.seq) then
            prior = r
        end
    end
    assert(not prior or prior.settled.stars == item.before.stars, 'missing star movement')
    local expected = prior and bound(prior) or false
    if item.result ~= 'battle' then
        assert(item.lower == nil, 'unexpected count')
        item.lower = expected
    else
        assert(not expected or expected == item.previous, 'unexplained battle count')
    end
    for _, saved in pairs(state.entries) do
        assert(follows(saved.latest, item), 'stale settlement')
    end
    local entry = { latest = item, first = event.first, last = event.last }
    if not old then
        state.size = state.size + 1
    elseif item.result ~= 'battle' then
        entry.first, entry.last = old.first, old.last
        entry.older = rule.battle(old)
    end
    state.seq, state.entries[event.key] = item.seq, entry
    return state, {}
end

return rule
