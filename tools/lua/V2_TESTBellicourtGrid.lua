-- Private Bellicourt Held Ground Grid TEST wrapper only (Copy 2 skirmish, zero campaign/saves).
-- Loads unmodified MapScripts.V2_BELLICOURT_00 first. Remains strictly passive during initial
-- Pre-Battle (no state on X, no veto, no creation hook) until the player accepts the offered
-- default trench template (HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_01_Continue).
-- After stock places the 6 known player sections and one short settle tick: verifies all 6
-- exact player sites and expected 12 Supply debit (excluding opponent works), marks ONLY
-- CAPTURE_POINT_GERMAN_01_000 (Village X) with V2_HeldGroundNoBuild (positive X readback +
-- explicit false Y readback) + schema-7 V2Engine.Add_Work_Veto_Circle, runs one settled
-- read-only stock-legality probe on the 3 surveyed horizontal Basic sites while veto_active,
-- binds read-only TrenchObjectCreated (logging owner_id to separate AI works), and tears down
-- cleanly on battle start or close.
require('MapScripts.V2_BELLICOURT_00')

local INSTANCE = 'V2_BELLICOURT_00'
local CP_X = 'CAPTURE_POINT_GERMAN_01_000'
local CP_Y = 'CAPTURE_POINT_GERMAN_02_000'
local NOBUILD_STATE = 'V2_HeldGroundNoBuild'
local REGION_G1 = 'Capturable_Region_German_01'
local TEMPLATE_CHOICE = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_01_Continue'
local EXPECTED_TEMPLATE_DEBIT = 12
local TEMPLATE_SETTLE_S = 1.0
local SITE_TOL = 2.0
local VETO_RADIUS = 2200
local WORK_TYPE = 'FIRING_TRENCH_BASIC'
local WORK_FACING = 269.97802734375
local WORK_HALF = 960

-- Exact 6 Central Powers (NORTH) player sites from V2_BELLICOURT_00_TMP_NORTH_000_PLAYER.lua.
local TEMPLATE_SITES = {
    { kind = 'FIRING_TRENCH_BASIC_05', x = 4820, y = 7620 },
    { kind = 'FIRING_TRENCH_BASIC_04', x = 4820, y = 9220 },
    { kind = 'FIRING_TRENCH_BASIC_05', x = 4820, y = -1980 },
    { kind = 'FIRING_TRENCH_BASIC_04', x = 4820, y = -380 },
    { kind = 'FIRING_TRENCH_BASIC_05', x = 4820, y = -9980 },
    { kind = 'FIRING_TRENCH_BASIC_04', x = 4820, y = -8380 },
}

local PROBE_SITES = {
    { name = 'held_x', x = 4340, y = 2020 },
    { name = 'control_home', x = 4340, y = 5220 },
    { name = 'unmarked_y', x = 7700, y = -8380 },
}

local armed = false
local marked_cp = nil
local created_bound = false
local in_battle = false
local template_started = false
local template_settled = false
local settle_timer = nil
local before_supply = -1
local before_ids = {}

local function emit(text)
    if type(V2Engine) == 'table' and type(V2Engine.Log) == 'function' then
        pcall(V2Engine.Log, 'INFO', 'HG GRID ' .. text)
    end
end

local function stop(reason, need, got)
    emit('stop reason=' .. reason .. ' need=' .. need .. ' got=' .. tostring(got):sub(1, 64))
end

local function u32_mask(raw)
    if type(raw) ~= 'number' then
        return -1
    end
    -- Get_Terrain_Region_Bits_At_Location returns a signed 32-bit bitmask (BUG-028).
    return raw < 0 and (raw + 4294967296) or raw
end

local function region_bits_at(x, y)
    local ok, raw = pcall(PGGame.Get_Terrain_Region_Bits_At_Location, x, y)
    if not ok or type(raw) ~= 'number' then
        return -1
    end
    return u32_mask(raw)
end

local function discover_region_bit(target)
    for bit = 0, 31 do
        local ok, name = pcall(PGGame.Get_Terrain_Region_Name, bit)
        if ok and name == target then
            return bit, 2 ^ bit
        end
    end
    return nil, nil
end

