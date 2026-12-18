-- V2_TEST: observe one formation, never a screen coordinate, a target or the nearest survivor.
-- Arguments supplied by the single-field seal. This file is never in a player build.
return function(instance, kind, east, north, radius)
    local setup, phase, timer = SetObjectiveText, GamePhaseStarted_Handler, CTrenchPauseTimer
    if type(setup) ~= 'function' or type(phase) ~= 'function' or type(timer) ~= 'function' then
        return
    end
    local player, company, id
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
    local function publish(text)
        Misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow1', text, false)
        Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
    end
    local function position(ref)
        assert(PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_Type_Name(ref) == kind, 'invalid company')
        assert(PGGame.Get_Object_Owner_Player(ref) == player, 'changed owner')
        local hp = PGGame.Get_Company_Health(ref)
        assert(hp and hp > 0 and hp < math.huge, 'invalid health')
        local x, y = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
        assert(x and y and math.abs(x) <= 20000 and math.abs(y) <= 20000, 'unknown position')
        return x, y
    end
    local function bind()
        for _, candidate in ipairs(Misc.SearchAllPlayerList(player, kind) or {}) do
            local x, y = position(candidate)
            if (x - east) ^ 2 + (y - north) ^ 2 <= radius ^ 2 then
                assert(not company, 'ambiguous start')
                company = candidate
            end
        end
        assert(company, 'empty start')
        -- SetupPGGlobals reserves 32767; Get_Object_By_ID expects a signed 32-bit integer.
        id = PGGame.Get_Object_ID(company)
        assert(id and id > 0 and id < 2 ^ 31 and id ~= 32767 and id == math.floor(id), 'invalid ID')
    end
    local function read()
        assert(ready() and MapData.SideAInfo.PlayerRef == player, 'wrong player')
        if not company then
            bind()
        end
        local x, y = position(company)
        assert(
            id and PGGame.Get_Object_ID(company) == id and PGGame.Get_Object_By_ID(id) == company,
            'lost company'
        )
        serial = serial + 1
        publish('R' .. serial .. ' #' .. id .. ' X' .. math.floor(x + 0.5) .. ' Y' .. math.floor(y + 0.5))
    end
    local function sample(...)
        if active and not stopped and not pcall(read) then
            stopped = true
            pcall(publish, 'Route lost')
        end
        return ...
    end
    local function mark()
        if ready() and not player then
            player = MapData.SideAInfo.PlayerRef
            publish('Route: one regular in B trench')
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
