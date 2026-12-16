-- Exactly one supported operation: a scoped one-round regional condition.
-- Cleanup uses the original module's allowlist, never an effect ID from a save.
local core = {}

function core.expire(runtime, root, used)
    for _,item in ipairs(runtime.modules) do
        for _,region in ipairs(item.data.order or {}) do
            local entry = root.active[region]
            if entry and entry.owner==item.rule.id and entry.expires<=root.round then
                used[region] = true
                local ok, result = pcall(runtime.apply,'remove',region,item.data.effect)
                if ok and result==true then root.active[region] = nil end
                runtime.log.result('remove',region,ok and result==true)
            end
        end
    end
end

function core.request(runtime,root,item,intent,used)
    local region, data = intent.region, item.data
    if intent.kind~='region' or not data.regions[region] or not data.regions[intent.source]
        or intent.id~='V2_'..item.rule.id..'_'..region..'_'..root.round
        or intent.expires~=root.round+1 or intent.cause~='destroyed' or not data.effect
        or not data.edges[intent.source..':'..region] or used[region] or root.active[region] then return end
    local n = used.candidates
    for _ in pairs(root.active) do n = n+1 end
    if n>=runtime.config.max_active then return end
    used[region] = true
    if runtime.config.effects~=true then
        used.candidates = used.candidates+1
        runtime.log.result('candidate',region,false)
        return
    end
    -- Reserve cleanup before crossing into native code. Unknown outcome is not success.
    local record = {owner=item.rule.id,expires=intent.expires,confirmed=false}
    root.active[region] = record
    local ok, result = pcall(runtime.apply,'add',region,data.effect)
    if ok and result==false then root.active[region] = nil end
    record.confirmed = ok and result==true
    runtime.log.result('add',region,record.confirmed)
end

function core.dispatch(runtime,root,event)
    local advance = event.kind=='round'
    if advance then
        if not runtime.util.integer(event.round,root.round+1,runtime.config.max_round) then return end
    elseif event.round~=root.round then return end
    local used, previous = {candidates=0}, root.round
    if advance then
        root.round = event.round
        runtime.core.expire(runtime,root,used)
    end
    for _,item in ipairs(runtime.modules) do
        local rule = item.rule
        local slot = root.slots[rule.id]
        if rule.events[event.kind] and not slot.disabled then
            local ok, data, intents = pcall(function()
                local copy = runtime.util.copy
                local updated, requests = rule.step(copy(slot.data),copy(event),copy(item.data))
                local clean = copy(updated)
                assert(rule.valid(copy(clean),copy(item.data),root.round,runtime.util))
                return clean, copy(requests)
            end)
            if not ok or type(intents)~='table' then
                slot.disabled,slot.data = true,{}
                runtime.log.result('disabled',rule.id,false)
            else
                slot.data = data
                if advance and previous+1==root.round then
                    for _,intent in ipairs(intents) do
                        if type(intent)=='table' then runtime.core.request(runtime,root,item,intent,used) end
                    end
                end
            end
        end
    end
end

return core
