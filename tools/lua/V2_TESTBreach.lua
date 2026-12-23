-- One disposable order. No timers, tickets or persisted consent.
local pivot = require('MapScripts.V2_TESTPivot')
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
local function field(t)
    assert(
        not PG.IsLoad and Get_Is_Campaign() == t.campaign and Get_Instance_Name():upper() == t.fieldName,
        'wrong field'
    )
    assert(
        t.stage == 'setup'
            or t.deploying and MapData.CurrentModeStringCheck == (t.campaign and 'CAMPAIGN' or 'SKIRMISH'),
        'outside deployment'
    )
end
local function check(t, label)
    field(t)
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
local function turn(t)
    t.stage = 'turning'
    show('X turning / HOLD INPUT')
    pivot.replace(t)
    t.stage, t.wait = 'paid', 0
    show('X paid 1 / HOLD INPUT / ' .. t.funds)
end
local function authorize(t)
    local function survey()
        assert(not t.stopped and t.stage == 'card' and t.funds >= 1, 'no quote')
        return pivot.census(t, 'quote')
    end
    local function commit(read, angle, price)
        assert(read == survey and price == 1 and angle == pivot.north, 'different quote')
        local ok, why = pcall(turn, t)
        if not ok then
            stop(t, why)
        end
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
-- The Building iterator can end at a deleted joint. Until +10, rely on
-- direct IDs. Retry only a short inventory, never an order or a verifier.
local function settle(t)
    t.wait = t.wait + 1
    pivot.watch(t)
    if t.wait < 10 then
        return
    end
    local complete = pivot.census(t, 'paid settled')
    if complete and t.campaign then
        complete = t.confirm()
    end
    if not complete then
        log('short census +' .. t.wait)
        if t.wait < 30 then
            return
        end
        assert(not t.campaign, 'short census at tick 30')
        t.review = true
    end
    log('settlement +' .. t.wait)
    t.stage, t.trace, t.wait = 'ready', nil, nil
    show((t.review and 'X check line / paid 1 / ' or 'X north / paid 1 / ') .. t.funds)
end
local function tick(t)
    if t.stage == 'battle' then
        t.clock = t.clock + 1
    elseif t.stage == 'pristine' and t.deploying and t.hud then
        pivot.census(t, 'pristine')
        pivot.damage(t)
        t.stage, t.wait = 'baseline', 0
        show('X measuring / HOLD INPUT')
    elseif t.stage == 'card' then
        pivot.census(t, 'watch')
    elseif t.stage == 'paid' then
        settle(t)
    elseif t.stage == 'baseline' then
        t.wait = t.wait + 1
        pivot.census(t, t.wait == 10 and 'baseline settled' or 'watch')
        if t.wait == 10 then
            t.wait = nil
            t.offer()
        end
    end
end
local function onPhase(t, data)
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
    local function prepared(...)
        t.hud = true
        return ...
    end
    function SetObjectiveText(...)
        return prepared(setup(...))
    end
    local function elapsed(...)
        if t.stopped and t.trace and not t.busy then
            t.wait = (t.wait or 0) + 1
            if t.wait >= 10 then
                local trace = t.trace
                t.trace = nil
                pcall(trace, t)
            end
        else
            run(t, tick, t)
        end
        return ...
    end
    function CTrenchPauseTimer(...)
        return elapsed(timer(...))
    end
    function GamePhaseStarted_Handler(data, ...)
        run(t, onPhase, t, data)
        return start(data, ...)
    end
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        if t.stopped or t.busy or t.stage ~= 'card' then
            stop(t, 'unexpected event')
            return signal(data, ...)
        end
        t.busy = true
        local ok, err = pcall(signal, data, ...)
        t.busy = false
        if not ok then
            stop(t, err)
        end
    end
