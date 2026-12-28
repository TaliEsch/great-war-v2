-- Private Bellicourt Battle Scars Look TEST wrapper only (Copy 2 skirmish, zero campaign/saves).
-- Loads unmodified MapScripts.V2_BELLICOURT_00 first. During Pre-Battle Deployment, stages one
-- full player-camera battlefield scene centered at (2800, 3400): shelled wood edge, 18 silent
-- stock-material bump-mapped ground patches (FadeoutTime=0), 6 sober fallen soldiers, and
-- surround debris (tank wreck, shell cases, broken poles) — all using SpellObject or Attachment
-- classifications with TrackPassability=False (never Decoration). After Begin, observes
-- ServerObjectCreationEvent/ObjectKilled (Q4) and steps permanent decals in the southern open
-- field to 100 -> 250 -> 450 across +20s/+50s/+80s for Performance_0.txt FPS measurement (Q3).
require('MapScripts.V2_BELLICOURT_00')

local INSTANCE = 'V2_BELLICOURT_00'
local CLEAR_X = 11580
local CLEAR_Y = 12820
local DEPLOY_DELAY_S = 2.0
local CHUNK_SIZE = 20
local CHUNK_STEP_S = 0.25
local MAX_SIG_LOGS = 64
local MAX_SIG_PER_TYPE = 2

-- 18 silent SpellObject ground patches (stock ShadowBlobMtl, adjacent patch centers spaced ~380-650 u
-- apart) forming a continuous churned shell belt and scorched wood edge centered near (2800, 3400).
local SCENE_DECALS = {
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 1800, y = 2650, a = 15 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 2350, y = 2900, a = 72 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 2900, y = 3150, a = 138 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 3450, y = 3400, a = 210 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 2100, y = 3450, a = 285 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 2650, y = 3700, a = 45 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 3200, y = 3950, a = 160 },
    { kind = 'V2_TEST_Scar_Spell_Belt', x = 3750, y = 2850, a = 315 },
    { kind = 'V2_TEST_Scar_Spell_Mud', x = 1950, y = 3100, a = 90 },
    { kind = 'V2_TEST_Scar_Spell_Mud', x = 2500, y = 3350, a = 180 },
    { kind = 'V2_TEST_Scar_Spell_Mud', x = 3050, y = 3600, a = 250 },
    { kind = 'V2_TEST_Scar_Spell_Mud', x = 3600, y = 3850, a = 35 },
    { kind = 'V2_TEST_Scar_Spell_Crater', x = 2250, y = 2450, a = 120 },
    { kind = 'V2_TEST_Scar_Spell_Crater', x = 2800, y = 2700, a = 200 },
    { kind = 'V2_TEST_Scar_Spell_Crater', x = 3350, y = 2950, a = 310 },
    { kind = 'V2_TEST_Scar_Spell_Crater', x = 2750, y = 4150, a = 55 },
    { kind = 'V2_TEST_Scar_Spell_Scorch', x = 2350, y = 4250, a = 140 },
    { kind = 'V2_TEST_Scar_Spell_Scorch', x = 3150, y = 4350, a = 265 },
}

-- 19 Attachment props (TrackPassability=False): 8 wood-edge props (3 seasonal live + 5 shelled),
-- 6 sober fallen soldiers (1 small 3-man cluster + 3 sparse), and 5 surround debris props.
local SCENE_PROPS = {
    -- Shelled wood edge (living back row -> splintered/shattered front edge).
    { kind = 'V2_TEST_Scar_Tree_Live', x = 2200, y = 4750, a = 20 },
    { kind = 'V2_TEST_Scar_Tree_Live', x = 2850, y = 4850, a = 135 },
    { kind = 'V2_TEST_Scar_Tree_Live', x = 3500, y = 4750, a = 245 },
    { kind = 'V2_TEST_Scar_Wood_Stage2', x = 2150, y = 4300, a = 60 },
    { kind = 'V2_TEST_Scar_Wood_Stage2', x = 3400, y = 4350, a = 195 },
    { kind = 'V2_TEST_Scar_Wood_Stage3', x = 2650, y = 4200, a = 300 },
    { kind = 'V2_TEST_Scar_Dead_Group', x = 3050, y = 4250, a = 110 },
    { kind = 'V2_TEST_Scar_Dead_Trunk', x = 2400, y = 4050, a = 40 },
    -- 6 fallen soldiers: 1 small 3-man cluster + 3 sparse across the churned belt.
    { kind = 'V2_TEST_Scar_Corpse_GE_00', x = 2580, y = 3280, a = 35 },
    { kind = 'V2_TEST_Scar_Corpse_GE_01', x = 2660, y = 3220, a = 145 },
    { kind = 'V2_TEST_Scar_Corpse_GE_02', x = 2610, y = 3150, a = 275 },
    { kind = 'V2_TEST_Scar_Corpse_GE_01', x = 3180, y = 3480, a = 80 },
    { kind = 'V2_TEST_Scar_Corpse_AL_00', x = 2240, y = 2960, a = 210 },
    { kind = 'V2_TEST_Scar_Corpse_AL_01', x = 2920, y = 3620, a = 320 },
    -- Surround debris: 1 tank wreck, 2 shell-case piles, 2 broken telephone poles.
    { kind = 'V2_TEST_Scar_Wreck_Tank', x = 3350, y = 3180, a = 245 },
    { kind = 'V2_TEST_Scar_Cases', x = 3550, y = 3550, a = 50 },
    { kind = 'V2_TEST_Scar_Cases', x = 2050, y = 3650, a = 175 },
    { kind = 'V2_TEST_Scar_Pole', x = 2150, y = 2650, a = 15 },
    { kind = 'V2_TEST_Scar_Pole', x = 3520, y = 2720, a = 200 },
}

