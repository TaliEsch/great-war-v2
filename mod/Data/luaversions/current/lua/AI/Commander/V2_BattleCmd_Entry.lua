-- Live game & simulator entry script for the unified Battle Commander (`new-battle-commander`).
-- Same source runs in both the real game and `tools/sim/replay.py` (no second test copy).
-- Zero forked stock files; all stock manager hook functions are top-level zero-upvalue globals
-- for build-17044257 SaveLoad safety; zero engine-test references (`player_only`-clean).

local function load_modules()
    local ok_stock = pcall(function()
        require('AI.TGWAI')
    end)
    if not ok_stock then
        return {}
    end
    local ok_mods, mods = pcall(function()
        return {
            Data = require('AI.Commander.V2_BattleCmd_Data'),
            Takeover = require('AI.Commander.V2_BattleCmd_Takeover'),
            Core = require('AI.Commander.V2_BattleCmd_Core'),
            Shell = require('AI.Commander.V2_BattleCmd_Shell'),
            Siting = require('AI.Commander.V2_BattleCmd_Siting'),
            Defence = require('AI.Commander.V2_BattleCmd_Defence'),
            Attack = require('AI.Commander.V2_BattleCmd_Attack'),
            SupportData = require('AI.Commander.V2_BattleCmd_SupportData'),
            FireSafety = require('AI.Commander.V2_BattleCmd_FireSafety'),
            AirBalloon = require('AI.Commander.V2_BattleCmd_AirBalloon'),
            FireSupport = require('AI.Commander.V2_BattleCmd_FireSupport'),
            TankCoord = require('AI.Commander.V2_BattleCmd_TankCoord'),
            PrebattleSupport = require('AI.Commander.V2_BattleCmd_PrebattleSupport'),
            SupportBridge = require('AI.Commander.V2_BattleCmd_SupportBridge'),
            UnitTraits = require('AI.V2_Strategies.V2_AI_UnitTraits'),
            UnitTraitsData = require('V2.Mechanics.unit_traitsData'),
        }
    end)
    if not ok_mods or type(mods) ~= 'table' then
        return {}
    end
    if mods.UnitTraits and mods.UnitTraitsData then
        mods.UnitTraits.set_config(mods.UnitTraitsData)
    end
    local ok_ott, ott_mod = pcall(function()
        return require('AI.V2_Strategies.V2_AI_OTTUnitTraits')
    end)
    local ok_ott_d, ott_data = pcall(function()
        return require('V2.Mechanics.ott_unit_traitsData')
    end)
    if ok_ott and type(ott_mod) == 'table' and ok_ott_d and type(ott_data) == 'table' then
        ott_mod.set_config(ott_data)
        mods.OTTUnitTraits = ott_mod
    end
    return mods
end

local MODS = load_modules()
local Data, Takeover, Core = MODS.Data, MODS.Takeover, MODS.Core
local Shell, Siting, Defence, Attack = MODS.Shell, MODS.Siting, MODS.Defence, MODS.Attack
local UnitTraits, OTTUnitTraits = MODS.UnitTraits, MODS.OTTUnitTraits
local SupportData, FireSafety, AirBalloon = MODS.SupportData, MODS.FireSafety, MODS.AirBalloon
local FireSupport, TankCoord = MODS.FireSupport, MODS.TankCoord
local PrebattleSupport, SupportBridge = MODS.PrebattleSupport, MODS.SupportBridge
local SUPPORT_CFG = (SupportData and Data) and SupportData.build_config(Data) or nil

local RUNTIME = {
    inst = nil,
    originals = nil,
    ---@type table<string, any>?
    cmd = nil,
    player_ref = nil,
    player_id = nil,
    timer_id = nil,
    elapsed = 0.0,
    own_flags_initial = {},
    last_own_flags = {},
    last_own_trenches = {},
    own_entrances = {},
    entrances_scanned = false,
    entrances_anchor_missing = false,
    own_hq = nil,
    own_team = nil,
    company_peak_hp = {},
    refs_by_id = {},
    static_meta = {},
    static_meta_n = 0,
    trait_cache = {},
    valid_state_cache = {},
    logged_limit_zero = {},
    own_flag_ids_cache = nil,
    seen_wires = {},
    wire_breaches = {},
    support_rt = nil,
    prebattle_works_done = false,
    prebattle_infantry_bought = false,
    prebattle_reserve_floor = nil,
    held_ground = nil,
    stock_deploy_fallback_used = false,
    in_stock_dm_rescue = false,
    refused_company_types = {},
    reinforce_backoff_until = 0.0,
    last_reinforce_fail = nil,
    ceasefire_offered = false,
}

local function get_global_rpc(name)
    if name == 'AIReturnToDefense' then
        return AIReturnToDefense
    elseif name == 'AIContinueAttacking' then
        return AIContinueAttacking
    elseif name == 'AIRallyUnits' then
        return AIRallyUnits
    elseif name == 'AISendAttack' then
        return AISendAttack
    elseif name == 'AISetEventEnabled' then
        return AISetEventEnabled
    elseif name == 'AISetTargetingPriorities' then
        return AISetTargetingPriorities
    elseif name == 'AIDisableSurrender' then
        return AIDisableSurrender
    elseif name == 'LoadGameplayData' then
        return LoadGameplayData
    end
    return nil
end

local function set_global_rpc(name, fn)
    if name == 'AIReturnToDefense' then
        AIReturnToDefense = fn
    elseif name == 'AIContinueAttacking' then
        AIContinueAttacking = fn
    elseif name == 'AIRallyUnits' then
        AIRallyUnits = fn
    elseif name == 'AISendAttack' then
        AISendAttack = fn
    elseif name == 'AISetEventEnabled' then
        AISetEventEnabled = fn
    elseif name == 'AISetTargetingPriorities' then
        AISetTargetingPriorities = fn
    elseif name == 'AIDisableSurrender' then
        AIDisableSurrender = fn
    elseif name == 'LoadGameplayData' then
        LoadGameplayData = fn
    end
end

local function capture_env_table()
    return {
        AIData = AIData,
        PGAI = PGAI,
        PGGame = PGGame,
        PGServer = PGServer,
        TGWAI = TGWAI,
        Companies = Companies,
        PreBattleManager = PreBattleManager,
        DefenseManager = DefenseManager,
        OffenseManager = OffenseManager,
        AbilityManager = AbilityManager,
        EventManager = EventManager,
        TrenchManager = TrenchManager,
        CompanyBehaviors = CompanyBehaviors,
        rpc_access = { get = get_global_rpc, set = set_global_rpc },
    }
end

if Takeover and type(Takeover.capture_originals) == 'function' then
    RUNTIME.originals = Takeover.capture_originals(capture_env_table())
end

V2_BattleCmd_State = V2_BattleCmd_State or nil

