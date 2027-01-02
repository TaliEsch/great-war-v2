-- Private Held Ground TEST setup only. Loads the full player V2_MarchOrders entry first.
-- Battle 1 of Verdun 19:2 (when df.hg.19.2 is absent, never reading border battle_count):
-- shortens clock 1800 -> 45 s and wraps MainObjectiveTimerComplete outside V2_MarchOrders to
-- flip A1 -> F2 and G1 -> F1, log read1, wait 1 s on a one-shot settle timer, log read2, and
-- call the prior MainObjectiveTimerComplete (freeze + stock end) exact once (falling back
-- immediately and once on any refusal, flip error, or timer failure).
-- Battle 2 of Verdun 19:2 (when df.hg.19.2 decodes against signed df.in with A1=F2): flips
-- A1 to F2 before placement (matching Battle 1), probes read-only Check_Structure_Placement
-- (with a single 0.5 s pre-SetObjectiveText settle fallback if territory/fog lags a tick),
-- places three stock horizontal north FIRING_TRENCH_BASIC works (3 x 2 = 6 seats) at
-- surveyed Capturable_Region_Allied_01 sites, and verifies faction, full footprint, capacity,
-- and clear occupant counts so the 4-infantry forward cap can be tested without touching
-- player code or gifting trenches in the normal build.
local armed = require('MapScripts.V2_MarchOrders')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
local VERDUN_D1_KEY = 'df.hg.19.2'
local HG_BUCKET_PREFIX = 'df.hg.b'
local MAX_HG_BUCKETS = 8
local TICKET_KEY = 'df.in'
local BATTLE1_TIMER_S = 45
local SETTLE_DELAY_S = 1
local FIXTURE_SETTLE_S = 0.5
local FIXTURE_CP = 'CAPTURE_POINT_ALLIED_01_000'
local FIXTURE_TYPE = 'FIRING_TRENCH_BASIC'
local FIXTURE_FACING = 269.97802734375
local FIXTURE_HALF_LEN = 960
local FIXTURE_POS_TOL = 5
local FIXTURE_MIN_CAP = 5
local FIXTURE_WORK_CAP = 2
local FIXTURE_REGION = 'Capturable_Region_Allied_01'
local FIXTURE_SITES = {
    { x = -9580, y = -8380 },
    { x = -10060, y = -5980 },
    { x = -6220, y = -4380 },
}

local function emit(text)
    if type(V2Engine) == 'table' and type(V2Engine.Log) == 'function' then
        pcall(V2Engine.Log, 'INFO', 'HG TEST ' .. text)
    end
end

local function stop(reason, need, got)
    emit('stop reason=' .. reason .. ' need=' .. need .. ' got=' .. tostring(got):sub(1, 64))
end

local function read_kv(key, api_reason, read_reason)
    if type(V2Engine) ~= 'table' or type(V2Engine.KV_Get) ~= 'function' then
        stop(
            api_reason,
            'V2Engine.KV_Get',
            type(V2Engine) == 'table' and type(V2Engine.KV_Get) or type(V2Engine)
        )
        return false, nil
    end
    local ok, val, err = pcall(V2Engine.KV_Get, key)
    if not ok or err ~= nil then
        stop(read_reason, 'nil_or_packet', ok and err or val)
        return false, nil
    end
    return true, val
end

local function find_verdun_d1_in_bucket(bucket)
    for line in bucket:gmatch('[^\n]+') do
        if line:match('^HG1:[^:]+:19:2:') then
            return line
        end
    end
    return nil
end

local function read_saved_hg()
    for i = 1, MAX_HG_BUCKETS do
        local ok, bucket = read_kv(HG_BUCKET_PREFIX .. tostring(i), 'kv_api', 'kv_read')
        if not ok then
            return false, nil
        end
        if bucket == nil then
            break
        end
        if type(bucket) ~= 'string' then
            stop('kv_value', 'nil_or_nonempty_string', type(bucket))
            return false, nil
        end
        local found = find_verdun_d1_in_bucket(bucket)
        if found then
            return true, found
        end
    end
    return read_kv(VERDUN_D1_KEY, 'kv_api', 'kv_read')