local function dist_int(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
end

local function read_supply(player)
    local ok, val = pcall(PGGame.Get_Player_Currency, player)
    return ok and type(val) == 'number' and val or -1
end

local function collect_player_works(player_ref)
    local out = {}
    local set = PGGame.Create_ObjectSet()
    pcall(PGGame.Collect_Objects_By_Classification, set, 'Building')
    for obj in PGGame.ObjectSet_Values(set) do
        local ok_o, owner = pcall(PGGame.Get_Object_Owner_Player, obj)
        if ok_o and owner == player_ref then
            local oid = Get_Object_ID(obj)
            local ok_t, kind = pcall(PGGame.Get_Object_Type_Name, obj)
            local x, y = Get_Object_X(obj), Get_Object_Y(obj)
            if
                type(oid) == 'number'
                and ok_t
                and type(kind) == 'string'
                and type(x) == 'number'
                and type(y) == 'number'
            then
                out[#out + 1] = { id = oid, kind = kind, x = x, y = y }
            end
        end
    end
    return out
end

local function match_template_site(works, used_ids, site)
    for i = 1, #works do
        local w = works[i]
        if
            not before_ids[w.id]
            and not used_ids[w.id]
            and w.kind == site.kind
            and math.abs(w.x - site.x) <= SITE_TOL
            and math.abs(w.y - site.y) <= SITE_TOL
        then
            used_ids[w.id] = true
            return true
        end
    end
    return false
end

local function verify_template_and_debit(ctx)
    local works = collect_player_works(ctx.human.PlayerRef)
    local new_count = 0
    for i = 1, #works do
        if not before_ids[works[i].id] then
            new_count = new_count + 1
        end
    end
    local matched, used_ids = 0, {}
    for i = 1, #TEMPLATE_SITES do
        if match_template_site(works, used_ids, TEMPLATE_SITES[i]) then
            matched = matched + 1
        end
    end
    local after_supply = read_supply(ctx.human.PlayerRef)
    local debit = (before_supply >= 0 and after_supply >= 0) and (before_supply - after_supply) or -1
    emit(
        string.format(
            'template owner_id=%d matched=%d/%d supply_before=%d supply_after=%d debit=%d new_player_works=%d',
            ctx.human_id,
            matched,
            #TEMPLATE_SITES,
            before_supply,
            after_supply,
            debit,
            new_count
        )
    )
    if matched ~= #TEMPLATE_SITES or debit ~= EXPECTED_TEMPLATE_DEBIT then
        stop(
            'template_verify',
            tostring(#TEMPLATE_SITES) .. '_sites_debit_' .. tostring(EXPECTED_TEMPLATE_DEBIT),
            tostring(matched) .. '_debit_' .. tostring(debit)
        )
        return false
    end
    return true
end

local function verify_cp(name, expected_team)
    local ref = Get_Object_By_Name(name)
    if not ref or Is_Object_Valid(ref) ~= true then
        stop('missing_cp', name, ref)
        return nil
    end
    local id = Get_Object_ID(ref)
    local got_name = Get_Object_Name(ref)
    local team = Get_Capture_Point_Owning_Team(ref)
    local x, y = Get_Object_X(ref), Get_Object_Y(ref)
    if got_name ~= name or team ~= expected_team or type(x) ~= 'number' or type(y) ~= 'number' then
        stop('cp_mismatch', name .. ':' .. tostring(expected_team), tostring(got_name) .. ':' .. tostring(team))
        return nil
    end
    return { ref = ref, id = id, team = team, x = x, y = y }
end

local function valid_nonneg_id(v)
    return type(v) == 'number' and v >= 0 and math.floor(v) == v
end

local function check_player_ids(human, ai)
    local ok_h, h_is_human = pcall(Is_Player_Human, human.PlayerRef)
    local ok_a, a_is_human = pcall(Is_Player_Human, ai.PlayerRef)
    if not ok_h or not ok_a or h_is_human ~= true or a_is_human ~= false then
        stop('human_check', 'SideA_human_SideB_ai', tostring(h_is_human) .. '/' .. tostring(a_is_human))
        return nil
    end
    local human_id = Get_Object_ID(human.PlayerRef)
    local ai_id = Get_Object_ID(ai.PlayerRef)
    if not valid_nonneg_id(human_id) or not valid_nonneg_id(ai_id) or ai_id == human_id then
        stop('player_id', 'distinct_nonneg_ids', tostring(human_id) .. '/' .. tostring(ai_id))
        return nil
    end
    return { human = human, human_id = human_id, ai_id = ai_id }
end

local function check_sides_and_players()
    local human = type(MapData) == 'table' and MapData.SideAInfo or nil
    local ai = type(MapData) == 'table' and MapData.SideBInfo or nil
    if type(human) ~= 'table' or type(ai) ~= 'table' then
        stop('sides', 'Faction2_human_vs_Faction1_ai', 'nil')
        return nil
    end
    if
        human.FactionRef ~= 'Faction2'
        or ai.FactionRef ~= 'Faction1'
        or human.TeamRef == nil
        or ai.TeamRef == nil
        or human.TeamRef == ai.TeamRef
    then
        stop('sides', 'Faction2_human_vs_Faction1_ai', human.FactionRef)
        return nil
    end
    return check_player_ids(human, ai)
end

local function check_skirmish_context()
    if Get_Is_Campaign() ~= false then
        stop('mode', 'skirmish', 'campaign')
        return nil
    end
    local inst = Get_Instance_Name()
    if inst ~= INSTANCE then
        stop('instance', INSTANCE, inst)
        return nil
    end
    return check_sides_and_players()
end

local function probe_sites(ctx, cp_x, cp_y)
    local can_check = type(V2Engine) == 'table' and type(V2Engine.Check_Structure_Placement) == 'function'
    local cur = read_supply(ctx.human.PlayerRef)
    local legal_count = 0
    for i = 1, #PROBE_SITES do
        local s = PROBE_SITES[i]
        local mc = region_bits_at(s.x, s.y)
        local ml = region_bits_at(s.x - WORK_HALF, s.y)
        local mr = region_bits_at(s.x + WORK_HALF, s.y)
        local d1 = dist_int(s.x, s.y, cp_x.x, cp_x.y)
        local d2 = dist_int(s.x, s.y, cp_y.x, cp_y.y)
        local chk, why, err = 'na', 'no_api', 'na'
        if can_check then
            -- Check_Structure_Placement evaluates stock placement legality (orig_validate_place),
            -- NOT server live-order veto interception; all three sites must be stock-legal.
            local ok, res, rwhy, rerr =
                pcall(V2Engine.Check_Structure_Placement, WORK_TYPE, ctx.human_id, s.x, s.y, WORK_FACING)
            if ok then
                chk, why, err = tostring(res), tostring(rwhy or 'ok'), tostring(rerr or 0)
                if res == true then
                    legal_count = legal_count + 1
                end
            else
                chk, why = 'err', tostring(res):sub(1, 32)
            end
        end
        emit(
            string.format(
                'site name=%s owner_id=%d x=%d y=%d d_g1=%d d_g2=%d mask=%.0f ends=%.0f/%.0f'
                    .. ' stock_legal=%s stock_why=%s stock_err=%s supply=%d',
                s.name,
                ctx.human_id,
                s.x,
                s.y,
                d1,
                d2,
                mc,
                ml,
                mr,
                chk,
                why,
                err,
                cur
            )
        )
    end
    local all_legal = legal_count == #PROBE_SITES
    emit(
        string.format(
            'stock_probe_summary all_stock_legal=%s legal=%d total=%d supply=%d',
            tostring(all_legal),
            legal_count,
            #PROBE_SITES,
            cur
        )
    )
    if not all_legal then
        stop('stock_illegal', tostring(#PROBE_SITES) .. '_stock_legal', tostring(legal_count))
        return false
    end
    return true
end

local function stop_settle_timer()
    if settle_timer ~= nil and type(Stop_Timer) == 'function' then
        pcall(Stop_Timer, settle_timer)
    end
    settle_timer = nil
end

local function teardown()
    stop_settle_timer()
    if not armed and not marked_cp then
        return
    end
    if marked_cp then
        pcall(PGServer.Remove_Object_State, marked_cp, NOBUILD_STATE)
        marked_cp = nil
    end
    if type(V2Engine) == 'table' and type(V2Engine.Clear_Work_Veto_Circles) == 'function' then
        pcall(V2Engine.Clear_Work_Veto_Circles)
    end
    armed = false
    emit('cleared')
end

local function safe_owner_id(obj)
    local ok_o, owner = pcall(PGGame.Get_Object_Owner_Player, obj)
    if ok_o and owner then
        return Get_Object_ID(owner)
    end
    return -1
end

local function current_human_supply()
    if type(MapData) ~= 'table' or type(MapData.SideAInfo) ~= 'table' then
        return -1
    end
    local human = MapData.SideAInfo.PlayerRef
    return human and read_supply(human) or -1
end

local function on_trench_created(data)
    if not armed or type(data) ~= 'table' or not data.Object then
        return
    end
    local obj = data.Object
    local oid = Get_Object_ID(obj)
    local ok_t, wtype = pcall(PGGame.Get_Object_Type_Name, obj)
    local x, y = Get_Object_X(obj), Get_Object_Y(obj)
    local mask = -1
    if type(x) == 'number' and type(y) == 'number' then
        mask = region_bits_at(x, y)
    end
    emit(
        string.format(
            'created id=%s owner_id=%s type=%s x=%s y=%s mask=%.0f supply=%d',
            tostring(oid),
            tostring(safe_owner_id(obj)),
            ok_t and tostring(wtype) or 'unknown',
            tostring(x),
            tostring(y),
            mask,
            current_human_supply()
        )
    )
end

local function arm_veto(cp_x, bit_g1, mask_g1)
    if type(V2Engine) ~= 'table' or type(V2Engine.Clear_Work_Veto_Circles) ~= 'function' then
        stop('veto_api', 'Clear_Work_Veto_Circles', type(V2Engine))
        return false
    end
    if type(V2Engine.Add_Work_Veto_Circle) ~= 'function' then
        stop('veto_api', 'Add_Work_Veto_Circle', 'missing')
        return false
    end
    local ok_c, cleared = pcall(V2Engine.Clear_Work_Veto_Circles)
    if not ok_c or cleared ~= true then
        stop('veto_clear', 'true', ok_c and cleared or 'error')
        return false
    end
    local ok_a, added, count_or_err = pcall(V2Engine.Add_Work_Veto_Circle, cp_x.x, cp_x.y, VETO_RADIUS, mask_g1)
    emit(
        string.format(
            'veto bit=%d mask=%.0f radius=%d added=%s count=%s',
            bit_g1,
            mask_g1,
            VETO_RADIUS,
            tostring(ok_a and added),
            tostring(count_or_err)
        )
    )
    if not ok_a or added ~= true then
        stop('veto_add', 'true', ok_a and count_or_err or added)
        return false
    end
    return true
end

local function apply_and_verify_state(cp_x, cp_y)
    local ok_s = pcall(PGServer.Add_Object_State, cp_x.ref, NOBUILD_STATE)
    if not ok_s then
        stop('add_state', NOBUILD_STATE, 'error')
        return false
    end
    marked_cp = cp_x.ref
    -- Add_Object_State returns nil even on success; verify positive X readback and explicit false Y.
    local ok_x, x_marked = pcall(PGGame.Is_Object_In_State, cp_x.ref, NOBUILD_STATE)
    if not ok_x or x_marked ~= true then
        stop('state_readback', 'x_true', ok_x and tostring(x_marked) or 'error')
        return false
    end
    local ok_y, y_marked = pcall(PGGame.Is_Object_In_State, cp_y.ref, NOBUILD_STATE)
    if not ok_y or y_marked ~= false then
        stop('crossing_y_state', 'false', ok_y and tostring(y_marked) or 'error')
        return false
    end
    return true
end

local function resolve_target_cps(ctx)
    local cp_x = verify_cp(CP_X, ctx.human.TeamRef)
    if not cp_x then
        return nil, nil
    end
    local cp_y = verify_cp(CP_Y, ctx.human.TeamRef)
    if not cp_y then
        return nil, nil
    end
    if cp_x.id == cp_y.id then
        stop('duplicate_cp', 'distinct_ids', cp_x.id)
        return nil, nil
    end
    return cp_x, cp_y
end

local function bind_post_arm_hooks()
    if not created_bound and type(Register_Global_Signal) == 'function' then
        created_bound = true
        pcall(Register_Global_Signal, 'TrenchObjectCreated', on_trench_created)
    end
    if type(V2Engine) == 'table' and type(V2Engine.On_Before_Cache_Tactical) == 'function' then
        pcall(V2Engine.On_Before_Cache_Tactical, teardown)
    end
end

local function arm_grid_after_template()
    if armed or in_battle then
        return
    end
    local ctx = check_skirmish_context()
    if not ctx or not verify_template_and_debit(ctx) then
        return
    end
    local cp_x, cp_y = resolve_target_cps(ctx)
    if not cp_x or not cp_y then
        return
    end
    local bit_g1, mask_g1 = discover_region_bit(REGION_G1)
    if bit_g1 == nil or mask_g1 == nil then
        stop('region_bit', REGION_G1, 'not_found')
        return
    end
    if not apply_and_verify_state(cp_x, cp_y) or not arm_veto(cp_x, bit_g1, mask_g1) then
        teardown()
        return
    end
    armed = true
    emit(
        string.format(
            'armed cp=%s id=%s team=%s x=%d y=%d bit=%d mask=%.0f x_state=true crossing_y=clear y_x=%d y_y=%d ai_id=%d',
            CP_X,
            tostring(cp_x.id),
            tostring(cp_x.team),
            math.floor(cp_x.x + 0.5),
            math.floor(cp_x.y + 0.5),
            bit_g1,
            mask_g1,
            math.floor(cp_y.x + 0.5),
            math.floor(cp_y.y + 0.5),
            ctx.ai_id
        )
    )
    if not probe_sites(ctx, cp_x, cp_y) then
        teardown()
        return
    end
    bind_post_arm_hooks()
end

local function snapshot_before_template()
    local ctx = check_skirmish_context()
    if not ctx then
        return false
    end
    before_supply = read_supply(ctx.human.PlayerRef)
    local prior = collect_player_works(ctx.human.PlayerRef)
    before_ids = {}
    for i = 1, #prior do
        before_ids[prior[i].id] = true
    end
    emit(string.format('template_begin supply_before=%d prior_works=%d', before_supply, #prior))
    return true
end

local function schedule_template_settle()
    if type(Create_Timer) ~= 'function' or type(Start_Timer) ~= 'function' then
        stop('timer_api', 'Create_Timer/Start_Timer', 'missing')
        return
    end
    local t = Create_Timer()
    settle_timer = t
    Start_Timer(t, false, TEMPLATE_SETTLE_S, function()
        if type(Is_Timer_Active) == 'function' and Is_Timer_Active(t) == true then
            return
        end
        if template_settled or in_battle then
            return
        end
        template_settled = true
        settle_timer = nil
        local ok_arm, err = pcall(arm_grid_after_template)
        if not ok_arm then
            stop('arm_error', 'ok', err)
            pcall(teardown)
        end
    end)
end

-- Wrap BEFORE stock GamePhaseStarted_Handler registers ServerTacticalStrategicScriptEvent_Handler.
local stock_event = ServerTacticalStrategicScriptEvent_Handler
if type(stock_event) == 'function' then
    function ServerTacticalStrategicScriptEvent_Handler(data, ...)
        local should_arm = false
        if
            not template_started
            and not armed
            and not in_battle
            and type(data) == 'table'
            and data.ScriptString == TEMPLATE_CHOICE
        then
            template_started = true
            local ok_s, ready = pcall(snapshot_before_template)
            if not ok_s then
                stop('snapshot_error', 'ok', ready)
            end
            should_arm = ok_s and ready == true
        end
        local r1, r2, r3 = stock_event(data, ...)
        if should_arm then
            pcall(schedule_template_settle)
        end
        return r1, r2, r3
    end
end

local stock_phase = GamePhaseStarted_Handler
if type(stock_phase) == 'function' then
    function GamePhaseStarted_Handler(data, ...)
        local name = type(data) == 'table' and data.PhaseName or nil
        if name == 'GAME_PHASE_TACTICAL_BATTLE' then
            in_battle = true
            pcall(teardown)
        end
        return stock_phase(data, ...)
    end
end
