-- TEST only. Stock still awards the points, scores and closes the battle.
local settlement = require('MapScripts.V2_TESTSettlement')
local function show(text)
    settlement.show(PGServer, Phase01_ObjectiveObjects, Misc, 'V2 X 3380 13220 ', text)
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
    local ref, key, event, result = settlement.observe(read, cfg)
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
    local again, id, fresh = settlement.observe(read, cfg)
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
    local ready, runtime, root, cfg = pcall(settlement.start, require, 'salvage')
    local arm
    MainObjectiveTimerComplete, arm = settlement.once(stock, show, 'Transfer unknown')
    return function(a, b, sides)
        arm(function()
            if not ready then
                return 'Rule unavailable'
            end
            local home, away = sides()
            if home == a and away == b and a.CPoints.CPointsMax == 6 and b.CPoints.CPointsMax == 6 then
                return take(read, a, b, runtime, root, cfg)
            end
            return 'Wrong front'
        end)
        offer(a, b, sides)
    end
end