end

local function missing_saved_hg()
    local ok, val = read_saved_hg()
    if not ok then
        return false
    end
    if val == nil then
        return true
    end
    if type(val) == 'string' and #val > 0 then
        return false
    end
    stop('kv_value', 'nil_or_nonempty_string', type(val))
    return false
end

local function is_verdun_d1_campaign()
    if not PG or PG.IsLoad or Get_Is_Campaign() ~= true then
        return false
    end
    if MapData.CurrentModeStringCheck ~= 'CAMPAIGN' or Get_Is_Human_Attacker() ~= true then
        return false
    end
    if Get_Instance_Name():upper() ~= VERDUN_D1 then
        return false
    end
    return PGServer.Get_Current_Defender_Strategic_Region() == 19
end

local function battle1_eligible()
    return is_verdun_d1_campaign() and missing_saved_hg()
end

local function resolve_factions()
    local a, b = MapData.SideAInfo, MapData.SideBInfo
    if type(a) ~= 'table' or type(b) ~= 'table' or not a.PlayerRef or not b.PlayerRef then
        return nil, nil
    end
    local allied, german
    if a.FactionRef == 'Faction1' and b.FactionRef == 'Faction2' then
        allied, german = a, b
    elseif a.FactionRef == 'Faction2' and b.FactionRef == 'Faction1' then
        allied, german = b, a
    else
        return nil, nil
    end
    if Is_Player_Human(german.PlayerRef) ~= true or Is_Player_Human(allied.PlayerRef) ~= false then
        return nil, nil
    end
    return allied, german
end

local function shorten_timer()
    if not battle1_eligible() then
        return false
    end
    if not resolve_factions() then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return false
    end
    local obj = Phase01_ObjectiveObjects and Phase01_ObjectiveObjects.MainObjective or nil
    if type(obj) ~= 'table' or obj.main_timer_count ~= 1800 then
        stop('timer', '1800', type(obj) == 'table' and obj.main_timer_count or type(obj))
        return false
    end
    obj.main_timer_count = BATTLE1_TIMER_S
    emit('battle1 timer=45')
    return true
end

local function load_hg_modules()
    local ok_mod, hg = pcall(require, 'V2.Mechanics.held_ground')
    local ok_data, hg_data = pcall(require, 'V2.Mechanics.held_groundData')
    if not ok_mod or not ok_data or type(hg) ~= 'table' or type(hg_data) ~= 'table' then
        stop('fixture_module', 'held_ground', ok_mod and hg_data or hg)
        return nil, nil
    end
    return hg, hg_data
end

local function valid_verdun_packet(pkt)
    if type(pkt) ~= 'table' then
        stop('fixture_packet', 'signed_packet', 'invalid')
        return false
    end
    if pkt.region ~= 19 or pkt.depth ~= 2 or pkt.instance ~= VERDUN_D1 or pkt.hq_fell ~= false then
        stop('fixture_packet', 'verdun_d1_intact', tostring(pkt.region) .. ':' .. tostring(pkt.depth))
        return false
    end
    if pkt.holder ~= nil and pkt.holder ~= 'F1' then
        stop('fixture_packet', 'holder_F1', pkt.holder)
        return false
    end
    return true
end

local function load_signed_a1_packet(raw_hg)
    local ok_tk, ticket = read_kv(TICKET_KEY, 'fixture_ticket_api', 'fixture_ticket_read')
    if not ok_tk or type(ticket) ~= 'string' or #ticket == 0 then
        if ok_tk then
            stop('fixture_ticket', 'signed_df_in', type(ticket))
        end
        return nil, nil
    end
    local hg, hg_data = load_hg_modules()
    if not hg then
        return nil, nil
    end
    local pkt = hg.decode_packet(raw_hg, ticket, hg_data)
    if not valid_verdun_packet(pkt) then
        return nil, nil
    end
    if type(pkt.flags) ~= 'table' or pkt.flags.CAPTURE_POINT_ALLIED_01_000 ~= 'F2' then
        return nil, nil
    end
    return pkt, hg
