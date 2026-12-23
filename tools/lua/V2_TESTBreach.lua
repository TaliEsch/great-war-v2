-- One disposable skirmish. No timers, tickets or persisted consent.
local pivot = require('MapScripts.V2_TESTPivot')
local restored = 'V2_X_RESTORED'
local function log(text)
    assert(V2Engine.Log('INFO', 'Breach ' .. text) == true, 'missing receipt')
end
local function show(text)
    local group, row = 'designerTextListBox', Phase01_ObjectiveObjects.Bonus_02.Obj
    assert(row == group .. 'row2' and #text <= 38, 'HUD')
    Misc.ListBoxText_Set_Text(group, row, text, false)
    Misc.ListBoxText_Set_Hidden('designerTextGroup', false)
end
local function stop(t, err)
    if t.stopped then
        return
    end
    t.stopped, t.stage = true, 'stop'
    pcall(log, 'STOP ' .. tostring(err):sub(-76):gsub('[^%w _.:-]', '?'))
    pcall(show, 'X STOP / no more orders')
end
local function run(t, f, ...)
    if t.busy then
        stop(t, 'nested callback')
    elseif not t.stopped then
        t.busy = true
        local ok, err = pcall(f, ...)
        t.busy = false
        if not ok then
            stop(t, err)
        end
    end
end
local function player(side, human, faction)
    local ref = side.PlayerRef
    assert(ref and PGGame.Is_Object_Valid(ref) and Is_Player_Human(ref) == human, 'commander')
    assert(side.FactionRef == faction and PGGame.Get_Player_Faction(ref) == faction, 'faction')
    local n = PGGame.Get_Player_Supply(ref)
    assert(n and n >= 0 and n <= 999999 and n == math.floor(n), 'unknown funds')
    assert(PGGame.Get_Player_Currency(ref) == n, 'different balances')
    return n, ref
end
local function check(t, label)
    assert(not PG.IsLoad and Get_Is_Campaign() == false and Get_Instance_Name() == t.fieldName, 'wrong field')
    assert(
        t.stage == 'setup' or t.deploying and MapData.CurrentModeStringCheck == 'SKIRMISH',
        'outside deployment'
    )
    local funds, a = player(MapData.SideAInfo, true, 'Faction1')
    local enemy, b = player(MapData.SideBInfo, false, 'Faction2')
    if not t.a then
        t.a, t.b, t.funds, t.enemy = a, b, funds, enemy
        t.seat = PGGame.Get_Object_ID(a)
        assert(t.seat and t.seat > 0 and t.seat ~= 32767 and t.seat ~= PGGame.Get_Object_ID(b), 'bad seat')
    end
    if not t.locked and t.stage ~= 'setup' then
        t.enemy = enemy
    end
    log(label .. ' supply=currency ' .. funds .. '/' .. enemy)
    assert(t.a == a and t.b == b and t.funds == funds and t.enemy == enemy, 'changed account')
    assert(not t.stopped, 'cancelled')
    return funds, a
end
local function authorize(t)
    local function survey()
        assert(not t.stopped and t.stage == 'card' and t.funds >= 1, 'no quote')
        return pivot.census(t, 'quote')
    end
    local function commit(read, angle, price)
        assert(read == survey and price == 1 and angle == pivot.north, 'different quote')
        show('X rehearsal / HOLD INPUT')
        local ok, why = pcall(pivot.replace, t, false)
        if not ok then
            return stop(t, why)
        end
        t.stage, t.wait = 'rehearsal', 0
    end
    local function status(tag)
        log(tag)
        if tag == 'kept' then
            t.stage = 'closed'
            show('X kept / paid 0')
        elseif tag == 'order refused' or tag == 'offer refused' then
            stop(t, tag)
        else
            show('X ' .. tag .. ' / ' .. t.funds)
        end
    end
    local prompt = require('MapScripts.V2_TESTParapet')(commit, status)
    return function()
        t.stage = 'card'
        prompt(survey)
    end
end
local function receipt(t)
    t.stage = 'receipt'
    show('X restored / paid 0 / ' .. t.funds)
    Misc.StartTacticalStrategicGameEvent(restored)
end
local function acknowledge(t, data)
    assert(t.stage == 'receipt' and data.StrategicEvent == restored, 'wrong receipt')
    local answer = data.ScriptString
    if not t.checked and answer == 'V2_X_CHECK' then
        pivot.census(t, 'checked')
        t.checked = true
        return
    end
    assert(t.checked and answer == 'V2_X_CHECK_CONFIRM', 'receipt cancelled')
    t.stage = 'turning'
    show('X turning / HOLD INPUT')
    pivot.replace(t, true)
    t.stage, t.wait = 'paid', 0
    show('X paid 1 / HOLD INPUT / ' .. t.funds)
end
local function tick(t)
    if t.stage == 'battle' then
        t.clock = t.clock + 1
    elseif t.stage == 'pristine' and t.deploying and t.hud then
        pivot.census(t, 'pristine')
        pivot.damage(t)
        t.stage, t.wait = 'baseline', 0
        show('X measuring / HOLD INPUT')
    elseif t.stage == 'card' or t.stage == 'receipt' then
        pivot.census(t, 'watch')
    elseif t.wait then
        t.wait = t.wait + 1
        pivot.census(t, t.wait == 10 and t.stage .. ' settled' or 'watch')
        if t.wait == 10 then
            t.wait = nil
            if t.stage == 'baseline' then
                t.offer()
            elseif t.stage == 'rehearsal' then
                receipt(t)
            else
                assert(t.stage == 'paid', 'unexpected wait')
                t.stage, t.trace = 'ready', nil
                show('X north / paid 1 / ' .. t.funds)
            end
        end
    end
end
local function phase(t, data)
    local name = data.PhaseName
    if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_INIT' and not t.deploying and not t.init then
        t.init = true
    elseif name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not t.deploying then
        t.deploying = true
    elseif t.stage == 'ready' and name == 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' then
        t.stage = 'events'
    elseif (t.stage == 'ready' or t.stage == 'events') and name == 'GAME_PHASE_TACTICAL_BATTLE' then
        t.stage = 'battle'
        t.begin(t)
    else
        error('phase changed')
    end
end
local function install(t, prepare)
    local fill, setup, timer = FillTrenchDataByInstance, SetObjectiveText, CTrenchPauseTimer
    local start, signal = GamePhaseStarted_Handler, ServerTacticalStrategicScriptEvent_Handler
    function FillTrenchDataByInstance()
        fill()
        run(t, prepare)
    end
    function SetObjectiveText(...)
        setup(...)
        t.hud = true
    end
    function CTrenchPauseTimer(...)
        timer(...)
        if t.stopped and t.trace and not t.busy then
            local trace = t.trace
            t.trace = nil
            pcall(trace, t)
        else
            run(t, tick, t)
        end
    end
    function GamePhaseStarted_Handler(data, ...)
        run(t, phase, t, data)
        return start(data, ...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        if t.stopped or t.busy or (t.stage ~= 'card' and t.stage ~= 'receipt') then
            stop(t, 'unexpected event')
            return signal(data, ...)
        end
        t.busy = true
        if t.stage == 'receipt' then
            local accepted, why = pcall(acknowledge, t, data)
            if not accepted then
                stop(t, why)
            end
        end
        local ok, err = pcall(signal, data, ...)
        t.busy = false
        if not ok then
            stop(t, err)
        end
    end
end
return function(instance)
    local t = {
        fieldName = instance,
        stage = 'setup',
        log = log,
        show = show,
        read = require('MapScripts.V2_TESTWork'),
    }
    t.check = function(label)
        return check(t, label)
    end
    t.offer = authorize(t)
    install(t, function()
        assert(t.stage == 'setup' and MapData.UsePLayerTenchData == false, 'unexpected setup')
        t.check('start')
        assert(t.funds >= 1, 'no supply')
        t.begin = require('MapScripts.V2_TESTVolley')(t)
        require('MapScripts.V2_TESTLanding')(t.read, function(_, _, ask, grid)
            pivot.prepare(t, ask, grid)
        end)
        t.stage = 'pristine'
    end)
end
