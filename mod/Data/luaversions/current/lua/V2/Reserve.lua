-- One fresh tactical AI VM. Never catch a stock exception or retry either method.
-- Keep all native references in the reader; only pass plain facts through Core.
---@class V2BlockState: V2RuleState
---@field reason? string
---@field company? integer
---@field trench? integer
---@field point? integer
---@field margin? integer

---@class V2ReserveProbe
---@field opening fun(): table? # live role, wallet, count and pressure before purchase
---@field paid fun(before:table, bought:any): table? # recheck caller, debit and singleton identity
---@field sample fun(ticket:table, company:table): V2Event?
---@field target fun(ticket:table, company:table, result:V2BlockState): any
---@field report fun(stage:string, ticket?:table, decision?:V2BlockState, company?:table)

---@class V2Defence
---@field SpawnDefenders function
---@field AllocateTrenches function

local reserve = {}

local function single(list)
    return type(list) == 'table' and next(list) == 1 and not next(list, 1) and list[1]
end

---@param rt V2Runtime
---@param manager V2Defence
---@param reader V2ReserveProbe
---@param active boolean # false: shadow comparison, still consumes the one recommendation
function reserve.install(rt, manager, reader, active)
    local spawn, allocate = manager.SpawnDefenders, manager.AllocateTrenches
    assert(type(spawn) == 'function' and type(allocate) == 'function', 'missing stock entry')
    assert(
        type(active) == 'boolean' and not rt.config.effects and not rt.config.receipt,
        'invalid reserve config'
    )
    assert(#rt.modules == 1 and rt.modules[1].rule.id == 'block', 'expected single block module')
    local root = rt.store.start(rt, 0, nil, false)
    local slot = root.slots.block
    local pending, busy, closed = nil, false, false
    local function stop(reason)
        closed, pending = true, nil
        pcall(reader.report, reason)
    end
    local function enter(self)
        if closed then
            return false
        end
        if busy or self ~= manager then
            stop('interrupted')
            return false
        end
        busy = true
        return true
    end
    local function observe(before, list)
        local bought = single(list)
        if bought then
            local paid = reader.paid(before, bought)
            if paid and not closed then
                pending = paid
                reader.report('paid', paid)
            elseif not closed then
                reader.report('unmatched')
            end
        end
    end
    local function spawned(before, ...)
        if before and not closed and not pcall(observe, before, ...) then
            stop('purchase-fault')
        end
        busy = false
        return ...
    end
    local function purchase(self, ...)
        if not enter(self) then
            return spawn(self, ...)
        end
        local before
        if pending then
            pending = nil
            pcall(reader.report, 'overlap')
        elseif select('#', ...) == 1 and (...) == 1 then
            local ok, first = pcall(reader.opening)
            if not ok then
                stop('opening-fault')
            else
                before = first
            end
        end
        return spawned(before, spawn(self, ...))
    end
    local function choose(ticket, row)
        local event = reader.sample(ticket, row)
        if not event or closed then
            return nil
        end
        assert(event.kind == 'block_allocate' and event.round == 0, 'invalid allocation sample')
        rt.core.dispatch(rt, root, event)
        assert(not slot.disabled, 'block disabled')
        if closed then
            return nil
        end
        local decision = rt.util.copy(slot.data)
        -- Store validated the sole block slot above.
        ---@cast decision V2BlockState
        local trench
        if decision.reason == 'block' then
            trench = assert(reader.target(ticket, row, decision), 'lost vacancy')
            if closed then
                return nil
            end
            closed = true
        end
        return { ticket = ticket, row = row, decision = decision, trench = trench }
    end
    local function assigned(match, ...)
        if match then
            local stage = 'stock'
            if match.trench then
                stage = active and 'block' or 'shadow'
            end
            if not pcall(reader.report, stage, match.ticket, match.decision, match.row) then
                stop('receipt-fault')
            end
        end
        busy = false
        return ...
    end
    local function paired(ticket, list, explicit, focus)
        local row = single(list)
        if row and explicit == nil and (focus == nil or focus == false) then
            return choose(ticket, row)
        end
    end
    local function placement(self, ...)
        if not enter(self) then
            return allocate(self, ...)
        end
        local ticket = pending
        pending = nil
        if ticket then
            if select('#', ...) == 3 then
                local ok, match = pcall(paired, ticket, ...)
                if not ok then
                    stop('decision-fault')
                elseif match then
                    if active and match.trench then
                        return assigned(match, allocate(self, (...), { match.trench }, select(3, ...)))
                    end
                    return assigned(match, allocate(self, ...))
                end
            end
            if not closed then
                pcall(reader.report, 'mismatch', ticket)
            end
        end
        return assigned(nil, allocate(self, ...))
    end
    manager.SpawnDefenders, manager.AllocateTrenches = purchase, placement
end

return reserve
