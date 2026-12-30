local host, check = dofile('tools/lua/harness.lua')
local load, sandbox = host()
local script = arg[1] or 'tools/lua/V2_TESTImpacts.lua'
local scanner = arg[2] or 'mod/Data/luaversions/current/lua/V2/V2_Scars.lua'
local field = 'FAR_30x22_MAP_01_1918'
local function fixture(opts)
    local env = sandbox()
    local run = { scans = 0, logs = {}, rows = {}, ends = 0, starts = 0, calls = 0 }
    env.PG = { IsLoad = opts.load }
    env.Get_Is_Campaign = function()
        return opts.campaign == true
    end
    env.Get_Instance_Name = function()
        return opts.map or field
    end
    env.require = function(name)
        if name == 'V2.V2_Scars' then
            return load(scanner, sandbox())
        end
        check(name == 'MapScripts.FAR_20x22_MAP_03')
        env.GamePhaseStarted_Handler = function(data, extra)
            run.calls = run.calls + 1
            return data.PhaseName, nil, extra
        end
    end
    env.Create_Timer = function()
        if opts.no_timer then
            return nil
        end
        return run
    end
    env.Start_Timer = function(timer, repeat_flag, seconds, callback)
        check(timer == run and repeat_flag and seconds == 1)
        if opts.start_error then
            error('timer fault')
        end
        run.starts = run.starts + 1
        run.fire = callback
    end
    env.Stop_Timer = function(t)
        check(t == run)
        run.ends = run.ends + 1
    end
    env.V2Engine = {
        Log = function(level, text)
            check(level == 'INFO' and #text <= 512)
            run.logs[#run.logs + 1] = text
            return not opts.log_fault
        end,
    }
    env.PGGame = {
        Create_ObjectSet = function()
            return run.rows
        end,
        Collect_Objects_By_Classification = function(set, kind)
            check(set == run.rows and kind == 'SpellObject')
            run.scans = run.scans + 1
        end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set[i]
            end
        end,
        Is_Object_Valid = function(ref)
            return not ref.invalid
        end,
        Get_Object_ID = function(ref)
            return ref[1]
        end,
        Get_Object_Type_Name = function(ref)
            return ref[2]
        end,
        Get_Object_X = function(ref)
            if ref[5] then
                error('expired transform')
            end
            return ref[3]
        end,
        Get_Object_Y = function(ref)
            return ref[4]
        end,
    }
    load(script, env)
    function run.phase(name)
        local key = 'GAME_PHASE_TACTICAL_' .. name
        local a, b, c = env.GamePhaseStarted_Handler({ PhaseName = key }, 456)
        check(a == key and b == nil and c == 456)
    end
    function run.has(text)
        return table.concat(run.logs, '\n'):find(text, 1, true) ~= nil
    end
    run.phase('PRE_BATTLE')
    check(run.calls == 1 and run.starts == 0 and #run.logs == 0)
    run.phase('BATTLE')
    return run
end

for _, opts in ipairs({
    { load = true },
    { campaign = true },
    { map = 'FAR_30x22_MAP_01_1916' },
    {
        log_fault = true,
    },
}) do
    local r = fixture(opts)
    check(r.calls == 2 and r.starts == 0)
end
local function test_failures()
    local a = fixture({ no_timer = true })
    check(a.has('stop reason=timer need=timer got=nil') and not a.has('start instance='))
    local b = fixture({ start_error = true })
    check(b.ends == 1 and b.has('stop reason=timer need=running got=error') and not b.has('start instance='))
    check(fixture({ campaign = true }).has('stop reason=campaign need=skirmish got=campaign'))
    check(fixture({ load = true }).has('stop reason=load need=fresh got=load'))
    check(fixture({ map = 'other' }).has('stop reason=instance need=FAR_30X22_MAP_01_1918 got=OTHER'))
    local opts = {}
    local mid = fixture(opts)
    mid.fire()
    opts.log_fault = true
    mid.fire()
    opts.log_fault = false
    mid.fire()
    mid.phase('BATTLE')
    check(
        mid.ends == 1
            and mid.starts == 1
            and mid.scans == 2
            and mid.has('stop reason=error need=sample got=stream')
    )
end
test_failures()
local aim = 'ARTILLERY_AREA_BARRAGE_TARGET_LOCATION_SPELL_OBJECT'
local he = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT'
local air = 'AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT'
local r = fixture({})
r.phase('BATTLE')
check(r.starts == 1 and r.calls == 3)
r.rows = { { 123, aim, 100, -30 }, { 456, he, 135, -35 }, { 789, air, -10, 17 }, { 32, 'UNKNOWN', 1, 2 } }
r.fire()
r.fire()
check(r.has('first oid=123 type=' .. aim) and r.has('first oid=456 type=' .. he .. ' x=135 y=-35'))
check(r.has('t=2 tick seen=4 scans=2 ground=1 air=1 failed=0 truncated=0 dropped=0'))
r.rows[2][3] = 0 / 0
r.fire()
check(r.has('t=3 gap unreadable reason=position'))
r.rows[2][3] = 135
r.fire()
check(r.has('t=4 tick seen=4 scans=3 ground=1 air=1'))
r.rows[2][3] = 136
r.fire()
check(r.has('t=5 move oid=456') and r.has('first=1 last=5 n=4 class=ground'))
r.rows[2][2] = air
r.fire()
check(r.has('t=6 replaced oid=456'))
r.rows = {}
r.fire()
check(r.has('t=7 absent oid=789') and r.has('first=1 last=6 n=5 class=airburst'))
r.rows = { { 456, he, 135, -35 } }
r.fire()
check(r.has('t=8 first oid=456'))
r.phase('POST_BATTLE')
r.fire()
r.phase('BATTLE')
check(r.ends == 1 and r.starts == 1 and r.scans == 8 and r.has('t=8 end reason=phase'))
check(r.has('last_valid=8 live=1'))

-- P265d: replay observed gap timing, not invented identities for the missing rows.
local function test_position_gaps()
    local g = fixture({})
    local pre = 'PREBATTLE_ARTILLERY_BOMBARDMENT_EXPLOSION_SPELL_OBJECT'
    for t = 1, 25 do
        g.rows = { { 8, 'UNKNOWN', nil, 10 } }
        if t == 9 or t == 15 then
            g.rows = {}
        elseif t == 14 then
            g.rows = { { 3047, pre, -9982.08984375, -4429.6240234375 } }
        end
        g.fire()
    end
    check(g.ends == 0 and g.scans == 25 and g.has('t=15 absent oid=3047'))
    check(g.has('t=25 gap unreadable reason=position missing=1 seen=1 oid=8 type=UNKNOWN x=nil y=number'))
    g.rows = { { 1, he, 130, 20 } }
    g.fire()
    g.rows = { { 1, he, 130, 0 / 0 }, { 2, he, 145, 5 }, { 9, aim, 100, 0 } }
    g.fire()
    check(g.has('t=27 partial oid=2 type=' .. he .. ' x=145 y=5') and g.has('t=27 partial oid=9'))
    check(not g.has('absent oid=1') and not g.has('partial oid=1') and not g.has('t=27 tick'))
    g.rows = { { 1, he, 130, 20 } }
    g.fire()
    check(g.has('t=28 tick seen=1 scans=5 ground=1'))
    g.phase('POST_BATTLE')
    check(g.has('last_valid=28 live=1'))
end
test_position_gaps()

local function test_partial_cap()
    local g = fixture({})
    g.rows = { { 1, he, nil, 17, true } }
    for i = 2, 65 do
        g.rows[i] = { i, he, 0, 0 }
    end
    for _ = 1, 11 do
        g.fire()
    end
    check(g.has('x=error y=number') and g.has('t=8 partial oid=65'))
    check(g.has('t=9 partial_cap_reached') and not g.has('t=9 partial oid='))
    check(not g.has('t=10 partial_cap_reached') and not g.has('first oid='))
    g.rows = { { 2, he, 0, 0 } }
    g.fire()
    check(g.has('t=12 first oid=2') and g.has('first=12 last=12 n=1'))
    g.phase('POST_BATTLE')
    check(g.ends == 1 and g.has('events=1 dropped=0 last_valid=12 live=1'))
end
test_partial_cap()

local function test_caps()
    local g = fixture({})
    for i = 1, 129 do
        g.rows[i] = { i, he, 1, 1 }
    end
    g.fire()
    check(g.has('gap truncated') and not g.has('first oid='))
    g.rows[129] = nil
    for x = 1, 5 do
        g.rows[1][3] = x
        g.rows[2][3] = x
        g.fire()
        g.rows = {}
        g.fire()
        for i = 1, 128 do
            g.rows[i] = { i, he, 1, 1 }
        end
    end
    check(g.has('cap_reached'))
    g.rows = { { invalid = true } }
    for _ = 1, 11 do
        g.fire()
    end
    check(g.has('stop reason=gaps need=complete got=10'))
    check(g.ends == 1 and g.has('end reason=gaps events=512 dropped=768 last_valid=11 live=0'))
end
test_caps()
local function test_endpoints()
    local g = fixture({})
    g.rows = { { 18, he, 1, -7 } }
    for _ = 1, 1201 do
        g.fire()
    end
    check(
        g.ends == 1 and g.scans == 1200 and g.has('end reason=limit events=1 dropped=0 last_valid=1200 live=1')
    )
    local invalid = fixture({})
    invalid.rows = { { 3, he, 4, 8 }, { 3, aim, -5, 23 } }
    invalid.fire()
    invalid.phase('POST_BATTLE')
    check(invalid.has('gap unreadable') and invalid.has('events=0 dropped=0 last_valid=0 live=0'))
end
test_endpoints()
print('impacts: isolated field, one set per tick, aim, HE, air, censored gaps, reuse, limits and stock returns')
