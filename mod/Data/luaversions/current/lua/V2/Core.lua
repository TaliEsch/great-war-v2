-- Exactly one supported operation: a scoped temporary regional condition.
-- Cleanup uses the original module's allowlist, never an effect ID from a save.
---@class V2Config
---@field schema integer
---@field log_prefix string
---@field enabled boolean
---@field effects boolean
---@field receipt boolean
---@field max_active integer
---@field max_round integer

---@class V2Event
---@field kind string
---@field round integer
---@field region? string
---@field faction? integer
---@field source? string
---@field dest? string
---@field object_type? string
---@field count? integer

---@class V2RegionIntent
---@field kind 'region'
---@field id string
---@field source string
---@field region string
---@field cause string
---@field expires integer

---@class V2RoundUse
---@field candidates integer
---@field receipt? integer[]
---@field [string] boolean|integer|integer[]

---@class V2RuleState

---@class V2RuleData
---@field effect? string
---@field region_cause? string
---@field site? string
---@field receipt? boolean
---@field order? string[]
---@field regions? table<string, integer>
---@field edges? table<string, boolean>

---@class V2Rule
---@field id string
---@field version integer
---@field events table<string, boolean>
---@field valid fun(state: V2RuleState, cfg: V2RuleData, round: integer, util: V2Util): boolean
---@field step fun(state: V2RuleState, event: V2Event, cfg: V2RuleData): V2RuleState, V2RegionIntent[]

---@class V2Module
---@field rule V2Rule
---@field data V2RuleData

---@class V2Runtime
---@field config V2Config
---@field core V2Core
---@field hooks V2Hooks
---@field log V2Log
---@field store V2Store
---@field util V2Util
---@field modules V2Module[]
---@field apply? fun(action: 'add'|'remove', region: string, effect: string): boolean?
---@field show_receipt? fun(source: integer, dest: integer)

---@class V2Core
local core = { operations = {} }

---@param runtime V2Runtime
---@param root V2Root
---@param used V2RoundUse
---@param captured? string
function core.expire(runtime, root, used, captured)
    for _, item in ipairs(runtime.modules) do
        for _, region in ipairs(item.data.order or {}) do
            local entry = root.active[region]
            local due = captured and item.data.site and region == captured
                or not captured and entry and entry.expires <= root.round
            if entry and entry.owner == item.rule.id and due then
                used[region] = true
                local ok, result = pcall(runtime.apply, 'remove', region, item.data.effect)
                if ok and result == true then
                    root.active[region] = nil
                end
                runtime.log.result(runtime.config, 'remove', region, ok and result == true)
            end
        end
    end
end

---@param runtime V2Runtime
---@param root V2Root
---@param data V2RuleData
---@param intent V2RegionIntent
---@param event V2Event
---@param previous integer
---@return boolean
function core.permitted(runtime, root, data, intent, event, previous)
    if data.site then
        return event.kind == 'strategic_built'
            and event.object_type == data.site
            and event.count == 1
            and event.region == intent.region
            and intent.source == intent.region
            and intent.expires == root.round + 2
            and intent.expires <= runtime.config.max_round
    end
    return event.kind == 'round'
        and previous + 1 == root.round
        and intent.expires == root.round + 1
        and data.edges[intent.source .. ':' .. intent.region] == true
end

