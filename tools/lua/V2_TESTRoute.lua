-- V2_TEST only. Observe the original marcher, or two new companies on a field with declared entrances.
-- A new ID is eligible only on its first post-Begin sighting. Require the
-- same living reference both in its arrival strip and on the field beyond it.
-- SetupPGGlobals reserves 32767. Lookups use signed 32-bit integers.
local function identity(ref)
    local id = PGGame.Get_Object_ID(ref)
    assert(id and id > 0 and id < 2 ^ 31 and id ~= 32767 and id == math.floor(id), 'invalid ID')
    return id
end
local function position(ref, player, kind)
    assert(PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_Type_Name(ref) == kind, 'invalid company')
    assert(PGGame.Get_Object_Owner_Player(ref) == player, 'changed owner')
    local hp = PGGame.Get_Company_Health(ref)
    assert(hp and hp > 0 and hp < math.huge, 'invalid health')
    local x, y = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
    assert(x and y and math.abs(x) <= 20000 and math.abs(y) <= 20000, 'unknown position')
    return x, y, hp
end
local function same(ref, id)
    return PGGame.Is_Object_Valid(ref)
        and PGGame.Get_Object_ID(ref) == id
        and PGGame.Get_Object_By_ID(id) == ref
end
local function departure(edges, x, y)
    for _, e in ipairs(edges) do
        local distance = (x - e[1]) * e[3] + (y - e[2]) * e[4]
        if (x - e[1]) ^ 2 + (y - e[2]) ^ 2 <= 960 ^ 2 and distance >= -e[6] and distance < e[5] then
            return e
        end
    end
end
local function label(prefix, tick, id, x, y)
    return prefix .. tick .. ' #' .. id .. ' ' .. math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
