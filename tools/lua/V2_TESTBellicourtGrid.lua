-- Private Bellicourt Held Ground Grid TEST wrapper only (Copy 2 skirmish, zero campaign/saves).
-- Loads unmodified MapScripts.V2_BELLICOURT_00 first. On Central Powers human skirmish
-- Pre-Battle: discovers Capturable_Region_German_01 live by name (never hardcoding bit index,
-- never changing capture-point ownership), marks ONLY CAPTURE_POINT_GERMAN_01_000 (Village X)
-- with V2_HeldGroundNoBuild + schema-7 V2Engine.Add_Work_Veto_Circle (leaving Crossing Y clear),
-- probes the three surveyed horizontal Basic sites read-only (placing zero works), observes
-- TrenchObjectCreated read-only, and clears both state and veto on battle start or close.
require('MapScripts.V2_BELLICOURT_00')

local INSTANCE = 'V2_BELLICOURT_00'
local CP_X = 'CAPTURE_POINT_GERMAN_01_000'
local CP_Y = 'CAPTURE_POINT_GERMAN_02_000'
local NOBUILD_STATE = 'V2_HeldGroundNoBuild'
local REGION_G1 = 'Capturable_Region_German_01'
local VETO_RADIUS = 2200
local WORK_TYPE = 'FIRING_TRENCH_BASIC'
local WORK_FACING = 269.97802734375
local WORK_HALF = 960
local PROBE_SITES = {
    { name = 'held_x', x = 4340, y = 2020 },
    { name = 'control_home', x = 4340, y = 5220 },
    { name = 'unmarked_y', x = 7700, y = -8380 },
}

local armed = false
local marked_cp = nil
local created_bound = false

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
    local human = type(MapData) == 'table' and MapData.SideAInfo or nil
    local ai = type(MapData) == 'table' and MapData.SideBInfo or nil
    if
        type(human) ~= 'table'
        or type(ai) ~= 'table'
        or human.FactionRef ~= 'Faction2'
        or ai.FactionRef ~= 'Faction1'
        or human.TeamRef == nil
        or ai.TeamRef == nil
        or human.TeamRef == ai.TeamRef
    then
        stop('sides', 'Faction2_human_vs_Faction1_ai', human and human.FactionRef or 'nil')
        return nil
    end
    local ok_h, h_is_human = pcall(Is_Player_Human, human.PlayerRef)
    local ok_a, a_is_human = pcall(Is_Player_Human, ai.PlayerRef)
    if not ok_h or not ok_a or h_is_human ~= true or a_is_human ~= false then
        stop('human_check', 'SideA_human_SideB_ai', tostring(h_is_human) .. '/' .. tostring(a_is_human))
        return nil
    end
    local human_id = Get_Object_ID(human.PlayerRef)
    if type(human_id) ~= 'number' then
        stop('player_id', 'number', human_id)
        return nil
    end
    return { human = human, human_id = human_id }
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
                'site name=%s x=%d y=%d d_g1=%d d_g2=%d mask=%d ends=%d/%d'
                    .. ' stock_legal=%s stock_why=%s stock_err=%s supply=%d',
                s.name,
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

local function teardown()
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

local function on_trench_created(data)
    if not armed or type(data) ~= 'table' or not data.Object then
        return
    end
    local obj = data.Object
    local oid = Get_Object_ID(obj)
    local ok_t, wtype = pcall(PGGame.Get_Object_Type_Name, obj)
    local x, y = Get_Object_X(obj), Get_Object_Y(obj)
    local mask = (type(x) == 'number' and type(y) == 'number') and region_bits_at(x, y) or -1
    local human = type(MapData) == 'table' and MapData.SideAInfo and MapData.SideAInfo.PlayerRef or nil
    local cur = human and read_supply(human) or -1
    emit(
        string.format(
            'created id=%s type=%s x=%s y=%s mask=%d supply=%d',
            tostring(oid),
            ok_t and tostring(wtype) or 'unknown',
            tostring(x),
            tostring(y),
            mask,
            cur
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
            'veto bit=%d mask=%d radius=%d added=%s count=%s',
            bit_g1,
            mask_g1,
            VETO_RADIUS,
            tostring(ok_a and added),
            tostring(count_or_err)
        )
    )
    return ok_a and added == true
end

local function apply_and_verify_state(cp_x, cp_y)
    local ok_s = pcall(PGServer.Add_Object_State, cp_x.ref, NOBUILD_STATE)
    if not ok_s then
        stop('add_state', NOBUILD_STATE, 'error')
        return false
    end
    marked_cp = cp_x.ref
    -- Add_Object_State returns nil even on success; verify positive X readback and Y clear.
    local ok_x, x_marked = pcall(PGGame.Is_Object_In_State, cp_x.ref, NOBUILD_STATE)
    if not ok_x or x_marked ~= true then
        stop('state_readback', 'x_true', ok_x and tostring(x_marked) or 'error')
        return false
    end
    local ok_y, y_marked = pcall(PGGame.Is_Object_In_State, cp_y.ref, NOBUILD_STATE)
    if not ok_y or y_marked == true then
        stop('crossing_y_marked', 'clear', ok_y and tostring(y_marked) or 'error')
        return false
    end
    return true
end

local function arm_grid_test()
    if armed then
        return
    end
    local ctx = check_skirmish_context()
    if not ctx then
        return
    end
    local cp_x = verify_cp(CP_X, ctx.human.TeamRef)
    local cp_y = cp_x and verify_cp(CP_Y, ctx.human.TeamRef) or nil
    if not cp_x or not cp_y or cp_x.id == cp_y.id then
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
            'armed cp=%s id=%s team=%s x=%d y=%d bit=%d mask=%d x_state=true crossing_y=clear y_x=%d y_y=%d',
            CP_X,
            tostring(cp_x.id),
            tostring(cp_x.team),
            math.floor(cp_x.x + 0.5),
            math.floor(cp_x.y + 0.5),
            bit_g1,
            mask_g1,
            math.floor(cp_y.x + 0.5),
            math.floor(cp_y.y + 0.5)
        )
    )
    if not probe_sites(ctx, cp_x, cp_y) then
        teardown()
        return
    end
    if not created_bound and type(Register_Global_Signal) == 'function' then
        created_bound = true
        pcall(Register_Global_Signal, 'TrenchObjectCreated', on_trench_created)
    end
    if type(V2Engine) == 'table' and type(V2Engine.On_Before_Cache_Tactical) == 'function' then
        pcall(V2Engine.On_Before_Cache_Tactical, teardown)
    end
end

local stock_set_objective = SetObjectiveText
if type(stock_set_objective) == 'function' then
    function SetObjectiveText(...)
        local r1, r2, r3 = stock_set_objective(...)
        pcall(arm_grid_test)
        return r1, r2, r3
    end
end

local stock_phase = GamePhaseStarted_Handler
if type(stock_phase) == 'function' then
    function GamePhaseStarted_Handler(data, ...)
        local name = type(data) == 'table' and data.PhaseName or nil
        if name == 'GAME_PHASE_TACTICAL_BATTLE' then
            pcall(teardown)
        end
        return stock_phase(data, ...)
    end
end
