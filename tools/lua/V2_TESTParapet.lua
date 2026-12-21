-- A single order during deployment. Both the option and its matching Continue must come
-- from this event. Keep the quote out of the campaign save and never rearm on a load.
local function log(msg)
    assert(V2Engine.Log('INFO', 'C5 ' .. msg) == true, 'missing order record')
end

local function question(survey, commit)
    local rt, root, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'parapet')
    local function send(kind, name, button)
        local amount, player = survey()
        local funds = PGGame.Get_Player_Currency(player)
        log(kind .. ' supply=' .. amount .. ' currency=' .. tostring(funds))
        assert(funds == amount, 'different balances')
        rt.core.dispatch(rt, root, {
            kind = kind,
            round = 0,
            object_type = name,
            button = button,
            funds = funds,
            unchanged = true,
        })
        local slot = root.slots.parapet
        assert(not slot.disabled and slot.data.phase ~= 'closed', 'invalid order')
        log(slot.data.phase)
        return slot.data.phase
    end
    assert(send('offer', cfg.card) == 'quoted', 'no quote')
    return cfg.card,
        function(data)
            assert(type(data) == 'table' and data.StrategicEvent == cfg.card, 'wrong card')
            local phase = send('answer', data.StrategicEvent, data.ScriptString)
            if phase == 'ordered' then
                commit(cfg.north, cfg.price)
            end
            return phase == 'turn' or phase == 'keep'
        end
end

return function(commit)
    local phase, signal = GamePhaseStarted_Handler, ServerTacticalStrategicScriptEvent_Handler
    local deploying, expired, answer = false, false, nil
    local function close()
        expired, answer = true, nil
    end
    function GamePhaseStarted_Handler(data, ...)
        if deploying or type(data) ~= 'table' or data.PhaseName ~= 'GAME_PHASE_TACTICAL_PRE_BATTLE' then
            close()
        else
            deploying = true
        end
        return phase(data, ...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        local current = answer
        if current then
            -- Consume before calling the game. A nested callback cannot approve its own bill.
            answer = nil
            local ok, more = pcall(current, data)
            if ok and more and not expired then
                answer = current
            else
                close()
                if not ok then
                    pcall(log, 'order refused')
                end
            end
        end
        return signal(data, ...)
    end
    local function offer(survey)
        local card, handle = question(survey, function(angle, price)
            assert(not expired, 'phase changed')
            close()
            commit(survey, angle, price)
        end)
        assert(not expired, 'late offer')
        answer = handle
        Misc.StartTacticalStrategicGameEvent(card)
    end
    local attempted = false
    return function(survey)
        if attempted or not deploying or expired then
            return
        end
        attempted = true
        if not pcall(offer, survey) then
            close()
            pcall(log, 'offer refused')
        end
    end
end
