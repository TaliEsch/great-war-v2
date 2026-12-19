-- Isolated TEST only. Shift one centre before the engine saves the front.
-- No edits during construction or live play. Never move the caps by hand.
local settlement = require('MapScripts.V2_TESTSettlement')
local function show(text)
    settlement.show(PGServer, Phase01_ObjectiveObjects, Misc, 'V2 offset ', text)
end

-- Both ends must still be single-ended. A stock end lies one unbuilt diagonal
-- beyond the target west tip (P71b C:52562–63). Require that separate cap
-- at its own socket throughout, never a join or a free-form exclusion.
local anchors = {
    FIRING_TRENCH_BASIC_03 = 0,
    TRENCH_CONNECTOR_01_02 = -960,
    TRENCH_CONNECTOR_01_05 = 960,
}
local function footprint(read, cfg, neighbour)
    local seen, count, cap = {}, 0, nil
    local function inspect(id, name, x, y)
        local dx, dy = x - cfg.x, y - cfg.y
        if math.abs(dx + 1440) <= 1 and math.abs(dy - cfg.delta + 800) <= 1 then
            assert(not cap and name == 'TRENCH_CONNECTOR_01_05', 'joined')
            cap = id
        elseif math.abs(dx) <= 1922 and dy >= cfg.delta - 1100 and dy <= 1100 then
            local offset = anchors[name]
            assert(neighbour and offset and not seen[offset], 'occupied')
            assert(math.abs(dx - offset) <= 1 and math.abs(dy) <= 1, 'adjacent')
            seen[offset], count = id, count + 1
        end
    end
    local result = read(cfg.y - 1, cfg.y + 1, true, inspect)
    if result:sub(1, 1) == '?' or not cap then
        return
    end
    if not neighbour and count == 0 then
        return cap
    elseif neighbour == cap and count == 3 then
        return seen[0]
    end
end

-- Stock starts human attacks at override 3 (timeout draw); allow two one-second HUD ticks of lag.
local function expired()
    local left = Phase01_ObjectiveObjects.MainObjective.main_timer_count
    return MapData.Override_Victory == true
        and MapData.Override_Victory_Value == 3
        and type(left) == 'number'
        and left >= 0
        and left <= 2
end

local function moved(before, after, y)
    return settlement.same_work(before, after) and before.owner == after.owner and math.abs(after.y - y) <= 1
end

-- The engine may index positions separately from object coordinates. Distinguish
-- an unchanged ID in a fresh census from an empty destination radius.
local function locate(read, id, cfg)
    local position
    local result = read(cfg.y - 1, cfg.y + 1, true, function(key, name, x, y)
        if id == key and name == 'FIRING_TRENCH_BASIC_03' and math.abs(x - cfg.x) <= 1 then
            position = y
        end
    end)
    if result:sub(1, 1) == '?' or not position then
        return 'ID unknown'
    elseif math.abs(position - cfg.y) <= 1 then
        return 'ID at source'
    elseif math.abs(position - cfg.y - cfg.delta) <= 1 then
        return 'ID at target'
    end
    return 'ID elsewhere'
end

local function shift(read, id, a, b, runtime, root, cfg, cap, sweep)
    local ref, key, event, result = settlement.observe(read, cfg)
    if not ref or key ~= id then
        return 'No match: ' .. result
    end
    event.kind, event.round = sweep and 'offset_sweep' or 'offset_hold', 0
    if sweep then
        -- Stock marks an accepted AI surrender with override 7. Count awarded points separately.
        event.accepted = MapData.Override_Victory == true and MapData.Override_Victory_Value == 7
    else
        event.expired = expired()
    end
    event.home, event.away = a.CPoints.CPointsOwned, b.CPoints.CPointsOwned
    event.isolated = footprint(read, cfg, cap) == key
    runtime.core.dispatch(runtime, root, event)
    local slot = root.slots.offset
    ---@type V2OffsetState
    local state = slot.data
    if slot.disabled or state.delta ~= cfg.delta then
        return 'Stayed: ' .. result
    end
    local y = event.y + state.delta
    PGServer.Set_Object_Y(ref, y)
    local position = locate(read, id, cfg)
    local again, new_id, sample, row = settlement.observe(read, { x = cfg.x, y = y })
    if position == 'ID at target' and again == ref and new_id == id and moved(event, sample, y) then
        return 'Now ' .. row
    end
    return position .. ': unconfirmed'
end

return function(read, offer)
    local stock, setup = MainObjectiveTimerComplete, SetObjectiveText
    if type(stock) ~= 'function' or type(setup) ~= 'function' then
        return
    end
    local ready, runtime, root, cfg = pcall(settlement.start, require, 'offset')
    local arm, pending, cap
    -- Stock creates the actual list rows on a delayed setup tick. Only then
    -- sample the untouched world; never re-arm on a subsequent HUD redraw.
    local function initial(...)
        if pending then
            pending = nil
            local ok, neighbour = pcall(footprint, read, cfg)
            cap = ok and neighbour
            pcall(show, cap and 'Clear: leave Basic empty' or 'Site unavailable')
        end
        return ...
    end
    function SetObjectiveText(...)
        return initial(setup(...))
    end
    MainObjectiveTimerComplete, arm = settlement.once(stock, show, 'Shift unknown')
    return function(phase, sides)
        local a, b = sides()
        if not ready or not a or not b then
            return
        end
        if phase == 'open' then
            pending = true
        elseif phase == 'begin' then
            pending = nil
            if not cap then
                return
            end
            local id = footprint(read, cfg, cap)
            arm(function()
                local home, away = sides()
                if
                    id
                    and home == a
                    and away == b
                    and a.CPoints.CPointsMax == 6
                    and b.CPoints.CPointsMax == 6
                then
                    return shift(read, id, a, b, runtime, root, cfg, cap, offer ~= nil)
                end
                return 'No isolated Basic'
            end)
            local task = offer and 'Basic: await surrender' or 'Basic: hold to expiry'
            show(id and task or 'No isolated Basic')
            if id and offer then
                offer(a, b, sides)
            end
        end
    end
end
