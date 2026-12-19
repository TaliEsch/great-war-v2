-- TEST only. Stock still awards the points, scores and closes the battle.
local list = 'designerTextListBox'
local function show(text)
    -- Fixed statuses and bounded numbers only. No engine error strings or format tokens.
    pcall(PGServer.Console_Log, 'V2 X 3380 13220 ' .. text)
    local row = Phase01_ObjectiveObjects.Bonus_01.Obj
    if row == list .. 'row1' then
        Misc.ListBoxText_Set_Text(list, row, text, false)
    end
end

local function setup()
    local cfg = require('V2.Mechanics.salvageData')
    ---@type V2Runtime
    local runtime = {
        config = require('V2.Config'),
        core = require('V2.Core'),
        hooks = require('V2.Hooks'),
        store = require('V2.Store'),
        log = require('V2.Log'),
        util = require('V2.Util'),
        modules = { { rule = require('V2.Mechanics.salvage'), data = cfg } },
    }
    runtime.config = runtime.util.copy(runtime.config)
    assert(runtime.config.effects == false and runtime.config.receipt == false, 'unsafe config')
    runtime.config.enabled = true
    return runtime, runtime.store.start(runtime, 0), cfg
end

local function observe(read, cfg)
    local target, key, sample
    local result = read(cfg.x, cfg.y, false, function(ref, id, data)
        target, key, sample = ref, id, data
    end)
    return target, key, sample, result
end

local function unchanged(before, after)
    return after
        and after.owner == 'F1'
        and before.tag == after.tag
        and before.x == after.x
        and before.y == after.y
        and before.angle == after.angle
        and before.flags == after.flags
        and before.companies == after.companies
end

local function take(read, a, b, runtime, root, cfg)
    local ref, key, event, result = observe(read, cfg)
    if not ref then
        return 'Site unclear: ' .. result
    end
    event.kind, event.round = 'salvage_sweep', 0
    -- Stock uses 7 for an accepted AI surrender; other overrides are not a handover.
    event.accepted = MapData.Override_Victory == true and MapData.Override_Victory_Value == 7
    event.control, event.lost = a.CPoints.CPointsOwned, b.CPoints.CPointsOwned
    runtime.core.dispatch(runtime, root, event)
    local slot = root.slots.salvage
    ---@type V2SalvageState
    local state = slot.data
    if slot.disabled or state.take ~= true then
        return 'Not taken: ' .. event.owner .. ' ' .. event.flags .. ' ' .. event.companies
    end
    -- No return receipt. Re-read from a fresh set, never retry a write.
    PGServer.Set_Owner_Player(ref, a.PlayerRef)
    local again, id, fresh = observe(read, cfg)
    if again == ref and id == key and unchanged(event, fresh) then
        return 'X Basic F2>F1 ' .. event.flags .. ' @' .. event.degree
    end
    return 'Transfer unconfirmed'
end

return function(offer, read)
    local stock = MainObjectiveTimerComplete
    if type(stock) ~= 'function' then
        return
    end
    local ready, runtime, root, cfg = pcall(setup)
    local pending
    function MainObjectiveTimerComplete(...)
        local attempt = pending
        pending = nil
        if attempt then
            local ok, status = pcall(attempt)
            pcall(show, ok and status or 'Transfer unknown')
        end
        return stock(...)
    end
    return function(a, b, sides)
        pending = function()
            if not ready then
                return 'Rule unavailable'
            end
            local home, away = sides()
            if home == a and away == b and a.CPoints.CPointsMax == 6 and b.CPoints.CPointsMax == 6 then
                return take(read, a, b, runtime, root, cfg)
            end
            return 'Wrong front'
        end
        offer(a, b, sides)
    end
end
