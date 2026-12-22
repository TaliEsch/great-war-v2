-- A placement, order or surviving replacement must never masquerade as travel.
local host_fixture, confirm = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted, _, field = host_fixture(source)
local instance, unit = arg[3] or 'V2_FIELD_01', 'COMPANY_INFANTRY_BRITISH'
local east, north, radius = tonumber(arg[4]) or 6200, tonumber(arg[5]) or -5560, tonumber(arg[6]) or 700
local edges = {
    { { 13100, -3840, -1, 0, 560, 560 }, { 8960, -15000, 0, 1, 520, 520 } },
    { { -5760, 15000, 0, -1, 520, 520 }, { 9600, 15000, 0, -1, 520, 520 } },
}
local function synthetic(env, phase, lanes)
    local value = {}
    env.GamePhaseStarted_Handler = phase
    env.Get_Instance_Name = function()
        return instance
    end
    env.SetObjectiveText = function()
        return 4, nil, 2
    end
    env.Phase01_ObjectiveObjects =
        { Bonus_01 = { Obj = 'designerTextListBoxrow1' }, Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
    env.CTrenchPauseTimer = function(n)
        return 'timer', nil, n
    end
    env.Misc = {
        ListBoxText_Set_Text = function(key, handle, text, flag)
            confirm(
                key == 'designerTextListBox'
                    and (handle == key .. 'row1' or (lanes and handle == key .. 'row2'))
                    and flag == false
            )
            value[handle] = text
        end,
        ListBoxText_Set_Hidden = function(group, hide)
            confirm(group == 'designerTextGroup' and hide == false)
        end,
    }
    env.PGGame = {}
    load('tools/lua/V2_TESTRoute.lua', env)(
        instance,
        unit,
        east,
        north,
        radius,
        lanes,
        lanes and load('tools/lua/V2_TESTArrival.lua', env),
        lanes and load('tools/lua/V2_TESTCompanies.lua', env)
    )
    return function(n)
        return value['designerTextListBoxrow' .. (n or 1)]
    end
end
local function fixture(fault)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local live, reads, guard, runner, human = false, 0, {}, {}, {}
    local function phase(e, extra)
        confirm(extra == human and e.PhaseName == 'GAME_PHASE_TACTICAL_BATTLE')
        live = true
        return extra, nil, 8
    end
    local row = dir and field(dir, env, instance, phase, nil, true) or synthetic(env, phase)
    env.MapData = {
        ShowInstanceNameTimer = true,
        SideAInfo = {
            FactionRef = 'Faction1',
            PlayerRef = human,
            CPoints = { CPointsMax = 2, CPointsOwned = 2 },
        },
        CurrentModeStringCheck = 'SKIRMISH',
    }
    env.Get_Is_Campaign = function()
        return false
    end
    env.Is_Player_Human = function(p)
        return p == human
    end
    env.PG = { IsLoad = fault == 'load' }
    local x, y = east, north
    env.Misc.SearchAllPlayerList = function(p, kind)
        reads = reads + 1
        confirm(live and p == human and kind == unit)
        if fault ~= 'none' then
            return { guard, runner }
        end
    end
    local api = env.PGGame
    api.Get_Object_Owner_Player = function()
        return human
    end
    api.Get_Object_Type_Name = function()
        return unit
    end
    api.Get_Company_Health = function()
        return 225
    end
    api.Get_Object_X = function(ref)
        return ref == guard and fault ~= 'two' and east + radius + 1 or x
    end
    api.Get_Object_Y = function()
        return y
    end
    api.Get_Object_By_ID = function(id)
        if id == 38 then
            return runner
        end
    end
    api.Get_Object_ID = function()
        return 38
    end
    api.Is_Object_Valid = function()
        return true
    end
    local function move(a, b)
        x, y = a, b
    end
    return env, row, guard, human, move, function()
        return reads
    end
end
local function deploy(env, row, fault, human, count)
    local a, b, c = env.SetObjectiveText()
    confirm(dir or (a == 4 and b == nil and c == 2))
    env.CTrenchPauseTimer()
    confirm(count() == 0)
    if fault ~= 'load' then
        confirm(row() == 'Route: one regular in B trench')
    end
    local one, two, three = env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, human)
    confirm(one == human and two == nil and three == 8)
    if fault == 'load' then
        confirm(count() == 0)
        return false
    end
    confirm(count() == 1)
    if fault == 'none' or fault == 'two' then
        confirm(row() == 'Route lost')
        return false
    end
    confirm(row() == 'R1 #38 X' .. east .. ' Y' .. north)
    return true
