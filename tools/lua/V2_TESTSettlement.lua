-- Shared TEST settlement readings and single-rule bootstrap. No host globals.
local settlement = {}
local list = 'designerTextListBox'
function settlement.show(server, phase, misc, prefix, text)
    -- Fixed statuses and bounded numbers only. No engine error strings or format tokens.
    pcall(server.Console_Log, prefix .. text)
    local row = phase.Bonus_01.Obj
    if row == list .. 'row1' then
        misc.ListBoxText_Set_Text(list, row, text, false)
    end
end

---@param fetch fun(name: string): any
---@param name 'salvage'|'offset'|'carry'|'parapet'|'entrench'
function settlement.start(fetch, name)
    local key = 'V2.Mechanics.' .. name
    local cfg = fetch(key .. 'Data')
    ---@type V2Runtime
    local runtime = {
        config = fetch('V2.Config'),
        core = fetch('V2.Core'),
        hooks = fetch('V2.Hooks'),
        store = fetch('V2.Store'),
        log = fetch('V2.Log'),
        util = fetch('V2.Util'),
        modules = { { rule = fetch(key), data = cfg } },
    }
    runtime.config = runtime.util.copy(runtime.config)
    assert(runtime.config.effects == false and runtime.config.receipt == false, 'unsafe config')
    runtime.config.enabled = true
    return runtime, runtime.store.start(runtime, 0), cfg
end

function settlement.observe(read, cfg)
    local target, key, sample
    local result = read(cfg.x, cfg.y, false, function(ref, id, data)
        target, key, sample = ref, id, data
    end)
    return target, key, sample, result
end

-- Properties that neither an ownership request nor a Y offset should change.
function settlement.same_work(before, after)
    return after
        and before.x == after.x
        and before.tag == after.tag
        and before.angle == after.angle
        and before.flags == after.flags
        and before.companies == after.companies
end

-- Wrap before stock captures its timer callback. Consume the one opportunity
-- before any host call; never replace stock scoring, even on observer failure.
function settlement.once(stock, show, failure)
    local pending, spent
    local function arm(attempt)
        if not spent and not pending then
            pending = attempt
        end
    end
    local function complete(...)
        local attempt = pending
        pending, spent = nil, true
        if attempt then
            local ok, status = pcall(attempt)
            pcall(show, ok and status or failure)
        end
        return stock(...)
    end
    return complete, arm
end

return settlement