local TIER_KINDS = {
    'V2_TEST_Scar_Spell_Belt',
    'V2_TEST_Scar_Spell_Mud',
    'V2_TEST_Scar_Spell_Crater',
    'V2_TEST_Scar_Spell_Scorch',
}

local TIER_PLAN = {
    { delay = 20.0, target = 100 },
    { delay = 50.0, target = 250 },
    { delay = 80.0, target = 450 },
}

local deploy_done = false
local battle_started = false
local signals_bound = false
local teardown_bound = false
local sig_logged = 0
local sig_type_counts = {}
local total_decals = 0
local planned_decals = 0
local tier_grid_index = 0
local active_timers = {}
local stopped = false

local function emit(text)
    local line = 'SCARS LOOK ' .. text
    if type(V2Engine) == 'table' and type(V2Engine.Log) == 'function' then
        pcall(V2Engine.Log, 'INFO', line)
    end
    if type(PGServer) == 'table' and type(PGServer.Console_Log) == 'function' then
        pcall(PGServer.Console_Log, line)
    end
end

local function fail_stop(reason, need, got)
    emit('stop reason=' .. reason .. ' need=' .. need .. ' got=' .. tostring(got):sub(1, 64))
end

local function in_bounds(x, y)
    return type(x) == 'number' and type(y) == 'number' and math.abs(x) <= CLEAR_X and math.abs(y) <= CLEAR_Y
end

local function stop_all_timers()
    stopped = true
    if type(Stop_Timer) == 'function' then
        for i = 1, #active_timers do
            pcall(Stop_Timer, active_timers[i])
        end
    end
    active_timers = {}
end

local function ensure_teardown_hook()
    if teardown_bound then
        return
    end
    if type(V2Engine) == 'table' and type(V2Engine.On_Before_Cache_Tactical) == 'function' then
        teardown_bound = true
        pcall(V2Engine.On_Before_Cache_Tactical, stop_all_timers)
    end
end