end
local function run(fault)
    local env, row, guard, human, move, count = fixture(fault)
    if not deploy(env, row, fault, human, count) then
        return
    end
    local api = env.PGGame
    move(6012.4, -1860.36)
    local t, u, v = env.CTrenchPauseTimer(3)
    confirm(dir or (t == 'timer' and u == nil and v == 3))
    confirm(row() == 'R2 #38 X6012 Y-1860')
    if fault == 'reuse' then
        api.Get_Object_By_ID = function()
            return guard
        end
    elseif fault == 'dead' then
        api.Get_Company_Health = function()
            return 0
        end
    elseif fault == 'nan' then
        move(0 / 0, 0)
    elseif fault == 'missing' then
        api.Get_Object_X = nil
    elseif fault == 'changed' then
        env.MapData.SideAInfo.PlayerRef = guard
    elseif fault == 'duplicate' then
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }, human)
    end
    env.CTrenchPauseTimer()
    move(6401, 3999.9)
    env.CTrenchPauseTimer()
    local expected = 'Route lost'
    if fault == 'ok' then
        expected = 'R4 #38 X6401 Y4000'
    end
    if fault == 'duplicate' then
        expected = 'R2 #38 X6012 Y-1860'
    end
    confirm(count() == 1 and row() == expected, fault)
end
for _, fault in ipairs({
    'ok',
    'load',
    'two',
    'none',
    'duplicate',
    'dead',
    'nan',
    'reuse',
    'missing',
    'changed',
}) do
    if radius ~= 0 then
        run(fault)
    end
end
local function inject(fault, registry, fresh, ai, nextAI)
    if fault == 'reuse' then
        registry[30] = {}
    end
    if fault == 'dead' then
        fresh.hp = 0
    end
    if fault == 'foreign' then
        fresh.p = ai
    end
    if fault == 'same' then
        nextAI.y = 14900
    else
        nextAI.y = 14000
    end
end
local function arrival_fault(fault, fresh)
    if fault == 'interior' then
        fresh.x = 10500
    end
    if fault == 'outside' then
        fresh.x = 13661
    end
end
local function scenario()
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local row, after
    local human, ai = {}, {}
    local function phase()
        after = true
    end
    if dir then
        row = field(dir, env, instance, phase, nil, true)
    else
        row = synthetic(env, phase, edges)
    end
    env.MapData = {
        ShowInstanceNameTimer = true,
        SideAInfo = {
            PlayerRef = human,
            FactionRef = 'Faction1',
            CPoints = { CPointsMax = 2, CPointsOwned = 2 },
        },
        SideBInfo = { PlayerRef = ai, FactionRef = 'Faction2' },
        CurrentModeStringCheck = 'SKIRMISH',
    }
    env.PG = { IsLoad = false }
    env.Get_Is_Campaign = function()
        return false
    end
    env.Is_Player_Human = function(p)
        return p == human
    end
    return env, row, human, ai, function()
        return after
    end
end
local function companies(api, lists)
    api.Create_ObjectSet = function()
        return {}
    end
    api.Collect_Objects_By_Classification = function(set, class)
        confirm(class == 'Company')
        for _, refs in pairs(lists) do
            for _, ref in ipairs(refs) do
                table.insert(set, ref)
            end
        end
    end
    api.ObjectSet_Values = function(set)
        local i = 0
        return function()
            i = i + 1
            return set[i]
        end
    end
