-- Offline verification for tools/lua/V2_TESTScarsLook.lua (Copy 2 Battle Scars Look TEST kit).
local harness, check, helpers = dofile('tools/lua/harness.lua')
local loader, sandbox = harness()

local SCRIPT_PATH = arg and arg[1] or 'tools/lua/V2_TESTScarsLook.lua'

local function has_log(logs, needle)
    for i = 1, #logs do
        if logs[i]:find(needle, 1, true) then
            return true
        end
    end
    return false
end

local function make_env(opts)
    local cfg = type(opts) == 'table' and opts or {}
    local logs, spawns, timers, signals, cache_cbs = {}, {}, {}, {}, {}
    local owner_ref = { id = 1001 }
    local ai_ref = { id = 1002 }
    local phase_calls, now = 0, 0
    local env = sandbox()
    env.require = function(name)
        check(name == 'MapScripts.V2_BELLICOURT_00', 'loads unmodified Bellicourt script only')
        return true
    end
    env.Get_Is_Campaign = function()
        return cfg.campaign == true
    end
    env.Get_Instance_Name = function()
        return cfg.instance or 'V2_BELLICOURT_00'
    end
    helpers.skirmish_runtime(env, signals, timers, function()
        return now
    end)
    env.MapData = cfg.no_sides and {}
        or {
            SideAInfo = { PlayerRef = owner_ref, FactionRef = cfg.faction or 'Faction1' },
            SideBInfo = { PlayerRef = ai_ref, FactionRef = cfg.ai_faction or 'Faction2' },
        }
    env.PGGame = {
        Get_Object_Type_Name = function(o)
            return type(o) == 'table' and o.kind or nil
        end,
    }
    env.PGServer = {
        Console_Log = function(text)
            logs[#logs + 1] = text
        end,
        Create_Object = function(owner, kind, x, y, angle, pop)
            check(owner == owner_ref, 'spawns under SideA owner')
            check(pop == false, 'never counts toward population')
            check(math.abs(x) <= 11580 and math.abs(y) <= 12820, 'within compact playable bounds')
            spawns[#spawns + 1] = { kind = kind, x = x, y = y, angle = angle }
            return { id = #spawns, kind = kind, x = x, y = y }
        end,
    }
    env.V2Engine = {
        Log = function(level, text)
            check(level == 'INFO', 'INFO level only')
            logs[#logs + 1] = text
            return true
        end,
        On_Before_Cache_Tactical = function(cb)
            cache_cbs[#cache_cbs + 1] = cb
            return true
        end,
    }
    env.GamePhaseStarted_Handler = function(data)
        phase_calls = phase_calls + 1
        check(type(data) == 'table', 'phase table')
        return 'phase_ok'
    end
    loader(SCRIPT_PATH, env)
    return {
        env = env,
        logs = logs,
        spawns = spawns,
        timers = timers,
        signals = signals,
        cache_cbs = cache_cbs,
        phase_calls = function()
            return phase_calls
        end,
        set_now = function(v)
            now = v
        end,
    }
end

local function drain_timers(c)
    while true do
        local best
        for i = 1, #c.timers do
            local t = c.timers[i]
            if t.active and not t.stopped and (not best or t.due < best.due) then
                best = t
            end
        end
        if not best then
            return
        end
        c.set_now(best.due)
        -- Active duplicate tick must be ignored.
        best.fn()
        best.active = false
        best.fn()
    end
end

local function test_scars_look_full_lifecycle()
    local c = make_env()
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }) == 'phase_ok')
    check(c.phase_calls() == 1, 'forwards stock phase handler once')
    drain_timers(c)

    -- Deployment scene (default Faction1 Allies WEST): 18 decals + 19 props centered at (-2800, 3400).
    check(#c.spawns == 37, 'stages exact 18 decals + 19 scene props in Deployment')
    check(has_log(c.logs, 'SCARS LOOK deploy_scene decals=18/18 props=19/19 center=-2800,3400'))
    local corpses, live_trees = 0, 0
    for i = 1, #c.spawns do
        check(c.spawns[i].x < 0, 'Faction1 showcase spawns on Allied WEST bank (x < 0)')
        local k = c.spawns[i].kind
        if k:find('Corpse_', 1, true) then
            corpses = corpses + 1
        elseif k == 'V2_TEST_Scar_Tree_Live' then
            live_trees = live_trees + 1
        end
    end
    check(corpses == 6, 'stages 6 fallen soldiers (within 5-8 range)')
    check(live_trees == 3, 'stages 3 seasonal Attachment tree clusters')

    -- Teardown hook registers as soon as the first deploy timer is tracked (even before t=+2s).
    check(#c.cache_cbs == 1, 'registers cache teardown callback on first timer')
    -- Combat observers wait until GAME_PHASE_TACTICAL_BATTLE so Deployment spawns cannot starve Q4.
    check(c.signals.ServerObjectCreationEvent == nil, 'defers ServerObjectCreationEvent until battle')
    check(c.signals.ObjectKilled == nil, 'defers ObjectKilled until battle')

    -- Battle start binds combat observers and runs 100 -> 250 -> 450 chunked FPS tiers (450 + 19 = 469).
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }) == 'phase_ok')
    check(type(c.signals.ServerObjectCreationEvent) == 'function', 'binds ServerObjectCreationEvent at battle')
    check(type(c.signals.ObjectKilled) == 'function', 'binds ObjectKilled at battle')

    -- Observers ignore V2_TEST_Scar_*, cap repeated types (preventing infantry starvation), and log barrage spells.
    c.signals.ServerObjectCreationEvent({ Object = { kind = 'V2_TEST_Scar_Spell_Belt', x = 0, y = 0 } })
    for _ = 1, 70 do
        c.signals.ServerObjectCreationEvent({ Object = { kind = 'COMPANY_Infantry_Allied', x = 100, y = 200 } })
    end
    c.signals.ServerObjectCreationEvent({
        Object = { kind = 'Artillery_Area_Barrage_Shell_Explosion_Spell_Object', x = 2800, y = 4400 },
    })
    c.signals.ObjectKilled({ Object = { kind = 'COMPANY_Infantry_German', x = 2600, y = 3200 } })
    check(not has_log(c.logs, 'V2_TEST_Scar_Spell_Belt'), 'filters self-spawned scar spells from sig log')
    check(
        has_log(
            c.logs,
            'SCARS LOOK sig event=created n=3 type=Artillery_Area_Barrage_Shell_Explosion_Spell_Object'
        ),
        'logs stock artillery spell creation despite 70 repeated infantry spawns'
    )
    check(has_log(c.logs, 'SCARS LOOK sig event=killed n=4 type=COMPANY_Infantry_German'), 'logs combat kills')

    drain_timers(c)
    check(has_log(c.logs, 'SCARS LOOK battle_begin decals_carried=18'))
    check(has_log(c.logs, 'SCARS LOOK tier_done target=100 total=100'))
    check(has_log(c.logs, 'SCARS LOOK tier_done target=250 total=250'))
    check(has_log(c.logs, 'SCARS LOOK tier_done target=450 total=450'))
    check(#c.spawns == 469, 'exact 450 cumulative decals + 19 scene props')

    -- Cache teardown stops all tracked timers cleanly.
    c.cache_cbs[1]()
    for i = 1, #c.timers do
        check(c.timers[i].stopped == true, 'cache teardown stops all timers')
    end
end

local function test_early_teardown_before_deploy_timer()
    local c = make_env()
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }) == 'phase_ok')
    check(#c.cache_cbs == 1, 'early teardown hook bound before deploy timer completes')
    c.cache_cbs[1]()
    check(c.timers[1].stopped == true, 'early teardown stops pending deploy timer')
    drain_timers(c)
    check(#c.spawns == 0, 'early teardown prevents late deploy scene spawns')
end

local function test_central_east_bank_orientation()
    local c = make_env({ faction = 'Faction2', ai_faction = 'Faction1' })
    check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }) == 'phase_ok')
    drain_timers(c)
    check(#c.spawns == 37, 'Central EAST stages exact 37 items')
    check(has_log(c.logs, 'SCARS LOOK deploy_scene decals=18/18 props=19/19 center=2800,3400'))
    for i = 1, #c.spawns do
        check(c.spawns[i].x > 0, 'Faction2 showcase spawns on Central EAST bank (x > 0)')
    end
end

local function test_scars_look_negative_guards()
    local cases = {
        { label = 'campaign', opts = { campaign = true }, stop = 'stop reason=mode' },
        { label = 'wrong_instance', opts = { instance = 'V2_WAIST_00' }, stop = 'stop reason=instance' },
        { label = 'missing_sides', opts = { no_sides = true }, stop = 'stop reason=sides' },
    }
    for i = 1, #cases do
        local spec = cases[i]
        local c = make_env(spec.opts)
        check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' }) == 'phase_ok')
        drain_timers(c)
        check(c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' }) == 'phase_ok')
        drain_timers(c)
        check(#c.spawns == 0, spec.label .. ': zero spawns')
        check(c.signals.ServerObjectCreationEvent == nil, spec.label .. ': never binds creation signal')
        check(c.signals.ObjectKilled == nil, spec.label .. ': never binds killed signal')
        check(has_log(c.logs, spec.stop), spec.label .. ': logs ' .. spec.stop)
    end
end

test_scars_look_full_lifecycle()
test_central_east_bank_orientation()
test_early_teardown_before_deploy_timer()
test_scars_look_negative_guards()
print('test_scars_look_kit: PASS')