end

local function point_in_region(hg, x, y, region_name)
    local ok, mask = pcall(PGGame.Get_Terrain_Region_Bits_At_Location, x, y)
    if not ok or type(mask) ~= 'number' then
        return false
    end
    local regions = hg.decode_regions(mask, PGGame.Get_Terrain_Region_Name)
    return regions[region_name] == true
end

local function verify_fixture_footprint(ref, site, hg)
    local ax, ay = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
    local dx = type(ax) == 'number' and math.abs(ax - site.x) or nil
    local dy = type(ay) == 'number' and math.abs(ay - site.y) or nil
    if not dx or not dy or dx > FIXTURE_POS_TOL or dy > FIXTURE_POS_TOL then
        stop('fixture_footprint', 'xy_tol_5', tostring(ax) .. ',' .. tostring(ay))
        return false
    end
    if
        not point_in_region(hg, ax, ay, FIXTURE_REGION)
        or not point_in_region(hg, ax - FIXTURE_HALF_LEN, ay, FIXTURE_REGION)
        or not point_in_region(hg, ax + FIXTURE_HALF_LEN, ay, FIXTURE_REGION)
    then
        stop('fixture_footprint', FIXTURE_REGION, tostring(ax) .. ',' .. tostring(ay))
        return false
    end
    return true
end

local function probe_placement(german, site)
    if type(V2Engine) ~= 'table' or type(V2Engine.Check_Structure_Placement) ~= 'function' then
        return nil, nil
    end
    local ok_id, pid = pcall(PGGame.Get_Object_ID, german.PlayerRef)
    if not ok_id or type(pid) ~= 'number' then
        return nil, nil
    end
    local ok_p, valid, reason, code =
        pcall(V2Engine.Check_Structure_Placement, FIXTURE_TYPE, pid, site.x, site.y, FIXTURE_FACING)
    if not ok_p then
        return false, 'probe_err:' .. tostring(valid)
    end
    if valid == true then
        return true, 'ok'
    end
    local detail = tostring(reason or 'refused')
    if code ~= nil then
        detail = detail .. ':' .. tostring(code)
    end
    return false, detail
end

local function create_failure_detail(why, german, site)
    if why ~= nil then
        return why
    end
    local _, probed = probe_placement(german, site)
    return probed or 'nil'
end

local function verify_fixture_work(ref, why, site, allied, german, hg)
    if not ref or PGGame.Is_Object_Valid(ref) ~= true then
        stop('fixture_create', 'valid_ref', create_failure_detail(why, german, site))
        return nil
    end
    if type(PGGame.Get_Object_ID(ref)) ~= 'number' then
        stop('fixture_id', 'number', type(PGGame.Get_Object_ID(ref)))
        return nil
    end
    local kind = PGGame.Get_Object_Type_Name(ref)
    if kind ~= FIXTURE_TYPE then
        stop('fixture_type', FIXTURE_TYPE, kind)
        return nil
    end
    local owner = PGGame.Get_Object_Owner_Player(ref)
    local fac = owner and PGGame.Get_Player_Faction(owner) or nil
    if owner ~= german.PlayerRef or fac ~= 'Faction2' then
        stop('fixture_faction', 'Faction2', fac)
        return nil
    end
    if not verify_fixture_footprint(ref, site, hg) then
        return nil
    end
    local cap = PGGame.Get_Trench_Max_Occupation(ref)
    if type(cap) ~= 'number' or cap ~= FIXTURE_WORK_CAP then
        stop('fixture_cap', tostring(FIXTURE_WORK_CAP), cap)
        return nil
    end
    local occ_g = PGGame.Get_Trench_Occupation(ref, german.PlayerRef)
    local occ_a = PGGame.Get_Trench_Occupation(ref, allied.PlayerRef)
    if occ_g ~= 0 or occ_a ~= 0 then
        stop('fixture_occ', '0,0', tostring(occ_g) .. ',' .. tostring(occ_a))
        return nil
    end
    return cap
