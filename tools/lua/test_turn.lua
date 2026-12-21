-- Exercise the handlers that the stock field registers, not a vote sent to the rule directly.
return function(confirm, host, source)
    local load, sandbox, restricted = host(source)
    local card, pre = 'V2_TURN_AT_X', 'GAME_PHASE_TACTICAL_PRE_BATTLE'
    local function respond(env, offer, survey, fault, pay, count)
        local event = { PhaseName = pre }
        local a, b, c = env.GamePhaseStarted_Handler(event, nil, 3)
        confirm(a == event and b == nil and c == 3)
        if fault == 'duplicate phase' then
            env.GamePhaseStarted_Handler(event)
        end
        offer(survey)
        offer(survey)
        local function answer(action, other)
            local vote = { StrategicEvent = other or card, ScriptString = action }
            local i, j, k = env.ServerTacticalStrategicScriptEvent_Handler(vote, nil, 8)
            confirm(i == vote and j == nil and k == 8)
        end
        local action = pay and 'V2_X_TURN' or 'V2_X_KEEP'
        answer(action, fault == 'other' and 'OTHER' or nil)
        confirm(count() == 0)
        if fault == 'expire' then
            env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
        end
        answer(fault == 'mismatch' and 'UNKNOWN' or action .. '_CONFIRM')
        answer('V2_X_TURN_CONFIRM')
        offer(survey)
    end
    local function exercise(fault, pay)
        local env = restricted and restricted:new():get_sandbox_env() or sandbox()
        local calls, prompts, read, phases, signals = 0, 0, 0, 0, 0
        local player = {}
        env.require = function(key)
            if key == 'MapScripts.V2_TESTSettlement' then
                return load('tools/lua/V2_TESTSettlement.lua', env)
            end
            confirm(key:match('^V2%.[%a%.]+$'))
            return load('mod/Data/luaversions/current/lua/' .. key:gsub('%.', '/') .. '.lua', env)
        end
        env.V2Engine = {
            Log = function()
                return true
            end,
        }
        env.Misc = {
            StartTacticalStrategicGameEvent = function(name)
                confirm(name == card)
                prompts = prompts + 1
                if fault == 'prompt' then
                    error('declined')
                end
            end,
        }
        env.PGGame = {
            Get_Player_Currency = function(ref)
                confirm(ref == player)
                return fault == 'reserve' and 375 or 1125
            end,
        }
        env.GamePhaseStarted_Handler = function(...)
            phases = phases + 1
            return ...
        end
        env.ServerTacticalStrategicScriptEvent_Handler = function(...)
            signals = signals + 1
            return ...
        end
        local function survey()
            read = read + 1
            if read == 3 and fault == 'occupied' then
                error('occupied')
            end
            if read == 3 and fault == 'phase' then
                env.GamePhaseStarted_Handler({ PhaseName = 'LIVE' })
            end
            return 1125, player
        end
        local installed = load('tools/lua/V2_TESTParapet.lua', env)
        local offer = installed(function(check, angle, price)
            calls = calls + 1
            confirm(check == survey and price == 1 and angle == 90.022003173828125)
        end)
        respond(env, offer, survey, fault, pay, function()
            return calls
        end)
        confirm(prompts == ((fault == 'reserve' or fault == 'duplicate phase') and 0 or 1), fault)
        confirm(signals == 3 and phases >= 1 and calls == (pay and fault == 'normal' and 1 or 0), fault)
    end
    for _, fault in ipairs({
        'normal',
        'phase',
        'duplicate phase',
        'expire',
        'occupied',
        'other',
        'reserve',
        'mismatch',
        'prompt',
    }) do
        exercise(fault, true)
        exercise(fault, false)
    end
end
