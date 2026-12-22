-- May and June. Use the same frontier and spending test for each side.
---@class UpkeepData: V2RuleData
---@field price integer
---@field towns integer[]
---@field opening string
---@field neighbours table<integer, integer[]>
---@field spacers table<string, boolean>
---@field limits table<string, integer>
---@class UpkeepRule: V2Rule
local rule = {
    id = 'upkeep',
    version = 2,
    events = {
        ownership = true,
        quote = true,
        acknowledge = true,
        enemy = true,
        round = true,
        confirmed = true,
    },
}

-- Side 1 = Allied, 2 = German. Only the native signal uses 0 and 1.
---@param cfg UpkeepData
---@param owners string
local function holdings(cfg, owners)
    assert(#owners == #cfg.towns and not owners:find('[^12]'), 'incomplete ownership')
    local side = {}
    for i, town in ipairs(cfg.towns) do
        assert(not side[town], 'duplicate town')
        side[town] = owners:sub(i, i)
    end
    return side
end

-- Record an actual change, not a choice, star loss or object-owner observation.
-- Keep the last signal even when a recapture restores the opening side.
---@param cfg UpkeepData
---@param changes table<integer, boolean>
---@param town integer
---@param faction integer
function rule.transfer(cfg, changes, town, faction)
    assert(faction == 0 or faction == 1, 'unknown faction')
    local opening = holdings(cfg, cfg.opening)
    assert(opening[town], 'unknown town')
    local previous = changes[town]
    if previous == nil then
        previous = opening[town] == '1'
    end
    assert(type(previous) == 'boolean' and previous ~= (faction == 0), 'not a transfer')
    changes[town] = faction == 0
end

-- Reconcile only at a checkpoint, not inside the signal: stock may run second.
-- The stock table is the same evidence, not an independent ownership census.
---@param cfg UpkeepData
---@param changes table<integer, boolean>
---@param stock table<integer, boolean>
---@return string
function rule.front(cfg, changes, stock)
    local side = holdings(cfg, cfg.opening)
    for town, allied in pairs(changes) do
        assert(side[town] and type(allied) == 'boolean' and stock[town] == allied, 'unconfirmed transfer')
        side[town] = allied and '1' or '2'
    end
    for town, allied in pairs(stock) do
        assert(changes[town] == allied, 'missed transfer')
    end
    local owners = {}
    for i, town in ipairs(cfg.towns) do
        owners[i] = side[town]
    end
    return table.concat(owners)
end

-- A region still facing two enemy towns is one supply train, not two.
---@param cfg UpkeepData
---@param owners string
---@param capture? integer
---@return integer, integer, string, string
function rule.bills(cfg, owners, capture)
    local side = holdings(cfg, owners)
    if capture then
        assert(side[capture] == '2', 'not a German town')
        side[capture] = '1'
    end
    local bills = { ['1'] = {}, ['2'] = {} }
    for _, town in ipairs(cfg.towns) do
        local own = side[town]
        for _, peer in ipairs(cfg.neighbours[town]) do
            assert(side[peer], 'unknown neighbour')
            if side[peer] ~= own then
                table.insert(bills[own], town)
                break
            end
        end
    end
    local a, b = bills['1'], bills['2']
    return #a * cfg.price, #b * cfg.price, table.concat(a, ','), table.concat(b, ',')
end

-- A price is usable only for the actual quoted holdings. An unrelated change
-- can leave both totals unchanged, yet invalidate the available attacks.
---@param cfg UpkeepData
---@param owners string
---@return integer, integer, integer # Allied bill, German bill, captured town (0 = hold)
function rule.price(cfg, owners)
    local sides = holdings(cfg, owners)
    local capture = 0
    for i, town in ipairs(cfg.towns) do
        if sides[town] ~= cfg.opening:sub(i, i) then
            assert(capture == 0 and (town == 20 or town == 85) and sides[town] == '1', 'outside forecast')
            capture = town
        end
    end
    local a, b = rule.bills(cfg, owners)
    if capture == 85 then
        assert(a == 128 and b == 136, 'changed Longwy price')
    else
        assert(a == 120 and b == 120, 'changed flat price')
    end
    return a, b, capture
end

-- Localized cards cover only these live forecasts. If any line or price
-- differs, do not display a stale quote or authorize a later payment.
---@param cfg UpkeepData
---@param owners string
function rule.forecast(cfg, owners)
    local _, _, captured = rule.price(cfg, owners)
    assert(captured == 0, 'not the quoted line')
    local metz, flat = rule.bills(cfg, owners, 20)
    local longwy, raised = rule.bills(cfg, owners, 85)
    assert(metz == 120 and flat == 120 and longwy == 128 and raised == 136, 'stale projection')
end

-- Retain both ordinary assault gates and never induce a currency conversion.
-- If already below the conversion target there is no spare Supply for upkeep.
---@param cfg UpkeepData
---@param supply integer
---@param gold integer
---@param bill integer
---@return integer
function rule.affordable(cfg, supply, gold, bill)
    local t = cfg.limits
    local floor = math.max(t.attack, t.planned + 1, t.opportunity, gold > t.abundant and t.high or t.normal)
    return math.min(bill, math.max(0, supply - floor))
end

local function currency(n)
    return type(n) == 'number' and n >= 0 and n <= 1000000 and n == math.floor(n)
end

local function exact(record, keys)
    for key in pairs(record) do
        if not keys[key] then
            return false
        end
    end
    return true
end

-- Each half of a bill locks its own pre-debit bank. A confirmed half cannot
-- be attempted again. The price is recomputed even when checking a save.
local function funded(cfg, bank, gold, amount)
    return currency(bank) and currency(gold) and rule.affordable(cfg, bank, gold, amount) == amount
end

local function recorded(cfg, item, amount, complete)
    return type(item) == 'table'
        and exact(item, { bank = true, gold = true, left = true, amount = true })
        and item.amount == amount
        and funded(cfg, item.bank, item.gold, amount)
        and item.left == (complete and item.bank - amount or nil)
end

-- Only a single advertised change on the human turn is in scope. A reversal,
-- a new German conquest or another Allied win needs a new forecast.
local function history(cfg, changes)
    local owners = rule.front(cfg, changes, changes)
    local a, b, town = rule.price(cfg, owners)
    assert(exact(changes, town == 0 and {} or { [town] = true }), 'unpriced history')
    return owners, a, b
end

local function closed(cfg, item)
    if type(item) ~= 'table' or not exact(item, { central = true, allies = true, owners = true }) then
        return false
    end
    local a, b = rule.price(cfg, item.owners)
    return recorded(cfg, item.central, b, true) and recorded(cfg, item.allies, a, true)
end

local function previous(cfg, item, owners, cycle)
    if cycle == 19 then
        return closed(cfg, item) and (item.owners == cfg.opening or item.owners == owners)
    end
    return cycle == 18 and item == nil
end

local function valid_phase(state, round, owners, settled, cfg, a, b)
    local stage = state.stage
    if stage == 'quoted' or stage == 'armed' then
        return state.central == nil
            and state.allies == nil
            and (stage ~= 'quoted' or (round == 18 and owners == cfg.opening))
    end
    if not recorded(cfg, state.central, b, stage ~= 'central') then
        return false
    end
    if stage == 'central' or stage == 'paid' then
        return state.allies == nil
    end
    return settled and (stage ~= 'settled' or round == 20) and recorded(cfg, state.allies, a, stage ~= 'allies')
end

---@param state UpkeepState
---@param cfg UpkeepData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if
        type(state) ~= 'table'
        or cfg.price ~= 8
        or not exact(state, {
            stage = true,
            changes = true,
            alliedLine = true,
            germanLine = true,
            may = true,
            central = true,
            allies = true,
        })
    then
        return false
    end
    if not next(state) then
        return round == 18
    end
    local owners, a, b = history(cfg, state.changes)
    local _, _, allied, german = rule.bills(cfg, owners)
    if state.alliedLine ~= allied or state.germanLine ~= german then
        return false
    end
    local stage = state.stage
    local settled = stage == 'receipt' or stage == 'settled' or stage == 'allies'
    local cycle = settled and round - 1 or round
    return previous(cfg, state.may, owners, cycle) and valid_phase(state, round, owners, settled, cfg, a, b)
end

---@param event UpkeepEvent
local function balances(event)
    assert(
        currency(event.allies)
            and currency(event.central)
            and currency(event.frenchGold)
            and currency(event.germanGold),
        'balances'
    )
end

local function prepare(cfg, bank, gold, amount)
    assert(funded(cfg, bank, gold, amount), 'protected budget')
    return { bank = bank, gold = gold, amount = amount }
end

local function confirm(state, event)
    local ai = state.stage == 'central'
    assert(ai or state.stage == 'allies', 'no pending debit')
    local item = ai and state.central or state.allies
    local left = ai and event.central or event.allies
    assert(left == item.bank - item.amount and not item.left, 'wrong receipt')
    item.left = left
    state.stage = ai and 'paid' or 'receipt'
end

local function lines(state, cfg, owners)
    local _, _, allied, german = rule.bills(cfg, owners)
    state.alliedLine, state.germanLine = allied, german
end

local function accept(state, event, cfg)
    if state.stage == 'quoted' and event.round == 18 then
        rule.forecast(cfg, event.owners)
        assert(
            event.frenchGold == 6000
                and event.germanGold == 6000
                and event.allies == 2000
                and event.central == 2000,
            'opening funds'
        )
        if event.kind == 'acknowledge' then
            state.stage = 'armed'
        end
        return
    end
    assert(event.kind == 'acknowledge' and state.stage == 'receipt', 'unexpected close')
    if event.round == 20 then
        state.stage = 'settled'
    else
        if event.owners == cfg.opening then
            rule.forecast(cfg, event.owners)
        end
        state.may = { owners = event.owners, central = state.central, allies = state.allies }
        state.central, state.allies, state.stage = nil, nil, 'armed'
    end
end

---@param state UpkeepState
---@param event UpkeepEvent
---@param cfg UpkeepData
---@return UpkeepState, V2RegionIntent[]
function rule.step(state, event, cfg)
    local kind = event.kind
    if kind == 'ownership' then
        assert(state.stage == 'armed' and not next(state.changes) and event.faction == 0, 'unquoted change')
        local town = tonumber((event.region or ''):match('^STRATEGIC_REGION_(%d+)$'))
        assert(town == 20 or town == 85, 'outside forecast')
        rule.transfer(cfg, state.changes, town, event.faction)
        lines(state, cfg, rule.front(cfg, state.changes, state.changes))
        return state, {}
    end
    balances(event)
    if kind == 'quote' then
        assert(not next(state) and event.round == 18, 'repeated quote')
        state = { stage = 'quoted', changes = {} }
        lines(state, cfg, event.owners)
    end
    local owners, a, b = history(cfg, state.changes)
    assert(event.owners == owners, 'unconfirmed front')
    if kind == 'quote' or kind == 'acknowledge' then
        accept(state, event, cfg)
    elseif kind == 'enemy' and state.stage == 'armed' then
        assert(funded(cfg, event.allies, event.frenchGold, a), 'unfunded other side')
        state.central = prepare(cfg, event.central, event.germanGold, b)
        state.stage = 'central'
    elseif kind == 'round' and state.stage == 'paid' then
        state.allies = prepare(cfg, event.allies, event.frenchGold, a)
        state.stage = 'allies'
    elseif kind == 'confirmed' then
        confirm(state, event)
    else
        error('out of order')
    end
    return state, {}
end
return rule