end

local function fixture_apis_ready()
    if type(PGServer.Request_Create_Structure) ~= 'function' then
        stop('fixture_api', 'Request_Create_Structure', type(PGServer.Request_Create_Structure))
        return false
    end
    for _, name in ipairs({
        'Get_Object_By_Name',
        'Get_Capture_Point_Owning_Team',
        'Is_Object_Valid',
        'Get_Object_ID',
        'Get_Object_Type_Name',
        'Get_Object_Owner_Player',
        'Get_Player_Faction',
        'Get_Object_X',
        'Get_Object_Y',
        'Get_Terrain_Region_Bits_At_Location',
        'Get_Terrain_Region_Name',
        'Get_Trench_Max_Occupation',
        'Get_Trench_Occupation',
    }) do
        if type(PGGame[name]) ~= 'function' then
            stop('fixture_api', 'PGGame.' .. name, type(PGGame[name]))
            return false
        end
    end
    return true
end

local function flip_fixture_a1(german)
    local cp_a1 = PGGame.Get_Object_By_Name(FIXTURE_CP)
    if not cp_a1 then
        stop('fixture_cp', FIXTURE_CP, 'nil')
        return false
    end
    PGServer.Set_Capture_Point_Owning_Team(cp_a1, german.PlayerRef)
    local team = PGGame.Get_Capture_Point_Owning_Team(cp_a1)
    if german.TeamRef ~= nil and team ~= german.TeamRef then
        stop('fixture_owner', tostring(german.TeamRef), team)
        return false
    end
    emit('battle2 flip A1=F2')
    return true
end