end
-- The receiver has already checked the complete settlement. Keep its labels
-- through the one edit. A dead connector can truncate a same-tick Building
-- collection, so read all retained works directly in the payment callback.
local function campaign(t, frame, keys, baseline, ask, plan, scan, describe)
    local rule, util = frame.runtime.modules[1].rule, frame.runtime.util
    t.runtime, t.bare, t.caps, t.used = frame.runtime, {}, {}, {}
    t.inherited, t.ask, t.plan, t.inner = keys, ask, plan, {}
    for id, row in pairs(baseline) do
        t.used[id] = true
        if not row:find(' TRENCH_CONNECTOR_', 1, true) then
            t.bare[id] = row
        end
    end
    for id in pairs(keys) do
        t.used[id] = true
    end
    local verify, initial, before
    t.order = function()
        before = scan('order')
        verify('order', before, t.sites[2].id)
    end
    t.direct = function(old, direct)
        local current = t.sites[2].id
        keys[current], keys[old] = assert(keys[old], 'missing X receipt'), nil
        -- The two shared sockets can be absent until the next census.
        local function pending(id, tag, x, y, angle, side, flags)
            return describe(id, tag, x, y, angle, side, flags, id == current or id == t.west or id == t.east)
        end
        local rows = direct(keys, pending, before)
        for key, row in pairs(rows) do
            if row:match('^%d+|%w+|F2|') then
                assert(before[key] == row, 'enemy changed during order')
            end
            log('joints pending ' .. key .. ' ' .. row)
        end
        verify('paid', rows, current)
        t.debited = function()
            local after = direct(keys, pending, before)
            for key, row in pairs(rows) do
                assert(after[key] == row, 'debit changed works')
            end
            log('all works unchanged at debit')
        end
    end
    t.confirm = function()
        local rows = scan('turned')
        for key, row in pairs(before) do
            if not rows[key] and row:match('^%d+|%w+|F1|') then
                log('short Line ' .. key)
                return false
            end
        end
        verify('settled', rows, t.sites[2].id)
        return true
    end
    return function(phase)
        assert(not t.stopped, 'cancelled')
        local amount = require('MapScripts.V2_TESTBeach').balances(frame.again, frame.visit)
        local funds = assert(tonumber(amount:match('^%d+')))
        local french, a = player(MapData.SideAInfo, true, 'Faction1')
        local german, b = player(MapData.SideBInfo, false, 'Faction2')
        assert(a == t.a and b == t.b and french .. '/' .. german == amount, 'different accounts')
        log(phase .. ' supply=currency ' .. amount)
        local rows = scan(phase)
        if phase == 'settled' then
            assert(t.stage == 'setup' and t.deploying and t.hud and t.funds == funds, 'not ready')
            initial = funds
            t.sites, verify = rule.detachment(rows, frame.cfg, util)
            for _, site in ipairs(t.sites) do
                site.u, site.v = site.x, site.rawY
            end
            t.west, t.east, t.y = t.sites[1].id, t.sites[3].id, t.sites[2].v
            verify('offer', rows, t.sites[2].id)
            t.offer()
            return
        end
        assert(t.stage == 'battle' and t.rifle and t.funds == initial - 1, 'turn incomplete')
        assert(funds == initial + 371 or phase == 'begin' and funds == initial - 4, 'wrong bill')
        verify(phase, rows, t.sites[2].id)
        log(phase .. ' complete X=' .. t.sites[2].id)
    end
end

return function(instance, inherited)
    local t = {
        fieldName = instance:upper(),
        campaign = inherited == true,
        stage = 'setup',
        log = log,
        show = show,
        read = require('MapScripts.V2_TESTWork'),
    }
    -- Disposable skirmish observations go to the evaluator. Never wrap a
    -- mutation, consent, X identity/occupancy or wallet check in this policy.
    t.observe = function(f, ...)
        if t.campaign then
            return f(t, ...)
        end
        local ok, why = pcall(f, t, ...)
        if not ok then
            t.review = true
            log('review ' .. tostring(why):sub(-76):gsub('[^%w _.:-]', '?'))
        end
    end
    t.check = function(label)
        return check(t, label)
    end
    t.offer = authorize(t)
    local function prepare()
        assert(t.stage == 'setup' and MapData.UsePLayerTenchData == false, 'unexpected setup')
        t.check('start')
        assert(t.funds >= 1, 'no supply')
        t.begin = require('MapScripts.V2_TESTVolley')(t)
        if t.campaign then
            assert(t.order, 'missing receiver')
            return
        end
        require('MapScripts.V2_TESTLanding')(t.read, function(_, _, ask, grid)
            pivot.prepare(t, ask, grid)
        end)
        t.stage = 'pristine'
    end
    if t.campaign then
        return function(...)
            return campaign(t, ...)
        end, function()
            install(t, prepare)
        end
    end
    install(t, prepare)
end