end
-- Exact stock company types, not squads, artillery pieces or target records.
local german_types = {
    COMPANY_INFANTRY_PIONEER = 'Pio',
    COMPANY_INFANTRY_JAEGER_ELITE = 'Jgr',
    COMPANY_INFANTRY_BAVARIAN = 'Bav',
    COMPANY_INFANTRY_GERMAN = 'Reg',
    COMPANY_INFANTRY_GERMAN_ELITE = 'Elt',
    COMPANY_INFANTRY_GERMAN_CONSCRIPT = 'Con',
    COMPANY_INFANTRY_GERMAN_STORMTROOPER = 'Stm',
    COMPANY_INFANTRY_GERMAN_GRENADIER = 'Grn',
    COMPANY_TANK_GERMAN_M1 = 'M1',
    COMPANY_TANK_GERMAN_M4 = 'M4',
    COMPANY_TANK_GERMAN_M4_F = 'M4F',
    COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V = 'A7V',
    COMPANY_TANK_GERMAN_FLAKPANZERA7V = 'Flk',
    COMPANY_TANK_GERMAN_LIGHT_MG = 'LMG',
    COMPANY_TANK_GERMAN_LIGHT_C = 'LC',
}
-- Only names, also delayed. Leave each up for a normal sampling interval.
local function diagnostic()
    local known, queue = {}, {}
    return function(kind, tick)
        if kind then
            if not known[kind] then
                known[kind] = true
                queue[#queue + 1] = { ready = tick + 30, kind = kind, remaining = 20 }
            end
        elseif queue[1] and tick >= queue[1].ready then
            local item = queue[1]
            item.remaining = item.remaining - 1
            if item.remaining == 0 then
                table.remove(queue, 1)
            end
            return 'G unknown ' .. item.kind
        end
    end
end
local function census(player, kinds, edges, visit)
    local human, unknown = not visit, diagnostic()
    local seen, leaving = {}, {}
    local locked, origin, crossed, deadline, lost
    local attempts = 0
    local function enroll(ref, tick, id, kind)
        assert(same(ref, id), 'stale ID')
        local x, y = position(ref, player, kind)
        local edge = departure(edges, x, y)
        if edge then
            leaving[id] = { ref = ref, kind = kind, edge = edge, x = x, y = y, tick = tick }
        elseif human then
            error('outside edge')
        end
    end
    local function record(ref, tick)
        local id = identity(ref)
        if seen[id] then
            return
        end
        -- Never adopt a deployed company or an ID missed while tracking another.
        seen[id] = true
        if tick == 1 or locked then
            return
        end
        local kind = assert(PGGame.Get_Object_Type_Name(ref), 'no type')
        if human then
            assert(kinds[kind] and attempts < 3, 'unexpected order')
            attempts = attempts + 1
            locked = id
            enroll(ref, tick, id, kind)
        elseif not kinds[kind] then
            unknown(kind, tick)
        elseif not crossed then
            pcall(enroll, ref, tick, id, kind)
        end
    end
    local function scan(tick)
        if visit then
            visit(player, function(ref)
                record(ref, tick)
            end)
        else
            for kind in pairs(kinds) do
                for _, ref in ipairs(Misc.SearchAllPlayerList(player, kind) or {}) do
                    record(ref, tick)
                end
            end
        end
    end
    local function follow(id, track, tick)
        local ref = track.ref
        if
            human
            and (not PGGame.Is_Object_Valid(ref) or (same(ref, id) and PGGame.Get_Company_Health(ref) == 0))
        then
            -- Crossing the strip is not arrival in the ordered trench. Only
            -- the operator can see that. Preserve loss until a new paid ID.
            lost = id
            locked, origin, crossed, deadline = nil, nil, nil, nil
            leaving[id] = nil
            return 'B lost #' .. id
        end
        assert(same(ref, id), 'lost')
        local x, y, hp = position(ref, player, track.kind)
        local e = track.edge
        local shift = (x - track.x) * e[3] + (y - track.y) * e[4]
        local distance = (x - e[1]) * e[3] + (y - e[2]) * e[4]
        local side = human and 'B' or 'G' .. kinds[track.kind] .. ' '
        if not crossed and shift >= 800 and distance >= e[5] + 80 then
            origin = label(side, track.tick, id, track.x, track.y)
            crossed = label(side, tick, id, x, y)
            deadline = tick + 30
        end
        if human then
            return label('B', tick, id, x, y) .. ' ' .. math.ceil(hp)
        end
    end
    local function observe(tick)
        for id, track in pairs(leaving) do
            local ok, current = pcall(follow, id, track, tick)
            if human then
                assert(ok, 'identity lost')
                if lost == id then
                    return current
                end
                if not crossed and tick % 6 < 2 then
                    return label('From B', track.tick, id, track.x, track.y)
                end
                if crossed and tick % 12 < 2 then
                    return origin
                end
                return current
            end
            if not ok then
                leaving[id] = nil
            end
            if crossed then
                break
            end
        end
    end
    return function(tick)
        scan(tick)
        if not crossed or human then
            local report = observe(tick)
            if report then
                return report
            end
        end
        if human then
            return lost and 'B lost #' .. lost or 'B' .. tick .. ' no new regular'
        end
        -- No live enemy tracking: report only a completed crossing, delayed.
        if deadline and tick >= deadline then
            return tick % 8 < 4 and origin or crossed
        end
        return unknown(nil, tick) or 'G no confirmed crossing yet'
    end
end
return function(instance, kind, east, north, radius, exits, visitor, companies)
    local setup, phase, timer = SetObjectiveText, GamePhaseStarted_Handler, CTrenchPauseTimer
    if type(setup) ~= 'function' or type(phase) ~= 'function' or type(timer) ~= 'function' then
        return
    end
    local player, company, id, opponent, british, german
    local active, stopped, serial = false, false, 0
    local function ready()
        local side = MapData.SideAInfo
        return not PG.IsLoad
            and Get_Is_Campaign() == false
            and Get_Instance_Name() == instance
            and MapData.CurrentModeStringCheck == 'SKIRMISH'
            and side.FactionRef == 'Faction1'
            and side.PlayerRef
            and Is_Player_Human(side.PlayerRef) == true
            and Phase01_ObjectiveObjects.Bonus_01.Obj == 'designerTextListBoxrow1'
    end
    local function publish(text, second)
        Misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow1', text, false)
        if second then
            Misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow2', second, false)
        end
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
    end
    local function bind()
        for _, candidate in ipairs(Misc.SearchAllPlayerList(player, kind) or {}) do
            local x, y = position(candidate, player, kind)
            if (x - east) ^ 2 + (y - north) ^ 2 <= radius ^ 2 then
                assert(not company, 'ambiguous start')
                company = candidate
            end
        end
        assert(company, 'empty start')
        id = identity(company)
    end
    local function read()
        assert(ready() and MapData.SideAInfo.PlayerRef == player, 'wrong player')
        serial = serial + 1
        if exits then
            assert(british and german and visitor() == opponent, 'wrong opponent')
            local a, b = british(serial), german(serial)
            publish(a, b)
            return
        end
        if not company then
            bind()
        end
        local x, y = position(company, player, kind)
        assert(id and same(company, id), 'lost company')
        publish('R' .. serial .. ' #' .. id .. ' X' .. math.floor(x + 0.5) .. ' Y' .. math.floor(y + 0.5))
    end
    local function sample(...)
        if active and not stopped and not pcall(read) then
            stopped = true
            pcall(publish, 'Route lost', exits and 'No further readings')
        end
        return ...
    end
    local function mark()
        if ready() and not player then
            local side = MapData.SideAInfo.PlayerRef
            if exits then
                local other = visitor()
                assert(other and Is_Player_Human(other) == false, 'opponent')
                local first = census(side, { [kind] = true }, exits[1])
                local second = census(other, german_types, exits[2], assert(companies, 'no visitor'))
                publish('B: one order after Begin', 'G: delayed edge report')
                opponent, british, german = other, first, second
            else
                publish('Route: one regular in B trench')
            end
            player = side
        end
    end
    local function prepared(...)
        if not active then
            pcall(mark)
        end
        return ...
    end
    local function started(event, ...)
        if type(event) == 'table' and event.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE' then
            if player and not active then
                active = true
                return sample(...)
            end
            stopped = true
        elseif active then
            stopped = true
        end
        return ...
    end
    function SetObjectiveText(...)
        return prepared(setup(...))
    end
    function GamePhaseStarted_Handler(...)
        local event = ...
        return started(event, phase(...))
    end
    function CTrenchPauseTimer(...)
        return sample(timer(...))
    end
end
