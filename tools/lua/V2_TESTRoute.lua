-- TEST only. Observe the original marcher, or two new regulars on a field with declared entrances.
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
local function census(player, kind, edges, human)
    local seen, leaving = {}, {}
    local locked, origin, arrived, deadline, lost
    local attempts = 0
    local function recruit(ref, tick)
        local id = identity(ref)
        if seen[id] then
            return
        end
        seen[id] = true
        if tick == 1 then
            return
        end
        if human then
            assert(not locked and attempts < 3, 'extra order')
            attempts = attempts + 1
            locked = id
        end
        local x, y = position(ref, player, kind)
        local edge = departure(edges, x, y)
        if edge then
            leaving[id] = { ref = ref, edge = edge, x = x, y = y, tick = tick }
        elseif human then
            error('outside edge')
        end
    end
    local function follow(id, track, tick)
        local ref = track.ref
        if
            human and (
                not PGGame.Is_Object_Valid(ref) or (same(ref, id) and PGGame.Get_Company_Health(ref) == 0)
            )
        then
            -- Never join attempts. Show the old loss until a new ID is purchased.
            lost = id
            locked, origin, arrived, deadline = nil, nil, nil, nil
            leaving[id] = nil
            return 'B lost #' .. id
        end
        assert(same(ref, id), 'lost')
        local x, y, hp = position(ref, player, kind)
        local e = track.edge
        local shift = (x - track.x) * e[3] + (y - track.y) * e[4]
        local distance = (x - e[1]) * e[3] + (y - e[2]) * e[4]
        local side = human and 'B' or 'G'
        if not arrived and shift >= 800 and distance >= e[5] + 80 then
            origin = label(side, track.tick, id, track.x, track.y)
            arrived = label(side, tick, id, x, y)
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
                if not arrived and tick % 6 < 2 then
                    return label('From B', track.tick, id, track.x, track.y)
                end
                if arrived and tick % 12 < 2 then
                    return origin
                end
                return current
            end
            if not ok then
                leaving[id] = nil
            end
            if arrived then
                break
            end
        end
    end
    return function(tick)
        if not arrived or human then
            if not locked then
                for _, ref in ipairs(Misc.SearchAllPlayerList(player, kind) or {}) do
                    recruit(ref, tick)
                end
            end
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
            return tick % 8 < 4 and origin or arrived
        end
        return 'G no confirmed crossing yet'
    end
end
return function(instance, kind, east, north, radius, exits, visitor)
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
            player = MapData.SideAInfo.PlayerRef
            if exits then
                opponent = visitor()
                assert(opponent and Is_Player_Human(opponent) == false, 'opponent')
                british = census(player, kind, exits[1], true)
                german = census(opponent, 'COMPANY_INFANTRY_GERMAN', exits[2], false)
                publish('B: one order after Begin', 'G: delayed edge report')
            else
                publish('Route: one regular in B trench')
            end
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
