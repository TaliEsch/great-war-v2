-- Isolated TEST only. Shift one centre before the engine saves the front.
-- No edits during construction or live play. Never move the caps by hand.
local settlement = require('MapScripts.V2_TESTSettlement')
local function show(text)
    settlement.show(PGServer, Phase01_ObjectiveObjects, Misc, 'V2 offset ', text)
end

-- Both ends must still be single-ended. Reject even non-firing buildings
-- within one adjacent trench centre of either site or the gap between them.
local anchors = {
    FIRING_TRENCH_BASIC_03 = 0,
    TRENCH_CONNECTOR_01_02 = -960,
    TRENCH_CONNECTOR_01_05 = 960,
}
local function footprint(read, cfg, vacant)
    local seen, count = {}, 0
    local function inspect(id, name, x, y)
        local dx, dy = x - cfg.x, y - cfg.y
        if math.abs(dx) <= 1922 and dy >= cfg.delta - 1100 and dy <= 1100 then
            local offset = anchors[name]
            assert(not vacant and offset and not seen[offset], 'occupied')
            assert(math.abs(dx - offset) <= 1 and math.abs(dy) <= 1, 'adjacent')
            seen[offset], count = id, count + 1
        end
    end
    local result = read(cfg.y - 1, cfg.y + 1, true, inspect)
    if result:sub(1, 1) ~= '?' and count == (vacant and 0 or 3) then
        return vacant or seen[0]
    end
end

local function expired()
    local left = Phase01_ObjectiveObjects.MainObjective.main_timer_count
    return MapData.Override_Victory == true
        and MapData.Override_Victory_Value == 3
        and type(left) == 'number'
        and left >= 0
        and left <= 2
end

local function moved(before, after, y)
    return after
        and before.x == after.x
        and math.abs(after.y - y) <= 1
        and before.tag == after.tag
        and before.angle == after.angle
        and before.owner == after.owner
        and before.flags == after.flags
        and before.companies == after.companies
end

local function shift(read, id, a, b, runtime, root, cfg)
    local ref, key, event, result = settlement.observe(read, cfg)
    if not ref or key ~= id then
        return 'No match: ' .. result
    end
    event.kind, event.round = 'offset_hold', 0
    event.expired = expired()
    event.home, event.away = a.CPoints.CPointsOwned, b.CPoints.CPointsOwned
    event.isolated = footprint(read, cfg, false) == key
    runtime.core.dispatch(runtime, root, event)
    local slot = root.slots.offset
    ---@type V2OffsetState
    local state = slot.data
    if slot.disabled or state.delta ~= cfg.delta then
        return 'Stayed: ' .. result
    end
    local y = event.y + state.delta
    PGServer.Set_Object_Y(ref, y)
    local again, new_id, sample, row = settlement.observe(read, { x = cfg.x, y = y })
    if again == ref and new_id == id and moved(event, sample, y) then
        return 'Shifted: ' .. row
    end
    return 'Shift unconfirmed'
end

return function(read)
    local stock, setup = MainObjectiveTimerComplete, SetObjectiveText
    if type(stock) ~= 'function' or type(setup) ~= 'function' then
        return
    end
    local ready, runtime, root, cfg = pcall(settlement.start, require, 'offset')
    local arm, pending, clear
    -- Stock creates the actual list rows on a delayed setup tick. Only then
    -- sample the untouched world; never re-arm on a subsequent HUD redraw.
    local function initial(...)
        if pending then
            pending = nil
            local ok, empty = pcall(footprint, read, cfg, true)
            clear = ok and empty
            pcall(show, clear and 'Clear: leave Basic empty' or 'Site unavailable')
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
            if not clear then
                return
            end
            local id = footprint(read, cfg, false)
            arm(function()
                local home, away = sides()
                if
                    id
                    and home == a
                    and away == b
                    and a.CPoints.CPointsMax == 6
                    and b.CPoints.CPointsMax == 6
                then
                    return shift(read, id, a, b, runtime, root, cfg)
                end
                return 'No isolated Basic'
            end)
            show(id and 'Basic: hold to expiry' or 'No isolated Basic')
        end
    end
end
