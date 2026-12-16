---@class V2SignalData
---@field EventObjectType? string
---@field StartingTurn? integer
---@field CompletionContext? string
---@field Round? integer
---@field RegionID? integer
---@field Source? string
---@field Dest? string
---@field ObjectType? string
---@field Count? integer

---@alias V2Handle userdata|integer|string
---@alias V2Handler fun(data: V2SignalData, params: {kind: string})
---@alias V2Register fun(name: string, handler: V2Handler, params: {kind: string}): V2Handle?

---@class V2Hooks
local hooks = {
    bindings = {
        { 'ServerStrategicGameRoundAdvanced', 'round' },
        { 'ServerStrategicRegionOwnershipChanged', 'ownership' },
        { 'ServerStrategicTacticalObjectsBuilt', 'built' },
        { 'ServerStrategicTacticalObjectsDestroyed', 'destroyed' },
        { 'ServerStrategicTacticalObjectsCaptured', 'captured' },
        -- Observation only: a native event is not a correlated V2 receipt.
        { 'ServerStrategicEventAdded', 'added', 'NONE' },
        { 'ServerStrategicEventCompletedSuccess', 'success', 'SUCCESS' },
        { 'ServerStrategicEventCompletedExpired', 'expired', 'EXPIRED' },
        { 'ServerStrategicEventCompletedFailed', 'failed', 'FAILED' },
    },
}

---@param runtime V2Runtime
---@param round integer
---@param saved V2Root?
---@param loading boolean?
---@param register V2Register
---@param unregister fun(handle:V2Handle)
---@param handler V2Handler
---@return V2Root
function hooks.start(runtime, round, saved, loading, register, unregister, handler)
    local root = runtime.store.start(runtime, round, saved, loading)
    if not loading then
        local handles = {}
        for _, binding in ipairs(runtime.hooks.bindings) do
            local ok, token = pcall(register, binding[1], handler, { kind = binding[2] })
            if not ok or not token then
                for _, handle in ipairs(handles) do
                    pcall(unregister, handle)
                end
                error('registration failed')
            end
            handles[#handles + 1] = token
        end
    end
    runtime.log.event(runtime.config, { kind = loading and 'restore' or 'new', round = round })
    return root
end

---@param runtime V2Runtime
---@param root V2Root
---@param round integer?
---@param data V2SignalData
---@param params {kind:string}
---@return nil
function hooks.receive(runtime, root, round, data, params)
    local function identifier(s)
        if type(s) == 'string' and #s <= 96 and string.match(s, '^[%w_]+$') then
            return string.upper(s)
        end
    end
    local cfg = runtime.config
    local kind, context = 'unknown', nil
    if type(params) == 'table' then
        for _, binding in ipairs(runtime.hooks.bindings) do
            if binding[2] == params.kind then
                kind, context = binding[2], binding[3]
                break
            end
        end
    end
    local valid_round = runtime.util.integer(round, 0, cfg.max_round)
    local function reject()
        return runtime.log.ignored(cfg, kind, valid_round and round or '-')
    end
    if
        kind == 'ownership'
        and (
            not valid_round
            or round ~= root.round
            or type(data) ~= 'table'
            or not runtime.util.integer(data.RegionID, 1, 9999)
        )
    then
        runtime.core.ownership_gap(runtime, root)
        return reject()
    end
    if not valid_round or round == nil then
        return reject()
    end
    if type(data) ~= 'table' then
        return reject()
    end
    ---@param observed integer
    ---@return nil
    local function record_stock(observed)
        -- No attribution, choice index, recipient or dispatch to a reducer. Log the
        -- observed round even when the ordered round callback hasn't arrived yet.
        local name = identifier(data.EventObjectType)
        local start = data.StartingTurn
        if
            not name
            or not string.match(name, '^EVENT_[A-Z0-9_]+$')
            or not runtime.util.integer(start, 0, observed)
            or start == nil
        then
            return reject()
        end
        local actual = identifier(data.CompletionContext)
        if actual ~= context and not (kind == 'added' and actual == 'INVALID') then
            return reject()
        end
        return runtime.log.stock(cfg, kind, observed, name, start, actual)
    end
    if context then
        return record_stock(round)
    end
    ---@param observed integer
    ---@return nil
    local function dispatch(observed)
        ---@type V2Event
        local event = { round = observed, kind = kind }
        if event.kind == 'round' then
            if data.Round ~= observed then
                return reject()
            end
        elseif event.kind == 'ownership' then
            event.region = 'STRATEGIC_REGION_' .. data.RegionID
        elseif event.kind == 'destroyed' or event.kind == 'built' or event.kind == 'captured' then
            event.source, event.dest = identifier(data.Source), identifier(data.Dest)
            event.object_type = identifier(data.ObjectType)
            if
                not event.source
                or not event.dest
                or not event.object_type
                or not runtime.util.integer(data.Count, 1, 9999)
            then
                return reject()
            end
            event.count = data.Count
        else
            return reject()
        end
        runtime.log.event(runtime.config, event)
        runtime.core.dispatch(runtime, root, event)
    end
    return dispatch(round)
end

return hooks