end
local function arrivals(fault, visitor, code)
    local regular = 'COMPANY_INFANTRY_GERMAN'
    local prefix = 'G' .. (code or 'Reg') .. ' '

    local env, row, human, ai, started = scenario()
    local api, registry, lists = env.PGGame, {}, { [human] = {}, [ai] = {} }
    companies(api, lists)
    local function add(p, id, x, y, kind)
        local ref = { id = id, p = p, x = x, y = y, hp = 225, kind = kind or (p == human and unit or regular) }
        registry[id] = ref
        table.insert(lists[p], ref)
        return ref
    end
    env.Misc.SearchAllPlayerList = function(p, k)
        confirm(started() and p == human and k == unit)
        local matches = {}
        for _, ref in ipairs(lists[p]) do
            if ref.kind == k then
                table.insert(matches, ref)
            end
        end
        return matches[1] and matches or nil
    end
    api.Get_Object_Owner_Player = function(o)
        return o.p
    end
    api.Get_Object_Type_Name = function(o)
        return o.kind
    end
    api.Get_Company_Health = function(o)
        return o.hp
    end
    api.Get_Object_X = function(o)
        return o.x
    end
    api.Get_Object_Y = function(o)
        return o.y
    end
    api.Get_Object_By_ID = function(id)
        return registry[id]
    end
    api.Get_Object_ID = function(o)
        return o.id
    end
    api.Is_Object_Valid = function(o)
        return o.alive ~= false
    end
    local function tick(n)
        for _ = 1, n do
            env.CTrenchPauseTimer()
        end
    end
    local function expect(k, want)
        confirm(row(k) == want, 'row ' .. k .. ' ' .. tostring(row(k)) .. ' expected ' .. want)
    end
    add(ai, 17, 9600, 15000, 'OLD_UNKNOWN')
    local prior = add(ai, 19, 9600, 15000, visitor)
    add(human, 2, 8960, -15000)
    if not dir then
        env.MapData.SideBInfo.FactionRef = 'Faction1'
        env.SetObjectiveText()
        env.MapData.SideBInfo.FactionRef = 'Faction2'
    end
    env.SetObjectiveText()
    tick(2)
    expect(1, 'B: one order after Begin')
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    expect(1, 'B1 no new regular')
    prior.y = 13000
    -- A walk to the entry from inside does not make a fresh reinforcement.
    local wrong = add(ai, 20, 9600, 13700, visitor)
    local other = add(ai, 22, -5760, 15000)
    local aircraft = add(ai, 23, -5760, 15000, 'COMPANY_AIRCRAFT_GERMAN')
    local early = add(ai, 31, -5760, 15000, visitor)
    local fresh = add(human, 30, 13100, -3840)
    arrival_fault(fault, fresh)
    tick(1)
    if fault == 'interior' or fault == 'outside' then
        expect(1, 'Route lost')
        return
    end
    expect(1, 'B2 #30 13100,-3840 225')
    wrong.x, wrong.y = 9600, 15000
    other.alive = false
    add(ai, 77, 9600, 15000, 'COMPANY_AIRCRAFT_GERMAN')
    early.y = fault == 'early' and 14000 or 14900
    aircraft.y = 12000
    local fallen = add(ai, 27, 9600, 15000)
    fallen.hp = 0
    add(ai, 28, 9600, 15000).alive = false
    local nextAI = add(ai, 29, 9600, 15000, visitor)
    tick(1)
    fallen.hp = 225
    wrong.y = 12000
    fresh.x = 12100
    inject(fault, registry, fresh, ai, nextAI)
    tick(1)
    if fault == 'reuse' or fault == 'foreign' then
        expect(1, 'Route lost')
        return
    end
    if fault ~= 'dead' then
        expect(1, 'B4 #30 12100,-3840 225')
        tick(27)
        expect(2, 'G no confirmed crossing yet')
        tick(1)
        expect(2, 'G unknown COMPANY_AIRCRAFT_GERMAN')
    end
    if fault == 'early' then
        -- A completed enemy crossing needs no further company scans.
        api.Create_ObjectSet = nil
        tick(1)
        expect(2, prefix .. '2 #31 -5760,15000')
        tick(4)
        expect(2, prefix .. '3 #31 -5760,14000')
        return
    end
    if fault == 'dead' then
        expect(1, 'B lost #30')
        tick(1)
        expect(1, 'B lost #30')
        local retry = add(human, 41, 13100, -3840)
        tick(1)
        expect(1, 'From B6 #41 13100,-3840')
        retry.alive = false
        tick(1)
        expect(1, 'B lost #41')
        local last = add(human, 42, 8960, -15000)
        tick(1)
        expect(1, 'B8 #42 8960,-15000 225')
        last.y = -14000
        tick(1)
        expect(1, 'B9 #42 8960,-14000 225')
        last.hp = 0
        tick(1)
        expect(1, 'B lost #42')
        add(human, 43, 13100, -3840)
        tick(1)
        expect(1, 'Route lost')
        return
    end
    fallen.y = 12000
    tick(1)
    expect(2, 'G unknown COMPANY_AIRCRAFT_GERMAN')
    nextAI.alive = false
    tick(1)
    if fault == 'same' then
        tick(17)
        expect(2, 'G unknown COMPANY_AIRCRAFT_GERMAN')
        tick(1)
        expect(2, 'G no confirmed crossing yet')
    else
        expect(2, prefix .. '3 #29 9600,15000')
        tick(4)
        expect(2, prefix .. '4 #29 9600,14000')
    end
    if fault == 'ok' then
        expect(1, 'B38 #30 12100,-3840 225')
        local stale = add(human, 50, 13100, -3840)
        tick(1)
        fresh.hp = 0
        stale.x = 9000
        tick(2)
        expect(1, 'B lost #30')
        expect(2, prefix .. '3 #29 9600,15000')
        -- A death beyond the strip but short of the trench can still be retried.
        add(human, 51, 13100, -3840)
        tick(2)
        expect(1, 'From B42 #51 13100,-3840')
        tick(1)
        expect(1, 'B44 #51 13100,-3840 225')
    end