---@param runtime V2Runtime
---@param root V2Root
---@param item V2Module
---@param intent V2RegionIntent
---@param used V2RoundUse
---@param event V2Event
---@param previous integer
function core.operations.region(runtime, root, item, intent, used, event, previous)
    local region, data = intent.region, item.data
    local function eligible()
        return not (
            not data.effect
            or not data.region_cause
            or not data.regions[region]
            or not data.regions[intent.source]
            or intent.id ~= 'V2_' .. item.rule.id .. '_' .. region .. '_' .. root.round
            or intent.cause ~= data.region_cause
            or not runtime.core.permitted(runtime, root, data, intent, event, previous)
            or used[region]
            or root.active[region]
        )
    end
    if not eligible() then
        return
    end
    local n = used.candidates
    for _ in pairs(root.active) do
        n = n + 1
    end
    if n >= runtime.config.max_active then
        return
    end
    used[region] = true
    if runtime.config.effects ~= true then
        used.candidates = used.candidates + 1
        runtime.log.candidate(runtime.config, intent.source, region, root.round)
        -- Keep only the first validated edge, never an ID or caption from a save.
        if data.receipt == true and not used.receipt and runtime.config.receipt then
            used.receipt = { data.regions[intent.source], data.regions[region] }
        end
        return
    end
    if type(runtime.apply) ~= 'function' then
        return
    end
    -- Reserve cleanup before crossing into native code. Unknown outcome is not success.
    local record = { owner = item.rule.id, expires = intent.expires, confirmed = false }
    root.active[region] = record
    local ok, result = pcall(runtime.apply, 'add', region, data.effect)
    if ok and result == false then
        root.active[region] = nil
    end
    record.confirmed = ok and result == true
    runtime.log.result(runtime.config, 'add', region, record.confirmed)
end

---@param runtime V2Runtime
---@param root V2Root
---@param id string
function core.disable(runtime, root, id)
    local slot = root.slots[id]
    if not slot.disabled then
        slot.disabled, slot.data = true, {}
        runtime.log.result(runtime.config, 'disabled', id, false)
    end
end

-- Ownership has no round in the native payload. If its boundary is ambiguous,
-- never advance early, assign it to a guessed turn, or keep continuity claims.
---@param runtime V2Runtime
---@param root V2Root
function core.ownership_gap(runtime, root)
    for _, item in ipairs(runtime.modules) do
        if item.rule.events.ownership then
            runtime.core.disable(runtime, root, item.rule.id)
        end
    end
end

---@param runtime V2Runtime
---@param root V2Root
---@param event V2Event
function core.dispatch(runtime, root, event)
    local function show_receipt(used)
        if used.receipt and root.receipt_attempted == false then
            -- One diagnostic request per campaign, even if the UI errors or never replies.
            root.receipt_attempted = true
            local ok = pcall(runtime.show_receipt, used.receipt[1], used.receipt[2])
            if not ok then
                runtime.log.ignored(runtime.config, 'receipt', root.round)
            end
        end
    end
    local function prepare()
        local advance = event.kind == 'round'
        if advance then
            if not runtime.util.integer(event.round, root.round + 1, runtime.config.max_round) then
                return
            end
        elseif event.round ~= root.round then
            if event.kind == 'ownership' then
                runtime.core.ownership_gap(runtime, root)
            end
            return
        end
        ---@type V2RoundUse, integer
        local used, previous = { candidates = 0 }, root.round
        if event.kind == 'ownership' and event.region then
            runtime.core.expire(runtime, root, used, event.region)
        elseif advance then
            root.round = event.round
            runtime.core.expire(runtime, root, used)
        end
        return used, previous
    end
    local used, previous = prepare()
    if not used then
        return
    end
    for _, item in ipairs(runtime.modules) do
        local rule = item.rule
        local slot = root.slots[rule.id]
        if rule.events[event.kind] and not slot.disabled then
            local ok, data, intents = pcall(function()
                local copy = runtime.util.copy
                local updated, requests = rule.step(copy(slot.data), copy(event), copy(item.data))
                local clean = copy(updated)
                assert(
                    rule.valid(copy(clean), copy(item.data), root.round, runtime.util),
                    'invalid reducer state'
                )
                return clean, copy(requests)
            end)
            if not ok or type(intents) ~= 'table' then
                runtime.core.disable(runtime, root, rule.id)
            else
                slot.data = data
                for _, intent in ipairs(intents) do
                    local op = type(intent) == 'table' and runtime.core.operations[intent.kind]
                    if op then
                        op(runtime, root, item, intent, used, event, previous)
                    end
                end
            end
        end
    end
    show_receipt(used)
end

return core
