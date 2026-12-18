-- Fresh battle only. The stock manager supplies a paid reserve, never an opening guard.
---@class V2BlockPosition
---@field x number
---@field y number

---@class V2BlockContact: V2BlockPosition
---@field prior? V2BlockPosition # same company spotted at purchase

---@class V2BlockEvent: V2Event
---@field company integer
---@field reserve V2BlockPosition
---@field hq V2BlockPosition
---@field guarded boolean
---@field lanes table<integer,V2BlockPosition>
---@field covered table<integer,boolean>
---@field contacts table<integer,V2BlockContact>
---@field vacancies table<integer,V2BlockPosition>

---@class V2BlockState: V2RuleState
---@field reason? string
---@field company? integer
---@field trench? integer
---@field point? integer
---@field margin? integer

---@class V2BlockRule: V2Rule
local rule = { id = 'block', version = 1, events = { block_allocate = true } }
local refused = { guard = true, quiet = true, divided = true, covered = true, breach = true, race = true }

local function distance(a, b)
    local x, y = a.x - b.x, a.y - b.y
    return math.sqrt(x * x + y * y)
end

-- A contact on the bisector cannot be assigned to the more convenient flank.
local function nearer(contact, lanes, limit)
    local closest
    for id, point in pairs(lanes) do
        local gap = distance(contact, point)
        if gap < limit then
            closest, limit = id, gap
        elseif gap == limit and closest then
            closest = false
        end
    end
    return closest
end

local function closing(prior, e, id, cfg, gap)
    return nearer(prior, e.lanes, cfg.approach) == id and distance(prior, e.hq) - gap >= cfg.progress
end

local function twoLanes(lanes)
    local first = next(lanes)
    local second = first and next(lanes, first)
    return second and not next(lanes, second) and distance(lanes[first], lanes[second]) > 0
end

-- A split or a nearer breach takes precedence over any attractive target.
local function pressure(e, cfg)
    if not twoLanes(e.lanes) then
        return nil, 'guard'
    end
    local lane, advancing = nil, 0
    local nearest = math.huge
    for _, contact in pairs(e.contacts) do
        local gap = distance(contact, e.hq)
        nearest = math.min(nearest, gap)
        local id = nearer(contact, e.lanes, cfg.approach)
        if id == false then
            return nil, 'divided'
        elseif id then
            if lane and lane ~= id then
                return nil, 'divided'
            end
            lane = id
            local prior = contact.prior
            if prior and closing(prior, e, id, cfg, gap) then
                advancing = advancing + 1
            end
        end
    end
    if not lane or advancing < 2 then
        return nil, 'quiet'
    elseif nearest < distance(e.lanes[lane], e.hq) - cfg.depth then
        return nil, 'breach'
    elseif e.covered[lane] ~= false then
        return nil, 'covered'
    end
    return lane
end

-- Project onto the actual point-to-HQ axis, independent of the map's orientation.
local function behind(pos, point, hq, cfg)
    local length = distance(point, hq)
    local dx, dy = hq.x - point.x, hq.y - point.y
    local x, y = pos.x - point.x, pos.y - point.y
    local along, across = x * dx + y * dy, math.abs(x * dy - y * dx)
    return along > 0 and along < length * math.min(cfg.depth, length) and across <= length * cfg.width
end

local function lead(e, trench, cfg)
    local enemy = math.huge
    local depth = distance(trench, e.hq)
    for _, contact in pairs(e.contacts) do
        if distance(contact, e.hq) <= depth then
            return 0
        end
        enemy = math.min(enemy, distance(contact, trench))
    end
    return math.floor(enemy / cfg.column - distance(e.reserve, trench) * cfg.detour / cfg.run - cfg.entry)
end

local allowed = { reason = true, company = true, point = true, trench = true, margin = true }
local function assignment(state, util)
    for field in pairs(state) do
        if not allowed[field] then
            return false
        end
    end
    -- Positive signed 32-bit object ID; SetupPGGlobals reserves 32767 as invalid.
    local function id(n)
        return util.integer(n, 1, 2147483647) and n ~= 32767
    end
    return id(state.company)
        and id(state.trench)
        and id(state.point)
        and state.company ~= state.trench
        and state.company ~= state.point
        and state.point ~= state.trench
        and util.integer(state.margin, 1, 3600)
end

---@param state V2BlockState
---@param cfg V2BlockData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if round ~= 0 or type(state) ~= 'table' or cfg.column < cfg.run or cfg.run <= 0 then
        return false
    end
    if state.reason ~= 'block' then
        return not next(state)
            or (refused[state.reason] == true and next(state) == 'reason' and not next(state, 'reason'))
    end
    return assignment(state, util)
end

---@param state V2BlockState
---@param event V2BlockEvent
---@param cfg V2BlockData
---@return V2BlockState
---@return V2RegionIntent[]
function rule.step(state, event, cfg)
    if state.reason == 'block' then
        return state, {}
    end
    if event.guarded ~= true then
        return { reason = 'guard' }, {}
    end
    local point, reason = pressure(event, cfg)
    if not point then
        return { reason = reason }, {}
    end
    local target, best = nil, 0
    for id, trench in pairs(event.vacancies) do
        if behind(trench, event.lanes[point], event.hq, cfg) then
            local margin = lead(event, trench, cfg)
            if margin > best or (target and margin == best and id < target) then
                target, best = id, margin
            end
        end
    end
    if not target then
        return { reason = 'race' }, {}
    end
    return { reason = 'block', company = event.company, point = point, trench = target, margin = best }, {}
end

return rule