end
if not dir or radius == 0 then
    for _, fault in ipairs({ 'ok', 'dead', 'interior', 'outside', 'foreign', 'reuse', 'same' }) do
        arrivals(fault)
    end
    -- Fresh German arrivals seen in P129, and the other classes available in the game.
    arrivals('early', 'COMPANY_TANK_GERMAN_LIGHT_C', 'LC')
    local units = {
        Pio = 'INFANTRY_PIONEER',
        Jgr = 'INFANTRY_JAEGER_ELITE',
        Bav = 'INFANTRY_BAVARIAN',
        LC = 'TANK_GERMAN_LIGHT_C',
        Flk = 'TANK_GERMAN_FLAKPANZERA7V',
        Grn = 'INFANTRY_GERMAN_GRENADIER',
        Elt = 'INFANTRY_GERMAN_ELITE',
        Stm = 'INFANTRY_GERMAN_STORMTROOPER',
        Con = 'INFANTRY_GERMAN_CONSCRIPT',
        A7V = 'TANK_GERMAN_STURMPANZERWAGENA7V',
        LMG = 'TANK_GERMAN_LIGHT_MG',
        M1 = 'TANK_GERMAN_M1',
        M4 = 'TANK_GERMAN_M4',
        M4F = 'TANK_GERMAN_M4_F',
    }
    for code, name in pairs(units) do
        arrivals('ok', 'COMPANY_' .. name, code)
    end
end
