local rule = {
    id = 'front_memory',
    version = 1,
    events = { built = true, destroyed = true, captured = true, round = true, ownership = true },
}

-- Validate the shape again after a load. Only destroyed reports can qualify.
function rule.valid(state, cfg, round, util)
    if type(state) ~= 'table' then
        return false
    end
    if next(state) == nil then
        return true
    end
    if state.round ~= round or type(state.blocked) ~= 'table' or type(state.reports) ~= 'table' then
        return false
    end
    for region, v in pairs(state.blocked) do
        if not cfg.regions[region] or v ~= true then
            return false
        end
    end
    for edge, report in pairs(state.reports) do
        if not cfg.edges[edge] or type(report) ~= 'table' then
            return false
        end
        for kind, counts in pairs(report) do
            if kind ~= 'built' and kind ~= 'destroyed' and kind ~= 'captured' then
                return false
            end
            if type(counts) ~= 'table' then
                return false
            end
            for name, n in pairs(counts) do
                if not cfg.thresholds[name] or not util.integer(n, 1, 9999) then
                    return false
                end
            end
        end
    end
    return true
end

function rule.step(state, event, cfg)
    local function impaired(report)
        for name, n in pairs(report and report.destroyed or {}) do
            if cfg.thresholds[name] and n >= cfg.thresholds[name] then
                return true
            end
        end
        return false
    end
    local out, kind, round = {}, event.kind, event.round
    if kind == 'round' then
        if state.round and round <= state.round then
            return state, out
        end
        if state.round == round - 1 then
            for _, dest in ipairs(cfg.order) do
                for _, source in ipairs(cfg.order) do
                    local report = state.reports[source .. ':' .. dest]
                    if not state.blocked[dest] and not state.blocked[source] and impaired(report) then
                        out[#out + 1] = {
                            kind = 'region',
                            id = 'V2_front_memory_' .. dest .. '_' .. round,
                            region = dest,
                            source = source,
                            cause = 'destroyed',
                            expires = round + 1,
                        }
                        break
                    end
                end
            end
        end
        return {}, out
    end
    if state.round and state.round ~= round then
        return state, out
    end
    if kind == 'ownership' then
        if not cfg.regions[event.region] then
            return state, out
        end
    else
        if kind ~= 'built' and kind ~= 'destroyed' and kind ~= 'captured' then
            return state, out
        end
        if
            not cfg.thresholds[event.object_type]
            or not cfg.regions[event.source]
            or not cfg.regions[event.dest]
            or not cfg.edges[event.source .. ':' .. event.dest]
            or type(event.count) ~= 'number'
            or not (event.count >= 1 and event.count <= 9999 and event.count == math.floor(event.count))
        then
            return state, out
        end
    end
    -- Core transfers a private copy. Never edit the live store or the supplied facts.
    if not state.round then
        state = { round = round, blocked = {}, reports = {} }
    end
    if kind == 'ownership' then
        state.blocked[event.region] = true
    elseif not state.blocked[event.source] and not state.blocked[event.dest] then
        local key = event.source .. ':' .. event.dest
        local by_kind = state.reports[key] or {}
        local counts = by_kind[kind] or {}
        counts[event.object_type] = math.max(counts[event.object_type] or 0, event.count)
        by_kind[kind], state.reports[key] = counts, by_kind
    end
    return state, out
end

return rule