local function place_fixture_sites(allied, german, hg)
    local placed, total_cap = 0, 0
    for _, site in ipairs(FIXTURE_SITES) do
        local ref, why = PGServer.Request_Create_Structure(
            german.PlayerRef,
            FIXTURE_TYPE,
            site.x,
            site.y,
            FIXTURE_FACING,
            false,
            true
        )
        local cap = verify_fixture_work(ref, why, site, allied, german, hg)
        if not cap then
            return false
        end
        placed = placed + 1
        total_cap = total_cap + cap
    end
    if placed ~= #FIXTURE_SITES or total_cap < FIXTURE_MIN_CAP then
        stop(
            'fixture_total',
            tostring(#FIXTURE_SITES) .. '/' .. tostring(FIXTURE_MIN_CAP),
            placed .. '/' .. total_cap
        )
        return false
    end
    emit(
        'battle2 fixture count='
            .. placed
            .. ' cap='
            .. total_cap
            .. ' type='
            .. FIXTURE_TYPE
            .. ' region='
            .. FIXTURE_REGION
    )
    return true
end

local function defer_fixture_placement(state, allied, german, hg, detail)
    if type(Create_Timer) ~= 'function' or type(Start_Timer) ~= 'function' then
        stop('fixture_create', 'valid_ref', detail)
        return false
    end
    local handle = Create_Timer()
    if not handle then
        stop('fixture_create', 'valid_ref', detail)
        return false
    end
    emit('battle2 defer detail=' .. tostring(detail):sub(1, 64))
    local function on_ready()
        if state.fixture_done or state.objective_seen then
            return
        end
        state.fixture_done = true
        state.fixture_timer = nil
        local ok_p, err_p = pcall(place_fixture_sites, allied, german, hg)
        if not ok_p then
            stop('fixture_error', 'ok', err_p)
        end
    end
    local ok_s = pcall(Start_Timer, handle, false, FIXTURE_SETTLE_S, on_ready)
    if not ok_s then
        stop('fixture_create', 'valid_ref', detail)
        return false
    end
    if not state.fixture_done and not state.objective_seen then
        state.fixture_timer = handle
    end
    return true
end

local function maybe_place_b2_fixture(raw_hg, state)
    local allied, german = resolve_factions()
    if not allied or not german then
        return false
    end
    local pkt, hg = load_signed_a1_packet(raw_hg)
    if not pkt or not hg then
        return false
    end
    if not fixture_apis_ready() or not flip_fixture_a1(german) then
        return false
    end
    local probed, detail = probe_placement(german, FIXTURE_SITES[1])
    if probed == false then
        return defer_fixture_placement(state, allied, german, hg, detail)
    end
    state.fixture_done = true
    return place_fixture_sites(allied, german, hg)
end

local function handle_prebattle(state)
    if not is_verdun_d1_campaign() then
        return false
    end
    local ok_kv, raw_hg = read_saved_hg()
    if not ok_kv then
        return false
    end
    if raw_hg == nil then
        return shorten_timer()
    end
    if type(raw_hg) ~= 'string' or #raw_hg == 0 then
        stop('kv_value', 'nil_or_nonempty_string', type(raw_hg))
        return false
    end
    local ok_fx, err_fx = pcall(maybe_place_b2_fixture, raw_hg, state)
    if not ok_fx then
        stop('fixture_error', 'ok', err_fx)
    end
    return false
end

local function arm_state()
    return type(armed) == 'function' and tostring(armed()) or type(armed)
end

local function team_label(team, allied, german)
    if team == nil then
        return 'nil'
    end
    if allied.TeamRef ~= nil and team == allied.TeamRef then
        return 'F1'
    end
    if german.TeamRef ~= nil and team == german.TeamRef then
        return 'F2'
    end
    return tostring(team)
end

local function read_owner(cp, allied, german)
    if type(PGGame) ~= 'table' or type(PGGame.Get_Capture_Point_Owning_Team) ~= 'function' then
        return 'no_api'
    end
    local ok, team = pcall(PGGame.Get_Capture_Point_Owning_Team, cp)
    if not ok then
        return 'err'
    end
    return team_label(team, allied, german)
end

local function log_readback(tag, ctx)
    local a1 = read_owner(ctx.a1, ctx.allied, ctx.german)
    local g1 = read_owner(ctx.g1, ctx.allied, ctx.german)
    emit('battle1 ' .. tag .. ' A1=' .. a1 .. ' G1=' .. g1)
end

local function flip_flank_cps()
    if not battle1_eligible() then
        stop('ineligible', 'verdun_d1_battle1', Get_Instance_Name())
        return nil
    end
    if type(armed) ~= 'function' or armed() ~= true then
        stop('unarmed', 'precache_armed', arm_state())
        return nil
    end
    local allied, german = resolve_factions()
    if not allied or not german then
        stop('seats', 'human_f2_ai_f1', 'mismatch')
        return nil
    end
    local cp_a1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_ALLIED_01_000')
    local cp_g1 = PGGame.Get_Object_By_Name('CAPTURE_POINT_GERMAN_01_000')
    if not cp_a1 or not cp_g1 then
        stop('missing_cp', 'a1_and_g1', (cp_a1 and 'a1' or 'nil') .. ',' .. (cp_g1 and 'g1' or 'nil'))
        return nil
    end
    PGServer.Set_Capture_Point_Owning_Team(cp_a1, german.PlayerRef)
    PGServer.Set_Capture_Point_Owning_Team(cp_g1, allied.PlayerRef)
    local ctx = { a1 = cp_a1, g1 = cp_g1, allied = allied, german = german }
    emit('battle1 flip A1=F2 G1=F1 timer=45 settle=1')
    pcall(log_readback, 'read1', ctx)
    return ctx
end

local function schedule_settle(on_settle)
    if type(Create_Timer) ~= 'function' or type(Start_Timer) ~= 'function' then
        stop('timer_api', 'Create_Timer+Start_Timer', 'missing')
        return nil
    end
    local handle = Create_Timer()
    if not handle then
        stop('timer_handle', 'userdata', type(handle))
        return nil
    end
    Start_Timer(handle, false, SETTLE_DELAY_S, on_settle)
    return handle
end

local function disarm_timer(handle)
    if handle and type(Stop_Timer) == 'function' then
        pcall(Stop_Timer, handle)
    end
end

local function make_complete_runner(state, prior_complete)
    return function(...)
        if not (state.shortened and state.in_battle) then
            return prior_complete(...)
        end
        if state.triggered then
            return
        end
        state.triggered = true
        local argc, args = select('#', ...), { ... }
        local function finish_once()
            if state.completed then
                return
            end
            state.completed = true
            local handle = state.timer_handle
            state.timer_handle = nil
            disarm_timer(handle)
            return prior_complete(unpack(args, 1, argc))
        end
        local ok_flip, ctx = pcall(flip_flank_cps)
        if not ok_flip then
            stop('flip_error', 'ok', ctx)
            return finish_once()
        end
        if type(ctx) ~= 'table' then
            return finish_once()
        end
        local function on_settle()
            if state.completed or not state.in_battle then
                return
            end
            state.timer_handle = nil
            pcall(log_readback, 'read2', ctx)
            finish_once()
        end
        local ok_sched, handle = pcall(schedule_settle, on_settle)
        if not ok_sched or not handle then
            if not ok_sched then
                stop('schedule_error', 'ok', handle)
            end
            return finish_once()
        end
        if not state.completed then
            state.timer_handle = handle
        end
    end
end

local function install()
    local stock_phase = GamePhaseStarted_Handler
    if type(stock_phase) ~= 'function' then
        stop('handler', 'GamePhaseStarted_Handler', type(stock_phase))
        return
    end
    local prior_complete = MainObjectiveTimerComplete
    if type(prior_complete) ~= 'function' then
        stop('complete_handler', 'MainObjectiveTimerComplete', type(prior_complete))
        return
    end
    local state = {
        prebattle_done = false,
        objective_seen = false,
        fixture_done = false,
        fixture_timer = nil,
        shortened = false,
        in_battle = false,
        triggered = false,
        completed = false,
        timer_handle = nil,
    }
    local function disarm_fixture(reason)
        local handle = state.fixture_timer
        state.fixture_timer = nil
        disarm_timer(handle)
        if handle and not state.fixture_done and reason then
            stop('fixture_late', 'pre_objective', reason)
        end
    end
    local function on_phase(data, ...)
        if type(data) == 'table' then
            local name = data.PhaseName
            if name == 'GAME_PHASE_TACTICAL_PRE_BATTLE' and not state.prebattle_done then
                state.prebattle_done = true
                local ok, done = pcall(handle_prebattle, state)
                if not ok then
                    stop('timer_error', 'ok', done)
                end
                state.shortened = ok and done == true
            elseif name == 'GAME_PHASE_TACTICAL_BATTLE' then
                state.objective_seen = true
                disarm_fixture('battle_started')
                if state.shortened and not state.triggered then
                    state.in_battle = true
                end
            elseif state.in_battle and name ~= 'GAME_PHASE_TACTICAL_BATTLE' then
                state.in_battle = false
                disarm_timer(state.timer_handle)
                state.timer_handle = nil
            end
        end
        return ...
    end
    local stock_objective = SetObjectiveText
    if type(stock_objective) == 'function' then
        function SetObjectiveText(...)
            state.objective_seen = true
            disarm_fixture('objective_seen')
            return stock_objective(...)
        end
    end
    function GamePhaseStarted_Handler(data, ...)
        return on_phase(data, stock_phase(data, ...))
    end
    MainObjectiveTimerComplete = make_complete_runner(state, prior_complete)
end

if not pcall(install) then
    stop('install_error', 'ok', 'failed')
end
