-- One battle, one assignment. No operations: the extra row projects validated state.
---@class V2ReliefState: V2RuleState
---@field original? integer
---@field replacement? integer
---@field elapsed? integer
---@field checks? integer
---@field result? string

---@class V2ReliefSample: V2Event
---@field roster integer[]
---@field breach boolean
---@field outside? integer # positively checked surviving company, not a set difference

---@class V2ReliefRule: V2Rule
local rule = { id = 'relief', version = 1, events = { relief_start = true, relief_tick = true } }
local fields = { original = true, replacement = true, elapsed = true, checks = true }
local outcomes = { complete = true, failed = true, unavailable = true }

---@param state V2ReliefState
---@param cfg V2ReliefData
---@param round integer
---@param util V2Util
---@return boolean
function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' or round ~= 0 or cfg.seconds ~= 90 or cfg.checks ~= 5 then
        return false
    end
    if not next(state) then
        return true
    end
    if state.result then
        return outcomes[state.result] == true and next(state) == 'result' and not next(state, 'result')
    end
    for key in pairs(state) do
        if not fields[key] then
            return false
        end
    end
    local function company(id)
        return util.integer(id, 1, 2147483647) and id ~= 32767
    end
    local function live()
        if
            not company(state.original)
            or not util.integer(state.elapsed, 0, cfg.seconds - 1)
            or not util.integer(state.checks, 0, cfg.checks - 1)
        then
            return false
        end
        if state.replacement == nil then
            return state.checks == 0
        end
        return company(state.replacement)
            and state.replacement ~= state.original
            and state.elapsed > state.checks
    end
    return live()
end

local function inspect(state, sample)
    local first, second = sample.roster[1], sample.roster[2]
    if not first or sample.breach then
        return false
    end
    if second then
        if sample.outside or state.checks > 0 then
            return false
        end
        if second == state.original then
            first, second = second, first
        end
        if first ~= state.original or (state.replacement and state.replacement ~= second) then
            return false
        end
        state.replacement = second
    elseif not state.replacement then
        return first == state.original and not sample.outside
    elseif first == state.replacement and sample.outside == state.original then
        state.checks = state.checks + 1
    else
        return false
    end
    return true
end

---@param state V2ReliefState
---@param sample V2ReliefSample
---@param cfg V2ReliefData
---@return V2ReliefState
---@return V2RegionIntent[]
function rule.step(state, sample, cfg)
    if state.result then
        return state, {}
    end
    if sample.round ~= 0 or type(sample.breach) ~= 'boolean' or #sample.roster > 2 then
        return { result = 'unavailable' }, {}
    end
    if sample.kind == 'relief_start' then
        if state.original or sample.breach or #sample.roster ~= 1 then
            return { result = 'unavailable' }, {}
        end
        return { original = sample.roster[1], elapsed = 0, checks = 0 }, {}
    end
    if not state.original or sample.kind ~= 'relief_tick' then
        return { result = 'unavailable' }, {}
    end
    state.elapsed = state.elapsed + 1
    if not inspect(state, sample) then
        return { result = 'failed' }, {}
    elseif state.checks == cfg.checks then
        return { result = 'complete' }, {}
    elseif state.elapsed >= cfg.seconds then
        return { result = 'failed' }, {}
    end
    return state, {}
end

---@param state V2ReliefState
---@param cfg V2ReliefData
---@return string
function rule.text(state, cfg)
    if state.result then
        return 'Relief ' .. state.result
    end
    local clock = 'Relief ' .. (cfg.seconds - state.elapsed) .. 's: '
    if not state.replacement then
        return clock .. 'bring 2nd to HQ'
    elseif state.checks == 0 then
        return clock .. 'send 1st out'
    end
    return clock .. 'hold ' .. state.checks .. '/' .. cfg.checks
end

return rule
