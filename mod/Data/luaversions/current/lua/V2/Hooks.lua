---@class V2SignalData
---@field EventObjectType? string
---@field StartingTurn? integer
---@field CompletionContext? string
---@field Round? integer
---@field RegionID? integer
---@field FactionType? integer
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

-- Keep the registered globals free of upvalues. A broken clock is an unknown round,
-- not permission to use the saved month or skip ownership invalidation.
---@param runtime V2Runtime
---@param root V2Root
---@param clock fun():integer
---@param data V2SignalData
---@param params {kind:string}
function hooks.signal(runtime, root, clock, data, params)
    local read, round = pcall(clock)
    runtime.hooks.receive(runtime, root, read and round or nil, data, params)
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
    ---@param event V2Event
    local function built(event)
        local origin, target = identifier(data.Source), identifier(data.Dest)
        event.region, event.object_type, event.count = target or origin, identifier(data.ObjectType), data.Count
        if
            not event.region
            or not event.object_type
            or data.Count ~= 1
            or (data.Source ~= '' and origin ~= event.region)
            or (data.Dest ~= '' and target ~= event.region)
        then
            runtime.log.address(cfg, origin, target, event.object_type)
            return false
        end
        return true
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
            if data.FactionType == 0 or data.FactionType == 1 then
                event.faction = data.FactionType
            end
        elseif event.kind == 'strategic_built' then
            if not built(event) then
                return reject()
            end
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

-- Keep the tactical Store local to a fresh battle. No strategic subscriptions or saves.
---@class V2BattleAdapter
---@field setup fun()
---@field sample fun(state: V2RuleState): V2Event
---@field show fun(state: V2RuleState): boolean
---@field cancel fun()
---@field start fun()
---@field stop fun()

---@class V2Battle
---@field phase fun(name: string): (fun())? # optional continuation after stock
---@field setup fun()
---@field tick fun()
---@field close fun()
---@field choice fun(script: string)

---@param runtime V2Runtime
---@param adapter V2BattleAdapter
---@return V2Battle
function hooks.battle(runtime, adapter)
    assert(#runtime.modules == 1, 'expected one battle module')
    local phase, busy = 'new', false
    local root = runtime.store.start(runtime, 0)
    local slot = root.slots[runtime.modules[1].rule.id]
    local function close()
        if phase ~= 'closed' then
            local visible = phase == 'ready' or phase == 'live'
            phase = 'closed'
            pcall(adapter.stop)
            if visible then
                pcall(adapter.cancel)
            end
        end
    end
    local function guard(fn)
        if phase == 'closed' or busy then
            return
        end
        busy = true
        if not pcall(fn) then
            close()
        end
        busy = false
    end
    local function sample()
        local event = adapter.sample(slot.data)
        if phase ~= 'live' then
            return
        end
        runtime.core.dispatch(runtime, root, event)
        assert(not slot.disabled, 'invalid battle sample')
        if phase == 'live' and adapter.show(slot.data) then
            phase = 'closed'
            pcall(adapter.stop)
        end
    end
    local function start()
        phase = 'live'
        sample()
        if phase == 'live' then
            adapter.start()
        end
    end
    local function setup()
        adapter.setup()
        if phase == 'deploy' then
            phase = 'ready'
        end
    end
    local function deploy()
        if phase == 'new' then
            phase = 'deploy'
        end
    end
    local function begin()
        if phase == 'ready' then
            guard(start)
        end
    end
    return {
        close = close,
        choice = function(script)
            if
                script == 'HARDCHOICE_AI_CEASE_FIRE_00_Choice_02_Continue'
                or script == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue'
                or script == 'SKIRMISH_MISSION_RESOLVE_Continue'
            then
                close()
            end
        end,
        -- Game_Phase_Objects.xml: INIT → PRE_BATTLE → EVENTS → BATTLE.
        -- Reject unexpected phases before stock can trigger another timer tick.
        -- Only deployment and live have work to do after stock returns.
        phase = function(name)
            if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT' and phase == 'new' then
                return nil
            elseif name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and phase ~= 'live' then
                return deploy
            elseif
                name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' and (phase == 'deploy' or phase == 'ready')
            then
                return nil
            elseif name == 'GAME_PHASE_TACTICAL_BATTLE' and (phase == 'ready' or phase == 'live') then
                return begin
            end
            close()
            return nil
        end,
        setup = function()
            if phase == 'deploy' then
                guard(setup)
            end
        end,
        tick = function()
            if phase == 'live' then
                guard(sample)
            end
        end,
    }
end

---@class BreadState: V2RuleState
---@field phase? integer
---@field request? string

-- Only the two observed report names and the final balance check can reach this pilot.
---@param runtime V2Runtime
---@param root V2Root
---@param event V2Event
---@return integer, string?
function hooks.briefing(runtime, root, event)
    local kind = event.kind
    if kind ~= 'shown' and kind ~= 'closed' and kind ~= 'ready' then
        return 5
    end
    local slot = root.slots.bread
    local before = slot.data
    ---@cast before BreadState
    if slot.disabled or event.round ~= root.round or before.request then
        return 5
    end
    runtime.core.dispatch(runtime, root, event)
    if slot.disabled then
        return 5
    end
    local after = slot.data
    ---@cast after BreadState
    local phase = after.phase
    if phase == 5 and kind == 'ready' then
        return phase, after.request
    end
    return phase or 5
end

---@class UpkeepState: V2RuleState
---@field stage? string
---@field changes table<integer, boolean>
---@field may? table
---@field central? table
---@field allies? table
---@field alliedLine? string
---@field germanLine? string
---@class UpkeepEvent: V2Event
---@field owners string
---@field allies integer
---@field central integer
---@field frenchGold integer
---@field germanGold integer

-- A fresh transition, never a previously saved request, may reach the private payer.
---@param runtime V2Runtime
---@param root V2Root
---@param event UpkeepEvent
---@return string, integer?
function hooks.billing(runtime, root, event)
    local slot, kind = root.slots.upkeep, event.kind
    local function stage()
        assert(not slot.disabled, 'billing disabled')
        local data = slot.data
        ---@cast data UpkeepState
        return data.stage
    end
    local prior = stage()
    runtime.core.dispatch(runtime, root, event)
    local current = stage()
    assert(current and root.round == event.round and current ~= prior, 'no transition')
    local record = slot.data
    ---@cast record UpkeepState
    if kind == 'enemy' and prior == 'armed' and current == 'central' then
        local amount = record.central.amount
        assert(amount == 120 or amount == 136, 'unknown German charge')
        return current, amount
    elseif kind == 'round' and prior == 'paid' and current == 'allies' then
        local amount = record.allies.amount
        assert(amount == 120 or amount == 128, 'unknown Allied charge')
        return current, amount
    end
    return current
end

return hooks