local function dist(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    return math.sqrt(dx * dx + dy * dy)
end

local NON_COMBAT_SUBSTRINGS = {
    'PAWN',
    'DESTROYABLE',
    'INVISIBLE',
    'INDICATOR',
    'EFFECT',
    'VOTER',
    'DUMMY',
    'ABILITY',
    'SPAWNER',
    'PROJECTILE',
    'SPELL',
    'SUPERWEAPON',
    'HARDPOINT',
    'DECAL',
}

local STATES = {
    HQ = { 'HeadQuarters', 'ScoreTrackCapturePointHQ', 'AR_TYPE_TRENCH_HQ' },
    CP = {
        'ScoreTrackCapturePoint',
        'ScoreTrackCapturePointA',
        'ScoreTrackCapturePointB',
        'ScoreTrackCapturePointC',
        'ScoreTrackCapturePointD',
        'ScoreTrackCapturePointE',
        'ScoreTrackCapturePointF',
    },
    COMBAT = {
        'InCombat',
        'TrenchInCombat',
        'HitBySuppression',
        'UnderSniperFire',
        'UnderAntiTankFire',
    },
}

local function is_valid_state_name(st)
    if type(st) ~= 'string' or st == '' then
        return false
    end
    local cached = RUNTIME.valid_state_cache[st]
    if cached ~= nil then
        return cached
    end
    local valid = true
    if type(PGGame) == 'table' and type(PGGame.Is_Object_State_String_Valid) == 'function' then
        local ok, res = pcall(PGGame.Is_Object_State_String_Valid, st)
        valid = ok and res == true
    end
    RUNTIME.valid_state_cache[st] = valid
    return valid
end

local function has_state(ref, st)
    if ref == nil or type(PGGame) ~= 'table' or type(PGGame.Is_Object_In_State) ~= 'function' then
        return false
    end
    if not is_valid_state_name(st) then
        return false
    end
    local ok, res = pcall(PGGame.Is_Object_In_State, ref, st)
    return ok and res == true
end

local function has_any_state(ref, states)
    if ref == nil or type(PGGame) ~= 'table' or type(PGGame.Is_Object_In_State) ~= 'function' then
        return false
    end
    for i = 1, #states do
        if has_state(ref, states[i]) then
            return true
        end
    end
    return false
end

local function is_non_combat_type(upper)
    -- Exempt spawn magnets and HQ spawn structures before scanning because 'PAWN' collides with 'SPAWN'.
    if
        string.find(upper, 'REINFORCEMENT_SPAWN_POINT', 1, true) ~= nil
        or string.find(upper, '_HQ_', 1, true) ~= nil
        or string.find(upper, 'COMMAND_TR', 1, true) ~= nil
    then
        return false
    end
    for i = 1, #NON_COMBAT_SUBSTRINGS do
        if string.find(upper, NON_COMBAT_SUBSTRINGS[i], 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function read_trench_static_fields(ref, upper)
    local is_comm = string.find(upper, 'COMMUNICATION', 1, true) ~= nil
    local tier = string.find(upper, 'ADVANCED', 1, true) and 3
        or (string.find(upper, 'TRIANGLE_TEST', 1, true) and 2 or 1)
    local ok_max, raw_max = pcall(PGGame.Get_Trench_Max_Occupation, ref)
    local max_occ = (ok_max and tonumber(raw_max)) or 2
    local facing = type(PGGame.Get_Object_Facing) == 'function' and (PGGame.Get_Object_Facing(ref) or 90) or 90
    return is_comm, tier, max_occ, facing
end

local function store_static_meta(oid, meta)
    if oid == nil then
        return
    end
    if RUNTIME.static_meta[oid] == nil then
        if RUNTIME.static_meta_n >= 2048 then
            RUNTIME.static_meta = {}
            RUNTIME.static_meta_n = 0
        end
        RUNTIME.static_meta_n = RUNTIME.static_meta_n + 1
    end
    RUNTIME.static_meta[oid] = meta
end

local function is_trench_static_type(upper, cls, is_hq, is_cp)
    if is_hq or is_cp or cls == 'Company' or string.find(upper, 'SPUR', 1, true) ~= nil then
        return false
    end
    return string.find(upper, 'TRENCH', 1, true) ~= nil or string.find(upper, 'BUNKER', 1, true) ~= nil
end

local NON_COMBAT_META = {
    ref = nil,
    cls = nil,
    ot = '',
    upper = '',
    is_non_combat = true,
    is_entrance = false,
    is_hq = false,
    is_cp = false,
    is_trench = false,
    is_comm = false,
    tier = 1,
    max_occ = 2,
    facing = 90,
}

local function detect_hq_meta(ref, upper)
    if string.find(upper, '_HQ_', 1, true) ~= nil or string.find(upper, 'COMMAND_TR', 1, true) ~= nil then
        return true
    end
    return has_any_state(ref, STATES.HQ)
end

local function detect_cp_meta(ref, cls, upper, is_hq)
    if is_hq then
        return false
    end
    if cls == 'CapturePoint' or string.find(upper, 'CAPTURE_POINT', 1, true) ~= nil then
        return true
    end
    return has_any_state(ref, STATES.CP)
end

local function read_static_meta(ref, oid)
    local cached = oid ~= nil and RUNTIME.static_meta[oid] or nil
    if cached ~= nil and cached.ref == ref then
        return cached
    end
    local ot = PGGame.Get_Object_Type_Name(ref) or ''
    local upper = string.upper(ot)
    if is_non_combat_type(upper) then
        return NON_COMBAT_META
    end
    local is_entrance = string.find(upper, 'REINFORCEMENT_SPAWN_POINT', 1, true) ~= nil
    if is_entrance then
        local emeta = {
            ref = ref,
            cls = nil,
            ot = ot,
            upper = upper,
            is_non_combat = false,
            is_entrance = true,
            is_hq = false,
            is_cp = false,
            is_trench = false,
            is_comm = false,
            tier = 1,
            max_occ = 2,
            facing = 90,
        }
        store_static_meta(oid, emeta)
        return emeta
    end
    local cls = PGGame.Get_Object_Classification(ref)
    local is_hq = detect_hq_meta(ref, upper)
    local is_cp = detect_cp_meta(ref, cls, upper, is_hq)
    local is_trench = is_trench_static_type(upper, cls, is_hq, is_cp)
    local is_comm, tier, max_occ, facing = false, 1, 2, 90
    if is_trench then
        is_comm, tier, max_occ, facing = read_trench_static_fields(ref, upper)
    end
    local meta = {
        ref = ref,
        cls = cls,
        ot = ot,
        upper = upper,
        is_non_combat = false,
        is_entrance = false,
        is_hq = is_hq,
        is_cp = is_cp,
        is_trench = is_trench,
        is_comm = is_comm,
        tier = tier,
        max_occ = max_occ,
        facing = facing,
    }
    store_static_meta(oid, meta)
    return meta
end

local function evict_object_caches(oid)
    RUNTIME.company_peak_hp[oid] = nil
    RUNTIME.trait_cache[oid] = nil
    if RUNTIME.static_meta[oid] ~= nil then
        RUNTIME.static_meta[oid] = nil
        RUNTIME.static_meta_n = math.max(0, RUNTIME.static_meta_n - 1)
    end
    local rt = RUNTIME.support_rt
    if rt ~= nil then
        rt.prev_pos[oid] = nil
        rt.watched_enemy_arty[oid] = nil
    end
end

local function cache_object_ref(oid, ref)
    if oid == nil or ref == nil then
        return
    end
    local prev = RUNTIME.refs_by_id[oid]
    if prev ~= nil and prev ~= ref then
        evict_object_caches(oid)
    end
    RUNTIME.refs_by_id[oid] = ref
end

local function prune_dead_caches()
    for oid, ref in pairs(RUNTIME.refs_by_id) do
        if ref == nil or not PGGame.Is_Object_Valid(ref) or has_state(ref, 'Dead') then
            RUNTIME.refs_by_id[oid] = nil
            evict_object_caches(oid)
        end
    end
    for oid in pairs(RUNTIME.company_peak_hp) do
        if RUNTIME.refs_by_id[oid] == nil then
            RUNTIME.company_peak_hp[oid] = nil
        end
    end
    for oid in pairs(RUNTIME.trait_cache) do
        if RUNTIME.refs_by_id[oid] == nil then
            RUNTIME.trait_cache[oid] = nil
        end
    end
    for oid in pairs(RUNTIME.static_meta) do
        if RUNTIME.refs_by_id[oid] == nil then
            RUNTIME.static_meta[oid] = nil
            RUNTIME.static_meta_n = math.max(0, RUNTIME.static_meta_n - 1)
        end
    end
end

local function is_alive_obj(ref)
    return ref ~= nil and PGGame.Is_Object_Valid(ref) and not has_state(ref, 'Dead')
end

local function resolve_object_ref(oid)
    if oid == nil then
        return nil
    end
    local cached = RUNTIME.refs_by_id[oid]
    if is_alive_obj(cached) then
        return cached
    end
    if type(PGGame.Get_Object_By_ID) == 'function' then
        local ok, ref = pcall(PGGame.Get_Object_By_ID, oid)
        if ok and is_alive_obj(ref) then
            cache_object_ref(oid, ref)
            return ref
        end
    end
    return nil
end

local function live_aidata()
    local env = type(RUNTIME.inst) == 'table' and RUNTIME.inst.env or nil
    if type(env) == 'table' and type(env.AIData) == 'table' then
        return env.AIData
    end
    return type(AIData) == 'table' and AIData or nil
end

local function get_ai_player()
    if RUNTIME.player_ref ~= nil and PGGame.Is_Object_Valid(RUNTIME.player_ref) then
        return RUNTIME.player_ref
    end
    local gd = live_aidata()
    if gd ~= nil and gd.AIPlayer ~= nil then
        RUNTIME.player_ref = gd.AIPlayer
        return gd.AIPlayer
    end
    if RUNTIME.player_id ~= nil then
        local p = resolve_object_ref(RUNTIME.player_id)
        if p ~= nil then
            RUNTIME.player_ref = p
            return p
        end
    end
    if type(PGAI) == 'table' and type(PGAI.Get_Local_Player) == 'function' then
        local ok, p = pcall(PGAI.Get_Local_Player)
        if ok and p ~= nil then
            RUNTIME.player_ref = p
            return p
        end
    end
    return nil
end

local function drain_object_set(set)
    local out = {}
    if set == nil or type(PGGame) ~= 'table' then
        return out
    end
    local it = PGGame.ObjectSet_Values(set)
    if type(it) == 'function' then
        for obj in it do
            out[#out + 1] = obj
        end
    elseif type(it) == 'table' then
        return it
    end
    return out
end

local function list_player_objects(player_ref)
    if player_ref == nil or type(PGGame) ~= 'table' then
        return {}
    end
    local set = PGGame.Create_ObjectSet()
    PGGame.Collect_Player_Objects(set, player_ref)
    return drain_object_set(set)
end

local function collect_techs(player_ref)
    local techs = {}
    if player_ref == nil or not Data then
        return techs
    end
    for _, key in pairs(Data.TECHS) do
        if has_state(player_ref, key) then
            techs[key] = true
        end
    end
    return techs
end

local function classify_trench_row(ref, oid, meta, player_ref, hq_y)
    local ok_occ, raw_occ = pcall(PGGame.Get_Trench_Occupation, ref, player_ref)
    local occ = (ok_occ and tonumber(raw_occ)) or 0
    local tx = PGGame.Get_Object_X(ref)
    local ty = PGGame.Get_Object_Y(ref)
    local from_hq = hq_y ~= nil and math.abs(ty - hq_y) or 3500
    local upper = meta.upper or ''
    local is_angled = string.find(upper, '_01', 1, true) ~= nil
        or string.find(upper, '_02', 1, true) ~= nil
        or string.find(upper, '_04', 1, true) ~= nil
        or string.find(upper, '_05', 1, true) ~= nil
    return {
        id = oid,
        x = tx,
        y = ty,
        facing = meta.facing,
        tier = meta.tier,
        obj_type = meta.ot,
        is_comm = meta.is_comm,
        is_angled = is_angled,
        is_front = (not meta.is_comm) and from_hq >= 3200,
        free_slots = math.max(0, meta.max_occ - occ),
    }
end

local function company_hp_frac(ref, oid, hp)
    local cur = tonumber(hp) or 0
    local max_hp = nil
    if ref ~= nil and type(PGGame.Get_Company_Max_Health) == 'function' then
        local ok_m, raw_m = pcall(PGGame.Get_Company_Max_Health, ref)
        local n_m = ok_m and tonumber(raw_m) or nil
        if n_m ~= nil and n_m > 0 then
            max_hp = n_m
        end
    end
    if max_hp ~= nil then
        local peak = math.max(max_hp, cur, 1.0)
        if oid ~= nil then
            RUNTIME.company_peak_hp[oid] = peak
        end
        return cur / peak
    end
    if oid == nil then
        return cur > 0 and 1.0 or 0.0
    end
    local prev = RUNTIME.company_peak_hp[oid] or cur
    local peak = math.max(prev, cur, 1.0)
    RUNTIME.company_peak_hp[oid] = peak
    return cur / peak
end

local function is_light_artillery_name(upper)
    return string.find(upper, 'LIGHT', 1, true) ~= nil
        or string.find(upper, '_75', 1, true) ~= nil
        or string.find(upper, '18PDR', 1, true) ~= nil
        or string.find(upper, 'FK96', 1, true) ~= nil
end

local function fallback_company_role(upper)
    if string.find(upper, 'ARTY', 1, true) or string.find(upper, 'ARTILLERY', 1, true) then
        return 'artillery', is_light_artillery_name(upper), false
    end
    if string.find(upper, 'TANK', 1, true) then
        return 'tank', false, false
    end
    if string.find(upper, 'AIRCRAFT', 1, true) or string.find(upper, 'BOMBER', 1, true) then
        return 'support', false, false
    end
    return 'infantry', false, string.find(upper, 'STORMTROOPER', 1, true) ~= nil
end

local function classify_company_role(ref, upper)
    if UnitTraits and type(UnitTraits.get_profile) == 'function' then
        local ok, prof = pcall(UnitTraits.get_profile, PGGame, live_aidata(), ref, RUNTIME.trait_cache)
        if ok and type(prof) == 'table' then
            local tags = type(prof.tags) == 'table' and prof.tags or {}
            local role = prof.role or 'infantry'
            local is_light = tags.light_arty == true
                or (role == 'artillery' and tags.heavy_arty ~= true and is_light_artillery_name(upper))
            return role, is_light, tags.storm == true
        end
    end
    return fallback_company_role(upper)
end

local function append_own_company(ref, oid, upper, own_cos, mobile_guns)
    local hp = PGGame.Get_Company_Health(ref) or 0
    local role, is_light = classify_company_role(ref, upper)
    if role == 'artillery' and is_light then
        mobile_guns[#mobile_guns + 1] = { id = oid, x = PGGame.Get_Object_X(ref), y = PGGame.Get_Object_Y(ref) }
    elseif role == 'infantry' or role == 'tank' then
        local occ_ref = PGGame.Get_Trench_Occupied_By_Company(ref)
        own_cos[#own_cos + 1] = {
            id = oid,
            x = PGGame.Get_Object_X(ref),
            y = PGGame.Get_Object_Y(ref),
            hp = company_hp_frac(ref, oid, hp),
            occupied_trench_id = occ_ref and PGGame.Get_Object_ID(occ_ref) or nil,
            under_fire = has_any_state(ref, STATES.COMBAT),
            suppressed = has_state(ref, 'UnderSuppression'),
            is_tank = role == 'tank',
        }
    end
end

local function resolve_player_team(player_ref)
    if player_ref == nil or type(PGGame.Get_Player_Team_ID) ~= 'function' then
        return nil
    end
    local ok_t, pt = pcall(PGGame.Get_Player_Team_ID, player_ref)
    if ok_t and type(pt) == 'number' and pt >= 0 then
        return pt
    end
    return nil
end

local function record_own_capture_point(ref, oid, own_flags, player_ref)
    local row = { id = oid, x = PGGame.Get_Object_X(ref), y = PGGame.Get_Object_Y(ref) }
    local team = PGGame.Get_Capture_Point_Owning_Team(ref)
    if RUNTIME.own_team == nil then
        local pt = resolve_player_team(player_ref)
        if pt ~= nil then
            RUNTIME.own_team = pt
        elseif team ~= nil and team ~= 0 then
            RUNTIME.own_team = team
        end
    end
    if RUNTIME.own_team == nil or team == RUNTIME.own_team then
        own_flags[#own_flags + 1] = row
        if oid ~= nil then
            if RUNTIME.own_flags_initial[oid] == nil then
                RUNTIME.own_flag_ids_cache = nil
            end
            RUNTIME.own_flags_initial[oid] = row
        end
    end
end

local function record_own_entrance(own_entrances, oid, ref)
    own_entrances[#own_entrances + 1] = {
        id = oid,
        x = PGGame.Get_Object_X(ref),
        y = PGGame.Get_Object_Y(ref),
    }
end

local function update_side_hq(ref, hq_y, hq_found_now)
    local hx, hy = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
    RUNTIME.own_hq = { x = hx, y = hy }
    if hq_y ~= hy then
        return hy, true
    end
    return hq_y, hq_found_now
end

local ENTRANCES = {}

function ENTRANCES.append_unique(list, seen, ref)
    if ref == nil or not is_alive_obj(ref) then
        return
    end
    local oid = PGGame.Get_Object_ID(ref)
    if oid ~= nil and seen[oid] then
        return
    end
    local meta = read_static_meta(ref, oid)
    if not meta.is_entrance then
        return
    end
    if oid ~= nil then
        seen[oid] = true
    end
    list[#list + 1] = {
        id = oid,
        x = PGGame.Get_Object_X(ref),
        y = PGGame.Get_Object_Y(ref),
    }
end

function ENTRANCES.scan_via_set(list, seen, fn, arg)
    if type(fn) ~= 'function' or type(PGGame.Create_ObjectSet) ~= 'function' then
        return
    end
    local set = PGGame.Create_ObjectSet()
    if pcall(fn, set, arg) then
        local objs = drain_object_set(set)
        for i = 1, #objs do
            ENTRANCES.append_unique(list, seen, objs[i])
        end
    end
end

function ENTRANCES.scan_all_players(list, seen)
    if type(PGGame.Get_Players) ~= 'function' or type(PGGame.Create_ObjectSet) ~= 'function' then
        return
    end
    local pset = PGGame.Create_ObjectSet()
    if not pcall(PGGame.Get_Players, pset) then
        return
    end
    local plist = drain_object_set(pset)
    for p = 1, #plist do
        if plist[p] ~= nil and PGGame.Is_Object_Valid(plist[p]) then
            local objs = list_player_objects(plist[p])
            for i = 1, #objs do
                ENTRANCES.append_unique(list, seen, objs[i])
            end
        end
    end
end

function ENTRANCES.filter_own_side(raw, anchor_y)
    if #raw == 0 or anchor_y == nil then
        return raw
    end
    local min_y, max_y = 1e18, -1e18
    for i = 1, #raw do
        local ey = tonumber(raw[i].y)
        if ey ~= nil then
            if ey < min_y then
                min_y = ey
            end
            if ey > max_y then
                max_y = ey
            end
        end
    end
    if max_y - min_y < 2000 then
        return raw
    end
    local mid_y = (min_y + max_y) * 0.5
    local own_sign = anchor_y - mid_y
    local kept = {}
    for i = 1, #raw do
        local ey = tonumber(raw[i].y) or mid_y
        if (ey - mid_y) * own_sign >= 0 then
            kept[#kept + 1] = raw[i]
        end
    end
    return #kept > 0 and kept or raw
end

function ENTRANCES.merge_seed(raw, seen, seed_entrances)
    for i = 1, #(seed_entrances or {}) do
        local e = seed_entrances[i]
        if e.id == nil or not seen[e.id] then
            if e.id ~= nil then
                seen[e.id] = true
            end
            raw[#raw + 1] = e
        end
    end
end

function ENTRANCES.collect_world(seed_entrances, own_hq, own_flags)
    local has_anchor = own_hq ~= nil or #(own_flags or {}) > 0
    if RUNTIME.entrances_scanned and (not RUNTIME.entrances_anchor_missing or not has_anchor) then
        return RUNTIME.own_entrances
    end
    local raw, seen = {}, {}
    ENTRANCES.scan_via_set(raw, seen, PGGame.Collect_Objects_By_Type, 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT')
    if #raw == 0 then
        ENTRANCES.scan_via_set(raw, seen, PGGame.Collect_Objects_By_Classification, 'Building')
        ENTRANCES.scan_via_set(raw, seen, PGGame.Collect_Objects_By_Classification, 'Marker')
    end
    if #raw == 0 then
        ENTRANCES.scan_all_players(raw, seen)
    end
    ENTRANCES.merge_seed(raw, seen, seed_entrances)
    local anchor_y = own_hq and own_hq.y or (own_flags and own_flags[1] and own_flags[1].y or nil)
    RUNTIME.entrances_scanned = true
    RUNTIME.entrances_anchor_missing = not has_anchor
    return ENTRANCES.filter_own_side(raw, anchor_y)
end

local function hydrate_hq_and_flags_from_aidata(player_ref, own_flags, hq_y, hq_found_now)
    local gd = live_aidata()
    if gd == nil then
        return hq_y, hq_found_now
    end
    if RUNTIME.own_hq == nil and gd.MyHQTrench ~= nil and is_alive_obj(gd.MyHQTrench) then
        hq_y, hq_found_now = update_side_hq(gd.MyHQTrench, hq_y, hq_found_now)
    end
    if #own_flags == 0 and type(gd.MyControlPoints) == 'table' then
        for i = 1, #gd.MyControlPoints do
            local cp = gd.MyControlPoints[i]
            if cp ~= nil and is_alive_obj(cp) then
                local oid = PGGame.Get_Object_ID(cp)
                local meta = read_static_meta(cp, oid)
                if not meta.is_hq then
                    cache_object_ref(oid, cp)
                    record_own_capture_point(cp, oid, own_flags, player_ref)
                end
            end
        end
    end
    return hq_y, hq_found_now
end

local function collect_side_entities(player_ref)
    local own_cos, own_trs, own_flags, mobile_guns, own_entrances = {}, {}, {}, {}, {}
    if RUNTIME.own_team == nil then
        RUNTIME.own_team = resolve_player_team(player_ref)
    end
    local objs = list_player_objects(player_ref)
    local hq_y = RUNTIME.own_hq and RUNTIME.own_hq.y or nil
    local hq_found_now = false
    for i = 1, #objs do
        local ref = objs[i]
        if is_alive_obj(ref) then
            local oid = PGGame.Get_Object_ID(ref)
            cache_object_ref(oid, ref)
            local meta = read_static_meta(ref, oid)
            if meta.is_hq then
                hq_y, hq_found_now = update_side_hq(ref, hq_y, hq_found_now)
            end
            if meta.is_entrance then
                record_own_entrance(own_entrances, oid, ref)
            elseif meta.is_cp then
                record_own_capture_point(ref, oid, own_flags, player_ref)
            elseif meta.cls == 'Company' then
                append_own_company(ref, oid, meta.upper, own_cos, mobile_guns)
            elseif meta.is_trench then
                own_trs[#own_trs + 1] = classify_trench_row(ref, oid, meta, player_ref, hq_y)
            end
        end
    end
    hq_y, hq_found_now = hydrate_hq_and_flags_from_aidata(player_ref, own_flags, hq_y, hq_found_now)
    if hq_found_now and hq_y ~= nil then
        for i = 1, #own_trs do
            local tr = own_trs[i]
            tr.is_front = (not tr.is_comm) and math.abs(tr.y - hq_y) >= 3200
        end
    end
    RUNTIME.own_entrances = ENTRANCES.collect_world(own_entrances, RUNTIME.own_hq, own_flags)
    return own_cos, own_trs, own_flags, mobile_guns
end

local function can_see_xy(player_ref, x, y)
    if player_ref == nil or x == nil or y == nil or type(PGServer.Can_See_Position) ~= 'function' then
        return false
    end
    local ok, vis = pcall(PGServer.Can_See_Position, player_ref, x, y)
    return ok and vis == true
end

local function can_see_enemy_ref(ref, x, y)
    local player = get_ai_player()
    if player == nil or x == nil or y == nil then
        return false
    end
    if has_state(ref, 'IsInBrush') then
        return false
    end
    return can_see_xy(player, x, y)
end

local function classify_enemy_weapon_flags(ot)
    local is_fort = string.find(ot, 'FORT_', 1, true) ~= nil
    local is_turret = string.find(ot, 'TURRET_', 1, true) ~= nil
    local is_mg = string.find(ot, 'SPUR_MG', 1, true) ~= nil
        or string.find(ot, 'TURRET_MG', 1, true) ~= nil
        or (
            is_fort
            and (string.find(ot, 'MACHINE_GUN', 1, true) ~= nil or string.find(ot, '_MG', 1, true) ~= nil)
        )
    local is_mortar = string.find(ot, 'MORTAR', 1, true) ~= nil
    local is_wire = string.find(ot, 'BARBWIRE', 1, true) ~= nil
        or string.find(ot, 'RAZORWIRE', 1, true) ~= nil
        or string.find(ot, 'BARB_WIRE', 1, true) ~= nil
        or string.find(ot, 'RAZOR_WIRE', 1, true) ~= nil
    local is_at = (not is_mg) and (string.find(ot, 'CANNON', 1, true) ~= nil or (is_fort and not is_mortar))
    local los_only = is_turret and not is_fort
    return is_mg, is_mortar, is_wire, is_at, los_only
end

local ENEMY = {}

function ENEMY.is_hard_trench(meta)
    return meta.tier == 3
        or string.find(meta.upper, 'CONCRETE', 1, true) ~= nil
        or string.find(meta.upper, 'BUNKER', 1, true) ~= nil
end

function ENEMY.is_company_trenched(ref)
    local ok_tr, tr_ref = pcall(PGGame.Get_Trench_Occupied_By_Company, ref)
    return ok_tr and tr_ref ~= nil and is_alive_obj(tr_ref)
end

function ENEMY.record_static_weapon(ref, oid, ot, x, y, visible, is_mg, is_mortar, is_wire, is_at, bag)
    local suppressed = visible and has_state(ref, 'UnderSuppression')
    bag.enemy_weapons[#bag.enemy_weapons + 1] = {
        id = oid,
        x = x,
        y = y,
        is_mg = is_mg,
        is_concrete = string.find(ot, 'CONCRETE', 1, true) ~= nil,
        is_mortar = is_mortar,
        is_wire = is_wire,
        is_at_cannon = is_at,
        suppressed = suppressed,
    }
    if visible and (is_mg or is_at) then
        bag.raw_enemies[#bag.raw_enemies + 1] = {
            id = oid,
            x = x,
            y = y,
            hp = 1.0,
            kind = is_mg and 'mg' or 'at_cannon',
            is_mg = is_mg,
            is_static = true,
            suppressed = suppressed,
        }
    end
end

local function classify_enemy_static(ref, oid, meta, bag)
    local x, y = PGGame.Get_Object_X(ref), PGGame.Get_Object_Y(ref)
    if meta.is_hq then
        bag.enemy_hq = { id = oid, x = x, y = y }
        return
    end
    if meta.is_trench then
        local visible = can_see_xy(get_ai_player(), x, y)
        local is_hard = ENEMY.is_hard_trench(meta)
        local row = {
            id = oid,
            x = x,
            y = y,
            tier = is_hard and 3 or meta.tier,
            is_concrete = is_hard,
            is_comm = meta.is_comm,
            visible = visible,
        }
        if visible then
            bag.all_trs[#bag.all_trs + 1] = row
        end
        bag.enemy_trs[#bag.enemy_trs + 1] = row
        return
    end
    local ot = meta.upper
    local is_mg, is_mortar, is_wire, is_at, los_only = classify_enemy_weapon_flags(ot)
    if not (is_mg or is_mortar or is_wire or is_at) then
        return
    end
    local visible = can_see_enemy_ref(ref, x, y)
    if los_only and not visible then
        return
    end
    if is_wire and oid ~= nil then
        bag.live_wire_ids[oid] = true
        RUNTIME.seen_wires[oid] = { id = oid, x = x, y = y }
    end
    ENEMY.record_static_weapon(ref, oid, ot, x, y, visible, is_mg, is_mortar, is_wire, is_at, bag)
end

local function inspect_enemy_object(ref, own_team, bag)
    if has_state(ref, 'Dead') then
        return 0
    end
    local oid = PGGame.Get_Object_ID(ref)
    cache_object_ref(oid, ref)
    local meta = read_static_meta(ref, oid)
    if meta.is_non_combat then
        return 0
    end
    if meta.is_cp then
        if own_team == nil or PGGame.Get_Capture_Point_Owning_Team(ref) ~= own_team then
            local frow = { id = oid, x = PGGame.Get_Object_X(ref), y = PGGame.Get_Object_Y(ref) }
            bag.enemy_flags[#bag.enemy_flags + 1] = frow
            if oid ~= nil and RUNTIME.own_flags_initial[oid] then
                bag.lost_targets[#bag.lost_targets + 1] = {
                    id = oid,
                    kind = 'flag',
                    x = frow.x,
                    y = frow.y,
                    enemy_disordered = true,
                }
            end
            return 1
        end
    elseif meta.cls == 'Company' then
        local role, _, is_storm = classify_company_role(ref, meta.upper)
        if role == 'infantry' or role == 'tank' then
            local hp = PGGame.Get_Company_Health(ref) or 0
            bag.raw_enemies[#bag.raw_enemies + 1] = {
                id = oid,
                x = PGGame.Get_Object_X(ref),
                y = PGGame.Get_Object_Y(ref),
                hp = company_hp_frac(ref, oid, hp),
                kind = role == 'tank' and 'tank' or 'company',
                is_tank = role == 'tank',
                is_stormtrooper = is_storm,
                trenched = ENEMY.is_company_trenched(ref),
            }
        end
    else
        classify_enemy_static(ref, oid, meta, bag)
    end
    return 0
end

local function is_hostile_combat_player(p)
    if type(PGGame.Get_Player_Faction) == 'function' then
        local ok_f, fac = pcall(PGGame.Get_Player_Faction, p)
        if ok_f and type(fac) == 'string' and fac ~= 'Faction1' and fac ~= 'Faction2' then
            return false
        end
    end
    local pt = resolve_player_team(p)
    if RUNTIME.own_team ~= nil and pt ~= nil and pt == RUNTIME.own_team then
        return false
    end
    return true
end

local function collect_enemy_players(own_pid)
    local out, seen = {}, {}
    local function add_if_enemy(p)
        if p ~= nil and PGGame.Is_Object_Valid(p) and is_hostile_combat_player(p) then
            local pid = PGGame.Get_Object_ID(p)
            if pid ~= nil and pid ~= own_pid and not seen[pid] then
                seen[pid] = true
                out[#out + 1] = p
            end
        end
    end
    local gd = live_aidata()
    if gd ~= nil then
        add_if_enemy(gd.HumanPlayer)
        add_if_enemy(gd.AIPlayer)
    end
    if #out == 0 and type(PGGame.Get_Players) == 'function' then
        local pset = PGGame.Create_ObjectSet()
        if pcall(PGGame.Get_Players, pset) then
            local plist = drain_object_set(pset)
            for i = 1, #plist do
                add_if_enemy(plist[i])
            end
        end
    end
    if #out == 0 and type(PGGame.Get_First_Player_Of_Faction) == 'function' then
        for fac = 1, 2 do
            local ok, p = pcall(PGGame.Get_First_Player_Of_Faction, fac)
            if ok then
                add_if_enemy(p)
            end
        end
    end
    return out
end

local function update_wire_breaches(live_wire_ids)
    for wid, rec in pairs(RUNTIME.seen_wires) do
        if not live_wire_ids[wid] then
            RUNTIME.wire_breaches[#RUNTIME.wire_breaches + 1] = {
                id = rec.id,
                x = rec.x,
                y = rec.y,
                safe = true,
            }
            RUNTIME.seen_wires[wid] = nil
        end
    end
end

local function collect_enemy_and_flags(own_pid, own_team, own_trs)
    local bag = {
        raw_enemies = {},
        lost_targets = {},
        all_trs = {},
        enemy_trs = {},
        enemy_flags = {},
        enemy_weapons = {},
        live_wire_ids = {},
        enemy_hq = nil,
    }
    for i = 1, #own_trs do
        bag.all_trs[i] = own_trs[i]
    end
    local enemy_flags_held = 0
    local players = collect_enemy_players(own_pid)
    for p_idx = 1, #players do
        local objs = list_player_objects(players[p_idx])
        for i = 1, #objs do
            if is_alive_obj(objs[i]) then
                enemy_flags_held = enemy_flags_held + inspect_enemy_object(objs[i], own_team, bag)
            end
        end
    end
    update_wire_breaches(bag.live_wire_ids)
    return bag, enemy_flags_held
end

local function pick_rear_trench(own_trs, hq)
    if not hq or #own_trs == 0 then
        return own_trs[1]
    end
    local best, best_d = nil, 1e18
    for i = 1, #own_trs do
        local tr = own_trs[i]
        if not tr.is_comm then
            local d = dist(tr.x, tr.y, hq.x, hq.y)
            if d < best_d then
                best_d = d
                best = tr
            end
        end
    end
    return best or own_trs[1]
end

local function read_extra_infantry_reserves()
    if not (UnitTraits and type(UnitTraits.count_extra_reserves) == 'function') then
        return 0
    end
    local ok_e, extra = pcall(UnitTraits.count_extra_reserves, PGGame, live_aidata())
    if ok_e and type(extra) == 'number' and extra > 0 then
        return math.floor(extra)
    end
    return 0
end

local CATALOG = {
    F2_INF = {
        { unit = 'COMPANY_INFANTRY_GERMAN', attr = 'InfantryCompanyGermanCount' },
        { unit = 'COMPANY_INFANTRY_GERMAN_ELITE', attr = 'EliteCompanyGermanCount' },
        { unit = 'COMPANY_INFANTRY_GERMAN_CONSCRIPT', attr = 'ConscriptCompanyGermanCount' },
        { unit = 'COMPANY_INFANTRY_BAVARIAN', attr = 'InfantryCompanyBavarianCount' },
        { unit = 'COMPANY_INFANTRY_PIONEER', attr = 'InfantryCompanyPioneerCount' },
        { unit = 'COMPANY_INFANTRY_JAEGER_ELITE', attr = 'InfantryCompanyJaegerCount' },
        { unit = 'COMPANY_INFANTRY_GERMAN_GRENADIER', attr = 'InfantryCompanyGrenadierCount' },
        { unit = 'COMPANY_INFANTRY_GERMAN_STORMTROOPER', attr = 'InfantryCompanyStormtrooperCount' },
    },
    F1_INF = {
        { unit = 'COMPANY_INFANTRY_BRITISH', attr = 'InfantryCompanyBritishCount' },
        { unit = 'COMPANY_INFANTRY_FRENCH', attr = 'InfantryCompanyFrenchCount' },
        { unit = 'COMPANY_INFANTRY_AMERICAN', attr = 'InfantryCompanyAmericanCount' },
        { unit = 'COMPANY_INFANTRY_CANADIAN', attr = 'InfantryCompanyCanadianCount' },
        { unit = 'COMPANY_INFANTRY_BELGIAN', attr = 'InfantryCompanyBelgianCount' },
        { unit = 'COMPANY_INFANTRY_INDIAN', attr = 'InfantryCompanyIndianCount' },
        { unit = 'COMPANY_INFANTRY_AUSTRALIAN', attr = 'InfantryCompanyAustralianCount' },
        { unit = 'COMPANY_INFANTRY_AFRICAN', attr = 'InfantryCompanyAfricanCount' },
        { unit = 'COMPANY_INFANTRY_SENEGAL', attr = 'InfantryCompanySenegalCount' },
        { unit = 'COMPANY_INFANTRY_BRITISH_ELITE', attr = 'EliteCompanyBritishCount' },
        { unit = 'COMPANY_INFANTRY_FRENCH_ELITE', attr = 'EliteCompanyFrenchCount' },
        { unit = 'COMPANY_INFANTRY_AMERICAN_ELITE', attr = 'EliteCompanyAmericanCount' },
        { unit = 'COMPANY_INFANTRY_LEGION_ELITE', attr = 'InfantryCompanyLegionCount' },
        { unit = 'COMPANY_INFANTRY_COLONIAL_ELITE', attr = 'InfantryCompanyColonialCount' },
        { unit = 'COMPANY_INFANTRY_BRITISH_RAIDER', attr = 'InfantryCompanyRaiderCount' },
        { unit = 'COMPANY_INFANTRY_FRENCH_RAIDER', attr = 'InfantryCompanyFRERaiderCount' },
        { unit = 'COMPANY_INFANTRY_AMERICAN_RAIDER', attr = 'CompanyAmericanRaiderCount' },
        { unit = 'COMPANY_INFANTRY_CANADIAN_RAIDER', attr = 'CompanyCanadianRaiderCount' },
        { unit = 'COMPANY_INFANTRY_INDIAN_RAIDER', attr = 'InfantryCompanyIndianRaiderCount' },
        { unit = 'COMPANY_INFANTRY_BRITISH_FLAMETHROWER', attr = 'InfantryCompanyFlamethrowerCount' },
        { unit = 'COMPANY_INFANTRY_FRENCH_FLAMETHROWER', attr = 'InfantryCompanyFREFlamethrowerCount' },
    },
    F2_TANK = {
        { attr = 'TankCompanySturmCount', unit = 'COMPANY_TANK_GERMAN_STURMPANZERWAGENA7V' },
        { attr = 'TankCompanyGermanM4Count', unit = 'COMPANY_TANK_GERMAN_M4' },
        { attr = 'TankCompanyGermanM4FCount', unit = 'COMPANY_TANK_GERMAN_M4_F' },
        { attr = 'TankCompanyGermanM1Count', unit = 'COMPANY_TANK_GERMAN_M1' },
        { attr = 'GermanLightTankCannonCount', unit = 'COMPANY_TANK_GERMAN_LIGHT_C' },
        { attr = 'GermanLightTankMGCount', unit = 'COMPANY_TANK_GERMAN_LIGHT_MG' },
    },
    F1_TANK = {
        { attr = 'FrenchHeavyTankCount', unit = 'COMPANY_TANK_FRENCH_HEAVY' },
        { attr = 'TankCompanyM4Count', unit = 'COMPANY_TANK_BRITISH_M4' },
        { attr = 'TankCompanyM4FCount', unit = 'COMPANY_TANK_BRITISH_M4_F' },
        { attr = 'TankCompanyM1Count', unit = 'COMPANY_TANK_BRITISH_M1' },
        { attr = 'TankCompanyM1FCount', unit = 'COMPANY_TANK_BRITISH_M1_F' },
        { attr = 'TankCompanyFrenchCount', unit = 'COMPANY_TANK_FRENCH_FT' },
        { attr = 'TankCompanyFrenchMCount', unit = 'COMPANY_TANK_FRENCH_FT_M' },
        { attr = 'TankCompanyAmericanCount', unit = 'COMPANY_TANK_AMERICAN_FT' },
        { attr = 'TankCompanyAmericanMCount', unit = 'COMPANY_TANK_AMERICAN_FT_M' },
        { attr = 'TankCompanyWhippetCount', unit = 'COMPANY_TANK_BRITISH_WHIPPET' },
    },
}

local ROSTER = {}

function ROSTER.classify_dynamic(obj_type, tracked_type)
    if tracked_type == 'TANK' or tracked_type == 'TANK_LIGHT' then
        return 'tank'
    end
    if tracked_type == 'INFANTRY' or tracked_type == 'INFANTRY_STORMTROOPER' then
        return 'infantry'
    end
    if type(obj_type) ~= 'string' or obj_type == '' then
        return nil
    end
    local upper = string.upper(obj_type)
    if string.find(upper, 'COMPANY_TANK', 1, true) ~= nil then
        return 'tank'
    end
    if string.find(upper, 'COMPANY_INFANTRY', 1, true) ~= nil then
        return 'infantry'
    end
    return nil
end

function ROSTER.append_row(out, seen_units, unit, attr, want_kind, kind)
    if type(unit) ~= 'string' or unit == '' or kind ~= want_kind then
        return
    end
    local key = string.upper(unit)
    local clean_attr = type(attr) == 'string' and attr ~= '' and attr or nil
    local prev = seen_units[key]
    if prev ~= nil then
        if type(prev) == 'table' and prev.attr == nil and clean_attr ~= nil then
            prev.attr = clean_attr
        end
        return
    end
    local row = { unit = unit, attr = clean_attr }
    seen_units[key] = row
    out[#out + 1] = row
end

ROSTER.F2_TOKENS = { 'GERMAN', 'BAVARIAN', 'PIONEER', 'JAEGER', 'STURM', 'CENTRAL' }
ROSTER.F1_TOKENS = {
    'BRITISH',
    'FRENCH',
    'AMERICAN',
    'CANADIAN',
    'BELGIAN',
    'INDIAN',
    'AUSTRALIAN',
    'AFRICAN',
    'SENEGAL',
    'LEGION',
    'COLONIAL',
    'WHIPPET',
    'ALLIED',
}

function ROSTER.has_any_token(upper, tokens)
    for i = 1, #tokens do
        if string.find(upper, tokens[i], 1, true) ~= nil then
            return true
        end
    end
    return false
end

function ROSTER.matches_faction(obj_type, fac)
    if fac == nil or type(obj_type) ~= 'string' then
        return true
    end
    local upper = string.upper(obj_type)
    if fac == 'Faction2' then
        return not ROSTER.has_any_token(upper, ROSTER.F1_TOKENS)
    end
    if fac == 'Faction1' then
        return not ROSTER.has_any_token(upper, ROSTER.F2_TOKENS)
    end
    return true
end

function ROSTER.index_tracked_kinds(tracked)
    local kinds = {}
    if type(tracked) ~= 'table' then
        return kinds
    end
    for obj_name, raw_kind in pairs(tracked) do
        if type(obj_name) == 'string' and type(raw_kind) == 'string' then
            local norm = ROSTER.classify_dynamic(obj_name, raw_kind)
            if norm ~= nil then
                kinds[string.upper(obj_name)] = norm
            end
        end
    end
    return kinds
end

function ROSTER.add_mod_companies(fac, want_kind, out, seen_units)
    if type(ModCompanyData) ~= 'table' then
        return
    end
    for _, item in pairs(ModCompanyData) do
        if type(item) == 'table' and type(item.CompanyName) == 'string' and item.CompanyName ~= '' then
            if item.Faction ~= nil and fac ~= nil and item.Faction ~= fac then
                seen_units[string.upper(item.CompanyName)] = true
            else
                local kind = ROSTER.classify_dynamic(item.CompanyName, item.Type)
                ROSTER.append_row(out, seen_units, item.CompanyName, item.CountAttribute, want_kind, kind)
            end
        end
    end
end

function ROSTER.add_aidata_attrs(fac, want_kind, out, seen_units)
    local ad = live_aidata()
    if type(ad) ~= 'table' or type(ad.PlayerAttributes) ~= 'table' then
        return
    end
    local pa = ad.PlayerAttributes
    local tracked_kinds = ROSTER.index_tracked_kinds(ad.ObjectsToTrack)
    for obj_type, attr in pairs(pa) do
        if
            type(obj_type) == 'string'
            and type(attr) == 'string'
            and string.upper(attr) ~= 'INFANTRYCOMPANYCOUNT'
            and ROSTER.matches_faction(obj_type, fac)
        then
            local kind = tracked_kinds[string.upper(obj_type)] or ROSTER.classify_dynamic(obj_type, nil)
            ROSTER.append_row(out, seen_units, obj_type, attr, want_kind, kind)
        end
    end
end

function ROSTER.seed_catalog_units(seen_units, list)
    for i = 1, #(list or {}) do
        seen_units[string.upper(list[i].unit)] = true
    end
end

function ROSTER.collect_dynamic(fac, want_tank, existing_list)
    if not Core.feature_enabled(Data, 'gap3_dynamic_roster') then
        return {}
    end
    local want_kind = want_tank and 'tank' or 'infantry'
    local seen_units, out = {}, {}
    ROSTER.seed_catalog_units(seen_units, existing_list)
    ROSTER.seed_catalog_units(seen_units, CATALOG.F2_INF)
    ROSTER.seed_catalog_units(seen_units, CATALOG.F1_INF)
    ROSTER.seed_catalog_units(seen_units, CATALOG.F2_TANK)
    ROSTER.seed_catalog_units(seen_units, CATALOG.F1_TANK)
    ROSTER.add_mod_companies(fac, want_kind, out, seen_units)
    ROSTER.add_aidata_attrs(fac, want_kind, out, seen_units)
    table.sort(out, function(a, b)
        return a.unit < b.unit
    end)
    return out
end

function ROSTER.sum_attrs(player, list, dyn_rows)
    local total, seen_attrs = 0, {}
    local function add_rows(rows)
        for i = 1, #(rows or {}) do
            local attr = rows[i].attr
            if type(attr) == 'string' and attr ~= '' then
                local key = string.upper(attr)
                if key ~= 'INFANTRYCOMPANYCOUNT' and not seen_attrs[key] then
                    seen_attrs[key] = true
                    local ok, val = pcall(PGGame.Get_Object_Attribute_Value, player, attr)
                    local n = ok and math.floor(tonumber(val) or 0) or 0
                    if n > 0 then
                        total = total + n
                    end
                end
            end
        end
    end
    add_rows(list)
    add_rows(dyn_rows)
    return total
end

local function read_infantry_stock(player)
    local ok_tot, raw_tot = pcall(PGGame.Get_Object_Attribute_Value, player, 'InfantryCompanyCount')
    local base_tot = ok_tot and math.floor(tonumber(raw_tot) or 0) or 0
    local ok_f, fac = pcall(PGGame.Get_Player_Faction, player)
    local fac_name = ok_f and fac or nil
    local list = fac_name == 'Faction2' and CATALOG.F2_INF or CATALOG.F1_INF
    local dyn_rows = ROSTER.collect_dynamic(fac_name, false, list)
    local attr_sum = ROSTER.sum_attrs(player, list, dyn_rows)
    local best = math.max(base_tot + read_extra_infantry_reserves(), attr_sum)
    if best == 0 and type(PGGame.Get_Is_Campaign) == 'function' then
        local ok_c, is_camp = pcall(PGGame.Get_Is_Campaign)
        if ok_c and is_camp == false then
            return 12
        end
    end
    return best
end

local function count_seen_enemy_companies(cmd)
    local seen = 0
    local contacts = cmd and type(cmd.intel) == 'table' and cmd.intel.contacts or nil
    if type(contacts) == 'table' then
        for _, c in pairs(contacts) do
            if not c.is_static and (c.confidence or 0) >= 0.20 then
                seen = seen + 1
            end
        end
    end
    return seen
end

local function build_live_trench_links(own_trs)
    local firing, comms = {}, {}
    for i = 1, #(own_trs or {}) do
        if own_trs[i].is_comm then
            comms[#comms + 1] = own_trs[i]
        else
            firing[#firing + 1] = own_trs[i]
        end
    end
    local links = {}
    for i = 1, #comms do
        local cm = comms[i]
        local a_id, b_id, da, db = nil, nil, 1600.0, 1600.0
        for j = 1, #firing do
            local d = dist(cm.x, cm.y, firing[j].x, firing[j].y)
            if d < da then
                b_id, db = a_id, da
                a_id, da = firing[j].id, d
            elseif d < db then
                b_id, db = firing[j].id, d
            end
        end
        if a_id ~= nil and b_id ~= nil then
            links[#links + 1] = { a_id, b_id }
        end
    end
    return links
end

local function build_live_snapshot()
    local player = get_ai_player()
    if player == nil then
        return {}
    end
    local own_pid = PGGame.Get_Object_ID(player)
    local own_cos, own_trs, own_flags, mobile_guns = collect_side_entities(player)
    local bag, enemy_flags = collect_enemy_and_flags(own_pid, RUNTIME.own_team, own_trs)
    prune_dead_caches()
    RUNTIME.last_own_flags = own_flags
    RUNTIME.last_own_trenches = own_trs
    local rear_tr = pick_rear_trench(own_trs, RUNTIME.own_hq)
    local stock = read_infantry_stock(player)
    local desired = math.min(20, math.max(16, count_seen_enemy_companies(RUNTIME.cmd) + 6))
    return {
        observer_id = own_pid,
        supply = PGGame.Get_Player_Currency(player) or 0,
        corps_stock = stock,
        desired_companies = desired,
        own_hq = RUNTIME.own_hq,
        enemy_hq = bag.enemy_hq,
        own_companies = own_cos,
        own_trenches = own_trs,
        enemy_trenches = bag.enemy_trs,
        enemy_weapons = bag.enemy_weapons,
        wire_breaches = RUNTIME.wire_breaches,
        mobile_guns = mobile_guns,
        all_trenches = bag.all_trs,
        trenches = own_trs,
        fallback_trench = rear_tr,
        staging_trench_id = rear_tr and rear_tr.id or nil,
        own_flags = own_flags,
        enemy_flags = bag.enemy_flags,
        own_flags_held = #own_flags,
        enemy_flags_held = enemy_flags,
        lost_targets = bag.lost_targets,
        raw_enemies = bag.raw_enemies,
        time_remaining_s = nil,
        trench_intact = #own_trs > 0,
        under_bombardment = false,
        links = build_live_trench_links(own_trs),
    }
end

local function get_support_runtime()
    if RUNTIME.support_rt == nil and SupportBridge then
        RUNTIME.support_rt = SupportBridge.new_runtime()
        RUNTIME.support_rt.refs_by_id = RUNTIME.refs_by_id
        RUNTIME.support_rt.trait_cache = RUNTIME.trait_cache
    end
    return RUNTIME.support_rt
end

local function live_vision_query(_, target_id, x, y)
    local player = get_ai_player()
    if player == nil or x == nil or y == nil then
        return false, false, false
    end
    local ok, vis = pcall(PGServer.Can_See_Position, player, x, y)
    if not (ok and vis == true) then
        return false, false, false
    end
    if target_id ~= nil then
        local ref = resolve_object_ref(target_id)
        if ref ~= nil and PGGame.Is_Object_Valid(ref) then
            if has_state(ref, 'IsInBrush') then
                return false, false, true
            end
        end
    end
    return true, false, false
end

local function nearest_passable_xy(player, x, y)
    if player ~= nil and type(PGGame.Get_Nearest_Passable_Point) == 'function' then
        local ok, found, nx, ny = pcall(PGGame.Get_Nearest_Passable_Point, player, 'GroundNormal', x, y)
        if ok and found and type(nx) == 'number' and type(ny) == 'number' then
            return nx, ny
        end
    end
    return x, y
end

local ORDERS = {}

function ORDERS.is_tank(comp)
    local ok_t, tname = pcall(PGGame.Get_Object_Type_Name, comp)
    local upper = ok_t and type(tname) == 'string' and string.upper(tname) or ''
    local role = classify_company_role(comp, upper)
    return role == 'tank'
end

function ORDERS.set_skirmish(comp)
    if not Core.feature_enabled(Data, 'gap1_combat_orders') then
        return
    end
    if type(PGServer.Set_Company_Formation) == 'function' and not ORDERS.is_tank(comp) then
        pcall(PGServer.Set_Company_Formation, comp, 'Skirmish')
    end
end

function ORDERS.ungarrison(comp)
    if
        PGGame.Get_Trench_Occupied_By_Company(comp) ~= nil
        and type(PGServer.Order_Company_Ungarrison) == 'function'
    then
        pcall(PGServer.Order_Company_Ungarrison, comp)
    end
end

function ORDERS.attack_target(comp, target_id)
    if not Core.feature_enabled(Data, 'gap1_combat_orders') then
        return false
    end
    if target_id == nil or type(PGServer.Order_Company_With_Target_Object) ~= 'function' then
        return false
    end
    local tgt = resolve_object_ref(target_id)
    if tgt == nil or not is_alive_obj(tgt) then
        return false
    end
    if not can_see_enemy_ref(tgt, PGGame.Get_Object_X(tgt), PGGame.Get_Object_Y(tgt)) then
        return false
    end
    if PGGame.Get_Trench_Occupied_By_Company(comp) == nil then
        ORDERS.set_skirmish(comp)
    end
    local ok, res = pcall(PGServer.Order_Company_With_Target_Object, comp, 'Attack', tgt)
    return ok and res ~= false
end

function ORDERS.retreat(comp)
    if not Core.feature_enabled(Data, 'gap1_combat_orders') then
        return false
    end
    ORDERS.ungarrison(comp)
    if type(PGServer.Retreat_Company) == 'function' then
        local ok, res = pcall(PGServer.Retreat_Company, comp)
        return ok and res ~= false
    end
    return false
end

function ORDERS.enter_trench(comp, target_id)
    local tr = target_id ~= nil and resolve_object_ref(target_id) or nil
    if tr ~= nil and is_alive_obj(tr) then
        ORDERS.set_skirmish(comp)
        local ok, res = pcall(PGServer.Order_Company_Garrison_Trench, comp, tr)
        return ok and res ~= false
    end
    return false
end

local function live_issue_order(unit_id, kind, target_id, x, y)
    local comp = resolve_object_ref(unit_id)
    if comp == nil or not is_alive_obj(comp) then
        return false
    end
    if kind == 'retreat' then
        return ORDERS.retreat(comp)
    end
    if kind == 'enter_trench' then
        return ORDERS.enter_trench(comp, target_id)
    end
    if kind == 'attack_target' and ORDERS.attack_target(comp, target_id) then
        return true
    end
    if x ~= nil and y ~= nil then
        ORDERS.ungarrison(comp)
        ORDERS.set_skirmish(comp)
        local tx, ty = nearest_passable_xy(get_ai_player(), x, y)
        local ok, res = pcall(PGServer.Order_Company_With_Target_Position, comp, 'MoveToLocation', tx, ty)
        return ok and res ~= false
    end
    return false
end

local function first_xy_row(list)
    if type(list) == 'table' and #list > 0 and list[1].x ~= nil and list[1].y ~= nil then
        return { x = list[1].x, y = list[1].y }
    end
    return nil
end

local function first_intel_xy(intel)
    local contacts = type(intel) == 'table' and intel.contacts or nil
    if type(contacts) ~= 'table' then
        return nil
    end
    for _, c in pairs(contacts) do
        if c and c.x ~= nil and c.y ~= nil then
            return { x = c.x, y = c.y }
        end
    end
    return nil
end

local function active_attack_axis_xy(cmd)
    local atk = (type(cmd) == 'table' and cmd.role == 'attack') and cmd.attack or nil
    if type(atk) == 'table' and atk.axis_id ~= nil and atk.axis_x ~= nil and atk.axis_y ~= nil then
        return { x = atk.axis_x, y = atk.axis_y }
    end
    return nil
end

local function pick_forward_target(snap, intel, sctx, cmd)
    local pt = active_attack_axis_xy(cmd)
        or first_xy_row(type(snap) == 'table' and snap.enemy_flags or nil)
        or first_xy_row(type(sctx) == 'table' and sctx.revealed_enemy_works or nil)
        or first_intel_xy(intel)
    if pt ~= nil then
        return pt
    end
    local hq = RUNTIME.own_hq
    if hq and hq.y ~= nil then
        local fwd = hq.y < 0 and 1.0 or -1.0
        return { x = hq.x or 0.0, y = hq.y + fwd * 7500.0 }
    end
    return nil
end

local function near_any_tank(e, own_tanks, max_d)
    for t = 1, #own_tanks do
        if dist(e.x, e.y, own_tanks[t].x, own_tanks[t].y) <= max_d then
            return true
        end
    end
    return false
end

local function select_wave_escorts(own_tanks, all_escorts, registry)
    local near_wave, wave_all, near_any = {}, {}, {}
    for i = 1, #all_escorts do
        local e = all_escorts[i]
        local rec = registry and Core and Core.reg_owner(registry, e.id) or nil
        local is_wave = rec ~= nil and (rec.group_id == 'assault' or rec.group_id == 'breach_walk')
        if is_wave then
            wave_all[#wave_all + 1] = e
            if near_any_tank(e, own_tanks, 1600.0) then
                near_wave[#near_wave + 1] = e
            end
        elseif near_any_tank(e, own_tanks, 1200.0) then
            near_any[#near_any + 1] = e
        end
    end
    if #near_wave > 0 then
        return near_wave
    end
    if #wave_all > 0 then
        return wave_all
    end
    return #near_any > 0 and near_any or all_escorts
end

local function step_live_attack_tanks(cmd, sctx, snap, now_s)
    if type(cmd.attack) == 'table' and cmd.attack.phase ~= 'ASSAULT' then
        return
    end
    local own_tanks, all_escorts = {}, {}
    for i = 1, #(sctx.friendlies or {}) do
        local f = sctx.friendlies[i]
        if f.is_tank then
            own_tanks[#own_tanks + 1] = f
        else
            all_escorts[#all_escorts + 1] = f
        end
    end
    local axis = pick_forward_target(snap, cmd.intel, sctx, cmd)
    if #own_tanks == 0 or not axis then
        return
    end
    local escorts = select_wave_escorts(own_tanks, all_escorts, cmd.registry)
    local orders, t_reqs = TankCoord.step_attack_tanks({
        tanks = own_tanks,
        escorts = escorts,
        axis_target = axis,
        spotted_at_guns = sctx.spotted_at_guns,
        spotted_mgs = sctx.spotted_mgs,
    }, SUPPORT_CFG, Core)
    for i = 1, #t_reqs do
        sctx.requests[#sctx.requests + 1] = t_reqs[i]
    end
    for i = 1, #orders do
        local o = orders[i]
        Core.reg_transfer(cmd.registry, o.tank_id, 'armor', 'tank_coord', 'ARMOR', now_s, o.reason, false)
        if
            Core.reg_can_issue(cmd.registry, o.tank_id, 'tank_coord')
            and o.action ~= 'leash_wait'
            and o.action ~= 'hold_await_infantry'
        then
            if o.target_id ~= nil and Core.feature_enabled(Data, 'gap1_combat_orders') then
                live_issue_order(o.tank_id, 'attack_target', o.target_id, o.x, o.y)
            else
                live_issue_order(o.tank_id, 'move', nil, o.x, o.y)
            end
        end
    end
end

local function append_tank_support_requests(cmd, sctx, snap, now_s)
    if not (TankCoord and SUPPORT_CFG and Core) then
        return
    end
    if cmd.role == 'attack' then
        if Core.feature_enabled(Data, 'attack_orders') then
            step_live_attack_tanks(cmd, sctx, snap, now_s)
        end
        return
    end
    local _, def_reqs = TankCoord.step_defense_anti_tank(sctx, SUPPORT_CFG, Core)
    for i = 1, #def_reqs do
        sctx.requests[#sctx.requests + 1] = def_reqs[i]
    end
end

local function summarize_fire_receipt(cmds, results)
    local assault_kinds = {
        barrage_lift = true,
        smoke_screen = true,
        counter_mg = true,
        pin_target = true,
        wire_breach = true,
        gas_cluster = true,
        anti_clump = true,
    }
    local arty_fired, assault_arty_fired, lift_fired, spent_supply = false, false, false, 0.0
    for i = 1, #(cmds or {}) do
        if results[i] and results[i].ok == true then
            spent_supply = spent_supply + (tonumber(cmds[i].cost) or 0.0)
            if cmds[i].kind == 'artillery_fire' then
                arty_fired = true
                if assault_kinds[cmds[i].request_kind] then
                    assault_arty_fired = true
                end
                if cmds[i].request_kind == 'barrage_lift' then
                    lift_fired = true
                end
            end
        end
    end
    return {
        arty_fired = arty_fired,
        assault_arty_fired = assault_arty_fired,
        lift_fired = lift_fired,
        spent_supply = spent_supply,
    }
end

local function live_step_fire_support(cmd, snap, now_s)
    if
        not (
            SupportBridge
            and SUPPORT_CFG
            and FireSupport
            and cmd
            and type(cmd.step_fire_support) == 'function'
        )
    then
        return 0, { arty_fired = false, lift_fired = false }
    end
    local player = get_ai_player()
    local rt = get_support_runtime()
    if player == nil or rt == nil then
        return 0, { arty_fired = false, lift_fired = false }
    end
    local own_pid = PGGame.Get_Object_ID(player)
    local api = { PGGame = PGGame, PGServer = PGServer }
    local assaulting = cmd.posture == 'STEP_ASSAULT'
    if cmd.role == 'attack' and type(cmd.attack) == 'table' then
        assaulting = cmd.attack.phase == 'ASSAULT'
    end
    local sctx = SupportBridge.collect_context(api, rt, player, collect_enemy_players(own_pid), {
        now = now_s,
        dt = 1.0,
        is_offense = cmd.role == 'attack',
        is_assaulting = assaulting,
        unit_traits = UnitTraits,
        aidata = live_aidata(),
        on_arty_signal = V2_BC_OnEnemyArtyFired,
        intel = cmd.intel,
    }, SUPPORT_CFG)
    sctx.silent_front_target = pick_forward_target(snap, cmd.intel, sctx, cmd)
    append_tank_support_requests(cmd, sctx, snap, now_s)
    local cmds = cmd.step_fire_support(sctx)
    if #cmds == 0 then
        return 0, { arty_fired = false, lift_fired = false }
    end
    local executed, results = SupportBridge.execute_commands(api, rt, player, cmds, SUPPORT_CFG)
    cmd.commit_fire_results(now_s, cmds, results)
    return executed, summarize_fire_receipt(cmds, results)
end

local function attr_count(player, attr)
    local ok, val = pcall(PGGame.Get_Object_Attribute_Value, player, attr)
    return ok and math.floor(tonumber(val) or 0) or 0
end

local function log_commander(msg)
    if type(TGWAI) == 'table' and type(TGWAI.Print) == 'function' then
        pcall(TGWAI.Print, TGWAI, msg)
    elseif type(DefenseManager) == 'table' and type(DefenseManager.Print) == 'function' then
        pcall(DefenseManager.Print, DefenseManager, msg)
    elseif type(PreBattleManager) == 'table' and type(PreBattleManager.Print) == 'function' then
        pcall(PreBattleManager.Print, PreBattleManager, msg)
    end
end

local function is_site_reinforce_failure(reason)
    local u = string.upper(tostring(reason or ''))
    return u == 'TRENCH_FULL'
        or string.find(u, 'TRENCH_FULL', 1, true) ~= nil
        or string.find(u, 'INVALID_TARGET', 1, true) ~= nil
end

local function is_transient_reinforce_failure(reason)
    if is_site_reinforce_failure(reason) then
        return true
    end
    local u = string.upper(tostring(reason or ''))
    return u == 'POP_CAP'
        or u == 'LIMIT_ZERO'
        or string.find(u, 'NOT_PASSABLE', 1, true) ~= nil
        or string.find(u, 'INSUFFICIENT', 1, true) ~= nil
        or string.find(u, 'CURRENCY', 1, true) ~= nil
        or string.find(u, 'SUPPLY', 1, true) ~= nil
        or string.find(u, 'POP_CAP', 1, true) ~= nil
        or string.find(u, 'MAX_COMP', 1, true) ~= nil
        or string.find(u, 'NO_SPAWN_POINT', 1, true) ~= nil
end

local function record_reinforce_failure(obj_type, reason, x, y, trench_ref)
    local r = tostring(reason or 'CREATE_FAILED')
    local tr_id = trench_ref ~= nil and PGGame.Get_Object_ID(trench_ref) or 'nil'
    local prev = RUNTIME.last_reinforce_fail
    local count = (prev and prev.obj_type == obj_type and prev.reason == r) and (prev.count + 1) or 1
    RUNTIME.last_reinforce_fail = { obj_type = obj_type, reason = r, count = count }
    if count <= 3 then
        log_commander(
            string.format(
                'V2_BC reinforce refused: type=%s reason=%s x=%.0f y=%.0f tr=%s',
                tostring(obj_type),
                r,
                tonumber(x) or 0,
                tonumber(y) or 0,
                tostring(tr_id)
            )
        )
    end
    if not is_transient_reinforce_failure(r) then
        RUNTIME.refused_company_types[obj_type] = r
    elseif not is_site_reinforce_failure(r) and r ~= 'LIMIT_ZERO' then
        RUNTIME.reinforce_backoff_until = (RUNTIME.elapsed or 0.0) + 12.0
    end
end

local function query_reinforcement_limit(player, obj_type)
    if type(PGServer.Get_Company_Reinforcement_Limit) ~= 'function' then
        return nil, nil
    end
    local ok_l, lim, reason = pcall(PGServer.Get_Company_Reinforcement_Limit, player, obj_type)
    if ok_l and type(lim) == 'number' then
        return lim, reason
    end
    return nil, nil
end

local function infantry_row_eligible(player, row, use_limit_api)
    if RUNTIME.refused_company_types[row.unit] ~= nil then
        return false
    end
    if use_limit_api then
        local lim, reason = query_reinforcement_limit(player, row.unit)
        if lim ~= nil then
            if lim <= 0 and reason ~= nil and reason ~= '' then
                local log_k = row.unit .. ':' .. tostring(reason)
                if not RUNTIME.logged_limit_zero[log_k] then
                    RUNTIME.logged_limit_zero[log_k] = true
                    log_commander('V2_BC limit=0: type=' .. row.unit .. ' reason=' .. tostring(reason))
                end
            end
            return lim > 0
        end
    end
    if type(row.attr) ~= 'string' or row.attr == '' then
        return false
    end
    return attr_count(player, row.attr) > 0
end

local function collect_available_types(player, f2_list, f1_list, want_tank)
    local ok_f, fac = pcall(PGGame.Get_Player_Faction, player)
    local fac_name = ok_f and fac or nil
    local is_f2 = fac_name == 'Faction2'
    local list = is_f2 and f2_list or f1_list
    local dyn_rows = ROSTER.collect_dynamic(fac_name, want_tank, list)
    local use_limit_api = type(PGServer.Get_Company_Reinforcement_Limit) == 'function'
    local out = {}
    for i = 1, #list do
        if infantry_row_eligible(player, list[i], use_limit_api) then
            out[#out + 1] = list[i].unit
        end
    end
    for i = 1, #dyn_rows do
        if infantry_row_eligible(player, dyn_rows[i], use_limit_api) then
            out[#out + 1] = dyn_rows[i].unit
        end
    end
    return out, is_f2, use_limit_api
end

local function collect_available_infantry_types(player)
    local out, is_f2, use_limit_api = collect_available_types(player, CATALOG.F2_INF, CATALOG.F1_INF, false)
    if #out == 0 and not use_limit_api then
        local def = is_f2 and 'COMPANY_INFANTRY_GERMAN' or 'COMPANY_INFANTRY_BRITISH'
        if RUNTIME.refused_company_types[def] == nil then
            out[1] = def
        end
    end
    return out
end

local function collect_available_tank_types(player)
    local out = collect_available_types(player, CATALOG.F2_TANK, CATALOG.F1_TANK, true)
    return out
end

local function has_population_headroom(player)
    if
        type(PGGame.Get_Player_Max_Population) ~= 'function'
        or type(PGGame.Get_Player_Population) ~= 'function'
    then
        return true
    end
    local ok_m, max_p = pcall(PGGame.Get_Player_Max_Population, player)
    local ok_c, cur_p = pcall(PGGame.Get_Player_Population, player)
    if ok_m and ok_c and type(max_p) == 'number' and max_p > 0 and type(cur_p) == 'number' then
        return cur_p < max_p
    end
    return true
end

local function has_reinforcement_limit(player, obj_type)
    local lim = query_reinforcement_limit(player, obj_type)
    if lim ~= nil then
        return lim > 0
    end
    return true
end

local function trench_free_capacity(trench_ref, player)
    if trench_ref == nil or not is_alive_obj(trench_ref) then
        return 0
    end
    local oid = PGGame.Get_Object_ID(trench_ref)
    local meta = read_static_meta(trench_ref, oid)
    local max_occ = meta and meta.max_occ or nil
    if type(max_occ) ~= 'number' or max_occ <= 0 then
        max_occ = 2
    end
    local ok_occ, raw_occ = pcall(PGGame.Get_Trench_Occupation, trench_ref, player)
    local cur_occ = (ok_occ and tonumber(raw_occ)) or 0
    return math.max(0, max_occ - cur_occ)
end

local function resolve_spawn_xy(player, x, y, trench_ref)
    if trench_ref == nil then
        local sx, sy = nearest_passable_xy(player, x, y)
        return sx, sy, nil
    end
    if trench_free_capacity(trench_ref, player) <= 0 then
        return nil, nil, 'TRENCH_FULL'
    end
    return PGGame.Get_Object_X(trench_ref) or x, PGGame.Get_Object_Y(trench_ref) or y, nil
end

local function spawn_company_type(player, obj_type, x, y, trench_ref)
    if player == nil or type(obj_type) ~= 'string' or type(PGServer.Create_Reinforcement) ~= 'function' then
        return nil, 'UNAVAILABLE'
    end
    if not has_population_headroom(player) then
        record_reinforce_failure(obj_type, 'POP_CAP', x, y, trench_ref)
        return nil, 'POP_CAP'
    end
    if not has_reinforcement_limit(player, obj_type) then
        record_reinforce_failure(obj_type, 'LIMIT_ZERO', x, y, trench_ref)
        return nil, 'LIMIT_ZERO'
    end
    local sx, sy, xy_err = resolve_spawn_xy(player, x, y, trench_ref)
    if xy_err ~= nil then
        return nil, xy_err
    end
    local fail_reason = {}
    local ok, obj = pcall(PGServer.Create_Reinforcement, player, obj_type, sx, sy, trench_ref, fail_reason)
    if ok and obj ~= nil and PGGame.Is_Object_Valid(obj) then
        cache_object_ref(PGGame.Get_Object_ID(obj), obj)
        RUNTIME.reinforce_backoff_until = 0.0
        return obj, nil
    end
    local reason = fail_reason[0] or (not ok and tostring(obj) or 'CREATE_FAILED')
    record_reinforce_failure(obj_type, reason, sx, sy, trench_ref)
    return nil, reason
end

local function spawn_first_eligible_type(player, cands, x, y, trench_ref, empty_err)
    local last_err = empty_err
    for i = 1, #cands do
        local obj, err = spawn_company_type(player, cands[i], x, y, trench_ref)
        if obj ~= nil then
            return obj, nil
        end
        last_err = err or last_err
        if is_transient_reinforce_failure(last_err) and last_err ~= 'LIMIT_ZERO' then
            return nil, last_err
        end
    end
    return nil, last_err
end

local function spawn_one_infantry(player, x, y, trench_ref)
    return spawn_first_eligible_type(
        player,
        collect_available_infantry_types(player),
        x,
        y,
        trench_ref,
        'NO_AVAILABLE_INFANTRY'
    )
end

local function spawn_one_tank(player, x, y)
    return spawn_first_eligible_type(
        player,
        collect_available_tank_types(player),
        x,
        y,
        nil,
        'NO_AVAILABLE_TANK'
    )
end

local function find_nearest_own_trench_to(ax, ay)
    local own_trs = RUNTIME.last_own_trenches or {}
    local best_tr, best_d = nil, 1e18
    for i = 1, #own_trs do
        local row = own_trs[i]
        if not row.is_comm then
            local d = dist(row.x, row.y, ax, ay)
            local ref = d < best_d and resolve_object_ref(row.id) or nil
            if ref ~= nil and is_alive_obj(ref) then
                best_d, best_tr = d, ref
            end
        end
    end
    return best_tr
end

local function obj_xy_or(ref, dx, dy)
    return PGGame.Get_Object_X(ref) or dx, PGGame.Get_Object_Y(ref) or dy
end

local function fallback_reinforce_xy()
    local fb = RUNTIME.own_hq
    if fb == nil and RUNTIME.last_own_flags ~= nil then
        fb = RUNTIME.last_own_flags[1]
    end
    if fb ~= nil then
        return fb.x, fb.y
    end
    return 0, 0
end

local function pick_reinforce_target(staging_tr_id)
    local cmd = RUNTIME.cmd
    local atk = cmd and cmd.role == 'attack' and cmd.attack or nil
    if atk and atk.axis_x ~= nil and atk.axis_y ~= nil then
        local best_tr = find_nearest_own_trench_to(atk.axis_x, atk.axis_y)
        if best_tr ~= nil then
            local bx, by = obj_xy_or(best_tr, atk.axis_x, atk.axis_y)
            return best_tr, bx, by
        end
        return nil, atk.axis_x, atk.axis_y
    end
    local tr = resolve_object_ref(staging_tr_id)
    if tr ~= nil and is_alive_obj(tr) then
        local tx, ty = obj_xy_or(tr, 0, 0)
        return tr, tx, ty
    end
    local fx, fy = fallback_reinforce_xy()
    return nil, fx, fy
end

local function pull_assembly_on_map(ent, target_x, target_y)
    -- Keep Create_Reinforcement's move destination strictly on-map while closest to the chosen entrance.
    local ax = ent.x + (target_x - ent.x) * 0.25
    local ay = ent.y + (target_y - ent.y) * 0.25
    return ax, ay
end

local function resolve_reinforce_destination(staging_tr_id)
    local tr_ref, tx, ty = pick_reinforce_target(staging_tr_id)
    if tr_ref ~= nil then
        return tr_ref, tx, ty
    end
    local fallback = { x = tx, y = ty }
    if Siting and type(Siting.pick_reinforce_entrance) == 'function' then
        local ent = Siting.pick_reinforce_entrance(RUNTIME.own_entrances, fallback, fallback)
        if ent.from_magnet then
            local ax, ay = pull_assembly_on_map(ent, tx, ty)
            return nil, ax, ay
        end
        return nil, ent.x, ent.y
    end
    return nil, tx, ty
end

local function maybe_spawn_attack_tank(player, tx, ty)
    local is_atk = RUNTIME.cmd ~= nil and RUNTIME.cmd.role == 'attack'
    if not is_atk or (PGGame.Get_Player_Currency(player) or 0) < 180 then
        return 0
    end
    local obj = spawn_one_tank(player, tx, ty)
    return obj ~= nil and 1 or 0
end

local function live_issue_reinforce(n_call, staging_tr_id)
    local player = get_ai_player()
    if player == nil or type(PGServer.Create_Reinforcement) ~= 'function' then
        return false
    end
    if (RUNTIME.elapsed or 0.0) < (RUNTIME.reinforce_backoff_until or 0.0) then
        return false
    end
    local tr_ref, tx, ty = resolve_reinforce_destination(staging_tr_id)
    local bought = maybe_spawn_attack_tank(player, tx, ty)
    for _ = 1, math.min(4, (n_call or 0) - bought) do
        local dest_tr = (tr_ref ~= nil and trench_free_capacity(tr_ref, player) > 0) and tr_ref or nil
        if spawn_one_infantry(player, tx, ty, dest_tr) == nil then
            break
        end
        bought = bought + 1
    end
    return bought > 0
end
local function nearest_two_trenches(cx, cy, trenches)
    local a_id, b_id, da, db = nil, nil, 1600, 1600
    for i = 1, #trenches do
        local tr = trenches[i]
        local d = dist(cx, cy, tr.x, tr.y)
        if d < da then
            b_id, db = a_id, da
            a_id, da = tr.id, d
        elseif d < db then
            b_id, db = tr.id, d
        end
    end
    return a_id, b_id
end

local function is_diagonal_type(upper)
    return string.find(upper, '_01', 1, true) ~= nil
        or string.find(upper, '_02', 1, true) ~= nil
        or string.find(upper, '_04', 1, true) ~= nil
        or string.find(upper, '_05', 1, true) ~= nil
end

local function near_any_flag(x, y, flags)
    for f = 1, #(flags or {}) do
        if dist(x, y, flags[f].x, flags[f].y) <= 2600 then
            return true
        end
    end
    return false
end

local function classify_firepower_row(cands, upper, entry)
    if string.find(upper, 'ARTILLERY', 1, true) or string.find(upper, 'FIELD_GUN', 1, true) then
        entry.price = 60
        cands.guns[#cands.guns + 1] = entry
    elseif string.find(upper, 'SPUR_MG', 1, true) or string.find(upper, 'TURRET_MG', 1, true) then
        entry.weapon_kind = string.find(upper, 'SPUR_MG', 1, true) and 'spur_mg' or 'turret_mg'
        entry.price = 30
        cands.mgs[#cands.mgs + 1] = entry
    elseif string.find(upper, 'SPUR_MORTAR', 1, true) then
        entry.price = 30
        cands.mortars[#cands.mortars + 1] = entry
    elseif string.find(upper, 'BARBWIRE', 1, true) or string.find(upper, 'RAZORWIRE', 1, true) then
        entry.price = string.find(upper, 'RAZOR', 1, true) and 15 or 7
        cands.wires[#cands.wires + 1] = entry
    end
end

local function classify_layout_row(cands, raw_comms, row, idx, hq, flags)
    local pos = type(row) == 'table' and row.Position or nil
    if not (pos and pos.X and pos.Y) then
        return
    end
    local ot = tostring(row.ObjectType or '')
    local upper = string.upper(ot)
    local entry = {
        id = idx,
        obj_type = ot,
        x = pos.X,
        y = pos.Y,
        facing = row.Facing or 90,
        raw = row,
        is_diagonal = is_diagonal_type(upper),
    }
    -- Check COMMUNICATION_TRENCH before TRIANGLE_TEST (comm trenches can carry TRIANGLE_TEST).
    if string.find(upper, 'COMMUNICATION_TRENCH', 1, true) then
        entry.price = 2
        raw_comms[#raw_comms + 1] = entry
    elseif string.find(upper, 'FIRING_TRENCH', 1, true) or string.find(upper, 'TRIANGLE_TEST', 1, true) then
        entry.is_rear_junction = hq ~= nil and math.abs(pos.Y - hq.y) < 4200
        entry.is_front_flag = near_any_flag(pos.X, pos.Y, flags)
        cands.trenches[#cands.trenches + 1] = entry
    else
        classify_firepower_row(cands, upper, entry)
    end
end

local function normalize_layout_row(manager, row)
    if type(row) ~= 'table' then
        return row
    end
    if type(manager) == 'table' and type(manager.GetBaseObjectType) == 'function' then
        local copy = { ObjectType = row.ObjectType, Position = row.Position, Facing = row.Facing }
        local ok, base = pcall(manager.GetBaseObjectType, manager, copy)
        if ok and type(base) == 'table' then
            return base
        end
    end
    return row
end

local function ordered_layout_rows(layout)
    local rows = {}
    if #layout > 0 then
        for i = 1, #layout do
            rows[#rows + 1] = layout[i]
        end
        return rows
    end
    local keys = {}
    for k in pairs(layout) do
        keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)
    for i = 1, #keys do
        rows[#rows + 1] = layout[keys[i]]
    end
    return rows
end

local function convert_layout_to_candidates(manager, layout, hq, flags)
    local cands = { trenches = {}, comms = {}, mgs = {}, mortars = {}, wires = {}, guns = {} }
    if type(layout) ~= 'table' then
        return cands
    end
    local raw_comms = {}
    local rows = ordered_layout_rows(layout)
    for i = 1, #rows do
        classify_layout_row(cands, raw_comms, normalize_layout_row(manager, rows[i]), i, hq, flags)
    end
    for i = 1, #raw_comms do
        local cm = raw_comms[i]
        cm.a_id, cm.b_id = nearest_two_trenches(cm.x, cm.y, cands.trenches)
        cands.comms[#cands.comms + 1] = cm
    end
    return cands
end

local function upgraded_row(raw, upg_prefix)
    if not upg_prefix then
        return raw
    end
    local suffix = string.match(tostring(raw.ObjectType or ''), '(_%d%d)$') or '_00'
    local above_t1 = string.find(upg_prefix, 'TRIANGLE_TEST', 1, true) ~= nil
        or string.find(upg_prefix, 'ADVANCED', 1, true) ~= nil
    local obj_type = (above_t1 and suffix == '_00') and upg_prefix or (upg_prefix .. suffix)
    return {
        ObjectType = obj_type,
        Position = raw.Position,
        Facing = raw.Facing,
    }
end

local function map_mg_to_mortar_type(manager, obj_type)
    local eq = type(manager) == 'table'
        and type(manager.EquivalenceData) == 'table'
        and manager.EquivalenceData.MortarEquivalents
    if type(eq) == 'table' and eq[obj_type] then
        return eq[obj_type]
    end
    local s = tostring(obj_type or '')
    local upper = string.upper(s)
    if not string.find(upper, 'SPUR_MG', 1, true) then
        return nil
    end
    local suffix = string.match(s, '(_%d%d)$') or ''
    if string.find(upper, 'CONCRETE', 1, true) then
        local base = string.find(upper, 'GERMAN', 1, true) and 'TRENCH_SPUR_MORTAR_CONCRETE_GERMAN'
            or 'TRENCH_SPUR_MORTAR_CONCRETE_ALLIES'
        return base .. suffix
    end
    if string.find(upper, 'GERMAN', 1, true) then
        return 'TRENCH_SPUR_MORTAR_GERMAN' .. suffix
    end
    return 'TRENCH_SPUR_MORTAR_STOKES' .. suffix
end

local function promote_south_mortar_candidates(manager, cands, profile)
    if not (profile and profile.mortar) or #cands.mortars > 0 or #cands.mgs < 2 then
        return
    end
    local converted = 0
    for i = #cands.mgs, 1, -1 do
        local mg = cands.mgs[i]
        if converted < 2 and mg.weapon_kind == 'spur_mg' and (i % 2 == 0 or converted == 0) then
            local mtype = map_mg_to_mortar_type(manager, mg.obj_type)
            if mtype then
                cands.mortars[#cands.mortars + 1] = {
                    id = mg.id,
                    obj_type = mtype,
                    x = mg.x,
                    y = mg.y,
                    facing = mg.facing,
                    price = 30,
                    raw = { ObjectType = mtype, Position = mg.raw.Position, Facing = mg.raw.Facing },
                }
                table.remove(cands.mgs, i)
                converted = converted + 1
            end
        end
    end
end

local function resolve_planned_spawn_row(item, by_id, upgrades_by_id)
    local src = by_id[item.id]
    local base_row = (src and src.raw)
        or (item.obj_type ~= nil and item.x ~= nil and item.y ~= nil and {
            ObjectType = item.obj_type,
            Position = { X = item.x, Y = item.y },
            Facing = item.facing or 90,
        })
        or nil
    if base_row == nil then
        return nil, nil
    end
    if upgrades_by_id and upgrades_by_id[item.id] then
        return upgraded_row(base_row, upgrades_by_id[item.id]), base_row
    end
    if item.obj_type and item.obj_type ~= base_row.ObjectType then
        return { ObjectType = item.obj_type, Position = base_row.Position, Facing = base_row.Facing }, base_row
    end
    return base_row, base_row
end

local PREBATTLE = {}

function PREBATTLE.try_fallback_types(manager, player, item, row)
    local fbs = item.fallback_types
    if type(fbs) ~= 'table' or row.Position == nil then
        return nil
    end
    for i = 1, #fbs do
        local alt = {
            ObjectType = fbs[i].obj_type,
            Position = row.Position,
            Facing = fbs[i].facing or row.Facing,
        }
        local ok_a, a_obj = pcall(manager.SpawnAsset, manager, player, alt, false)
        if ok_a and a_obj ~= nil and is_alive_obj(a_obj) then
            return a_obj
        end
    end
    return nil
end

function PREBATTLE.estimate_item_cost(item, upgrades_by_id, observed_cost)
    local k = tostring(item.kind or 'work')
    local cost = tonumber(item.cost) or 0
    if upgrades_by_id and upgrades_by_id[item.id] then
        local upg = string.upper(tostring(upgrades_by_id[item.id]))
        cost = math.max(cost, string.find(upg, 'ADVANCED', 1, true) and 30 or 20)
    end
    return k, math.max(cost, observed_cost[k] or 0)
end

function PREBATTLE.record_spawned_work(player, cur, k, observed_cost, work_state)
    if work_state then
        work_state.total = work_state.total + 1
    end
    if cur ~= nil then
        local after_cur = PGGame.Get_Player_Currency(player) or cur
        local actual = cur - after_cur
        if actual > (observed_cost[k] or 0) then
            observed_cost[k] = actual
        end
    end
end

local function spawn_one_planned_item(manager, player, item, by_id, upgrades_by_id)
    local row, base_row = resolve_planned_spawn_row(item, by_id, upgrades_by_id)
    if row == nil then
        return nil
    end
    local ok_s, obj = pcall(manager.SpawnAsset, manager, player, row, false)
    if ok_s and obj ~= nil and is_alive_obj(obj) then
        return obj
    end
    if base_row and base_row.ObjectType ~= row.ObjectType then
        log_commander(
            'V2_BC work fallback: ' .. tostring(row.ObjectType) .. ' -> ' .. tostring(base_row.ObjectType)
        )
        local ok_fb, fb_obj = pcall(manager.SpawnAsset, manager, player, base_row, false)
        if ok_fb and fb_obj ~= nil and is_alive_obj(fb_obj) then
            return fb_obj
        end
    end
    return PREBATTLE.try_fallback_types(manager, player, item, row)
end

local function spawn_planned_list(manager, player, items, by_id, upgrades_by_id, reserve_floor, work_state)
    if type(manager) ~= 'table' or type(manager.SpawnAsset) ~= 'function' then
        return
    end
    local floor = tonumber(reserve_floor)
    local observed_cost = {}
    for i = 1, #items do
        if work_state and work_state.total >= work_state.cap then
            break
        end
        local item = items[i]
        local k, est = PREBATTLE.estimate_item_cost(item, upgrades_by_id, observed_cost)
        local cur = floor ~= nil and (PGGame.Get_Player_Currency(player) or 0) or nil
        if cur == nil or (cur - est) >= floor then
            local created = spawn_one_planned_item(manager, player, item, by_id, upgrades_by_id)
            if created ~= nil then
                PREBATTLE.record_spawned_work(player, cur, k, observed_cost, work_state)
            end
        end
    end
end

local function append_trench_arc_targets(targets, trs, fwd)
    if not Core then
        return
    end
    for i = 1, math.min(16, #(trs or {})) do
        local deg = tonumber(trs[i].facing) or 90
        local sy = Core.sin_deg(deg)
        if (sy * fwd) > -0.15 then
            targets[#targets + 1] = {
                x = trs[i].x + Core.cos_deg(deg) * 900.0,
                y = trs[i].y + sy * 900.0,
            }
        end
    end
end

local function build_approach_targets(snap, cands)
    local targets = {}
    local flags = snap.own_flags or {}
    local hq_y = RUNTIME.own_hq and RUNTIME.own_hq.y or -8000
    local fwd = hq_y < 0 and 1 or -1
    for i = 1, #flags do
        targets[#targets + 1] = { x = flags[i].x, y = flags[i].y + fwd * 1400 }
        targets[#targets + 1] = { x = flags[i].x, y = flags[i].y + fwd * 2800 }
        targets[#targets + 1] = { x = flags[i].x, y = flags[i].y + fwd * 4200 }
    end
    if type(cands) == 'table' then
        append_trench_arc_targets(targets, cands.trenches, fwd)
        local wires = cands.wires or {}
        for i = 1, math.min(12, #wires) do
            targets[#targets + 1] = { x = wires[i].x, y = wires[i].y }
        end
    end
    if #targets == 0 then
        targets[1] = { x = 0, y = 0 }
    end
    return targets, fwd
end

local function index_candidates(cands)
    local by_id = {}
    local groups = { cands.trenches, cands.comms, cands.mgs, cands.mortars, cands.wires, cands.guns }
    for g = 1, #groups do
        for i = 1, #groups[g] do
            by_id[groups[g][i].id] = groups[g][i]
        end
    end
    return by_id
end

local function collect_existing_trench_sectors(own_trs)
    local sectors = {}
    if not Core or not Data then
        return sectors
    end
    for i = 1, #(own_trs or {}) do
        local tr = own_trs[i]
        if not tr.is_comm then
            sectors[#sectors + 1] = Core.build_sector(Data, tr.id, 'trench', tr.x, tr.y, tr.facing, tr.tier)
        end
    end
    return sectors
end

local function buy_extra_template_guns(manager, player, guns, reserve_floor)
    local sites = (PrebattleSupport and SUPPORT_CFG and Core)
            and PrebattleSupport.select_split_battery_sites(guns, 2, SUPPORT_CFG, Core)
        or guns
    local guns_bought = 0
    for i = 1, #sites do
        local cur = PGGame.Get_Player_Currency(player) or 0
        if guns_bought < 2 and (cur - 60) >= reserve_floor then
            local ok_g, g_obj = pcall(manager.SpawnAsset, manager, player, sites[i].raw, false)
            if ok_g and g_obj ~= nil then
                guns_bought = guns_bought + 1
            end
        end
    end
end

local function run_prebattle_support_plan(active_cmd, player)
    if
        not (PrebattleSupport and SupportBridge and SUPPORT_CFG and Core)
        or not Core.feature_enabled(Data, 'prebattle_support')
    then
        return
    end
    local rt = get_support_runtime()
    if rt == nil then
        return
    end
    local own_pid = PGGame.Get_Object_ID(player)
    local api = { PGGame = PGGame, PGServer = PGServer }
    local sctx = SupportBridge.collect_context(api, rt, player, collect_enemy_players(own_pid), {
        now = 0.0,
        dt = 1.0,
        is_offense = active_cmd.role == 'attack',
        unit_traits = UnitTraits,
        aidata = live_aidata(),
    }, SUPPORT_CFG)
    local sup_plan = PrebattleSupport.plan_prebattle({
        supply = sctx.supply,
        is_offense = active_cmd.role == 'attack',
        siege_count = sctx.siege_count,
        techs = sctx.techs,
        weather = sctx.weather,
        has_balloon = sctx.balloon ~= nil,
        balloon_allowed = false,
        revealed_enemy_works = sctx.revealed_enemy_works,
    }, SUPPORT_CFG, Core)
    local gd = live_aidata()
    local phase = (gd and gd.GamePhase) or 'GAME_PHASE_PRE_BATTLE'
    SupportBridge.execute_prebattle(api, player, sup_plan, phase)
end

local function sync_commander_role(active_cmd)
    if type(active_cmd) ~= 'table' then
        return
    end
    local gd = live_aidata()
    if gd == nil or gd.OffensiveMode == nil then
        return
    end
    local role = gd.OffensiveMode == true and 'attack' or 'defend'
    if active_cmd.role ~= role then
        active_cmd.role = role
        active_cmd.side = role == 'attack' and 'atk' or 'def'
        active_cmd.posture = role == 'attack' and 'STEP_ASSAULT' or 'HOLD_IN_DEPTH'
    end
end

local function count_open_trench_slots(trs)
    local slots = 0
    for i = 1, #trs do
        if not trs[i].is_comm then
            slots = slots + (trs[i].free_slots or 1)
        end
    end
    return slots
end

local function pick_attack_staging_trench(own_trs, own_hq)
    local best, best_d = nil, -1.0
    for i = 1, #(own_trs or {}) do
        local tr = own_trs[i]
        if not tr.is_comm then
            local d = own_hq and dist(tr.x, tr.y, own_hq.x, own_hq.y) or 0.0
            if d > best_d then
                best_d, best = d, tr
            end
        end
    end
    return best
end

local function prebattle_spawn_anchor(snap, role)
    if role == 'attack' then
        local fwd = pick_attack_staging_trench(snap.own_trenches, RUNTIME.own_hq)
        if fwd then
            return fwd.x, fwd.y
        end
    end
    if snap.fallback_trench then
        return snap.fallback_trench.x, snap.fallback_trench.y
    end
    if RUNTIME.own_hq then
        return RUNTIME.own_hq.x, RUNTIME.own_hq.y
    end
    if snap.own_flags and snap.own_flags[1] then
        return snap.own_flags[1].x, snap.own_flags[1].y
    end
    return 0, 0
end

local function split_front_rear_trenches(trs)
    local front, rear = {}, {}
    for i = 1, #(trs or {}) do
        if not trs[i].is_comm then
            if trs[i].is_front then
                front[#front + 1] = trs[i]
            else
                rear[#rear + 1] = trs[i]
            end
        end
    end
    return front, rear
end

local function can_afford_prebattle_company(player, cur_total, reserve_floor)
    local cur_supply = PGGame.Get_Player_Currency(player) or 0
    if cur_supply < 50 then
        return false
    end
    local floor = tonumber(reserve_floor) or 150
    return cur_total < 4 or (cur_supply - 50) >= floor
end

local function fill_one_trench_direct(player, tr_ref, want_slots, state)
    local filled = 0
    if tr_ref == nil or not is_alive_obj(tr_ref) or want_slots <= 0 then
        return 0
    end
    local cap = math.min(want_slots, trench_free_capacity(tr_ref, player))
    local tx = PGGame.Get_Object_X(tr_ref) or 0
    local ty = PGGame.Get_Object_Y(tr_ref) or 0
    for _ = 1, cap do
        if state.remaining_stock <= 0 or state.total_cos >= state.max_total then
            break
        end
        if not can_afford_prebattle_company(player, state.total_cos, state.reserve_floor) then
            break
        end
        local obj = spawn_one_infantry(player, tx, ty, tr_ref)
        if obj == nil then
            break
        end
        filled = filled + 1
        state.bought = state.bought + 1
        state.total_cos = state.total_cos + 1
        state.remaining_stock = state.remaining_stock - 1
    end
    return filled
end

local function count_own_infantry(cos)
    local n = 0
    for i = 1, #(cos or {}) do
        if cos[i].is_tank ~= true then
            n = n + 1
        end
    end
    return n
end

local function count_garrisoned_infantry(cos)
    local n = 0
    for i = 1, #(cos or {}) do
        if cos[i].is_tank ~= true and cos[i].occupied_trench_id ~= nil then
            n = n + 1
        end
    end
    return n
end

local function prebattle_company_reserve(active_cmd, reserve_floor)
    local base = tonumber(reserve_floor) or 150
    if active_cmd and active_cmd.role == 'attack' then
        return math.max(base, 320)
    end
    return base
end

local function derive_bucket_reserve_floor(active_cmd, supply)
    if RUNTIME.prebattle_reserve_floor ~= nil then
        return RUNTIME.prebattle_reserve_floor
    end
    local b = Data
        and Data.SUPPLY_BUCKETS
        and Data.SUPPLY_BUCKETS[active_cmd and active_cmd.role == 'attack' and 'attack' or 'defend']
    if type(b) ~= 'table' then
        return 150
    end
    local total = math.max(0, tonumber(supply) or 0)
    if total < b.reserve_floor_min then
        return math.floor(total * 0.50)
    end
    return math.min(total, math.max(math.floor(total * b.reserve_floor_share), b.reserve_floor_min))
end

local function make_prebattle_fill_state(snap, reserve_floor, active_cmd)
    local cur_inf = count_own_infantry(snap.own_companies)
    local garrisoned = count_garrisoned_infantry(snap.own_companies)
    local stock = math.max(0, snap.corps_stock or 0)
    local cap = math.min(12, math.max(4, garrisoned + count_open_trench_slots(snap.own_trenches or {})))
    return {
        bought = 0,
        total_cos = cur_inf,
        max_total = math.min(cap, cur_inf + stock),
        remaining_stock = stock,
        reserve_floor = prebattle_company_reserve(active_cmd, reserve_floor),
    }
end

local function fill_planned_trenches_direct(player, snap, active_cmd, reserve_floor)
    if player == nil or type(PGServer.Create_Reinforcement) ~= 'function' then
        return 0
    end
    local state = make_prebattle_fill_state(snap, reserve_floor, active_cmd)
    local open_budget = math.max(0, state.max_total - state.total_cos)
    if open_budget <= 0 then
        return 0
    end
    if Siting and type(Siting.plan_deployment_slots) == 'function' and #(snap.own_trenches or {}) > 0 then
        local plan = Siting.plan_deployment_slots(active_cmd.role, snap.own_trenches, {
            own_flags = snap.own_flags,
            enemy_flags = snap.enemy_flags,
            own_hq = RUNTIME.own_hq,
            max_companies = open_budget,
        })
        for i = 1, #plan do
            local tr_ref = resolve_object_ref(plan[i].trench_id)
            fill_one_trench_direct(player, tr_ref, plan[i].slots, state)
        end
        return state.bought
    end
    local base_x, base_y = prebattle_spawn_anchor(snap, active_cmd.role)
    for _ = 1, open_budget do
        if not can_afford_prebattle_company(player, state.total_cos, state.reserve_floor) then
            break
        end
        if spawn_one_infantry(player, base_x, base_y, nil) == nil then
            break
        end
        state.bought = state.bought + 1
        state.total_cos = state.total_cos + 1
    end
    return state.bought
end

local function pick_tank_deploy_xy(snap, role)
    if role == 'attack' then
        local front, rear = split_front_rear_trenches(snap.own_trenches)
        local anchor = rear[1] or front[1] or snap.fallback_trench or RUNTIME.own_hq
        if anchor then
            return anchor.x, anchor.y
        end
    end
    return prebattle_spawn_anchor(snap, role)
end

local function count_own_tanks(cos)
    local n = 0
    for i = 1, #(cos or {}) do
        if cos[i].is_tank == true then
            n = n + 1
        end
    end
    return n
end

local function deploy_opening_tanks(player, snap, active_cmd, reserve_floor)
    if active_cmd.role ~= 'attack' or player == nil then
        return 0
    end
    local want = 2 - count_own_tanks(snap.own_companies)
    if want <= 0 then
        return 0
    end
    local floor = math.max(tonumber(reserve_floor) or 150, 320)
    local tx, ty = pick_tank_deploy_xy(snap, active_cmd.role)
    local placed = 0
    for _ = 1, want do
        if (PGGame.Get_Player_Currency(player) or 0) < (floor + 120) then
            break
        end
        if spawn_one_tank(player, tx, ty) == nil then
            break
        end
        placed = placed + 1
    end
    return placed
end

function V2_SetHeldGroundContext(ctx)
    if type(ctx) ~= 'table' or ctx.active ~= true then
        RUNTIME.held_ground = nil
        return false
    end
    RUNTIME.held_ground = {
        active = true,
        zones = type(ctx.zones) == 'table' and ctx.zones or {},
        blocked_regions = type(ctx.blocked_regions) == 'table' and ctx.blocked_regions or {},
    }
    return true
end

function PREBATTLE.build_plan_ctx(active_cmd, player, snap, targets, fwd)
    -- Unified digging planner is switched on for DEFENCE only until the attack half is tuned separately.
    local use_planner = active_cmd.role ~= 'attack' and Core.feature_enabled(Data, 'digging_planner')
    if not use_planner then
        return {
            seed = active_cmd.seed,
            enable_lattice = false,
            front_targets = targets,
            wire_gaps = targets,
            own_flags = snap.own_flags,
            fwd_y = fwd,
            existing_sectors = collect_existing_trench_sectors(snap.own_trenches),
        },
            0
    end
    local facts = Siting.collect_world_facts(PGGame, player, RUNTIME.held_ground, fwd, {
        is_alive = is_alive_obj,
        read_meta = read_static_meta,
        has_state = has_state,
    })
    return {
        seed = active_cmd.seed,
        enable_lattice = true,
        own_hq = RUNTIME.own_hq,
        bounds = facts.bounds,
        faction = facts.faction,
        front_targets = targets,
        wire_gaps = targets,
        forest_exits = facts.forest_exits,
        own_flags = snap.own_flags,
        fwd_y = fwd,
        existing_sectors = collect_existing_trench_sectors(snap.own_trenches),
        existing_works = facts.existing_works,
        existing_total_works = facts.existing_total_works,
        nobuild_zones = facts.nobuild_zones,
        terrain_ok_fn = facts.terrain_ok_fn,
    },
        facts.existing_total_works or 0
end

function PREBATTLE.validate_prebattle_args(active_cmd, manager, player, supply)
    if not Siting or not Data or not Core or not active_cmd then
        error('battlecmd_prebattle_uninitialized')
    end
    if type(manager) ~= 'table' or type(manager.SpawnAsset) ~= 'function' then
        error('battlecmd_prebattle_missing_manager')
    end
    if player == nil or type(supply) ~= 'number' then
        error('battlecmd_prebattle_bad_args')
    end
end

function PREBATTLE.sum_item_costs(items)
    local sum = 0
    for i = 1, #(items or {}) do
        sum = sum + (tonumber(items[i].cost) or 0)
    end
    return sum
end

function PREBATTLE.planned_works_reserved_cost(plan, guns)
    local c = PREBATTLE.sum_item_costs(plan.comms) + PREBATTLE.sum_item_costs(plan.firepower)
    local g_n = math.min(2, #(guns or {}))
    return c + g_n * 60
end

function PREBATTLE.execute_works_and_fill(
    manager,
    player,
    active_cmd,
    plan,
    cands,
    by_id,
    upg_by_id,
    ctx,
    existing_works_n,
    budget
)
    if ctx.enable_lattice then
        local work_state = { total = existing_works_n, cap = 192 }
        -- Keep at least 1-2 infantry companies' Supply above plan.reserve_floor during earthworks construction
        -- so tight-Supply maps never dig trenches they cannot man while preserving plan.reserve_floor.
        local base_floor = plan.reserve_floor or 0
        local spendable_now = math.max(0, (PGGame.Get_Player_Currency(player) or budget) - base_floor)
        local works_floor = base_floor + math.min(200, math.floor(spendable_now * 0.50))
        spawn_planned_list(manager, player, plan.trenches, by_id, upg_by_id, works_floor, work_state)
        spawn_planned_list(manager, player, plan.comms, by_id, nil, works_floor, work_state)
        spawn_planned_list(manager, player, plan.firepower, by_id, nil, works_floor, work_state)
        local after_tr = build_live_snapshot()
        fill_planned_trenches_direct(player, after_tr, active_cmd, base_floor)
        buy_extra_template_guns(manager, player, cands.guns, base_floor)
        return
    end
    -- Non-lattice path (Attack or digging_planner=false): preserve exact baseline build/fill/support sequence.
    spawn_planned_list(manager, player, plan.trenches, by_id, upg_by_id)
    local after_tr = build_live_snapshot()
    local fill_floor = (plan.reserve_floor or 0) + PREBATTLE.planned_works_reserved_cost(plan, cands.guns)
    fill_planned_trenches_direct(player, after_tr, active_cmd, fill_floor)
    spawn_planned_list(manager, player, plan.comms, by_id, nil, plan.reserve_floor)
    spawn_planned_list(manager, player, plan.firepower, by_id, nil, plan.reserve_floor)
    buy_extra_template_guns(manager, player, cands.guns, plan.reserve_floor)
    run_prebattle_support_plan(active_cmd, player)
end

local function run_live_prebattle(cmd, _, manager, player, supply, layout)
    local active_cmd = cmd or RUNTIME.cmd
    PREBATTLE.validate_prebattle_args(active_cmd, manager, player, supply)
    if RUNTIME.prebattle_works_done then
        return 0
    end
    RUNTIME.player_ref = player
    sync_commander_role(active_cmd)
    local techs = collect_techs(player)
    active_cmd.own_techs = techs
    active_cmd.profile = Core.build_capability_profile(Data, techs, nil, active_cmd.difficulty)
    local start_cur = PGGame.Get_Player_Currency(player) or supply
    local use_lattice_role = active_cmd.role ~= 'attack' and Core.feature_enabled(Data, 'digging_planner')
    if use_lattice_role then
        run_prebattle_support_plan(active_cmd, player)
    end
    local after_sup_cur = PGGame.Get_Player_Currency(player) or start_cur
    local budget = math.min(supply, after_sup_cur)
    local snap = build_live_snapshot()
    local cands = convert_layout_to_candidates(manager, layout, RUNTIME.own_hq, snap.own_flags)
    promote_south_mortar_candidates(manager, cands, active_cmd.profile)
    local by_id = index_candidates(cands)
    local targets, fwd = build_approach_targets(snap, cands)
    local ctx, existing_works_n = PREBATTLE.build_plan_ctx(active_cmd, player, snap, targets, fwd)
    local plan = Siting.plan_prebattle(Data, Core, active_cmd.profile, active_cmd.role, budget, cands, ctx)
    RUNTIME.prebattle_reserve_floor = plan.reserve_floor
    local upg_by_id = {}
    for i = 1, #plan.upgrades do
        upg_by_id[plan.upgrades[i].id] = plan.upgrades[i].obj_type
    end
    PREBATTLE.execute_works_and_fill(
        manager,
        player,
        active_cmd,
        plan,
        cands,
        by_id,
        upg_by_id,
        ctx,
        existing_works_n,
        budget
    )
    RUNTIME.prebattle_works_done = true
    local end_cur = PGGame.Get_Player_Currency(player) or start_cur
    return math.max(0, start_cur - end_cur)
end

local function buy_prebattle_infantry(player, snap, active_cmd)
    if RUNTIME.prebattle_infantry_bought then
        return 0
    end
    RUNTIME.prebattle_infantry_bought = true
    local floor = derive_bucket_reserve_floor(active_cmd, snap.supply)
    local inf_n = fill_planned_trenches_direct(player, snap, active_cmd, floor)
    local tk_n = deploy_opening_tanks(player, snap, active_cmd, floor)
    return inf_n + tk_n
end

local function collect_usable_trench_refs(snap)
    local gd = live_aidata()
    local existing = gd and type(gd.Assets) == 'table' and gd.Assets.DefensiveTrenches or nil
    if type(existing) == 'table' and #existing > 0 then
        return existing
    end
    local refs = {}
    for i = 1, #(snap.own_trenches or {}) do
        local tr = snap.own_trenches[i]
        local ref = not tr.is_comm and resolve_object_ref(tr.id) or nil
        if ref ~= nil and is_alive_obj(ref) then
            refs[#refs + 1] = ref
        end
    end
    return refs
end

local function invoke_stock_allocate_chain(dm, trench_refs)
    local orig_dm = RUNTIME.originals and RUNTIME.originals.dm or nil
    if dm == nil or type(orig_dm) ~= 'table' or type(orig_dm.AllocateDefenses) ~= 'function' then
        return false, 'missing_orig_dm_allocate'
    end
    RUNTIME.in_stock_dm_rescue = true
    local ok_a, err_a = pcall(orig_dm.AllocateDefenses, dm, trench_refs)
    RUNTIME.in_stock_dm_rescue = false
    return ok_a, err_a
end

local function collect_new_infantry_ids(before_cos, after_cos)
    local seen = {}
    for i = 1, #(before_cos or {}) do
        if before_cos[i].id ~= nil then
            seen[before_cos[i].id] = true
        end
    end
    local added = {}
    for i = 1, #(after_cos or {}) do
        local c = after_cos[i]
        if c.is_tank ~= true and c.id ~= nil and not seen[c.id] then
            added[#added + 1] = c.id
        end
    end
    return added
end

local function run_zero_company_safety_net(player, snap)
    if RUNTIME.stock_deploy_fallback_used or player == nil then
        return nil
    end
    if count_own_infantry(snap.own_companies) > 0 then
        return nil
    end
    local before_cur = PGGame.Get_Player_Currency(player) or 0
    if before_cur < 50 or (snap.corps_stock or 0) <= 0 then
        return nil
    end
    RUNTIME.stock_deploy_fallback_used = true
    local dm = (RUNTIME.inst and RUNTIME.inst.defense_mgr) or DefenseManager
    local trench_refs = collect_usable_trench_refs(snap)
    log_commander(
        'V2_BC safety net: 0 infantry after deploy (Supply='
            .. tostring(before_cur)
            .. ', stock='
            .. tostring(snap.corps_stock)
            .. ', trenches='
            .. tostring(#trench_refs)
            .. '); running stock AllocateDefenses chain'
    )
    local ok_a, err_a = invoke_stock_allocate_chain(dm, trench_refs)
    if not ok_a then
        log_commander('V2_BC safety net stock AllocateDefenses error: ' .. tostring(err_a))
    end
    local after_snap = build_live_snapshot()
    local added_ids = collect_new_infantry_ids(snap.own_companies, after_snap.own_companies)
    local after_cur = PGGame.Get_Player_Currency(player) or before_cur
    if #added_ids > 0 then
        log_commander(
            'V2_BC safety net rescued '
                .. tostring(#added_ids)
                .. ' infantry (spent='
                .. tostring(math.max(0, before_cur - after_cur))
                .. ', ok='
                .. tostring(ok_a)
                .. ')'
        )
        return after_snap
    end
    if ok_a then
        log_commander('V2_BC safety net stock AllocateDefenses created 0 infantry companies')
    end
    return nil
end

local function next_deploy_trench(trs, used)
    for i = 1, #(trs or {}) do
        local tr = trs[i]
        local avail = (tr.free_slots or 2) - (used[tr.id] or 0)
        if avail > 0 then
            used[tr.id] = (used[tr.id] or 0) + 1
            return tr
        end
    end
    return nil
end

local function deploy_attack_jump_off(cos, front, rear)
    local used = {}
    for i = 1, #(cos or {}) do
        local c = cos[i]
        if c.is_tank ~= true then
            local tr = next_deploy_trench(front, used) or next_deploy_trench(rear, used)
            if tr ~= nil then
                live_issue_order(c.id, 'enter_trench', tr.id, nil, nil)
            end
        end
    end
end

local function dispatch_deploy_assignments(assignments)
    for i = 1, #assignments do
        local a = assignments[i]
        if a.trench_id ~= nil then
            live_issue_order(a.unit_id, 'enter_trench', a.trench_id, nil, nil)
        elseif a.x ~= nil and a.y ~= nil then
            live_issue_order(a.unit_id, 'attack_move', nil, a.x, a.y)
        end
    end
end

local function collect_ungarrisoned_companies(cos)
    local loose = {}
    for i = 1, #(cos or {}) do
        if cos[i].occupied_trench_id == nil then
            loose[#loose + 1] = cos[i]
        end
    end
    return loose
end

local function run_live_deploy(cmd)
    local active_cmd = cmd or RUNTIME.cmd
    if not Defence or not active_cmd then
        return
    end
    sync_commander_role(active_cmd)
    local player = get_ai_player()
    local snap = build_live_snapshot()
    if buy_prebattle_infantry(player, snap, active_cmd) > 0 then
        snap = build_live_snapshot()
    end
    local rescued_snap = run_zero_company_safety_net(player, snap)
    if rescued_snap ~= nil then
        snap = rescued_snap
    end
    local loose = collect_ungarrisoned_companies(snap.own_companies)
    local front, rear = split_front_rear_trenches(snap.own_trenches)
    if active_cmd.role == 'attack' and (#front > 0 or #rear > 0) then
        if #loose > 0 then
            deploy_attack_jump_off(loose, front, rear)
        end
        return
    end
    local res_id = snap.fallback_trench and snap.fallback_trench.id or (rear[1] and rear[1].id)
    local dep = Defence.plan_depth_deployment(loose, front, rear, res_id, {
        own_flags = snap.own_flags,
        own_hq = snap.own_hq,
    })
    dispatch_deploy_assignments(dep.assignments)
end

local ensure_hydrated
local persist_state

-- Zero-upvalue top-level hook dispatchers (build-17044257 SaveLoad-safe).
function V2_BC_Dispatch(group, key, ...)
    if RUNTIME.in_stock_dm_rescue and group == 'dm' then
        local orig_fn = RUNTIME.originals and RUNTIME.originals.dm and RUNTIME.originals.dm[key]
        if type(orig_fn) == 'function' then
            return orig_fn(...)
        end
        return nil
    end
    if Takeover then
        ensure_hydrated()
        if RUNTIME.inst ~= nil and type(AIData) == 'table' and type(Takeover.sync_aidata) == 'function' then
            Takeover.sync_aidata(RUNTIME.inst, AIData)
        end
        local prev_l, prev_u = Takeover.order_leak_counts(RUNTIME.inst)
        local res = Takeover.dispatch_slot(RUNTIME, RUNTIME.originals, group, key, ...)
        if Takeover.should_persist_dispatch(RUNTIME.inst, group, key, prev_l, prev_u) then
            persist_state()
        end
        return res
    end
    return nil
end

function V2_BC_PbmInit(...)
    return V2_BC_Dispatch('pbm', 'Init', ...)
end
function V2_BC_PbmPurchase(...)
    return V2_BC_Dispatch('pbm', 'PurchaseTrenches', ...)
end
function V2_BC_PbmSupplement(...)
    return V2_BC_Dispatch('pbm', 'Supplement', ...)
end
function V2_BC_DmAlloc(...)
    return V2_BC_Dispatch('dm', 'AllocateDefenses', ...)
end
function V2_BC_DmInit(...)
    return V2_BC_Dispatch('dm', 'Init', ...)
end
function V2_BC_DmSpawn(...)
    return V2_BC_Dispatch('dm', 'SpawnDefenders', ...)
end
function V2_BC_DmSend(...)
    return V2_BC_Dispatch('dm', 'SendDefenders', ...)
end
function V2_BC_DmTrenches(...)
    return V2_BC_Dispatch('dm', 'AllocateTrenches', ...)
end
function V2_BC_DmAdjust(...)
    return V2_BC_Dispatch('dm', 'AdjustDefenses', ...)
end
function V2_BC_OmInit(...)
    return V2_BC_Dispatch('om', 'Init', ...)
end
function V2_BC_OmPhase(...)
    return V2_BC_Dispatch('om', 'GamePhase_Start', ...)
end
function V2_BC_OmCoord(...)
    return V2_BC_Dispatch('om', 'CoordinateAttackers', ...)
end
function V2_BC_OmDir(...)
    return V2_BC_Dispatch('om', 'Director', ...)
end
function V2_BC_OmCf(...)
    return V2_BC_Dispatch('om', 'Director_CheckCeaseFireOrSurrender', ...)
end
function V2_BC_OmScout(...)
    return V2_BC_Dispatch('om', 'ScoutCheck', ...)
end
function V2_BC_OmRally(...)
    return V2_BC_Dispatch('om', 'Rally', ...)
end
function V2_BC_OmRallyDone(...)
    return V2_BC_Dispatch('om', 'IsRallyComplete', ...)
end
function V2_BC_OmAtkRallied(...)
    return V2_BC_Dispatch('om', 'AttackWithRalliedForces', ...)
end
function V2_BC_OmAtk(...)
    return V2_BC_Dispatch('om', 'Attack', ...)
end
function V2_BC_OmSendAtk(...)
    return V2_BC_Dispatch('om', 'SendAttackForce', ...)
end
function V2_BC_OmManual(...)
    return V2_BC_Dispatch('om', 'ManualAttack', ...)
end
function V2_BC_OmRallyUnits(...)
    return V2_BC_Dispatch('om', 'RallyUnits', ...)
end
function V2_BC_OmRetDef(...)
    return V2_BC_Dispatch('om', 'ReturnToDefense', ...)
end
function V2_BC_OmContAtk(...)
    return V2_BC_Dispatch('om', 'ContinueAttacking', ...)
end
function V2_BC_OmUndermine(...)
    return V2_BC_Dispatch('om', 'ConductUndermining', ...)
end
function V2_BC_OmRedirect(...)
    return V2_BC_Dispatch('om', 'RedirectRally', ...)
end
function V2_BC_OmRetAtk(...)
    return V2_BC_Dispatch('om', 'ReturnAttackers', ...)
end
function V2_BC_AmInit(...)
    return V2_BC_Dispatch('am', 'Init', ...)
end
function V2_BC_AmPhase(...)
    return V2_BC_Dispatch('am', 'GamePhase_Start', ...)
end
function V2_BC_AmObjCreated(...)
    return V2_BC_Dispatch('am', 'ObjectCreated', ...)
end
function V2_BC_AmCB(...)
    return V2_BC_Dispatch('am', 'CounterBatteryFire', ...)
end
function V2_BC_AmBalRaised(...)
    return V2_BC_Dispatch('am', 'BalloonRaised', ...)
end
function V2_BC_AmReq(...)
    return V2_BC_Dispatch('am', 'RequestArtillery', ...)
end
function V2_BC_AmFire(...)
    return V2_BC_Dispatch('am', 'FireArtillery', ...)
end
function V2_BC_AmAir(...)
    return V2_BC_Dispatch('am', 'LaunchAirMission', ...)
end
function V2_BC_AmBalloon(...)
    return V2_BC_Dispatch('am', 'AdjustBalloons', ...)
end
function V2_BC_EmInit(...)
    return V2_BC_Dispatch('em', 'Init', ...)
end
function V2_BC_EmFns(...)
    return V2_BC_Dispatch('em_fn', 'FireActions', ...)
end
function V2_BC_EmFn(...)
    return V2_BC_Dispatch('em_fn', 'FireAction', ...)
end
function V2_BC_EmDelay(...)
    return V2_BC_Dispatch('em_fn', 'FireActionDelayed', ...)
end
function V2_BC_EmRep(...)
    return V2_BC_Dispatch('em_fn', 'FireActionRepeat', ...)
end
function V2_BC_EmWDelay(...)
    return V2_BC_Dispatch('em_fn', 'FireActionsWithDelay', ...)
end
function V2_BC_TmEnter(...)
    return V2_BC_Dispatch('tm', 'EnterTrench', ...)
end
function V2_BC_CbCap(...)
    return V2_BC_Dispatch('cb', 'cb_capture', ...)
end
function V2_BC_CbComb(...)
    return V2_BC_Dispatch('cb', 'cb_combat', ...)
end
function V2_BC_CbCombState(...)
    return V2_BC_Dispatch('cb', 'cb_combat_state', ...)
end
function V2_BC_CbCtrl(...)
    return V2_BC_Dispatch('cb', 'cb_control', ...)
end
function V2_BC_CbArty(...)
    return V2_BC_Dispatch('cb', 'cb_arty', ...)
end
function V2_BC_CbHelp(...)
    return V2_BC_Dispatch('cb', 'cb_help', ...)
end
function V2_BC_RpcRetDef(...)
    return V2_BC_Dispatch('rpc', 'AIReturnToDefense', ...)
end
function V2_BC_RpcContAtk(...)
    return V2_BC_Dispatch('rpc', 'AIContinueAttacking', ...)
end
function V2_BC_RpcRally(...)
    return V2_BC_Dispatch('rpc', 'AIRallyUnits', ...)
end
function V2_BC_RpcSendAtk(...)
    return V2_BC_Dispatch('rpc', 'AISendAttack', ...)
end
function V2_BC_RpcSetEvent(...)
    return V2_BC_Dispatch('rpc', 'AISetEventEnabled', ...)
end
function V2_BC_RpcSetPrio(...)
    return V2_BC_Dispatch('rpc', 'AISetTargetingPriorities', ...)
end
function V2_BC_RpcDisSurr(...)
    return V2_BC_Dispatch('rpc', 'AIDisableSurrender', ...)
end
function V2_BC_LoadGameplayData(...)
    return V2_BC_Dispatch('rpc', 'LoadGameplayData', ...)
end
function V2_BC_TgwaiInit(...)
    return V2_BC_Dispatch('tgwai', 'Initialize', ...)
end
function V2_BC_TgwaiPrebattle(...)
    return V2_BC_Dispatch('tgwai', 'CheckUnderminingAndPrebattleBombardment', ...)
end
function V2_BC_PgsSetCurrency(...)
    return V2_BC_Dispatch('pgs', 'Set_Player_Currency', ...)
end
function V2_BC_PgsQueuePrebattleArty(...)
    return V2_BC_Dispatch('pgs', 'Queue_Pre_Battle_Artillery_Event', ...)
end
function V2_BC_PgsOrderPos(...)
    return V2_BC_Dispatch('pgs', 'Order_Company_With_Target_Position', ...)
end
function V2_BC_PgsOrderObj(...)
    return V2_BC_Dispatch('pgs', 'Order_Company_With_Target_Object', ...)
end
function V2_BC_PgsGarrison(...)
    return V2_BC_Dispatch('pgs', 'Order_Company_Garrison_Trench', ...)
end
function V2_BC_PgsUngarrison(...)
    return V2_BC_Dispatch('pgs', 'Order_Company_Ungarrison', ...)
end
function V2_BC_PgsRetreat(...)
    return V2_BC_Dispatch('pgs', 'Retreat_Company', ...)
end

function V2_BC_OnObjectCreated(ev)
    if not (Takeover and SupportBridge) then
        return
    end
    ensure_hydrated()
    if not RUNTIME.inst or not Takeover.is_active(RUNTIME.inst) then
        return
    end
    local rt = get_support_runtime()
    if rt then
        SupportBridge.on_object_created(
            { PGGame = PGGame, PGServer = PGServer },
            rt,
            get_ai_player(),
            ev,
            UnitTraits,
            live_aidata()
        )
    end
end

function V2_BC_OnEnemyArtyFired(_, user_data)
    if not (Takeover and SupportBridge) then
        return
    end
    ensure_hydrated()
    if not RUNTIME.inst or not Takeover.is_active(RUNTIME.inst) then
        return
    end
    local rt = get_support_runtime()
    if rt then
        SupportBridge.on_enemy_arty_fired(
            { PGGame = PGGame, PGServer = PGServer },
            rt,
            get_ai_player(),
            user_data
        )
    end
end

local function stop_tick_timer()
    if RUNTIME.timer_id ~= nil and type(PGGame.Stop_Timer) == 'function' then
        pcall(PGGame.Stop_Timer, RUNTIME.timer_id)
    end
    RUNTIME.timer_id = nil
end

function V2_BC_Tick()
    if not Takeover then
        stop_tick_timer()
        return
    end
    ensure_hydrated()
    if not RUNTIME.inst or not Takeover.is_active(RUNTIME.inst) then
        stop_tick_timer()
        return
    end
    RUNTIME.elapsed = RUNTIME.elapsed + 1.0
    Takeover.tick(RUNTIME.inst, RUNTIME.elapsed, 1.0)
    if not Takeover.is_active(RUNTIME.inst) then
        stop_tick_timer()
    end
    persist_state()
end

local function start_tactical_battle_phase()
    if Takeover.check_human_seat(RUNTIME.inst) then
        stop_tick_timer()
        persist_state()
        return
    end
    RUNTIME.elapsed = 0.0
    sync_commander_role(RUNTIME.cmd)
    local player = get_ai_player()
    if player ~= nil and RUNTIME.cmd and Core and Data then
        local techs = collect_techs(player)
        RUNTIME.cmd.own_techs = techs
        RUNTIME.cmd.profile = Core.build_capability_profile(Data, techs, nil, RUNTIME.cmd.difficulty)
    end
    if not RUNTIME.inst.state.deploy_handled then
        local ok_d, err_d = Takeover.run_scoped(RUNTIME.inst, run_live_deploy, RUNTIME.cmd)
        if not ok_d then
            Takeover.rollback(RUNTIME.inst, tostring(err_d), 'on_deploy')
            stop_tick_timer()
            persist_state()
            return
        end
    end
    Takeover.battle_start(RUNTIME.inst, 0.0)
    if Takeover.is_active(RUNTIME.inst) then
        if RUNTIME.timer_id == nil then
            RUNTIME.timer_id = PGGame.Create_Timer()
        end
        PGGame.Start_Timer(RUNTIME.timer_id, true, 1.0, V2_BC_Tick)
    else
        stop_tick_timer()
    end
    persist_state()
end

function V2_BC_PhaseStarted(payload)
    local phase = type(payload) == 'table' and (payload.PhaseName or payload.GamePhase) or nil
    if phase == 'GAME_PHASE_TACTICAL_BATTLE' and Takeover then
        ensure_hydrated()
        if RUNTIME.inst and Takeover.is_active(RUNTIME.inst) then
            start_tactical_battle_phase()
        end
    elseif
        phase ~= nil
        and phase ~= 'GAME_PHASE_PRE_BATTLE'
        and phase ~= 'GAME_PHASE_TACTICAL_PRE_BATTLE'
        and phase ~= 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS'
    then
        stop_tick_timer()
    end
end

function V2_BestAI_PurchaseTrenches(manager, player, supply, layout)
    if not Takeover then
        return 0
    end
    ensure_hydrated()
    if not RUNTIME.inst or not Takeover.is_active(RUNTIME.inst) then
        return 0
    end
    local ok, res =
        Takeover.run_scoped(RUNTIME.inst, run_live_prebattle, RUNTIME.cmd, nil, manager, player, supply, layout)
    if not ok then
        Takeover.rollback(RUNTIME.inst, tostring(res), 'on_prebattle')
        persist_state()
        return 0
    end
    persist_state()
    return tonumber(res) or 0
end

local function build_wrapper_map()
    return {
        pbm_Init = V2_BC_PbmInit,
        pbm_PurchaseTrenches = V2_BC_PbmPurchase,
        pbm_Supplement = V2_BC_PbmSupplement,
        dm_AllocateDefenses = V2_BC_DmAlloc,
        dm_Init = V2_BC_DmInit,
        dm_SpawnDefenders = V2_BC_DmSpawn,
        dm_SendDefenders = V2_BC_DmSend,
        dm_AllocateTrenches = V2_BC_DmTrenches,
        dm_AdjustDefenses = V2_BC_DmAdjust,
        om_Init = V2_BC_OmInit,
        om_GamePhase_Start = V2_BC_OmPhase,
        om_CoordinateAttackers = V2_BC_OmCoord,
        om_Director = V2_BC_OmDir,
        om_Director_CheckCeaseFireOrSurrender = V2_BC_OmCf,
        om_ScoutCheck = V2_BC_OmScout,
        om_Rally = V2_BC_OmRally,
        om_IsRallyComplete = V2_BC_OmRallyDone,
        om_AttackWithRalliedForces = V2_BC_OmAtkRallied,
        om_Attack = V2_BC_OmAtk,
        om_SendAttackForce = V2_BC_OmSendAtk,
        om_ManualAttack = V2_BC_OmManual,
        om_RallyUnits = V2_BC_OmRallyUnits,
        om_ReturnToDefense = V2_BC_OmRetDef,
        om_ContinueAttacking = V2_BC_OmContAtk,
        om_ConductUndermining = V2_BC_OmUndermine,
        om_RedirectRally = V2_BC_OmRedirect,
        om_ReturnAttackers = V2_BC_OmRetAtk,
        am_Init = V2_BC_AmInit,
        am_GamePhase_Start = V2_BC_AmPhase,
        am_ObjectCreated = V2_BC_AmObjCreated,
        am_CounterBatteryFire = V2_BC_AmCB,
        am_BalloonRaised = V2_BC_AmBalRaised,
        am_RequestArtillery = V2_BC_AmReq,
        am_FireArtillery = V2_BC_AmFire,
        am_LaunchAirMission = V2_BC_AmAir,
        am_AdjustBalloons = V2_BC_AmBalloon,
        em_Init = V2_BC_EmInit,
        em_fn_FireActions = V2_BC_EmFns,
        em_fn_FireAction = V2_BC_EmFn,
        em_fn_FireActionDelayed = V2_BC_EmDelay,
        em_fn_FireActionRepeat = V2_BC_EmRep,
        em_fn_FireActionsWithDelay = V2_BC_EmWDelay,
        tm_EnterTrench = V2_BC_TmEnter,
        cb_capture = V2_BC_CbCap,
        cb_combat = V2_BC_CbComb,
        cb_combat_state = V2_BC_CbCombState,
        cb_control = V2_BC_CbCtrl,
        cb_arty = V2_BC_CbArty,
        cb_help = V2_BC_CbHelp,
        rpc_AIReturnToDefense = V2_BC_RpcRetDef,
        rpc_AIContinueAttacking = V2_BC_RpcContAtk,
        rpc_AIRallyUnits = V2_BC_RpcRally,
        rpc_AISendAttack = V2_BC_RpcSendAtk,
        rpc_AISetEventEnabled = V2_BC_RpcSetEvent,
        rpc_AISetTargetingPriorities = V2_BC_RpcSetPrio,
        rpc_AIDisableSurrender = V2_BC_RpcDisSurr,
        rpc_LoadGameplayData = V2_BC_LoadGameplayData,
        tgwai_Initialize = V2_BC_TgwaiInit,
        tgwai_CheckUnderminingAndPrebattleBombardment = V2_BC_TgwaiPrebattle,
        pgs_Set_Player_Currency = V2_BC_PgsSetCurrency,
        pgs_Queue_Pre_Battle_Artillery_Event = V2_BC_PgsQueuePrebattleArty,
        pgs_Order_Company_With_Target_Position = V2_BC_PgsOrderPos,
        pgs_Order_Company_With_Target_Object = V2_BC_PgsOrderObj,
        pgs_Order_Company_Garrison_Trench = V2_BC_PgsGarrison,
        pgs_Order_Company_Ungarrison = V2_BC_PgsUngarrison,
        pgs_Retreat_Company = V2_BC_PgsRetreat,
    }
end

local function dispatch_step_plugin(cmd, ctx, snap)
    if cmd.role == 'attack' and Attack and type(Attack.step_attack) == 'function' then
        return Attack.step_attack(cmd, ctx, snap)
    end
    return Defence.step_defence(cmd, ctx, snap)
end

local function live_issue_ceasefire()
    if RUNTIME.ceasefire_offered then
        return false
    end
    if type(PGGame.Get_Is_Campaign) == 'function' then
        local ok_c, is_camp = pcall(PGGame.Get_Is_Campaign)
        if ok_c and is_camp == false then
            return false
        end
    end
    if type(Misc) ~= 'table' or type(Misc.StartTacticalStrategicGameEvent) ~= 'function' then
        return false
    end
    local player = get_ai_player()
    local ok_f, fac = false, nil
    if player ~= nil then
        ok_f, fac = pcall(PGGame.Get_Player_Faction, player)
    end
    local event_name = (ok_f and fac == 'Faction1') and 'HARDCHOICE_AI_CEASE_FIRE_AS_ALLIED_00'
        or 'HARDCHOICE_AI_CEASE_FIRE_AS_GERMANS_00'
    local ok = pcall(Misc.StartTacticalStrategicGameEvent, event_name)
    if ok then
        RUNTIME.ceasefire_offered = true
    end
    return ok
end

local function build_commander(player)
    local gd = live_aidata()
    local role = (gd ~= nil and gd.OffensiveMode == true) and 'attack' or 'defend'
    local support_bundle = (SUPPORT_CFG and FireSupport and FireSafety and AirBalloon)
            and { cfg = SUPPORT_CFG, fire_support = FireSupport, safety = FireSafety, air = AirBalloon }
        or nil
    return Shell.new(Data, Core, {
        side = role == 'attack' and 'atk' or 'def',
        role = role,
        own_techs = collect_techs(player),
        unit_traits = UnitTraits,
        support = support_bundle,
        step_plugin = dispatch_step_plugin,
        on_prebattle_fn = run_live_prebattle,
        on_deploy_fn = run_live_deploy,
        snapshot_fn = build_live_snapshot,
        vision_fn = live_vision_query,
        issue_order = live_issue_order,
        run_fire_support = live_step_fire_support,
        issue_reinforce = live_issue_reinforce,
        issue_ceasefire = live_issue_ceasefire,
    })
end

local function export_numeric_key_set(tbl)
    local ids = {}
    if type(tbl) ~= 'table' then
        return ids
    end
    for oid in pairs(tbl) do
        if type(oid) == 'number' then
            ids[#ids + 1] = oid
        end
    end
    table.sort(ids)
    return ids
end

local function export_initial_flag_ids()
    if RUNTIME.own_flag_ids_cache == nil then
        RUNTIME.own_flag_ids_cache = export_numeric_key_set(RUNTIME.own_flags_initial)
    end
    local out = {}
    for i = 1, #RUNTIME.own_flag_ids_cache do
        out[i] = RUNTIME.own_flag_ids_cache[i]
    end
    return out
end

local function restore_initial_flag_ids(ids)
    if type(ids) ~= 'table' then
        return
    end
    RUNTIME.own_flag_ids_cache = nil
    for i = 1, #ids do
        local oid = tonumber(ids[i])
        if oid ~= nil then
            RUNTIME.own_flags_initial[oid] = RUNTIME.own_flags_initial[oid] or { id = oid }
        end
    end
end

local function restore_watched_enemy_arty_ids(ids)
    local rt = get_support_runtime()
    if rt == nil or type(ids) ~= 'table' then
        return
    end
    for i = 1, #ids do
        local oid = tonumber(ids[i])
        if oid ~= nil then
            rt.watched_enemy_arty[oid] = true
        end
    end
end

local function export_peak_hp()
    local out = {}
    for oid, hp in pairs(RUNTIME.company_peak_hp) do
        if type(oid) == 'number' and type(hp) == 'number' then
            out[oid] = hp
        end
    end
    return out
end

local function restore_peak_hp(tbl)
    if type(tbl) ~= 'table' then
        return
    end
    for oid, hp in pairs(tbl) do
        if type(oid) == 'number' and type(hp) == 'number' then
            RUNTIME.company_peak_hp[oid] = hp
        end
    end
end

local function extract_entry_oid(entry)
    if type(entry) == 'table' then
        if entry.gameReference ~= nil then
            return PGGame.Get_Object_ID(entry.gameReference)
        end
        if entry.id ~= nil then
            return entry.id
        end
    end
    return PGGame.Get_Object_ID(entry)
end

local function collect_existing_list_ids(list)
    local seen = {}
    if type(list.GetList) ~= 'function' then
        return seen
    end
    local ok, items = pcall(list.GetList, list)
    if ok and type(items) == 'table' then
        for _, entry in pairs(items) do
            local oid = extract_entry_oid(entry)
            if oid ~= nil then
                seen[oid] = true
            end
        end
    end
    return seen
end

local function build_stock_behaviors(ref)
    if type(CompanyBehaviors) == 'table' and type(CompanyBehaviors.SetBehaviors) == 'function' then
        local ok_b, handle = pcall(CompanyBehaviors.SetBehaviors, CompanyBehaviors, ref, {})
        if ok_b then
            return handle
        end
    end
    return nil
end

local function is_handoff_company_ref(ref)
    if ref == nil or not PGGame.Is_Object_Valid(ref) or has_state(ref, 'Dead') then
        return false
    end
    if PGGame.Get_Object_Classification(ref) ~= 'Company' then
        return false
    end
    local ot = string.upper(PGGame.Get_Object_Type_Name(ref) or '')
    local role = classify_company_role(ref, ot)
    return role == 'infantry' or role == 'tank'
end

local function add_handoff_company(list, seen, ref, gd)
    if not is_handoff_company_ref(ref) then
        return
    end
    local oid = PGGame.Get_Object_ID(ref)
    if oid ~= nil and seen[oid] then
        return
    end
    if oid ~= nil then
        seen[oid] = true
    end
    pcall(list.Add, list, ref, build_stock_behaviors(ref), gd)
end

local function handoff_companies_to_stock(env)
    stop_tick_timer()
    local dm = type(env) == 'table' and env.DefenseManager or DefenseManager
    local player = get_ai_player()
    if type(dm) ~= 'table' or type(dm.Assets) ~= 'table' or player == nil then
        return
    end
    local list = dm.Assets.DefensiveCompanies
    if type(list) ~= 'table' or type(list.Add) ~= 'function' then
        return
    end
    local gd = dm.GameplayData or live_aidata()
    local seen = collect_existing_list_ids(list)
    local objs = list_player_objects(player)
    for i = 1, #objs do
        add_handoff_company(list, seen, objs[i], gd)
    end
    if type(dm.AllocateTrenches) == 'function' and type(list.GetList) == 'function' then
        local ok_l, items = pcall(list.GetList, list)
        if ok_l and type(items) == 'table' then
            pcall(dm.AllocateTrenches, dm, items)
        end
    end
end

local function build_takeover_opts(enabled)
    return {
        enabled = enabled,
        wrappers = build_wrapper_map(),
        originals = RUNTIME.originals,
        get_player = get_ai_player,
        get_aidata = function()
            return type(AIData) == 'table' and AIData or nil
        end,
        on_log = log_commander,
        on_handoff = handoff_companies_to_stock,
        on_bind = function(inst)
            RUNTIME.inst = inst
        end,
        on_om_init = function()
            if not RUNTIME.phase_registered then
                RUNTIME.phase_registered = true
                PGGame.Register_Global_Signal('GamePhaseStarted', V2_BC_PhaseStarted)
                PGGame.Register_Global_Signal('ServerObjectCreationEvent', V2_BC_OnObjectCreated)
            end
        end,
        commander = RUNTIME.cmd,
    }
end

local function export_wire_breaches()
    local ids, xs, ys = {}, {}, {}
    for i = 1, #(RUNTIME.wire_breaches or {}) do
        local b = RUNTIME.wire_breaches[i]
        ids[#ids + 1] = b.id or i
        xs[#xs + 1] = b.x or 0
        ys[#ys + 1] = b.y or 0
    end
    return { ids = ids, xs = xs, ys = ys }
end

local function restore_wire_breaches(saved_wb)
    RUNTIME.wire_breaches = {}
    if type(saved_wb) ~= 'table' or type(saved_wb.ids) ~= 'table' then
        return
    end
    for i = 1, #saved_wb.ids do
        RUNTIME.wire_breaches[#RUNTIME.wire_breaches + 1] = {
            id = saved_wb.ids[i],
            x = tonumber(saved_wb.xs and saved_wb.xs[i]) or 0,
            y = tonumber(saved_wb.ys and saved_wb.ys[i]) or 0,
            safe = true,
        }
    end
end

persist_state = function()
    if not Takeover or not RUNTIME.inst then
        return
    end
    local exported = Takeover.export_state(RUNTIME.inst)
    if RUNTIME.cmd and type(RUNTIME.cmd.export_state) == 'function' then
        exported.cmd = RUNTIME.cmd.export_state()
    end
    if Attack and RUNTIME.cmd and type(Attack.export_state) == 'function' then
        exported.attack = Attack.export_state(RUNTIME.cmd)
    end
    exported.elapsed = RUNTIME.elapsed
    exported.prebattle_works_done = RUNTIME.prebattle_works_done == true
    exported.prebattle_infantry_bought = RUNTIME.prebattle_infantry_bought == true
    exported.prebattle_reserve_floor = RUNTIME.prebattle_reserve_floor
    exported.stock_deploy_fallback_used = RUNTIME.stock_deploy_fallback_used == true
    exported.ceasefire_offered = RUNTIME.ceasefire_offered == true
    exported.wire_breaches = export_wire_breaches()
    exported.own_team = RUNTIME.own_team
    exported.own_flag_ids = export_initial_flag_ids()
    exported.company_peak_hp = export_peak_hp()
    local rt = RUNTIME.support_rt
    exported.watched_enemy_arty_ids = export_numeric_key_set(rt and rt.watched_enemy_arty)
    exported.opening_supply = rt and tonumber(rt.opening_supply) or nil
    if RUNTIME.cmd and type(RUNTIME.cmd.feature_metadata) == 'function' then
        exported.features = RUNTIME.cmd.feature_metadata()
    end
    V2_BattleCmd_State = exported
end

local function sync_ott_traits()
    if OTTUnitTraits and UnitTraits and type(OTTUnitTraits.register_if_active) == 'function' then
        pcall(OTTUnitTraits.register_if_active, UnitTraits, PGGame, ModCompanyData)
    end
end

ensure_hydrated = function()
    if RUNTIME.inst ~= nil or not (Data and Takeover and Core and Shell and Defence) then
        return
    end
    if type(V2_BattleCmd_State) ~= 'table' then
        return
    end
    sync_ott_traits()
    local saved = V2_BattleCmd_State
    RUNTIME.cmd = build_commander(get_ai_player())
    if type(saved.cmd) == 'table' and type(RUNTIME.cmd.hydrate_state) == 'function' then
        RUNTIME.cmd.hydrate_state(saved.cmd)
    end
    if Attack and type(saved.attack) == 'table' and type(Attack.hydrate_state) == 'function' then
        Attack.hydrate_state(RUNTIME.cmd, saved.attack)
    end
    local function restore_runtime_fields(s)
        RUNTIME.elapsed = tonumber(s.elapsed) or 0.0
        RUNTIME.prebattle_works_done = s.prebattle_works_done == true
        RUNTIME.prebattle_infantry_bought = s.prebattle_infantry_bought == true
        RUNTIME.prebattle_reserve_floor = tonumber(s.prebattle_reserve_floor)
        RUNTIME.stock_deploy_fallback_used = s.stock_deploy_fallback_used == true
        RUNTIME.ceasefire_offered = s.ceasefire_offered == true
        restore_wire_breaches(s.wire_breaches)
        RUNTIME.own_team = s.own_team
        RUNTIME.entrances_scanned = false
        RUNTIME.entrances_anchor_missing = false
        RUNTIME.valid_state_cache = {}
        RUNTIME.logged_limit_zero = {}
        restore_initial_flag_ids(s.own_flag_ids)
        restore_peak_hp(s.company_peak_hp)
        restore_watched_enemy_arty_ids(s.watched_enemy_arty_ids)
        if s.opening_supply ~= nil then
            local rt = get_support_runtime()
            if rt ~= nil then
                rt.opening_supply = tonumber(s.opening_supply)
            end
        end
    end
    restore_runtime_fields(saved)
    local env = capture_env_table()
    if RUNTIME.originals == nil then
        RUNTIME.originals = Takeover.capture_originals(env)
    end
    local inst = Takeover.new(env, build_takeover_opts(false))
    Takeover.hydrate_state(inst, saved)
end

local orig_init_ai = InitializeAI

function InitializeAI(player_id, a2, a3)
    if type(player_id) == 'number' then
        RUNTIME.player_id = player_id
    elseif player_id ~= nil then
        RUNTIME.player_ref = player_id
    end
    if type(orig_init_ai) == 'function' then
        orig_init_ai(player_id, a2, a3)
    end
    if not (Data and Takeover and Core and Shell and Defence) then
        return
    end
    sync_ott_traits()
    RUNTIME.prebattle_works_done = false
    RUNTIME.prebattle_infantry_bought = false
    RUNTIME.prebattle_reserve_floor = nil
    RUNTIME.stock_deploy_fallback_used = false
    RUNTIME.refused_company_types = {}
    RUNTIME.reinforce_backoff_until = 0.0
    RUNTIME.last_reinforce_fail = nil
    RUNTIME.ceasefire_offered = false
    RUNTIME.last_own_flags = {}
    RUNTIME.last_own_trenches = {}
    RUNTIME.own_entrances = {}
    RUNTIME.entrances_scanned = false
    RUNTIME.entrances_anchor_missing = false
    RUNTIME.valid_state_cache = {}
    RUNTIME.logged_limit_zero = {}
    RUNTIME.static_meta = {}
    RUNTIME.static_meta_n = 0
    RUNTIME.trait_cache = {}
    RUNTIME.refs_by_id = {}
    RUNTIME.company_peak_hp = {}
    RUNTIME.support_rt = nil
    RUNTIME.own_flag_ids_cache = nil
    RUNTIME.seen_wires = {}
    RUNTIME.wire_breaches = {}
    RUNTIME.cmd = build_commander(get_ai_player())
    local env = capture_env_table()
    if RUNTIME.originals == nil then
        RUNTIME.originals = Takeover.capture_originals(env)
    end
    local master_on = Core.feature_enabled(Data, 'master_enabled')
    Takeover.new(env, build_takeover_opts(master_on))
    persist_state()
end