local function track_timer(delay_s, fn)
    if type(Create_Timer) ~= 'function' or type(Start_Timer) ~= 'function' then
        fail_stop('timer_api', 'Create_Timer/Start_Timer', 'missing')
        return nil
    end
    ensure_teardown_hook()
    local t = Create_Timer()
    local fired = false
    active_timers[#active_timers + 1] = t
    Start_Timer(t, false, delay_s, function()
        if stopped or fired then
            return
        end
        if type(Is_Timer_Active) == 'function' and Is_Timer_Active(t) == true then
            return
        end
        fired = true
        local ok, err = pcall(fn)
        if not ok then
            fail_stop('timer_err', 'ok', err)
        end
    end)
    return t
end

local function check_context()
    if Get_Is_Campaign() ~= false then
        fail_stop('mode', 'skirmish', 'campaign')
        return nil
    end
    local inst = Get_Instance_Name()
    if inst ~= INSTANCE then
        fail_stop('instance', INSTANCE, inst)
        return nil
    end
    local side_a = type(MapData) == 'table' and MapData.SideAInfo or nil
    local side_b = type(MapData) == 'table' and MapData.SideBInfo or nil
    if type(side_a) ~= 'table' or type(side_b) ~= 'table' or side_a.PlayerRef == nil then
        fail_stop('sides', 'valid_SideA_SideB', type(side_a))
        return nil
    end
    if type(PGServer) ~= 'table' or type(PGServer.Create_Object) ~= 'function' then
        fail_stop('create_api', 'PGServer.Create_Object', type(PGServer))
        return nil
    end
    -- Mirror showcase X to the Allied WEST bank (-2800, 3400) when SideA is Faction1 so the
    -- scene sits inside Allied opening vision (no east-bank fog risk before firing).
    local x_sign = (side_a.FactionRef == 'Faction1') and -1 or 1
    return { owner = side_a.PlayerRef, x_sign = x_sign }
end

local function spawn_item(owner, kind, x, y, angle)
    if not in_bounds(x, y) then
        fail_stop('bounds', 'inside_clear', tostring(x) .. ',' .. tostring(y))
        return false
    end
    local ok, obj = pcall(PGServer.Create_Object, owner, kind, x, y, angle, false)
    if not ok or obj == nil then
        fail_stop('spawn_failed', kind, ok and 'nil' or obj)
        return false
    end
    return true
end

local function log_combat_signal(ev_name, data)
    if not battle_started or sig_logged >= MAX_SIG_LOGS or type(data) ~= 'table' or not data.Object then
        return
    end
    local ok_t, kind = pcall(PGGame.Get_Object_Type_Name, data.Object)
    if not ok_t or type(kind) ~= 'string' or kind:sub(1, 13) == 'V2_TEST_Scar_' then
        return
    end
    local bucket = ev_name .. ':' .. kind
    local seen = sig_type_counts[bucket] or 0
    if seen >= MAX_SIG_PER_TYPE then
        return
    end
    sig_type_counts[bucket] = seen + 1
    local ok_x, x = pcall(Get_Object_X, data.Object)
    local ok_y, y = pcall(Get_Object_Y, data.Object)
    sig_logged = sig_logged + 1
    emit(
        string.format(
            'sig event=%s n=%d type=%s x=%s y=%s',
            ev_name,
            sig_logged,
            kind,
            ok_x and tostring(x) or 'err',
            ok_y and tostring(y) or 'err'
        )
    )
end

local function bind_combat_observers()
    if signals_bound or type(Register_Global_Signal) ~= 'function' then
        return
    end
    signals_bound = true
    sig_logged = 0
    sig_type_counts = {}
    pcall(Register_Global_Signal, 'ServerObjectCreationEvent', function(data)
        log_combat_signal('created', data)
    end)
    pcall(Register_Global_Signal, 'ObjectKilled', function(data)
        log_combat_signal('killed', data)
    end)
end

local function stage_deploy_scene()
    if deploy_done or stopped then
        return
    end
    local ctx = check_context()
    if not ctx then
        return
    end
    deploy_done = true
    local d_ok, p_ok = 0, 0
    for i = 1, #SCENE_DECALS do
        local d = SCENE_DECALS[i]
        if spawn_item(ctx.owner, d.kind, ctx.x_sign * d.x, d.y, d.a) then
            d_ok = d_ok + 1
        end
    end
    for i = 1, #SCENE_PROPS do
        local p = SCENE_PROPS[i]
        if spawn_item(ctx.owner, p.kind, ctx.x_sign * p.x, p.y, p.a) then
            p_ok = p_ok + 1
        end
    end
    total_decals = total_decals + d_ok
    planned_decals = total_decals
    emit(
        string.format(
            'deploy_scene decals=%d/%d props=%d/%d center=%d,3400',
            d_ok,
            #SCENE_DECALS,
            p_ok,
            #SCENE_PROPS,
            ctx.x_sign * 2800
        )
    )
end

-- Deterministic southern open-field coordinates (y in [-9600..-3600], x in [-3000..+3600], 300 u
-- grid spacing with 150 u row stagger) completely clear of the northern showcase scene and trenches.
local function next_tier_point()
    local idx = tier_grid_index
    tier_grid_index = idx + 1
    local cols = 22
    local col = idx % cols
    local row = math.floor(idx / cols)
    local x = -3000 + col * 300 + (row % 2) * 150
    local y = -9600 + row * 300
    local kind = TIER_KINDS[(idx % #TIER_KINDS) + 1]
    local angle = (idx * 37) % 360
    return kind, x, y, angle
end

local function spawn_tier_chunks(owner, target, remaining)
    if stopped or remaining <= 0 then
        emit(string.format('tier_done target=%d total=%d', target, total_decals))
        return
    end
    local batch = math.min(CHUNK_SIZE, remaining)
    local ok_n = 0
    for _ = 1, batch do
        local kind, x, y, angle = next_tier_point()
        if spawn_item(owner, kind, x, y, angle) then
            ok_n = ok_n + 1
        end
    end
    total_decals = total_decals + ok_n
    local left = remaining - batch
    if left > 0 then
        track_timer(CHUNK_STEP_S, function()
            spawn_tier_chunks(owner, target, left)
        end)
    else
        emit(string.format('tier_done target=%d total=%d', target, total_decals))
    end
end

local function schedule_fps_tiers()
    local ctx = check_context()
    if not ctx then
        return
    end
    battle_started = true
    bind_combat_observers()
    emit(string.format('battle_begin decals_carried=%d', total_decals))
    for i = 1, #TIER_PLAN do
        local step = TIER_PLAN[i]
        track_timer(step.delay, function()
            local need = step.target - planned_decals
            if need > 0 then
                planned_decals = step.target
                emit(string.format('tier_start target=%d add=%d current=%d', step.target, need, total_decals))
                spawn_tier_chunks(ctx.owner, step.target, need)
            end
        end)
    end
end

local stock_phase = GamePhaseStarted_Handler
if type(stock_phase) == 'function' then
    function GamePhaseStarted_Handler(data, ...)
        local name = type(data) == 'table' and data.PhaseName or nil
        if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not deploy_done then
            track_timer(DEPLOY_DELAY_S, stage_deploy_scene)
        elseif name == 'GAME_PHASE_TACTICAL_BATTLE' and not battle_started then
            schedule_fps_tiers()
        end
        return stock_phase(data, ...)
    end
end
