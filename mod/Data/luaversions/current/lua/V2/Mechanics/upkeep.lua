-- One opening cycle. Use the same frontier and spending test for each side.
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
    version = 1,
    events = { quote = true, acknowledge = true, enemy = true, round = true, confirmed = true },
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

local function listed(value)
    return value == 2000 or value == 1900
end

local function fields(state)
    for key in pairs(state) do
        if key ~= 'stage' and key ~= 'before' and key ~= 'alliedLine' and key ~= 'germanLine' then
            return false
        end
    end
    return true
end

---@param state UpkeepState
---@param cfg UpkeepData
---@param round integer
---@return boolean
function rule.valid(state, cfg, round)
    if type(state) ~= 'table' or cfg.price ~= 8 or not fields(state) then
        return false
    end
    if not next(state) then
        return round == 18
    end
    local a, b, allied, german = rule.bills(cfg, cfg.opening)
    if a ~= 120 or b ~= 120 or state.alliedLine ~= allied or state.germanLine ~= german then
        return false
    end
    local stage = state.stage
    if round == 19 then
        return (stage == 'allies' or stage == 'settled') and listed(state.before)
    end
    local may = { quoted = true, armed = true, central = true, paid = true }
    return round == 18 and state.before == nil and may[stage] == true
end

local function currency(n)
    return type(n) == 'number' and n >= 0 and n <= 1000000 and n == math.floor(n)
end

---@param event UpkeepEvent
---@param cfg UpkeepData
local function verify(event, cfg)
    assert(event.owners == cfg.opening, 'front changed')
    assert(
        currency(event.allies)
            and currency(event.central)
            and currency(event.frenchGold)
            and currency(event.germanGold),
        'balances'
    )
    local a, b, allied, german = rule.bills(cfg, event.owners)
    assert(a == 120 and b == 120, 'unquoted cost')
    local own = rule.affordable(cfg, event.allies, event.frenchGold, a)
    local their = rule.affordable(cfg, event.central, event.germanGold, b)
    if event.kind == 'round' then
        -- Only the observed stock defence or no intervention. No catch-up on a new front.
        assert(listed(event.allies) and own == a, 'changed budget')
    else
        assert(event.germanGold == 6000, 'German purchases already started')
        assert(event.allies == 2000 and event.central == 2000 and own == a and their == b, 'unfunded')
    end
    if event.kind == 'quote' or event.kind == 'acknowledge' then
        assert(
            event.frenchGold == 6000
                and rule.bills(cfg, event.owners, 32) == 128
                and rule.bills(cfg, event.owners, 20) == 120,
            'changed estimate'
        )
    end
    return allied, german
end

local function confirm(state, event)
    local stage = state.stage
    -- Delivered by the adapter only for the synchronous two-wallet readback.
    if stage == 'central' and event.round == 18 and event.central == 1880 and event.allies == 2000 then
        state.stage = 'paid'
        return state, {}
    elseif stage == 'allies' and event.round == 19 and event.allies == state.before - 120 then
        state.stage = 'settled'
        return state, {}
    end
    error('wrong receipt')
end

---@param state UpkeepState
---@param event UpkeepEvent
---@param cfg UpkeepData
---@return UpkeepState, V2RegionIntent[]
function rule.step(state, event, cfg)
    local stage = state.stage
    if event.kind == 'confirmed' then
        return confirm(state, event)
    end
    local allied, german = verify(event, cfg)
    if event.kind == 'quote' and not stage and event.round == 18 then
        return { stage = 'quoted', alliedLine = allied, germanLine = german }, {}
    end
    assert(state.alliedLine == allied and state.germanLine == german, 'changed towns')
    if event.kind == 'acknowledge' and stage == 'quoted' and event.round == 18 then
        state.stage = 'armed'
    elseif event.kind == 'enemy' and stage == 'armed' and event.round == 18 then
        state.stage = 'central'
    elseif event.kind == 'round' and stage == 'paid' and event.round == 19 then
        state.stage, state.before = 'allies', event.allies
    else
        error('out of order')
    end
    return state, {}
end
return rule
