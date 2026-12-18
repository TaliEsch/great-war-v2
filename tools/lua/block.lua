-- One reinforcement, two human companies. Exercise real Store/Core, not pathfinding.
local hostFixture, check, fixture = dofile('tools/lua/harness.lua')
local rule, cfg, rt, lib, readLib, sandbox = fixture.mechanic('block', arg[1])
check(not rt.config.enabled and not rt.config.effects)
rt.config.enabled, rt.modules = true, { { rule = rule, data = cfg } }
local function pos(x, y)
    return { x = x, y = y }
end
local function forward(x, y, progress)
    return { x = x, y = y, prior = pos(x, y - progress) }
end
local function sample()
    return {
        kind = 'block_allocate',
        round = 0,
        company = 73,
        reserve = pos(0, 4800),
        guarded = true,
        hq = pos(0, 12000),
        lanes = { [51] = pos(0, 0), [52] = pos(11500, 11000) },
        covered = { [51] = false, [52] = false },
        contacts = { [32] = forward(0, -3150, 750), [33] = forward(0, -3300, 700) },
        vacancies = { [88] = pos(0, 3000), [86] = pos(0, 4100), [91] = pos(0, 4100) },
    }
end
local count = 0
local function trial(event, reason, root)
    root = root or rt.store.start(rt, 0, nil, false)
    rt.core.dispatch(rt, root, event)
    local slot = root.slots.block
    check(not slot.disabled and not next(root.active) and slot.data.reason == reason, reason)
    check((slot.data.trench ~= nil) == (reason == 'block'))
    count = count + 1
    return slot.data, root
end
local function failures()
    local e = sample()
    e.guarded = false
    local _, root = trial(e, 'guard')
    e = sample()
    e.lanes[53] = pos(-6000, 0)
    trial(e, 'guard')
    e.lanes[53] = nil
    e.lanes[52] = nil
    trial(e, 'guard')
    e.lanes[52] = pos(0, 0)
    trial(e, 'guard')
    e = sample()
    e.lanes[52] = pos(2500, 0)
    e.contacts[32].prior = pos(1550, -3900)
    trial(e, 'quiet')
    e = sample()
    e.contacts[32].prior = nil
    trial(e, 'quiet', root)
    e.contacts[32].prior = pos(0, -3150)
    trial(e, 'quiet')
    e.contacts[32].prior = pos(0, -2800)
    trial(e, 'quiet')
    e.contacts[32] = nil
    trial(e, 'quiet')
    e.contacts = {}
    trial(e, 'quiet')
    e = sample()
    e.contacts[41] = pos(9500, 8000)
    trial(e, 'divided')
    e.contacts[41] = pos(0, 10500)
    trial(e, 'breach')
    e = sample()
    e.covered[51] = true
    trial(e, 'covered')
    e.covered[51] = nil
    trial(e, 'covered')
    e = sample()
    e.vacancies = { [84] = pos(2201, 4100), [81] = pos(0, 6100), [80] = pos(0, -500) }
    trial(e, 'race')
    e = sample()
    e.reserve = pos(0, 12000)
    trial(e, 'race')
    e = sample()
    e.contacts[34] = pos(0, 4500)
    trial(e, 'race')
    e = sample()
    e.lanes[52] = pos(2000, 0)
    e.contacts[34] = pos(1000, 0)
    trial(e, 'divided')
    return root
end
local before = failures()
local result, battle = trial(sample(), 'block', before)
check(result.company == 73 and result.point == 51 and result.trench == 86 and result.margin == 25)
check(not rule.valid(result, cfg, 1, rt.util))
local extra = rt.util.copy(result)
extra.other = true
check(not rule.valid(extra, cfg, 0, rt.util))
local second = sample()
second.company = 85
second.vacancies[86] = nil
check(trial(second, 'block', battle).company == 73)
check(trial(second, 'block').trench == 91)
-- Rotate the entire situation by 90 degrees and swap which point is threatened.
local rotated = sample()
local function rotate(t)
    if t.x then
        t.x, t.y = -t.y, t.x
    end
    for _, v in pairs(t) do
        if type(v) == 'table' then
            rotate(v)
        end
    end
