-- Closed standalone host: no package paths, engine, file IO, debug or registration outside this VM.
local args = { ... }
local bind = assert(loadstring(args[1], '@bind.lua'))()
local source = {}
local first = #args - 14
for i = 2, first - 1, 2 do
    source[args[i]] = args[i + 1]
end
local delivery = source.delivery and assert(loadstring(source.delivery, '@delivery.lua'))(args[1], source)
local unit = 'COMPANY_INFANTRY_BRITISH'
local function noop() end
local function shallow(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end
    return out
end
local function run(mode)
    local ai = { team = 1, faction = 'Faction1', human = false }
    local human = { team = 0, faction = 'Faction2', human = true }
    local byName, roles, sets, lookups, signals, timers = {}, {}, {}, {}, {}, {}
    local function build_roles()
        for i = first, #args, 3 do
            local id, name = #roles + 1, args[i]
            local owner = (id == 1 or id == 3) and ai or human
            local kind = id <= 2 and ('STRUCTURE_FACTION' .. id .. '_HQ_00_SPAWN_OBJECT') or name:sub(1, -5)
            local obj = {
                id = id,
                name = name,
                kind = kind,
                owner = owner,
                capture = owner.team,
                px = tonumber(args[i + 1]),
                py = tonumber(args[i + 2]),
            }
            byName[name], roles[id] = obj, obj
        end
    end
    build_roles()
    local own, enemy = roles[1], roles[2]
    local game, server, clock, allocation, events, trench = {}, {}, {}, {}, {}, {}
    local phase, recorded, scan, requested, notified, nearest, nilSignal
    local function blank()
        return {}
    end
    game.Create_ObjectSet = blank
    function game.Get_Players(set)
        sets[set] = mode == 'extra' and { ai, human, {} } or { ai, human }
    end
    function game.ObjectSet_Values(set)
        local n = 0
        return function()
            n = n + 1
            return sets[set][n]
        end
    end
    function game.Collect_Objects_By_Type(set, kind)
        local list = {}
        for _, o in ipairs(roles) do
            if o.kind == kind then
                table.insert(list, o)
            end
        end
        sets[set] = list
    end
    function game.Collect_Objects_In_Range_Of_Point(set, x, y, r)
        assert(r == 999999, 'unexpected scan radius')
        sets[set], scan = {}, { x, y }
    end
    function game.Get_Instance_Name()
        return mode == 'foreign' and 'OTHER' or 'V2_BELLICOURT_PROBE'
    end
    function game.Get_Is_Campaign()
        return false
    end
    function game.Get_Player_Faction(p)
        return p.faction
    end
    function game.Get_Player_Team_ID(p)
        return p.team
    end
    function game.Is_Player_Human(p)
        return p.human
    end
    function game.Is_Object_Valid(o)
        return o ~= nil and not o.invalid
    end
    function game.Get_Object_By_Name(name)
        lookups[#lookups + 1] = name
        return byName[name]
    end
    function game.Get_Object_ID(o)
        return o.id
    end
    function game.Get_Object_Type_Name(o)
        return o.kind
    end
    function game.Get_Object_Name(o)
        return o.name
    end
    function game.Get_Object_X(o)
        return o.px
    end
    function game.Get_Object_Y(o)
        return o.py
    end
    function game.Get_Object_Owner_Player(o)
        return o.owner
    end
    function game.Get_Capture_Point_Owning_Team(o)
        return o.capture
    end
    function game.Is_Object_In_State()
        return false
    end
    function game.Get_Player_Currency()
        return 2000
    end
    function game.Get_Player_Max_Population()
        return 10
    end
    function game.Get_Player_Population()
        return mode == 'full' and 10 or 0
    end
    function game.Get_Object_Attribute_Value(p, k)
        if p == ai and (k == 'InfantryCompanyBritishCount' or k == 'InfantryCompanyCount') then
            return mode == 'empty' and 0 or 3
        end
        if p == human and (k == 'InfantryCompanyGermanCount' or k == 'InfantryCompanyCount') then
            return 3
        end
        return 0
    end
    function game.Register_Global_Signal(k, fn)
        if k == 'GamePhaseStarted' then
            assert(not phase, 'duplicate phase handler')
            phase = fn
        else
            assert(
                k == 'ObjectEnteredTerrainRegion' or k == 'ObjectExitedTerrainRegion',
                'unknown terrain signal'
            )
        end
    end
    function game.Register_Object_Signal(o, k)
        assert(k == 'ObjectCaptureEvent', 'unknown claim signal')
        if not o then
            nilSignal = true
            return
        end
        signals[o] = (signals[o] or 0) + 1
    end
    function game.Get_Nearest_Passable_Point(p, kind, x, y)
        assert(p == ai and kind == 'GroundNormal' and x == own.px and y == own.py, 'wrong location request')
        nearest = true
        return mode ~= 'impassable', x + 20, y - 20
    end
    server.Get_Current_Defender_Strategic_Region = noop
    server.Server_Register_Bark_Finished_Event = noop
    function server.Create_Reinforcement(p, kind, x, y, extra, fail)
        assert(
            not requested and nearest and p == ai and kind == unit and not extra,
            'unexpected reinforcement request'
        )
        assert(x == -8600 and y == -400, 'wrong reinforcement position')
        requested = true
        if mode == 'cost' then
            fail[0] = 'DIRECT_PLACE_FAILED_INSUFFICIENT_CURRENCY'
            return
        end
        if mode == 'impassable' then
            fail[0] = 'DIRECT_PLACE_FAILED_NOT_PASSABLE'
            return
        end
        return { kind = unit }
    end
    clock.Create_Timer = blank
    function clock.Start_Timer(_, recurring, delay, fn, param)
        assert(not recurring, 'recurring manager timer')
        timers[#timers + 1] = {
            delay = delay,
            fire = function()
                fn(param)
            end,
        }
    end
    local function fire(delay)
        local item = table.remove(timers, 1)
        assert(item.delay == delay and #timers == 0, 'timer order')
        item.fire()
    end
    allocation.Init, trench.Init, events.Init = noop, noop, noop
    function allocation.GetAllocatedItem(_, weights)
        assert(weights[unit], 'missing allocation weight')
        return unit
    end
    function events.SendSignal(_, name, data)
        assert(name == 'REINFORCEMENTS_CALLED' and #data.Targets == 1, 'reinforcement signal')
        notified = true
    end
    function trench.AddAllTrenches(_, hq)
        recorded = hq
    end
    local libs = {
        ['Libs.PGGame'] = game,
        ['Libs.PGClient'] = {},
        ['Libs.PGServer'] = server,
        ['Libs.Timers'] = clock,
        ['Utils.PGUtils'] = { Deep_Copy = shallow },
        ['AI.EventManager'] = events,
        ['AI.AbilityManager'] = { Init = noop },
        ['Design.TrenchManager'] = trench,
        ['Design.AIAllocation'] = allocation,
        ['Design.CompanyBehaviors'] = {},
        ['Design.Targeting'] = {},
        ['Design.AnnouncementManager'] = {},
        ['Libs.Client.ClientGUIUtils'] = {},
        ['Libs.Client.ClientDialogBox'] = {},
    }
    local env = {
        pairs = pairs,
        ipairs = ipairs,
        next = next,
        type = type,
        tostring = tostring,
        tonumber = tonumber,
        print = noop,
        PG_Print = noop,
        table = table,
        string = string,
        math = math,
        PG_Get_Type = function()
            return 'CObjectRef'
        end,
        GetTime = function()
            return 13
        end,
        PGAI = {
            Get_Local_Player = function()
                return ai
            end,
            Initialize_This_Player = noop,
            AI_Bind_Trigger = noop,
        },
    }
    local function load(name, scope)
        return setfenv(assert(loadstring(assert(source[name], name), '@' .. name)), scope or env)()
    end
    local loaded = { ['AI.AICommon'] = true, ['pglua.AI.Trench_Equivalents'] = true }
    local proposal
    function env.require(name)
        if not loaded[name] then
            if name == 'test.proposal' then
                -- Test-only data-module boundary. No edits to the default module/table.
                env.AIData = assert(proposal, 'proposal unavailable')
            elseif name == 'test.return_only' then
                return proposal
            else
                loaded[name] = load('lua/' .. name:gsub('%.', '/') .. '.lua') or true
            end
        end
        return loaded[name]
    end
    function env.PG_Require(name)
        if not libs[name] then
            libs[name] = load('pglua/' .. name:gsub('%.', '/') .. '.lua')
        end
        return assert(libs[name], 'missing host library')
    end
    if delivery then
        return delivery(mode, env, libs, load, fire, roles, lookups, signals, function()
            assert(phase and not requested and #timers == 0, 'startup not idle')
            return nilSignal
        end)
    end
    env.PG_Import = env.PG_Require
    load('lua/AI/TGWAI.lua')
    env.InitializeAI(1)
    assert(not env.AIData, 'premature AI data')
    fire(0)
    local stock = env.AIData
    assert(
        stock.AttackTargets.HQTrench == own.name and stock.Allocations.PreBattle.SpawnTarget == enemy.name,
        'wrong default HQ pair'
    )
    local other = { require = env.require, EventLibrary = env.EventLibrary }
    load('lua/AI/data/ATTACK_ALLIES.lua', other)
    local ctx = { stage = 'after_default_before_initialize', fresh = true, ai = ai, human = human, game = game }
    local bad = {
        early = function()
            ctx.stage = 'before_default'
        end,
        reload = function()
            ctx.fresh = false
        end,
        layout = function()
            ctx.layout = {}
        end,
        foreign = noop,
        extra = noop,
        swapped = function()
            ai.team = 0
        end,
        duplicate = function()
            roles[6] = shallow(own)
        end,
        missing = function()
            roles[5] = nil
        end,
        stale = function()
            byName[enemy.name] = { id = 100 }
        end,
        invalid = function()
            own.invalid = true
        end,
        wrong_side = function()
            roles[3].owner = human
        end,
        capture = function()
            roles[4].capture = 1
        end,
        moved = function()
            own.px = enemy.px
        end,
        alias = function()
            roles[4].id = 3
        end,
        active = function()
            stock.DisableDefense = false
        end,
    }
    if bad[mode] then
        bad[mode]()
        local ok, why = pcall(bind, ctx, stock, other.AIData)
        assert(
            not ok and why:find('bind.lua', 1, true) and not requested and not phase,
            'bad proposal accepted'
        )
        return
    end
    proposal = bind(ctx, stock, other.AIData)
    local function check_proposal()
        assert(
            proposal ~= stock
                and not next(proposal.Events)
                and proposal.DisableAttack
                and proposal.DisableDefense
                and proposal.DisableOffense
                and proposal.Allocations.PhaseResources.PREBATTLE == 5,
            'default budget or flags changed'
        )
        assert(
            #proposal.AttackTargets.Targets == 3 and proposal.AttackTargets.HQTrench == enemy.name,
            'proposal target shape'
        )
        for i = 1, 3 do
            assert(proposal.AttackTargets.Targets[i] == roles[i + 2].name, 'proposal target order')
        end
    end
    check_proposal()
    local function install()
        if mode == 'omitted' then
            proposal.AttackTargets.Targets[3] = nil
        end
        if mode == 'return_only' then
            env.LoadGameplayData('test.return_only')
        elseif mode ~= 'baseline' and mode ~= 'late' then
            env.LoadGameplayData('test.proposal')
        end
        if mode == 'lost_after_check' then
            roles[5].invalid = true
        end
        lookups = {}
        fire(5)
    end
    install()
    local d, o = env.DefenseManager, env.OffenseManager
    local gd = d.GameplayData
    local function check_ready()
        assert(
            gd == o.GameplayData
                and gd == env.PreBattleManager.GameplayData
                and phase
                and not requested
                and #timers == 0,
            'managers not idle'
        )
    end
    check_ready()
    local function check_default()
        assert(
            gd == stock
                and gd.MyHQTrench == enemy
                and gd.AttackTargets.HQTrench == own
                and d.SpawnTarget == enemy,
            'default roles'
        )
        assert(
            nilSignal
                and scan[1] == enemy.px
                and #lookups == 9
                and not gd.Allocations.PreBattle.DefensiveUnits[unit],
            'default lookup results'
        )
        if mode == 'late' then
            assert(not pcall(bind, ctx, stock, other.AIData), 'late rebind accepted')
            env.LoadGameplayData('test.proposal')
            assert(
                d.GameplayData == stock and env.AIData == proposal and not proposal.Managers,
                'late load changed managers'
            )
        end
    end
    if mode == 'baseline' or mode == 'return_only' or mode == 'late' then
        check_default()
        return
    end
    if mode == 'lost_after_check' or mode == 'omitted' then
        assert(not signals[roles[5]] and #gd.EnemyControlPoints == 2, 'missing target retained')
        return
    end
    local function check_headquarters()
        assert(
            gd == proposal and not stock.Managers and #stock.AttackTargets.Targets == 6,
            'unexpected stock mutation'
        )
        assert(
            gd.MyHQTrench == own
                and gd.AttackTargets.HQTrench == enemy
                and o.RallyObject == own
                and d.SpawnTarget == own,
            'proposal HQ mismatch'
        )
        assert(
            scan[1] == own.px and scan[2] == own.py and not nilSignal and #lookups == 6,
            'scan origin or lookups'
        )
        assert(
            lookups[1] == own.name and lookups[5] == enemy.name and lookups[6] == own.name,
            'unexpected HQ lookup order'
        )
    end
    check_headquarters()
    local function check_targets()
        local seen = {}
        for _, obj in pairs(gd.AttackTargets.Targets) do
            assert(not seen[obj], 'duplicate attack target')
            seen[obj] = true
        end
        assert(
            #gd.AttackTargets.Targets == 5 and #gd.MyControlPoints == 2 and #gd.EnemyControlPoints == 3,
            'control point counts'
        )
        for i, obj in ipairs(roles) do
            assert(seen[obj] and signals[obj] == (i <= 2 and 2 or 1), 'target membership or registrations')
        end
        assert(gd.MyControlPoints[1] == roles[3] and gd.MyControlPoints[2] == own, 'own points out of order')
    end
    check_targets()
    if mode == 'setup' then
        phase({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
        assert(recorded == own and not requested, 'unexpected battle start')
        return
    end
    local function check_endpoint()
        -- Separate endpoint probe, NOT part of bind or the default disabled decision path.
        local available = gd.AvailableReinforcements
        local result = d:SpawnDefenders(1)
        local function no_capacity()
            assert(
                not nearest and not requested and not notified and (not result or #result == 0),
                'spawn attempted with no capacity'
            )
        end
        if mode == 'full' or mode == 'empty' then
            no_capacity()
        elseif mode == 'impassable' or mode == 'cost' then
            assert(
                requested and not notified and available[unit] == 3 and #result == 0,
                'unexpected notification or debit'
            )
            if mode == 'cost' then
                assert(d.SpawnDefendersLockout, 'missing lockout')
            end
        else
            assert(
                mode == 'endpoint' and requested and notified and available[unit] == 2 and #result == 1,
                'spawn endpoint outcome'
            )
        end
    end
    check_endpoint()
end
for _, mode in
    ipairs(delivery and source.modes or {
        'baseline',
        'return_only',
        'late',
        'early',
        'reload',
        'layout',
        'foreign',
        'extra',
        'swapped',
        'duplicate',
        'missing',
        'stale',
        'invalid',
        'wrong_side',
        'capture',
        'moved',
        'alias',
        'active',
        'lost_after_check',
        'omitted',
        'setup',
        'full',
        'empty',
        'impassable',
        'cost',
        'endpoint',
    })
do
    local ok, why = xpcall(function()
        run(mode)
    end, debug.traceback)
    assert(ok, mode .. ': ' .. tostring(why))
end
return 'complete'
