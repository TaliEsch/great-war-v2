-- C4 and held-field controls. The engine healed P108k between fill and deployment. Spend the first
-- objective callback even if it arrives out of order. Never schedule our own timer.
return function(check, begin, network, failed)
    local phase, tick = GamePhaseStarted_Handler, CTrenchPauseTimer
    if type(phase) ~= 'function' or type(tick) ~= 'function' then
        return function() end
    end
    local active, closed, used, elapsed = false, false, false, nil
    local events, armed, battle, later = false, network == 'setup', nil, nil
    local function entered(start, ...)
        if start and armed then
            armed = false
            if not network or check('begin') then
                battle = 0
            end
        end
        if start and begin then
            pcall(begin)
        end
        return ...
    end
    function GamePhaseStarted_Handler(...)
        battle, later = nil, nil
        local data = ...
        local name = type(data) == 'table' and data.PhaseName
        local start = (active or events) and name == 'GAME_PHASE_TACTICAL_BATTLE'
        events = active and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS'
        local pre = name == 'GAME_PHASE_TACTICAL_PRE_BATTLE'
        if active or not (pre or name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT') then
            closed = true
        end
        active = not closed and pre
        return entered(start, phase(...))
    end
    local function completed(...)
        if battle then
            battle = battle + 1
            if battle == 60 then
                battle = nil
                local ok, next_step = check('battle')
                later = ok and next_step or nil
            end
        elseif later then
            local callback = later
            later = nil
            local ok, again = pcall(callback)
            if ok then
                later = again
            elseif failed then
                failed('clock failed', again)
            end
        elseif active and elapsed then
            elapsed = elapsed + 1
            if elapsed == 0 then
                if not check('restore') then
                    elapsed = nil
                end
            elseif elapsed == 10 then
                elapsed = nil
                armed = check('settled') and network
            end
        end
        return ...
    end
    function CTrenchPauseTimer(...)
        return completed(tick(...))
    end
    return function()
        if used then
            return
        end
        used = true
        if active then
            if begin then
                -- P118 could not census the first field on setup. Like P120,
                -- read it after ten stock ticks, before any player input.
                elapsed = -10
            elseif network then
                -- First complete census outside Fill; defer the independent
                -- ready census and damage request until one stock tick later.
                if check('pristine') then
                    elapsed = -1
                end
            elseif check('restore') then
                elapsed = 0
            end
        end
    end
end