end
rotate(rotated)
rotated.lanes[51], rotated.lanes[52] = rotated.lanes[52], rotated.lanes[51]
local mirror = trial(rotated, 'block')
check(mirror.point == 52 and mirror.trench == 86 and mirror.margin == result.margin)
-- Malformed readings must never reach the adapter as a recommendation.
local invalid = { 32767, 0, -1, 0.5, math.huge, 51, 86 }
for _, bad in ipairs(invalid) do
    local event, root = sample(), rt.store.start(rt, 0, nil, false)
    event.company = bad
    rt.core.dispatch(rt, root, event)
    check(root.slots.block.disabled and not next(root.slots.block.data))
end
print('block: allocation decisions, invalid IDs', count, #invalid)

-- The stock timer supplies the same company, not the same list, five seconds later.
local adapter = lib('Reserve')
local function setup(active)
    local f = { calls = {}, reports = {}, order = {}, event = sample() }
    local manager, row = {}, { gameReference = {}, id = 73 }
    local bought, ticket = { row.gameReference }, { id = 73 }
    f.manager, f.list, f.bought = manager, { row }, bought
    function manager:SpawnDefenders(...)
        check(self == manager)
        f.calls[#f.calls + 1] = { action = 'spawn', n = select('#', ...), args = { ... } }
        if f.badSpawn then
            error('stock spawn')
        end
        return bought, nil, 'paid', nil
    end
    function manager:AllocateTrenches(...)
        check(self == manager)
        local list, targets = ...
        f.calls[#f.calls + 1] = { action = 'allocate', n = select('#', ...), args = { ... } }
        if f.badAllocate then
            error('stock allocation')
        end
        if targets then
            list[1].destination = table.remove(targets, 1)
        end
        return nil, 'assigned', false
    end
    local probe = {}
    function probe.opening()
        return { gold = 100 }
    end
    function probe.paid(snapshot, company)
        check(snapshot.gold == 100 and company == row.gameReference)
        return ticket
    end
    function probe.sample(token, unit)
        check(token == ticket)
        if unit == row then
            return f.event
        end
    end
    function probe.target(token, unit, decision)
        check(token == ticket and unit == row and decision.trench == 86)
        return f.order
    end
    function probe.report(stage, token, decision, unit)
        f.reports[#f.reports + 1] = stage
        f.decision, f.token, f.unit = decision, token, unit
        f.actual = row.destination
    end
    f.probe = probe
    adapter.install(rt, manager, probe, active)
    return f
end
local function results(...)
    local first, secondValue, third = ...
    check(select('#', ...) == 4 and first and not secondValue and third == 'paid')
end
local function paid(f)
    results(f.manager:SpawnDefenders(1))
    check(f.calls[#f.calls].n == 1 and f.calls[#f.calls].args[1] == 1)
end
local function assign(f)
    local a, b, c = f.manager:AllocateTrenches(f.list, nil, nil)
    check(a == nil and b == 'assigned' and c == false)
    local last = f.calls[#f.calls]
    check(last.n == 3 and last.args[1] == f.list and last.args[3] == nil)
    return last.args[2]
end
local function arms(active)
    local f = setup(active)
    paid(f)
    check(f.reports[1] == 'paid')
    local target = assign(f)
    check((target ~= nil) == active and (not target or not next(target)))
    check(f.decision.trench == 86 and f.unit == f.list[1] and f.token.id == 73)
    check(f.reports[2] == (active and 'block' or 'shadow') and (f.actual == f.order) == active)
    paid(f)
    check(not assign(f) and #f.calls == 4 and #f.reports == 2)
end
arms(true)
arms(false)
local function refusals()
    local f = setup(true)
    f.event.guarded = false
    paid(f)
    check(not assign(f) and f.reports[2] == 'stock' and f.decision.reason == 'guard')
    f.event.guarded = true
    paid(f)
    check(assign(f) and f.reports[4] == 'block')
    f = setup(true)
    f.manager:SpawnDefenders(1, nil)
    check(not assign(f) and #f.reports == 0)
    paid(f)
    paid(f)
    check(not assign(f) and f.reports[2] == 'overlap')
    paid(f)
    f.manager:AllocateTrenches(f.list, nil, true)
    check(f.calls[#f.calls].args[3] == true and not assign(f))
    paid(f)
    f.manager:AllocateTrenches(f.list)
    check(f.calls[#f.calls].n == 1 and not assign(f))
    paid(f)
    f.manager:AllocateTrenches({ { id = 20 } }, nil, false)
    check(not assign(f))
    paid(f)
    f.manager:AllocateTrenches(f.list, {}, false)
    check(not assign(f) and f.reports[#f.reports] == 'mismatch')
end
refusals()
local function faults()
    for _, stage in ipairs({ 'opening', 'paid', 'sample', 'target', 'report' }) do
        local f = setup(true)
        f.probe[stage] = function()
            error(stage)
        end
        paid(f)
        check(not assign(f) and #f.calls == 2)
    end
    local f = setup(true)
    f.probe.target = function()
        f.manager:AllocateTrenches({})
        return f.order
    end
    paid(f)
    check(not assign(f) and #f.calls == 3 and f.reports[2] == 'interrupted')
    f = setup(true)
    f.badSpawn = true
    check(not pcall(paid, f) and #f.calls == 1)
    f = setup(true)
    f.badAllocate = true
    paid(f)
    check(not pcall(assign, f) and #f.calls == 2)
end
faults()
print('reserve: paid singleton, shadow, stock fallback, nested call and stock errors')

-- Native handles are deliberately distinct from their numeric IDs. Only the
-- engine is doubled on a private replay; public CI exercises the same reads.
local picket = lib('Picket')
local function constant(value)
    return function()
        return value
    end
end
local function scene()
    local e = sample()
    local refs = {}
    local function object(n, owner, kind, coords)
        local r = { n = n, owner = owner, kind = kind, coords = coords, states = {} }
        refs[n] = r
        return r
    end
    local ai, human = object(12), object(11)
    local hq = object(31, ai, 'TRENCH_HQ_TRIANGLE', e.hq)
    local one = object(51, ai, 'CP', e.lanes[51])
    local two = object(52, ai, 'CP', e.lanes[52])
    local a = object(32, human, 'COMPANY_INFANTRY_FRENCH', e.contacts[32].prior)
    local b = object(33, human, a.kind, e.contacts[33].prior)
    local unit = object(73, ai, 'COMPANY_INFANTRY_GERMAN', e.reserve)
    local post = object(86, ai, 'FIRING_TRENCH_BASIC_03', e.vacancies[86])
    local anchor = object(90, ai, 'FIRING_TRENCH_BASIC', pos(9500, 5300))
    post.states.CanGarrison, anchor.states.CanGarrison = true, true
    local f = {
        refs = refs,
        unit = unit,
        post = post,
        anchor = anchor,
        ai = ai,
        human = human,
        hq = hq,
        balance = 80,
        guards = 2,
        sight = true,
        reports = {},
    }
    function f.advance()
        a.coords, b.coords = e.contacts[32], e.contacts[33]
    end
    local api = {
        Get_Object_ID = function(ref)
            return ref.n
        end,
        Get_Object_By_ID = function(n)
            return refs[n]
        end,
        Is_Object_Valid = function(ref)
            return not not (ref and refs[ref.n] == ref)
        end,
        Get_Object_By_Name = function(name)
            if name == 'GERMAN_COMMAND_TRNCH' then
                return hq
            end
        end,
        Get_Object_Type_Name = function(ref)
            return ref.kind
        end,
        Get_Object_Owner_Player = function(ref)
            return ref.owner
        end,
        Get_Object_X = function(ref)
            return ref.coords.x
        end,
        Get_Object_Y = function(ref)
            return ref.coords.y
        end,
        Get_Player_Team_ID = function(ref)
            return ref == ai and 1 or 0
        end,
        Get_Player_Faction = function(ref)
            return ref == ai and 'Faction2' or 'Faction1'
        end,
        Is_Player_Human = function(ref)
            return ref == human
        end,
        Get_Capture_Point_Owning_Team = function(ref)
            return ref.team or 1
        end,
        Get_Is_Campaign = constant(true),
        Get_Is_Human_Attacker = constant(true),
        Get_Instance_Name = constant('FAR_20x25_MAP_02_000_ALLIED_1916'),
        Get_Player_Currency = function(player)
            check(player == ai)
            return f.balance
        end,
        Is_Object_In_State = function(ref, state)
            return ref.states[state] or false
        end,
        Get_Trench_Occupation = function(ref, player)
            return ref == hq and player == ai and f.guards or 0
        end,
        Get_Trench_Max_Occupation = constant(2),
        Get_Company_Max_Health = constant(100),
        Get_Company_Health = constant(100),
        Get_Company_Max_Morale = constant(100),
        Get_Company_Morale = constant(90),
    }
    local server = {
        Get_Current_Defender_Strategic_Region = constant(32),
        Get_Current_Front_Battle_Count = constant(0),
        Get_Current_Front_Age = constant(17),
        Can_See_Position = function()
            return f.sight
        end,
    }
    local misc =
        { IsViable = constant(true), IsCompanyInTrench = constant(false), IsCompanyInCombat = constant(false) }
    local data = {
        GameplayStarted = true,
        GamePhase = 'GAME_PHASE_TACTICAL_BATTLE',
        TutorialActive = false,
        IsNotHistorical = true,
        DefensiveStance = true,
        DefensiveStanceActive = true,
        AggressiveRallying = false,
        AIPlayer = ai,
        HumanPlayer = human,
        SpottedEnemyCompanies = { [a] = true, [b] = true },
        MyHQTrench = hq,
        MyControlPoints = { one, two, hq },
        TrenchMaximumGarrisonAmount = 2,
        ManualAttackCompanies = {},
        CompanyPreviousActions = {},
        ObjectsToTrack = { [unit.kind] = 'INFANTRY', [a.kind] = 'INFANTRY', COMPANY_ARTY = 'ARTILLERY' },
        AvailableReinforcements = { [unit.kind] = 4 },
        Assets = { DefensiveCompanies = { List = {} }, AttackForce = { List = {} }, RallyForce = { List = {} } },
        Managers = { OffenseManager = {} },
    }
    f.data = data
    f.host = {
        cfg = cfg,
        game = api,
        server = server,
        misc = misc,
        localPlayer = constant(ai),
        data = constant(data),
        fresh = constant(true),
    }
    function f.report(stage, token, decision)
        table.insert(f.reports, stage)
        f.token, f.decision = token, decision
    end
    function f.bind(d, trenches)
        data.Managers.DefenseManager, data.Managers.TrenchManager = d, trenches
        f.host.manager = d
        d.TrenchManager, d.Assets, d.GameplayData, d.Player = trenches, data.Assets, data, ai
        d.SpawnTarget, d.GamePhaseStarted = anchor, true
        trenches.Players, trenches.GameplayData, trenches.Signals = { ai, human }, data, {}
        return picket.reader(f.host, f.report)
    end
    return f
end
local function change(f)
    local ref = f.unit
    local stock = f.data.AvailableReinforcements
    stock[ref.kind] = stock[ref.kind] - 1
    f.balance = f.balance - 3
end
local function observed()
    local f = scene()
    local unit, ai, data = f.unit, f.ai, f.data
    local tm = { Trenches = {}, Companies = {} }
    tm.Trenches[f.post] =
        { Players = { [ai] = {}, [f.human] = {} }, TrenchInfo = { MaxOccupation = 2, IsDangerous = 0 } }
    local reader = f.bind({}, tm)
    local ticket = check(reader.opening())
    check(not reader.paid(ticket, unit))
    change(f)
    f.balance = 80
    check(not reader.paid(ticket, unit))
    f.balance = 77
    check(reader.paid(ticket, unit) == ticket and ticket.debit == 3)
    local order = {
        Player = ai,
        Company = unit,
        CompanyType = 'INFANTRY',
        Target = f.anchor,
        Trench = f.anchor,
        GameplayData = data,
        TrenchManager = tm,
    }
    local combat = {
        Company = unit,
        CompanyType = 'INFANTRY',
        DefensiveMode = true,
        GameplayData = data,
        TrenchManager = tm,
        OffenseManager = data.Managers.OffenseManager,
    }
    local handle = { Stage = 1, Units = unit, Behaviors = { order, combat }, State = 'STATE_SPAWN' }
    local function row()
        return { id = unit.n, gameReference = unit, behaviors = handle, GameplayData = data }
    end
    data.CompanyPreviousActions[unit] = {}
    data.Assets.DefensiveCompanies.List[1] = row()
    f.row, f.tm, f.reader, f.ticket = row(), tm, reader, ticket
    f.advance()
    return f
end
local function inspect(mutator, reason)
    local f = observed()
    mutator(f)
    local event = f.reader.sample(f.ticket, f.row)
    if not reason then
        check(not event)
        return
    end
    local decision = trial(check(event), reason)
    if reason == 'block' then
        check(f.reader.target(f.ticket, f.row, decision) == f.post)
        local post = f.tm.Trenches[f.post]
        f.tm.Trenches[f.post] = nil
        check(not f.reader.target(f.ticket, f.row, decision))
        f.tm.Trenches[f.post] = post
        f.tm.Companies[f.refs[32]] = f.post
        check(not f.reader.target(f.ticket, f.row, decision))
    end
end
inspect(function() end, 'block')
inspect(function(f)
    f.data.MyHQTrench = nil
    f.host.game.Get_Object_By_Name = function()
        return nil
    end
end)
inspect(function(f)
    f.row.behaviors = nil
    f.data.Assets.DefensiveCompanies.List[1].behaviors = nil
end)
inspect(function(f)
    f.post.coords = pos(0, cfg.cover)
    f.tm.Companies[f.refs[32]] = f.post
end, 'covered')
inspect(function(f)
    f.data.ManualAttackCompanies[{ gameReference = f.unit }] = { HoldGround = true }
end)
inspect(function(f)
    f.refs[f.anchor.n] = nil
end)
inspect(function(f)
    f.refs[f.unit.n] = nil
end)
local function changedBattlefield()
    local f = observed()
    local gun = { n = 99, owner = f.human, kind = 'COMPANY_ARTY', states = {}, coords = pos(0, 11000) }
    f.refs[99], f.data.SpottedEnemyCompanies[gun] = gun, true
    local event = check(f.reader.sample(f.ticket, f.row))
    check(not event.contacts[99])
    local decision = trial(event, 'block')
    f.tm.Companies[f.unit] = f.post
    f.refs[f.anchor.n], f.refs[f.post.n] = nil, nil
    f.reader.report('shadow', f.ticket, decision, f.row)
    check(f.reports[1] == 'shadow' and not f.ticket.actual and not f.ticket.reserved)
    local ticket = check(f.reader.opening())
    change(f)
    f.host.manager.SpawnTarget = nil
    check(not f.reader.paid(ticket, f.unit))
end
changedBattlefield()
inspect(function(f)
    f.guards = 1
end, 'guard')
inspect(function(f)
    f.refs[52].team = 0
end, 'guard')
inspect(function(f)
    f.refs[32].states.IsInBrush = true
end, 'quiet')
inspect(function(f)
    f.sight = false
end, 'quiet')
inspect(function(f)
    f.data.SpottedEnemyCompanies[f.refs[33]] = nil
end, 'quiet')
inspect(function(f)
    f.post.states.DangerTrench = true
end, 'race')
inspect(function(f)
    f.tm.Trenches[f.post].Players[f.human][1] = f.refs[32]
end, 'race')
inspect(function(f)
    f.tm.Companies[f.refs[32]] = f.post
end, 'race')
inspect(function(f)
    f.post.kind = 'TRENCH_RESERVE_BUNKER'
end, 'race')
inspect(function(f)
    f.host.fresh = constant(false)
end)
inspect(function(f)
    f.data.Managers.OffenseManager.FocusSpawnTarget = true
end)
inspect(function(f)
    f.data.Assets.AttackForce.List[1] = f.row
end)
inspect(function(f)
    f.row.behaviors.State = 'STATE_IDLE'
end)
inspect(function(f)
    f.data.CompanyPreviousActions[f.unit].isAfraid = true
end)
inspect(function(f)
    f.unit.states.UnderSuppression = true
end)
inspect(function(f)
    f.data.GamePhase = 'GAME_PHASE_TACTICAL_END'
end)
inspect(function(f)
    f.host.server.Get_Current_Front_Age = constant(18)
end)
print('picket: sighting, purchase, reservation, stance and identity checks')

local function fill(dst, src)
    for k, v in pairs(src) do
        dst[k] = v
    end
    return dst
end

-- Check entry dispatch with the restricted global table when stock is available.
-- The engine still owns the initial call to InitializeAI and the resulting timers.
local function entry(f, env, fault)
    local _, _, restricted = hostFixture(arg[1])
    local user = restricted and restricted:new():get_sandbox_env() or sandbox()
    local root = arg[2]
    local stages, logs, rows = {}, {}, {}
    local delegate = 0
    user.PG, user.PG_Import = { IsLoad = fault == 'load' }, env.PG_Import
    env.PG_Import('Libs.AI.PGAI').Get_Local_Player = f.host.localPlayer
    env.PG_Import('Libs.PGServer').Console_Log = function(text)
        logs[#logs + 1] = text
    end
    local misc = env.PG_Import('Design.Misc')
    misc.ListBoxText_Set_Text = function(group, handle, text, translate)
        local row = assert(tonumber(handle:match('^designerTextListBoxrow([12])$')))
        check(row and group == 'designerTextListBox' and translate == false)
        rows[row] = text
    end
    misc.ListBoxText_Set_Hidden = function(group, hidden)
        check(group == 'designerTextGroup' and not hidden)
    end
    user.require = function(name)
        local path = name:gsub('%.', '/') .. '.lua'
        local stage = name:match('^AI%.V2_TEST_(%w[%w_]*)$')
        if stage then
            stages[#stages + 1] = stage
            if root then
                readLib(root .. path, user)
            end
        elseif name:match('^V2%.') then
            return readLib((root or 'mod/Data/luaversions/current/lua/') .. path, user)
        elseif name == 'AI.TGWAI' then
            delegate = delegate + 1
            if fault == 'delegate' then
                return 'failed'
            elseif arg[1] then
                readLib(arg[1] .. 'lua/' .. path, user)
            else
                user.InitializeAI = constant(true)
                user.PGAI = env.PG_Import('Libs.AI.PGAI')
                user.DefenseManager = env.PG_Import('AI.DefenseManager')
                user.PGGame, user.PGServer = f.host.game, env.PG_Import('Libs.PGServer')
                user.Misc = misc
            end
        elseif name == 'AI.AICommon' then
            readLib(arg[1] .. 'lua/' .. path, user)
        else
            check(
                name == 'AI.data.ModCompanyData'
                    or name == 'AI.AITarget'
                    or name == 'AI.AIThreat'
                    or name == 'AI.AIGoal',
                name
            )
        end
        return true
    end
    readLib(root and root .. 'AI/V2_TESTApproach.lua' or 'tools/lua/V2_TESTApproach.lua', user)
    check(delegate == 1)
    user.AIData = f.data
    return stages, logs, rows
end
local function entryGates()
    for fault, expected in pairs({
        delegate = 'delegate_failed',
        load = 'load',
        bad = 'install_failed',
        fresh = 'ready',
    }) do
        local f, env = scene(), sandbox()
        local d = env.PG_Import('AI.DefenseManager')
        local function original(self, amount)
            check(self == d and amount == 1)
        end
        d.SpawnDefenders = original
        if fault ~= 'bad' then
            d.AllocateTrenches = original
        end
        f.bind(d, {})
        local stages = entry(f, env, fault)
        check(#stages == 1 and stages[1] == expected, fault)
        check((d.SpawnDefenders ~= original) == (fault == 'fresh'))
        if fault == 'fresh' then
            f.data.TutorialActive = true
            d:SpawnDefenders(1)
            d:SpawnDefenders(1)
            check(#stages == 2 and stages[2] == 'excluded')
        end
    end
end
entryGates()
print('approach: single delegate, load, setup failure and tutorial refusal')

-- Exercise the receipt channels without private files or a stock timer.
local function receiptCase(mode)
    local f, env = observed(), sandbox()
    local d = env.PG_Import('AI.DefenseManager')
    f.bind(d, f.tm)
    fill(env.PG_Import('Libs.PGGame'), f.host.game)
    fill(env.PG_Import('Libs.PGServer'), f.host.server)
    fill(env.PG_Import('Design.Misc'), f.host.misc)
    f.refs[32].coords, f.refs[33].coords = pos(0, -3900), pos(0, -4000)
    d.SpawnDefenders = function(self, amount)
        check(self == d and amount == 1)
        change(f)
        return { f.unit }
    end
    d.AllocateTrenches = function(self, list, explicit, focus)
        check(self == d and list[1] == f.row and not explicit and focus == (mode == 'mismatch'))
        f.tm.Companies[f.unit] = f.anchor
    end
    local stages, logs, rows = entry(f, env)
    d:SpawnDefenders(1)
    check(logs[1] == 'HQ paid #73 -3 S2' and rows[2] == 'S2', table.concat(stages, ','))
    f.advance()
    if mode == 'guard' then
        f.guards = 1
    end
    d:AllocateTrenches({ f.row }, nil, mode == 'mismatch')
    local first, detail = 'HQ shadow #73 -3 A90 R90', 'S2/2 L51 T86 +25'
    if mode == 'guard' then
        first, detail = 'HQ stock #73 -3 A90 R90', 'S2/2 guard'
    elseif mode == 'mismatch' then
        first, detail = 'HQ mismatch #73 -3', 'S2'
    end
    check(table.concat(stages, ',') == 'ready,eligible,paid,' .. mode, table.concat(stages, ','))
    check(rows[1] == first and rows[2] == detail and logs[2] == first .. ' ' .. detail, logs[2])
    if mode == 'mismatch' then
        f.refs[12] = nil
        d:SpawnDefenders(1)
        check(stages[5] == 'opening_fault' and logs[3] == 'HQ opening-fault -')
        check(rows[1] == first and rows[2] == detail)
    end
end
receiptCase('shadow')
receiptCase('guard')
receiptCase('mismatch')

local function firstPulse(f, env, d, probe, active, wrapped)
    local stages, logs, rows
    if wrapped then
        stages, logs, rows = entry(f, env)
        check(stages[1] == 'ready', stages[1])
    else
        adapter.install(rt, d, probe, active)
    end
    d.DefenseUpdate({ self = d })
    check(f.balance == 77, 'stock purchase')
    if wrapped then
        check(stages[2] == 'eligible' and stages[3] == 'paid', table.concat(stages, ','))
        check(logs[1] == 'HQ paid #73 -3 S2' and rows[2] == 'S2')
    else
        check(f.reports[1] == 'paid' and f.token.debit == 3)
    end
    return stages, logs, rows
end

local function confirmAssignment(f, stages, logs, rows, active, requests, selections)
    local expected = active and f.post or f.anchor
    if stages then
        check(stages[4] == 'shadow' and #stages == 4, table.concat(stages, ','))
        check(rows[1] == 'HQ shadow #73 -3 A90 R90' and rows[2] == 'S2/2 L51 T86 +25', logs[2])
        check(logs[2] == rows[1] .. ' ' .. rows[2])
    else
        check(f.reports[2] == (active and 'block' or 'shadow'), f.reports[2])
        check(f.decision.trench == f.post.n and f.token.actual == expected.n and f.token.reserved == expected.n)
    end
    check(#requests == 1 and requests[1] == expected and selections == (active and 1 or 2))
end

-- Private stock manager path from timer entry to the garrison order. Keep the
-- native spawn and payment, geometry, troop choices and engine callbacks fake.
local function replay(active, wrapped)
    local f = scene()
    local env = sandbox()
    local g, s, data = f.host.game, f.host.server, f.data
    local function stock(name)
        local path = arg[1] .. 'pglua/' .. name:gsub('%.', '/') .. '.lua'
        return fill(env.PG_Require(name), readLib(path, env))
    end
    env.PG_Require('Utils.PGUtils').Deep_Copy = function(t)
        return fill({}, t)
    end
    g.Get_Player_Population = constant(10)
    g.Get_Player_Max_Population = constant(30)
    g.Get_Object_Name = constant('stock anchor')
    g.Get_Nearest_Passable_Point = function(_, _, x, y)
        return true, x, y
    end
    g.Register_Global_Signal = constant(1)
    g.Register_Object_Signal = constant(2)
    g.Get_Trench_Occupied_By_Company = constant(nil)
    s.Set_Company_Formation = constant(true)
    local requests = {}
    function s.Order_Company_Garrison_Trench(ref, dest)
        check(ref == f.unit)
        requests[#requests + 1] = dest
    end
    fill(env.PG_Require('Libs.PGGame'), g)
    fill(env.PG_Require('Libs.PGServer'), s)
    local timers = env.PG_Require('Libs.Timers')
    local fire
    timers.Create_Timer = constant(1)
    function timers.Start_Timer(_, repeatCall, delay, run, params)
        check(not repeatCall and delay == 5 and not fire)
        fire = function()
            run(params)
        end
    end
    local spawner = env.PG_Require('Design.Spawner')
    function spawner.SpawnObjects(player, items, at)
        check(player == f.ai and #items == 1 and items[1].object == f.unit.kind and at.x == f.anchor.coords.x)
        change(f)
        -- Native accounts for currency. Stock SpawnDefenders debits its own inventory.
        data.AvailableReinforcements[f.unit.kind] = 4
        return { f.unit }
    end
    stock('Design.Timer')
    local companies = stock('Design.Companies')
    stock('Design.CompanyBehaviors')
    local tm = stock('Design.TrenchManager')
    local d = stock('AI.DefenseManager')
    local misc = env.PG_Require('Design.Misc')
    fill(misc, f.host.misc)
    misc.IsObjectValid = g.Is_Object_Valid
    local probe = f.bind(d, tm)
    tm.Trenches, tm.Companies = {}, {}
    tm:SetTrenchData(f.anchor)
    tm:SetTrenchData(f.post)
    local selections = 0
    function tm:GetNextDefensiveTrench()
        check(self == tm)
        selections = selections + 1
        return f.anchor
    end
    tm.GetNearbyTrenches = constant({})
    data.Assets.DefensiveCompanies = companies:NewList('defence')
    data.Managers.EventManager = { SendSignal = constant(true) }
    data.Allocations = { PreBattle = { DefensiveUnits = {} } }
    data.DefensePulse, data.DefenseAmbushDelay, data.MaxPopulation = 5, 10, 30
    data.EnemyIsAdvancing, data.Distance_Rally, data.MaximumCapturedControlPointDefenders = 0, 5000, 1
    data.PreviousMovement = {}
    d.DefensePulseCount, d.DefenseTick = 0, 5
    d.AIAllocation = { GetAllocatedItem = constant(f.unit.kind) }
    local stages, logs, rows = firstPulse(f, env, d, probe, active, wrapped)
    check(data.AvailableReinforcements[f.unit.kind] == 3 and #requests == 0 and selections == 1)
    f.advance()
    fire()
    confirmAssignment(f, stages, logs, rows, active, requests, selections)
end
if arg[1] then
    replay(false)
    replay(true)
    replay(false, true)
    print('stock DefenseUpdate: same purchase, distinct garrison requests')
end
