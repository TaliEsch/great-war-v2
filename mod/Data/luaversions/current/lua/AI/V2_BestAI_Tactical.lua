-- Thin additive tactical AI entrypoint wrapping unmodified stock `AI.TGWAI`.
-- Zero forked stock files, zero `PGServer` mutations; routes persona selection,
-- Stage 1 yield-ground defence, and Stage 2 attack decisions through `V2/Core.lua`
-- and `V2/Store.lua` validated plain-data slots stored in Save/Load-safe global
-- `V2_BestAI_State` (re-hydrated via `Store.start(..., saved, true)` after reload).

local ok_stock, stock_res = pcall(function()
    return require('AI.TGWAI')
end)
local stock_ok = ok_stock
    and (stock_res == nil or stock_res == true)
    and type(InitializeAI) == 'function'
    and type(LoadGameplayData) == 'function'

local Core, Store, Util, CommanderData, Commander, Fortify, Defense
local AttackData, AttackRule, AttackAdapter
local PersonasData, PersonasRule
local SitingData, SitingRule, SitingAdapter
local UnitTraitsData, UnitTraits
local OTTUnitTraitsData, OTTUnitTraits
local CheatsBridge
local deps_ok = stock_ok

local function load_dep(loader)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(loader)
    deps_ok = ok and type(mod) == 'table'
    return deps_ok and mod or nil
end

local function load_optional_dep(loader)
    if not deps_ok then
        return nil
    end
    local ok, mod = pcall(loader)
    return (ok and type(mod) == 'table') and mod or nil
end

local function valid_siting_bundle(siting_data, siting_rule, siting_adapter)
    return type(siting_data) == 'table'
        and type(siting_rule) == 'table'
        and type(siting_rule.id) == 'string'
        and type(siting_rule.step) == 'function'
        and type(siting_rule.valid) == 'function'
        and type(siting_adapter) == 'table'
        and type(siting_adapter.run) == 'function'
end

local function load_siting_modules()
    local data = load_optional_dep(function()
        return require('V2.Mechanics.trench_sitingData')
    end)
    local rule = load_optional_dep(function()
        return require('V2.Mechanics.trench_siting')
    end)
    local adapter = load_optional_dep(function()
        return require('AI.V2_Strategies.V2_AI_TrenchSiting')
    end)
    if valid_siting_bundle(data, rule, adapter) then
        SitingData, SitingRule, SitingAdapter = data, rule, adapter
    end
end

local function load_personas_modules()
    PersonasData = load_optional_dep(function()
        return require('V2.Mechanics.general_personasData')
    end)
    PersonasRule = load_optional_dep(function()
        return require('V2.Mechanics.general_personas')
    end)
    if
        not (
            PersonasData
            and PersonasRule
            and type(PersonasRule.valid_personas) == 'function'
            and PersonasRule.valid_personas(PersonasData)
        )
    then
        PersonasData, PersonasRule = nil, nil
    end
end

local function load_ott_unit_traits_module()
    OTTUnitTraitsData = load_optional_dep(function()
        return require('V2.Mechanics.ott_unit_traitsData')
    end)
    OTTUnitTraits = load_optional_dep(function()
        return require('AI.V2_Strategies.V2_AI_OTTUnitTraits')
    end)
    if
        OTTUnitTraitsData
        and OTTUnitTraits
        and type(OTTUnitTraits.set_config) == 'function'
        and type(OTTUnitTraits.register_if_active) == 'function'
        and type(UnitTraits.register_startup_hook) == 'function'
    then
        OTTUnitTraits.set_config(OTTUnitTraitsData)
        UnitTraits.register_startup_hook(OTTUnitTraits.register_if_active)
    else
        OTTUnitTraitsData, OTTUnitTraits = nil, nil
    end
end

local function load_unit_traits_modules()
    UnitTraitsData = load_optional_dep(function()
        return require('V2.Mechanics.unit_traitsData')
    end)
    UnitTraits = load_optional_dep(function()
        return require('AI.V2_Strategies.V2_AI_UnitTraits')
    end)
    if UnitTraitsData and UnitTraits and type(UnitTraits.set_config) == 'function' then
        UnitTraits.set_config(UnitTraitsData)
        if Defense and type(Defense.set_unit_traits) == 'function' then
            Defense.set_unit_traits(UnitTraits)
        end
        if AttackAdapter and type(AttackAdapter.set_unit_traits) == 'function' then
            AttackAdapter.set_unit_traits(UnitTraits)
        end
        load_ott_unit_traits_module()
    else
        UnitTraitsData, UnitTraits = nil, nil
    end
end

local function load_modules()
    Core = load_dep(function()
        return require('V2.Core')
    end)
    Store = load_dep(function()
        return require('V2.Store')
    end)
    Util = load_dep(function()
        return require('V2.Util')
    end)
    CommanderData = load_dep(function()
        return require('V2.Mechanics.enemy_commanderData')
    end)
    Commander = load_dep(function()
        return require('V2.Mechanics.enemy_commander')
    end)
    Fortify = load_dep(function()
        return require('AI.V2_Strategies.V2_AI_Fortify')
    end)
    Defense = load_dep(function()
        return require('AI.V2_Strategies.V2_AI_Defense')
    end)
    AttackData = load_optional_dep(function()
        return require('V2.Mechanics.enemy_commander_attackData')
    end)
    AttackRule = load_optional_dep(function()
        return require('V2.Mechanics.enemy_commander_attack')
    end)
    AttackAdapter = load_optional_dep(function()
        return require('AI.V2_Strategies.V2_AI_Attack')
    end)
    if not (AttackData and AttackRule and AttackAdapter) then
        AttackData, AttackRule, AttackAdapter = nil, nil, nil
    end
    load_personas_modules()
    load_siting_modules()
    load_unit_traits_modules()
    CheatsBridge = load_optional_dep(function()
        return require('ModSettings.AICheatsBridge')
    end)
    if not (CheatsBridge and type(CheatsBridge.init_tactical) == 'function') then
        CheatsBridge = nil
    end
    if deps_ok and Commander and not Commander.valid_personas(CommanderData) then
        deps_ok = false
    end
end

load_modules()

local default_siting = (SitingData and SitingRule and SitingAdapter)
        and {
            data = SitingData,
            rule = SitingRule,
            adapter = SitingAdapter,
            witness = nil,
            opts = {},
        }
    or nil

-- Volatile per-VM references (rebuilt on script load/reload; never placed in `_G` so SaveLoad
-- only serializes plain battle data in `V2_BestAI_State` and never trips on witness closures).
local HOST = {
    stock_ok = stock_ok,
    deps_ok = deps_ok,
    CommanderData = CommanderData,
    Commander = Commander,
    Fortify = Fortify,
    Defense = Defense,
    AttackData = AttackData,
    AttackRule = AttackRule,
    AttackAdapter = AttackAdapter,
    PersonasData = PersonasData,
    PersonasRule = PersonasRule,
    UnitTraitsData = UnitTraitsData,
    UnitTraits = UnitTraits,
    trait_cache = {},
    CheatsBridge = CheatsBridge,
    cheats = {},
    cheats_data = nil,
    cheat_vstate = {},
    ---@type table?
    TrenchSiting = default_siting,
    witness = nil,
    tick_timer = nil,
    runtime = nil,
    hydrated_root = nil,
    last_line_points = nil,
    ground_bits = nil,
    ---@type table?
    held_ground = nil,
    company_refs = {},
    orig_load_gameplay_data = nil,
    orig_purchase_trenches = nil,
    orig_supplement = nil,
    orig_offense_init = nil,
    orig_offense_director = nil,
    orig_scout_check = nil,
    orig_reinforcements_available = nil,
    orig_offense_attack = nil,
    orig_coordinate_attackers = nil,
    pruned_def_allocs = {},
    orig_defense_init = nil,
    orig_spawn_defenders = nil,
    orig_allocate_defenses = nil,
    orig_allocate_trenches = nil,
    orig_launch_air = nil,
    orig_request_artillery = nil,
    orig_sort_artillery_targets = nil,
    orig_cb_engage_tbl = nil,
    orig_cb_check_danger = nil,
    orig_cb_control_idle = nil,
    orig_cb_control_enter = nil,
    defense_mgr = nil,
    defense_update_timer = nil,
    in_burst_spawn = false,
    burst_extra_companies = nil,
    dmg_signal_handles = {},
}

if HOST.UnitTraits and type(HOST.UnitTraits.set_cache) == 'function' then
    HOST.UnitTraits.set_cache(HOST.trait_cache)
end

-- Skip first 2 live ticks (4 s) so initial deployment/spawn HP jitter settles before tracking losses.
local SETTLE_TICKS = 2
-- 50 world units distinguishes true vanguard advance across no-man's-land from spawn/ungarrison jitter.
local WAVE_MOVING_DELTA = 50.0

local function empty_pending_damage()
    return { sector_loss = 0, far_loss = 0, hits = 0, by_sector = {} }
end

local function make_plain_state(disabled, root)
    return {
        disabled = disabled == true,
        mode = 'pending',
        free_vision = false,
        fog_honest = true,
        attack_ticks = 0,
        attack_fallback = false,
        scouted_ids = {},
        suppressed_ids = {},
        failed_fire_ids = {},
        cleared_axis_ids = {},
        smoke_until_tick = 0,
        last_axis_x = nil,
        last_axis_y = nil,
        active_wave_ids = {},
        wave_start_dist = nil,
        yield_rear_id = nil,
        company_hp = nil,
        company_peak_hp = nil,
        company_sector = nil,
        company_alive_ids = nil,
        dmg_registered_ids = {},
        dmg_peak_hp = {},
        dmg_company_loss = {},
        pending_damage = empty_pending_damage(),
        hp_probe = nil,
        bleeding_elsewhere = 0,
        root = root,
    }
end

local function build_runtime_cfg(base, overrides)
    if type(overrides) ~= 'table' or not Util then
        return base
    end
    local copy = Util.copy(base)
    if type(overrides.stop_feed_pressure) == 'number' then
        copy.stop_feed_pressure = overrides.stop_feed_pressure
    end
    if type(overrides.withdraw_pressure) == 'number' then
        copy.withdraw_pressure = overrides.withdraw_pressure
    end
    for _, spec in pairs(copy.personas) do
        if type(overrides.retake_delay_s) == 'number' then
            spec.retake_delay_s = overrides.retake_delay_s
        end
        if type(overrides.retake_min_reserves) == 'number' then
            spec.retake_min_reserves = overrides.retake_min_reserves
        end
    end
    return copy
end

local function make_runtime(cfg)
    local mods = { { rule = Commander, data = cfg } }
    if AttackRule and AttackData then
        mods[#mods + 1] = { rule = AttackRule, data = AttackData }
    end
    if HOST.PersonasRule and HOST.PersonasData then
        mods[#mods + 1] = { rule = HOST.PersonasRule, data = HOST.PersonasData }
    end
    if HOST.TrenchSiting and HOST.TrenchSiting.rule and HOST.TrenchSiting.data then
        mods[#mods + 1] = { rule = HOST.TrenchSiting.rule, data = HOST.TrenchSiting.data }
    end
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 ai ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 4,
            max_round = 500,
        },
        core = Core,
        store = Store,
        util = Util,
        log = {
            result = function() end,
            candidate = function() end,
            ignored = function() end,
            event = function() end,
        },
        modules = mods,
    }
end

local function init_fresh_state()
    local root = nil
    if deps_ok and Core and Store and Util and Commander and CommanderData then
        HOST.runtime = make_runtime(CommanderData)
        root = Store.start(HOST.runtime, 0, nil, false)
        HOST.hydrated_root = root
    end
    V2_BestAI_State = make_plain_state(not deps_ok, root)
end

init_fresh_state()

local sync_unit_traits_runtime

---Ensure Save/Load-persisted plain `V2_BestAI_State` is hydrated and validated via `Store.start`.
---@return table
local function ensure_state()
    if type(V2_BestAI_State) ~= 'table' then
        V2_BestAI_State = make_plain_state(not deps_ok, nil)
    end
    local s = V2_BestAI_State
    if not HOST.runtime or not Store then
        return s
    end
    if s.root == nil then
        s.root = Store.start(HOST.runtime, 0, nil, false)
        HOST.hydrated_root = s.root
    elseif s.root ~= HOST.hydrated_root then
        -- Table identity changed (e.g. restored from a mid-battle save by SaveLoad.lua):
        -- re-validate plain saved state through V2/Store (`is_load = true`).
        local ok, loaded = pcall(Store.start, HOST.runtime, 0, s.root, true)
        if ok and type(loaded) == 'table' then
            s.root = loaded
            HOST.hydrated_root = loaded
        else
            s.root = Store.start(HOST.runtime, 0, nil, false)
            HOST.hydrated_root = s.root
            s.attack_fallback = true
        end
        if not s.disabled and sync_unit_traits_runtime ~= nil then
            sync_unit_traits_runtime()
        end
    end
    return s
end

local function slot_data()
    local root = ensure_state().root
    local slot = root and root.slots and root.slots.enemy_commander or nil
    return (slot and slot.disabled ~= true) and slot.data or nil
end

local function attack_slot_data()
    local root = ensure_state().root
    local slot = root and root.slots and root.slots.enemy_commander_attack or nil
    return (slot and slot.disabled ~= true) and slot.data or nil
end

local function persona_slot_data()
    local root = ensure_state().root
    local slot = root and root.slots and root.slots.general_personas or nil
    return (slot and slot.disabled ~= true) and slot.data or nil
end

local function is_normal_battle()
    return type(AIData) ~= 'table' or (AIData.IsNotHistorical ~= false and AIData.TutorialActive ~= true)
end

local function is_campaign_battle()
    if type(PGGame) == 'table' and type(PGGame.Get_Is_Campaign) == 'function' then
        local ok, flag = pcall(PGGame.Get_Is_Campaign)
        return ok and flag == true
    end
    return false
end

local function notify_witness(method, ...)
    local w = HOST.witness
    if type(w) == 'table' and type(w[method]) == 'function' then
        pcall(w[method], ...)
    end
end

local function battle_count()
    if type(PGServer) == 'table' and type(PGServer.Get_Current_Front_Battle_Count) == 'function' then
        local ok, n = pcall(PGServer.Get_Current_Front_Battle_Count)
        if ok and type(n) == 'number' and n >= 0 then
            return math.floor(n)
        end
    end
    return 0
end

local function select_persona()
    local forced = HOST.witness and HOST.witness.forced_persona or nil
    local cur = slot_data()
    if forced == nil and cur and cur.persona_id ~= nil then
        return HOST.Commander.get_persona(HOST.CommanderData, cur.persona_id)
    end
    local s = ensure_state()
    local chosen_forced = forced
    if
        HOST.PersonasRule
        and HOST.PersonasData
        and s.root
        and s.root.slots
        and s.root.slots.general_personas
    then
        HOST.runtime.core.dispatch(HOST.runtime, s.root, {
            kind = 'persona_select',
            round = 0,
            payload = {
                seed = 1916 + battle_count() * 97,
                battle_index = math.max(1, battle_count() + 1),
                scope = 'adaptive',
                force_persona = forced,
            },
        })
        local pst = persona_slot_data()
        if pst and type(pst.persona_id) == 'string' then
            chosen_forced = pst.persona_id
        end
    end
    HOST.runtime.core.dispatch(HOST.runtime, s.root, {
        kind = 'ai_select',
        round = 0,
        payload = { seed = 1916 + battle_count() * 97, forced_persona = chosen_forced },
    })
    local st = slot_data()
    return HOST.Commander.get_persona(HOST.CommanderData, st and st.persona_id)
end

local function attach_runtime_ctx(ctx)
    ctx.traits = HOST.UnitTraits
    ctx.trait_cache = HOST.trait_cache
    if type(HOST.witness) == 'table' and type(HOST.witness.trait_overrides) == 'table' then
        ctx.trait_overrides = HOST.witness.trait_overrides
    end
    if type(HOST.witness) == 'table' and type(HOST.witness.trait_stats) == 'table' then
        ctx.trait_stats = HOST.witness.trait_stats
    end
    if HOST.cheats.free_vision == true then
        ctx.free_vision = true
    end
    return ctx
end

local function build_ctx()
    return attach_runtime_ctx({
        game = PGGame,
        server = PGServer,
        misc = Misc,
        data = AIData,
        spawn_attempted = false,
    })
end

local function is_live_battle()
    if type(AIData) == 'table' and AIData.GamePhase == 'GAME_PHASE_TACTICAL_BATTLE' then
        return true
    end
    return type(DefenseManager) == 'table' and DefenseManager.GamePhaseStarted == true
end

local function update_peak_hp(s, hp_map)
    if type(s.company_peak_hp) ~= 'table' then
        s.company_peak_hp = {}
    end
    if type(hp_map) ~= 'table' then
        return s.company_peak_hp
    end
    for id, hp in pairs(hp_map) do
        if type(hp) == 'number' and hp > (s.company_peak_hp[id] or 0) then
            s.company_peak_hp[id] = hp
        end
    end
    return s.company_peak_hp
end

local function decay_or_add(prev_val, delta)
    local base = prev_val or 0
    if delta > 0 then
        return base + delta
    end
    local decayed = base * 0.85
    return decayed < 0.01 and 0 or decayed
end

local function drain_pending_damage(s)
    local p = type(s.pending_damage) == 'table' and s.pending_damage or empty_pending_damage()
    s.pending_damage = empty_pending_damage()
    return p
end

local function merge_sector_losses(base, extra)
    if type(extra) ~= 'table' then
        return base
    end
    for sec, val in pairs(extra) do
        if type(val) == 'number' and val > (base[sec] or 0) then
            base[sec] = val
        end
    end
    return base
end

local function index_company_refs(game, list)
    local refs = {}
    if type(game) ~= 'table' or type(game.Get_Object_ID) ~= 'function' or type(list) ~= 'table' then
        return refs
    end
    for i = 1, #list do
        local ref = list[i]
        local ok, id = pcall(game.Get_Object_ID, ref)
        if ok and type(id) == 'number' then
            refs[id] = ref
        end
    end
    return refs
end

local function compute_combat_losses(s, st, hp_map, alive_ids, sector_map, next_ticks, gathered)
    local peaks = update_peak_hp(s, hp_map)
    local pend = drain_pending_damage(s)
    local cur_refs = index_company_refs(PGGame, gathered)
    if next_ticks <= SETTLE_TICKS then
        s.company_hp = hp_map
        s.company_sector = sector_map
        s.company_alive_ids = alive_ids
        HOST.company_refs = cur_refs
        s.bleeding_elsewhere = 0
        return 0, 0, {}, 0
    end
    local sec_loss, far_loss, by_sector = HOST.Defense.compute_classified_hp_loss(
        s.company_hp,
        hp_map,
        peaks,
        alive_ids,
        s.company_sector,
        sector_map,
        s.company_alive_ids,
        PGGame,
        HOST.company_refs
    )
    sec_loss = math.max(sec_loss, pend.sector_loss or 0)
    far_loss = math.max(far_loss, pend.far_loss or 0)
    by_sector = merge_sector_losses(by_sector, pend.by_sector)
    s.company_hp = hp_map
    s.company_sector = sector_map
    s.company_alive_ids = alive_ids
    HOST.company_refs = cur_refs
    local losses = decay_or_add(st.losses_per_min, sec_loss)
    local far = decay_or_add(s.bleeding_elsewhere, far_loss)
    s.bleeding_elsewhere = far
    return losses, far, by_sector, pend.hits or 0
end

local function has_other_sector_bleeding(s, st, army_read, rear_id)
    if st.yielded ~= true or type(army_read.by_sector) ~= 'table' then
        return false
    end
    local min_loss = (HOST.CommanderData and HOST.CommanderData.other_sector_bleed_min) or 1.5
    local saved_rear = type(s) == 'table' and s.yield_rear_id or nil
    for sid, loss in pairs(army_read.by_sector) do
        if
            sid ~= st.yielded_trench_id
            and sid ~= rear_id
            and sid ~= saved_rear
            and (tonumber(loss) or 0) >= min_loss
        then
            return true
        end
    end
    return false
end

local function build_defense_snapshot(ctx, s, st, target_obj, tx, ty, rear, army_read)
    local reserves = HOST.Defense.read_reserves(ctx.game, ctx.data)
    local supply = HOST.Defense.read_supply(ctx.game, ctx.data)
    local tank_threat, forward_contested, visible_enemies = HOST.Defense.observe_threat(ctx, target_obj, tx, ty)
    local has_can_see = type(ctx.server) == 'table' and type(ctx.server.Can_See_Position) == 'function'
    local bat = HOST.Defense.find_ready_artillery(ctx.game, ctx.data)
    local fwd_id = target_obj ~= nil and PGGame.Get_Object_ID(target_obj) or st.yielded_trench_id
    local rear_id = rear ~= nil and PGGame.Get_Object_ID(rear) or nil
    return {
        losses_per_min = army_read.losses,
        bleeding_elsewhere = army_read.far_losses,
        dmg_sig_hits = army_read.sig_hits or 0,
        hp_probe = army_read.hp_probe,
        has_unknown_role = army_read.unknown_role == true,
        tank_threat = tank_threat,
        forward_contested = forward_contested,
        visible_enemies = visible_enemies,
        has_can_see = has_can_see,
        has_prepared_rear = rear ~= nil,
        reserves = reserves,
        field_count = army_read.field_count,
        field_hp = army_read.field_hp,
        supply = supply,
        yielded = st.yielded == true,
        arty_ready = bat ~= nil,
        arty_prep_done = st.arty_prep_done == true,
        live_ticks = army_read.next_ticks,
        elapsed_since_yield = st.yielded and ((army_read.next_ticks - (st.yield_tick or 0)) * 2) or 0,
        other_sector_bleeding = has_other_sector_bleeding(s, st, army_read, rear_id),
        fwd_id = fwd_id,
        fwd_x = tx,
        fwd_y = ty,
    }
end

local function stop_defense_timer()
    if
        HOST.tick_timer
        and type(PGGame) == 'table'
        and type(PGGame.Is_Timer_Active) == 'function'
        and PGGame.Is_Timer_Active(HOST.tick_timer)
    then
        PGGame.Stop_Timer(HOST.tick_timer)
    end
    HOST.tick_timer = nil
end

local function restore_field(tbl, key, orig)
    if type(tbl) == 'table' and orig ~= nil then
        tbl[key] = orig
    end
end

local sync_aidata_cheats
local sync_defense_tick_timer

---Restore every wrapped stock callback, stop any active V2 timer, and disable V2 hooks on error.
function V2_BestAI_Rollback()
    ensure_state().disabled = true
    stop_defense_timer()
    if HOST.CheatsBridge and type(HOST.CheatsBridge.deactivate_tactical_effects) == 'function' then
        pcall(HOST.CheatsBridge.deactivate_tactical_effects, HOST.cheat_vstate)
    end
    HOST.cheats = {}
    sync_aidata_cheats({}, nil)
    sync_defense_tick_timer(HOST.defense_mgr or DefenseManager)
    HOST.burst_extra_companies = nil
    HOST.in_burst_spawn = false
    if HOST.orig_load_gameplay_data then
        LoadGameplayData = HOST.orig_load_gameplay_data
    end
    restore_field(PreBattleManager, 'PurchaseTrenches', HOST.orig_purchase_trenches)
    restore_field(PreBattleManager, 'Supplement', HOST.orig_supplement)
    restore_field(OffenseManager, 'Init', HOST.orig_offense_init)
    restore_field(OffenseManager, 'Director', HOST.orig_offense_director)
    restore_field(OffenseManager, 'ScoutCheck', HOST.orig_scout_check)
    restore_field(OffenseManager, 'ReinforcementsAvailable', HOST.orig_reinforcements_available)
    restore_field(OffenseManager, 'Attack', HOST.orig_offense_attack)
    restore_field(OffenseManager, 'CoordinateAttackers', HOST.orig_coordinate_attackers)
    restore_field(DefenseManager, 'Init', HOST.orig_defense_init)
    restore_field(DefenseManager, 'SpawnDefenders', HOST.orig_spawn_defenders)
    restore_field(DefenseManager, 'AllocateDefenses', HOST.orig_allocate_defenses)
    restore_field(DefenseManager, 'AllocateTrenches', HOST.orig_allocate_trenches)
    restore_field(AbilityManager, 'LaunchAirMission', HOST.orig_launch_air)
    restore_field(AbilityManager, 'RequestArtillery', HOST.orig_request_artillery)
    restore_field(AbilityManager, 'SortArtilleryTargets', HOST.orig_sort_artillery_targets)
    restore_field(HOST.orig_cb_engage_tbl, 'CheckForDanger', HOST.orig_cb_check_danger)
    restore_field(HOST.orig_cb_control_idle, 'ENTER', HOST.orig_cb_control_enter)
    HOST.orig_cb_engage_tbl = nil
    HOST.orig_cb_check_danger = nil
    HOST.orig_cb_control_idle = nil
    HOST.orig_cb_control_enter = nil
    if HOST.Defense then
        HOST.Defense.unregister_damage_signals(PGGame, HOST.dmg_signal_handles)
    end
    if HOST.UnitTraits and type(HOST.UnitTraits.clear_registered_traits) == 'function' then
        HOST.UnitTraits.clear_registered_traits()
    end
    if HOST.UnitTraits and type(HOST.UnitTraits.clear_startup_hooks) == 'function' then
        HOST.UnitTraits.clear_startup_hooks()
    end
    HOST.trait_cache = {}
    if HOST.UnitTraits and type(HOST.UnitTraits.set_cache) == 'function' then
        HOST.UnitTraits.set_cache(HOST.trait_cache)
    end
    HOST.company_refs = {}
    HOST.ground_bits = nil
    HOST.held_ground = nil
    HOST.pruned_def_allocs = {}
end

local function reset_trait_cache()
    HOST.trait_cache = {}
    if HOST.UnitTraits and type(HOST.UnitTraits.set_cache) == 'function' then
        HOST.UnitTraits.set_cache(HOST.trait_cache)
    end
end

sync_unit_traits_runtime = function()
    if HOST.UnitTraits == nil then
        return
    end
    if type(HOST.UnitTraits.set_cache) == 'function' then
        HOST.UnitTraits.set_cache(HOST.trait_cache)
    end
    if type(HOST.UnitTraits.run_startup_hooks) == 'function' then
        local ran =
            HOST.UnitTraits.run_startup_hooks(PGGame, type(ModCompanyData) == 'table' and ModCompanyData or nil)
        if ran > 0 then
            reset_trait_cache()
        end
    end
    if type(HOST.UnitTraits.sync_tracked_types) == 'function' then
        HOST.UnitTraits.sync_tracked_types(AIData)
    end
end

---Return zero to disable stock PreBattleManager free Supply supplements.
---@return integer
function V2_BestAI_NoOpSupplement()
    return 0
end

---Wrap stock LoadGameplayData to zero all 4 free-Supply supplement fields before init.
---@param data_name string
function V2_BestAI_LoadGameplayData(data_name)
    HOST.orig_load_gameplay_data(data_name)
    if ensure_state().disabled then
        return
    end
    HOST.Fortify.zero_supplements(AIData)
    sync_unit_traits_runtime()
    if HOST.AttackAdapter then
        HOST.AttackAdapter.sanitize_passive_flags(AIData, is_campaign_battle())
    end
end

local function notify_siting_witness(siting, method, ...)
    local w = siting and siting.witness or nil
    if type(w) == 'table' and type(w[method]) == 'function' then
        pcall(w[method], ...)
    end
end

local function resolve_siting_persona_id(persona)
    local pst = persona_slot_data()
    if pst and type(pst.persona_id) == 'string' then
        return pst.persona_id
    end
    return type(persona) == 'table' and persona.id or nil
end

local function build_siting_opts(siting, persona)
    local run_opts = {}
    if type(siting.opts) == 'table' then
        for k, v in pairs(siting.opts) do
            run_opts[k] = v
        end
    end
    run_opts.persona_id = run_opts.persona_id or resolve_siting_persona_id(persona)
    run_opts.seed = run_opts.seed or (1916 + battle_count() * 97)
    run_opts.witness = siting.witness
    if
        run_opts.nobuild_zones == nil
        and type(HOST.held_ground) == 'table'
        and type(HOST.held_ground.zones) == 'table'
        and #HOST.held_ground.zones > 0
    then
        run_opts.nobuild_zones = HOST.held_ground.zones
    end
    if
        run_opts.nobuild_regions == nil
        and type(HOST.held_ground) == 'table'
        and type(HOST.held_ground.blocked_regions) == 'table'
        and next(HOST.held_ground.blocked_regions) ~= nil
    then
        run_opts.nobuild_regions = HOST.held_ground.blocked_regions
    end
    return run_opts
end

local function append_unique_refs(dest, items)
    if type(dest) ~= 'table' or type(items) ~= 'table' then
        return
    end
    local seen = {}
    for _, existing in pairs(dest) do
        seen[existing] = true
    end
    for i = 1, #items do
        local obj = items[i]
        if obj ~= nil and not seen[obj] then
            seen[obj] = true
            dest[#dest + 1] = obj
        end
    end
end

local function register_siting_assets(gd, refs)
    if type(gd) ~= 'table' or type(refs) ~= 'table' then
        return
    end
    if type(gd.Assets) ~= 'table' then
        gd.Assets = {}
    end
    gd.Assets.DefensiveTrenches = type(gd.Assets.DefensiveTrenches) == 'table' and gd.Assets.DefensiveTrenches
        or {}
    gd.Assets.ARTILLERY_HEAVY = type(gd.Assets.ARTILLERY_HEAVY) == 'table' and gd.Assets.ARTILLERY_HEAVY or {}
    gd.Assets.ARTILLERY_LIGHT = type(gd.Assets.ARTILLERY_LIGHT) == 'table' and gd.Assets.ARTILLERY_LIGHT or {}
    gd.Assets.SPUR = type(gd.Assets.SPUR) == 'table' and gd.Assets.SPUR or {}
    gd.MySpurs = type(gd.MySpurs) == 'table' and gd.MySpurs or {}
    append_unique_refs(gd.Assets.DefensiveTrenches, refs.trenches)
    append_unique_refs(gd.Assets.ARTILLERY_HEAVY, refs.arty_heavy)
    append_unique_refs(gd.Assets.ARTILLERY_LIGHT, refs.arty_light)
    append_unique_refs(gd.Assets.SPUR, refs.spurs)
    append_unique_refs(gd.MySpurs, refs.spurs)
end

local function clamp_fallback_supply(player, supply)
    if type(PGGame) == 'table' and type(PGGame.Get_Player_Currency) == 'function' then
        local ok_c, live_cur = pcall(PGGame.Get_Player_Currency, player)
        if ok_c and type(live_cur) == 'number' then
            return math.min(supply, math.max(0, live_cur))
        end
    end
    return supply
end

local function run_trench_siting(siting, self, player, supply, layout, persona)
    HOST.Fortify.zero_supplements(AIData)
    local sup_zero = HOST.Fortify.supplements_zero(AIData)
    notify_siting_witness(siting, 'on_siting_start', sup_zero)
    local s = ensure_state()
    local ctx = build_ctx()
    ctx.pbm = self
    ctx.runtime = HOST.runtime
    ctx.root = s.root
    local ok, _, stats, refs = pcall(
        siting.adapter.run,
        siting.rule,
        siting.data,
        ctx,
        player,
        layout,
        build_siting_opts(siting, persona)
    )
    if not ok or type(stats) ~= 'table' or type(stats.spent) ~= 'number' then
        V2_BestAI_Rollback()
        local fb_supply = clamp_fallback_supply(player, supply)
        local fallback_res = HOST.orig_purchase_trenches(self, player, fb_supply, layout)
        return fallback_res
    end
    register_siting_assets(AIData, refs)
    notify_siting_witness(siting, 'on_siting_done', stats)
    return stats.spent
end

local apply_tactical_cheats

local function apply_prebattle_supply_cheat(s, player, supply)
    local had_supply = HOST.cheat_vstate.applied_battle_supply == true
    apply_tactical_cheats(s, player)
    if not had_supply and HOST.cheat_vstate.applied_battle_supply == true and type(supply) == 'number' then
        local delta = type(HOST.cheats) == 'table' and HOST.cheats.battle_supply_delta or nil
        if type(delta) == 'number' and delta > 0 then
            return math.floor((supply * delta) + 0.5)
        end
    end
    return supply
end

---Wrap PreBattleManager:PurchaseTrenches to run Stage 5 Design-C siting natively (or fall back to
---V2_AI_Fortify when siting modules are absent), bypassing Historical Battles and Tutorials.
---@param self table
---@param player any
---@param supply number
---@param layout table
---@return number?
function V2_BestAI_PurchaseTrenches(self, player, supply, layout)
    local s = ensure_state()
    if s.disabled or not is_normal_battle() then
        local orig_res = HOST.orig_purchase_trenches(self, player, supply, layout)
        return orig_res
    end
    if HOST.Defense and type(HOST.Defense.fix_vickers_nationality) == 'function' then
        HOST.Defense.fix_vickers_nationality(self)
    end
    -- Apply tactical cheats BEFORE fortification spending so battle_supply_delta scales full starting Supply.
    local eff_supply = apply_prebattle_supply_cheat(s, player, supply)
    local ok_p, persona = pcall(select_persona)
    if not ok_p or not persona then
        V2_BestAI_Rollback()
        notify_witness('on_fortify_fault', nil, 0, false)
        local fallback_res = HOST.orig_purchase_trenches(self, player, eff_supply, layout)
        return fallback_res
    end
    local siting = HOST.TrenchSiting
    if siting ~= nil then
        local siting_spent = run_trench_siting(siting, self, player, eff_supply, layout, persona)
        return siting_spent
    end
    local target = HOST.Commander.comm_trench_target(HOST.CommanderData, persona)
    local ctx = build_ctx()
    local spent, built, exhausted =
        HOST.Fortify.run(ctx, self, HOST.orig_purchase_trenches, player, eff_supply, layout, AIData, target)
    if spent == nil then
        V2_BestAI_Rollback()
        notify_witness('on_fortify_fault', persona, built, ctx.spawn_attempted)
        return nil
    end
    notify_witness('on_fortify', persona, AIData, built, target, exhausted)
    return spent
end

local function arm_defense_timer()
    if
        HOST.tick_timer ~= nil
        or type(PGGame) ~= 'table'
        or type(PGGame.Create_Timer) ~= 'function'
        or type(PGGame.Start_Timer) ~= 'function'
    then
        return
    end
    local handle = PGGame.Create_Timer()
    if handle ~= nil then
        PGGame.Start_Timer(handle, true, 2.0, V2_BestAI_DefenseTick)
        HOST.tick_timer = handle
    end
end

local function sync_max_tanks(cheats, cdata)
    if HOST.cheat_vstate.orig_max_tanks == nil and AIData.MaxActiveTanks ~= nil then
        HOST.cheat_vstate.orig_max_tanks = AIData.MaxActiveTanks
    end
    if cheats.relaxed_limits == true and cdata and cdata.relaxed then
        local want_tanks = cdata.relaxed.max_active_tanks or 8
        if (tonumber(AIData.MaxActiveTanks) or 4) < want_tanks then
            AIData.MaxActiveTanks = want_tanks
        end
    elseif HOST.cheat_vstate.orig_max_tanks ~= nil then
        AIData.MaxActiveTanks = HOST.cheat_vstate.orig_max_tanks
    end
end

local function sync_defense_pulse(cheats, cdata)
    if HOST.cheat_vstate.orig_def_pulse == nil and AIData.DefensePulse ~= nil then
        HOST.cheat_vstate.orig_def_pulse = AIData.DefensePulse
    end
    if cheats.fast_reinforce == true and cdata and cdata.fast_reinforce then
        AIData.DefensePulse = cdata.fast_reinforce.defense_pulse or 2.5
    elseif HOST.cheat_vstate.orig_def_pulse ~= nil then
        AIData.DefensePulse = HOST.cheat_vstate.orig_def_pulse
    end
end

function sync_aidata_cheats(cheats, cdata)
    if type(AIData) ~= 'table' then
        return
    end
    sync_max_tanks(cheats, cdata)
    sync_defense_pulse(cheats, cdata)
end

function sync_defense_tick_timer(dm)
    if type(dm) ~= 'table' then
        return
    end
    if HOST.cheat_vstate.orig_def_tick == nil and dm.DefenseTick ~= nil then
        HOST.cheat_vstate.orig_def_tick = dm.DefenseTick
    end
    local fast = HOST.cheats.fast_reinforce == true
    local fast_tick = HOST.cheats_data
            and HOST.cheats_data.fast_reinforce
            and HOST.cheats_data.fast_reinforce.defense_tick_s
        or 2.5
    local want = fast and fast_tick or HOST.cheat_vstate.orig_def_tick
    if want == nil then
        return
    end
    local prev = dm.DefenseTick
    dm.DefenseTick = want
    local ut = HOST.defense_update_timer
    if
        prev ~= want
        and type(ut) == 'table'
        and type(ut.Stop) == 'function'
        and type(ut.Start) == 'function'
        and ut.func ~= nil
    then
        pcall(ut.Stop, ut)
        pcall(ut.Start, ut, true, want, ut.func, ut.data)
    end
end

local function sync_tactical_cheat_flags(s, resolved, cdata)
    HOST.cheats = type(resolved) == 'table' and resolved or {}
    if type(cdata) == 'table' then
        HOST.cheats_data = cdata
    end
    s.free_vision = HOST.cheats.free_vision == true
    s.fog_honest = not s.free_vision
    sync_aidata_cheats(HOST.cheats, HOST.cheats_data)
    sync_defense_tick_timer(HOST.defense_mgr or DefenseManager)
    notify_witness('on_cheat_flags', HOST.cheats, HOST.defense_mgr or DefenseManager, AIData)
end

function apply_tactical_cheats(s, player_override)
    if HOST.CheatsBridge == nil or not is_normal_battle() then
        HOST.cheats = {}
        HOST.cheats_data = nil
        s.free_vision = false
        s.fog_honest = true
        return
    end
    local ai_player = player_override or (type(AIData) == 'table' and AIData.AIPlayer or nil)
    local ok, resolved, cdata = pcall(
        HOST.CheatsBridge.init_tactical,
        ai_player,
        HOST.cheat_vstate,
        function(upd, data)
            sync_tactical_cheat_flags(ensure_state(), upd, data)
        end,
        HOST.cheat_vstate.kv_bridge
    )
    if ok then
        sync_tactical_cheat_flags(s, resolved, cdata)
    else
        sync_tactical_cheat_flags(s, {}, nil)
    end
end

---Global `"ServerAI"` RPC receiver invoked by `V2_ModSettingsTacRelay` via `PGServer.Send_AI_Function_Call`.
---@param key string
---@param new_val any
function V2_ModSetting_Tac(key, new_val)
    local s = ensure_state()
    if s.disabled or HOST.CheatsBridge == nil or not is_normal_battle() then
        return
    end
    if type(HOST.CheatsBridge.apply_tactical_setting) ~= 'function' then
        return
    end
    local ai_player = type(AIData) == 'table' and AIData.AIPlayer or nil
    pcall(
        HOST.CheatsBridge.apply_tactical_setting,
        ai_player,
        HOST.cheat_vstate,
        key,
        new_val,
        function(upd, data)
            sync_tactical_cheat_flags(ensure_state(), upd, data)
        end
    )
end

local function activate_mode()
    local s = ensure_state()
    local persona = select_persona()
    assert(persona ~= nil, 'persona selection failed')
    HOST.Fortify.zero_supplements(AIData)
    sync_unit_traits_runtime()
    if HOST.AttackAdapter then
        HOST.AttackAdapter.sanitize_passive_flags(AIData, is_campaign_battle())
    end
    apply_tactical_cheats(s)
    local force_def = HOST.witness and HOST.witness.force_defense == true
    local force_atk = HOST.witness and HOST.witness.force_attack == true
    if force_def and type(AIData) == 'table' then
        AIData.OffensiveMode = false
    elseif force_atk and type(AIData) == 'table' then
        AIData.OffensiveMode = true
    end
    local is_off = type(AIData) == 'table' and AIData.OffensiveMode == true
    s.mode = is_off and 'attack' or 'defend'
    arm_defense_timer()
    notify_witness('on_activate', persona, s, AIData)
end

local function v2_attack_active()
    local s = ensure_state()
    return not s.disabled
        and not s.attack_fallback
        and s.mode == 'attack'
        and HOST.AttackRule ~= nil
        and HOST.AttackAdapter ~= nil
        and HOST.AttackData ~= nil
        and is_normal_battle()
        and attack_slot_data() ~= nil
end

---Wrap OffenseManager:Init to activate V2 after AIData is populated.
---@param self table
---@param player any
---@param gd table
---@return any
function V2_BestAI_OffenseInit(self, player, gd)
    local res = HOST.orig_offense_init(self, player, gd)
    if not ensure_state().disabled then
        if
            is_normal_battle()
            and type(self) == 'table'
            and type(self.MoraleByDifficulty) == 'table'
            and self.MoraleByDifficulty[11] == nil
            and self.MoraleByDifficulty[10] ~= nil
        then
            -- Fix stock OffenseManager.lua:59-70 & :211-213: slider 100 indexes [11], which
            -- was nil and fell back to 0.10 instead of staying at [10] (0.40).
            self.MoraleByDifficulty[11] = self.MoraleByDifficulty[10]
        end
        if
            is_normal_battle()
            and HOST.Defense
            and type(HOST.Defense.fix_attack_targeting_a7v) == 'function'
        then
            HOST.Defense.fix_attack_targeting_a7v(gd)
        end
        local ok = pcall(activate_mode)
        if not ok then
            V2_BestAI_Rollback()
            notify_witness('on_fault', 'activate')
        end
    end
    return res
end

---Switch off stock OffenseManager:Director in attack mode while V2 owns attack planning.
---On normal Defence (and Attack fallback), guards stock `OffenseManager.lua:463` (`targets[1]` sum bug).
---Preserves Historical Battles and Tutorials untouched and falls back to stock on V2 rollback.
---@param data table?
---@param ... any
---@return any
function V2_BestAI_OffenseDirector(data, ...)
    if v2_attack_active() then
        return nil
    end
    local s = ensure_state()
    if
        not s.disabled
        and is_normal_battle()
        and HOST.Defense
        and type(HOST.Defense.run_director_with_rush_fix) == 'function'
    then
        return HOST.Defense.run_director_with_rush_fix(PGGame, data, HOST.orig_offense_director)
    end
    return HOST.orig_offense_director(data, ...)
end

---Budget affordable infantry/stormtrooper reinforcements per company (cheapest first, skipping 0 rows).
---Fixes stock `OffenseManager.lua:954-970` on normal Defence and Attack fallback; Historical/Tutorial stay stock.
---@param self table
---@param currency number?
---@return integer
function V2_BestAI_ReinforcementsAvailable(self, currency)
    local s = ensure_state()
    if
        not s.disabled
        and is_normal_battle()
        and HOST.Defense
        and type(HOST.Defense.reinforcements_available) == 'function'
        and type(self) == 'table'
    then
        return HOST.Defense.reinforcements_available(self.GameplayData, currency)
    end
    return HOST.orig_reinforcements_available(self, currency)
end

---Switch off stock OffenseManager:ScoutCheck on defence (and on attack while V2 owns recon).
---On Attack fallback, requires actual order dispatch before marking targets scouted (`OffenseManager.lua:910-952`).
---Preserves Historical Battles and Tutorials untouched and falls back to stock on V2 rollback.
---@param self table
---@param ... any
---@return any
function V2_BestAI_ScoutCheck(self, ...)
    local s = ensure_state()
    if not s.disabled and is_normal_battle() then
        if s.mode == 'defend' or v2_attack_active() then
            notify_witness('on_scout_suppressed', s.mode)
            return nil
        end
        if s.attack_fallback and HOST.Defense and type(HOST.Defense.run_fallback_scout_check) == 'function' then
            local reinforcements = ...
            HOST.Defense.run_fallback_scout_check(self, reinforcements, HOST.orig_scout_check)
            return nil
        end
    end
    return HOST.orig_scout_check(self, ...)
end

---Guard stock `OffenseManager:Attack` against `OffenseManager.lua:1265` (unset global `player` == nil
---in `Get_Nearest_Passable_Point` on long deviation approaches). Historical/Tutorial stay stock.
---@param self table
---@param attack_data table?
---@return any
function V2_BestAI_OffenseAttack(self, attack_data)
    local s = ensure_state()
    if
        not s.disabled
        and is_normal_battle()
        and HOST.Defense
        and type(HOST.Defense.run_offense_attack_with_deviation_fix) == 'function'
    then
        return HOST.Defense.run_offense_attack_with_deviation_fix(
            PGGame,
            self,
            attack_data,
            HOST.orig_offense_attack
        )
    end
    return HOST.orig_offense_attack(self, attack_data)
end

local function collect_allocated_ids(companies)
    local alloc = {}
    if type(PGGame) ~= 'table' or type(PGGame.Get_Trench_Occupied_By_Company) ~= 'function' then
        return alloc
    end
    for i = 1, #companies do
        local c = companies[i]
        local ref = type(c) == 'table' and c.gameReference or nil
        if ref ~= nil and type(c.id) == 'number' then
            local ok, tr = pcall(PGGame.Get_Trench_Occupied_By_Company, ref)
            if ok and tr ~= nil then
                alloc[c.id] = true
            end
        end
    end
    return alloc
end

local function entry_company_id(entry)
    if type(entry) == 'table' and type(entry.id) == 'number' then
        return entry.id
    end
    local ref = type(entry) == 'table' and entry.gameReference or entry
    if ref ~= nil and type(PGGame) == 'table' and type(PGGame.Get_Object_ID) == 'function' then
        local ok, id = pcall(PGGame.Get_Object_ID, ref)
        if ok and type(id) == 'number' then
            return id
        end
    end
    return nil
end

local function filter_active_wave_entries(list, active_ids)
    if type(list) ~= 'table' or type(active_ids) ~= 'table' or next(active_ids) == nil then
        return list
    end
    local out = {}
    for _, entry in pairs(list) do
        local id = entry_company_id(entry)
        if id == nil or active_ids[id] ~= true then
            out[#out + 1] = entry
        end
    end
    return out
end

---Wrap stock OffenseManager:CoordinateAttackers (`data = { Companies, Targets, ManualAttackers, FireArtillery }`)
---to suppress stock artillery competition, protect active V2 assault waves, and filter unallocated STATE_SPAWN
---offensive reserves while preserving defensive micro for non-wave defenders.
---@param self table
---@param data table?
---@param ... any
---@return any
function V2_BestAI_CoordinateAttackers(self, data, ...)
    if
        not v2_attack_active()
        or type(data) ~= 'table'
        or type(data.Companies) ~= 'table'
        or data.ManualAttackers == true
    then
        return HOST.orig_coordinate_attackers(self, data, ...)
    end
    local s = ensure_state()
    local is_def = HOST.AttackAdapter.is_defensive_companies_list(AIData, data.Companies)
    local filtered = filter_active_wave_entries(data.Companies, s.active_wave_ids)
    if not is_def then
        filtered = HOST.AttackRule.filter_unallocated_spawns(filtered, collect_allocated_ids(filtered))
    end
    if #data.Companies > 0 and #filtered == 0 then
        return nil
    end
    local next_data = {}
    for k, v in pairs(data) do
        next_data[k] = v
    end
    next_data.Companies = filtered
    next_data.FireArtillery = false
    return HOST.orig_coordinate_attackers(self, next_data, ...)
end

---Wrap DefenseManager:AllocateDefenses, filtering out any yielded forward trench.
---@param self table
---@param trench_list table
---@return any
function V2_BestAI_AllocateDefenses(self, trench_list)
    local s = ensure_state()
    if s.disabled then
        return HOST.orig_allocate_defenses(self, trench_list)
    end
    if s.mode == 'pending' then
        pcall(activate_mode)
    end
    local st = slot_data()
    local filtered = st
            and st.yielded
            and HOST.Defense.filter_yielded_trenches(trench_list, PGGame, st.yielded_trench_id)
        or trench_list
    return HOST.orig_allocate_defenses(self, filtered)
end

local function should_burst_reinforce(dm)
    return HOST.cheats.fast_reinforce == true
        and not ensure_state().disabled
        and is_normal_battle()
        and type(dm) == 'table'
        and dm.GamePhaseStarted == true
end

local function register_burst_company(dm, company_ref)
    if company_ref == nil or type(dm.Assets) ~= 'table' or type(dm.Assets.DefensiveCompanies) ~= 'table' then
        return nil
    end
    local def_list = dm.Assets.DefensiveCompanies
    if type(def_list.Add) ~= 'function' then
        return nil
    end
    local bh = nil
    if type(CompanyBehaviors) == 'table' and type(CompanyBehaviors.SetBehaviors) == 'function' then
        local ok_b, handle = pcall(CompanyBehaviors.SetBehaviors, CompanyBehaviors, company_ref, {})
        if ok_b then
            bh = handle
        end
    end
    local ok_a, entry = pcall(def_list.Add, def_list, company_ref, bh, dm.GameplayData)
    return ok_a and entry or nil
end

---Wrap DefenseManager:Init to apply tactical cheats and reschedule the live DefenseUpdate timer
---when `fast_reinforce` is enabled (stock DefenseManager:Init hardcodes `self.DefenseTick = 5`
---and passes its file-local `DefenseManager.DefenseUpdate` into `Timer:Start`).
---@param self table
---@param player any
---@param gd table
---@param ai_alloc any
---@return any
function V2_BestAI_DefenseInit(self, player, gd, ai_alloc)
    local s = ensure_state()
    if not s.disabled and is_normal_battle() then
        apply_tactical_cheats(s, player)
    end
    local res = HOST.orig_defense_init(self, player, gd, ai_alloc)
    if not s.disabled and is_normal_battle() then
        if HOST.Defense and type(HOST.Defense.fix_attack_targeting_a7v) == 'function' then
            HOST.Defense.fix_attack_targeting_a7v(gd)
        end
        HOST.defense_mgr = self
        HOST.defense_update_timer = type(self) == 'table' and self.UpdateTimer or nil
        if type(self) == 'table' and self.DefenseTick ~= nil then
            HOST.cheat_vstate.orig_def_tick = self.DefenseTick
        end
        sync_defense_tick_timer(self)
    end
    return res
end

local function should_sync_def_allocs(self, s)
    return not s.disabled
        and is_normal_battle()
        and type(self) == 'table'
        and self.GamePhaseStarted == true
        and HOST.Defense ~= nil
        and type(HOST.Defense.sync_defensive_allocations) == 'function'
end

---Wrap `self:`-dispatched DefenseManager:SpawnDefenders to spawn a 2-company burst during live
---battle when `fast_reinforce` is enabled, without re-entering stock DefenseUpdate or leaking
---additional `Companies:NewList` global signals.
---@param self table
---@param space_available number?
---@param composition table?
---@param manual_target any
---@return table?
function V2_BestAI_SpawnDefenders(self, space_available, composition, manual_target)
    local s = ensure_state()
    local sync_alloc = should_sync_def_allocs(self, s)
    if sync_alloc then
        HOST.Defense.sync_defensive_allocations(self.GameplayData, HOST.pruned_def_allocs, self.AIAllocation)
    end
    local first = HOST.orig_spawn_defenders(self, space_available, composition, manual_target)
    if sync_alloc then
        HOST.Defense.sync_defensive_allocations(self.GameplayData, HOST.pruned_def_allocs, self.AIAllocation)
    end
    if
        HOST.in_burst_spawn
        or space_available ~= 1
        or composition ~= nil
        or type(first) ~= 'table'
        or next(first) == nil
        or not should_burst_reinforce(self)
    then
        return first
    end
    HOST.in_burst_spawn = true
    local ok_e, extra = pcall(HOST.orig_spawn_defenders, self, 1, nil, manual_target)
    HOST.in_burst_spawn = false
    if ok_e and type(extra) == 'table' and extra[1] ~= nil then
        local entry = register_burst_company(self, extra[1])
        if entry ~= nil then
            HOST.burst_extra_companies = HOST.burst_extra_companies or {}
            HOST.burst_extra_companies[#HOST.burst_extra_companies + 1] = entry
            notify_witness('on_burst_spawn', 1)
        end
    end
    return first
end

local function is_live_burst_entry(entry)
    if
        type(entry) ~= 'table'
        or entry.gameReference == nil
        or type(PGGame) ~= 'table'
        or type(PGGame.Is_Object_Valid) ~= 'function'
    then
        return false
    end
    local ok, valid = pcall(PGGame.Is_Object_Valid, entry.gameReference)
    return ok and valid == true
end

local function drain_burst_companies(list)
    local extras = HOST.burst_extra_companies
    if type(extras) ~= 'table' or #extras == 0 then
        return list
    end
    HOST.burst_extra_companies = nil
    local merged = {}
    if type(list) == 'table' then
        for i = 1, #list do
            merged[i] = list[i]
        end
    end
    for i = 1, #extras do
        if is_live_burst_entry(extras[i]) then
            merged[#merged + 1] = extras[i]
        end
    end
    return merged
end

---Wrap DefenseManager:AllocateTrenches so stock allocation never re-feeds a yielded trench
---and never pulls active Stage 2 assault wave companies back into rear trenches.
---@param self table
---@param list table
---@param trenches table?
---@param focus_rally boolean?
---@return any
function V2_BestAI_AllocateTrenches(self, list, trenches, focus_rally)
    local s = ensure_state()
    if s.disabled then
        return HOST.orig_allocate_trenches(self, list, trenches, focus_rally)
    end
    local with_burst = drain_burst_companies(list)
    local next_list = v2_attack_active() and filter_active_wave_entries(with_burst, s.active_wave_ids)
        or with_burst
    local st = slot_data()
    local filtered = st
            and st.yielded
            and HOST.Defense.filter_yielded_trenches(trenches, PGGame, st.yielded_trench_id)
        or trenches
    return HOST.orig_allocate_trenches(self, next_list, filtered, focus_rally)
end

---Additive `ObjectHealthChanged` callback (Save/Load-safe top-level global) accumulating exact HP deltas.
---@param data table?
---@param params table?
function V2_BestAI_ObjectDamaged(data, params)
    local s = ensure_state()
    if s.disabled or not HOST.Defense then
        return
    end
    if type(s.pending_damage) ~= 'table' then
        s.pending_damage = empty_pending_damage()
    end
    if type(s.dmg_peak_hp) ~= 'table' then
        s.dmg_peak_hp = {}
    end
    if type(s.dmg_company_loss) ~= 'table' then
        s.dmg_company_loss = {}
    end
    pcall(
        HOST.Defense.record_damage_event,
        PGGame,
        AIData,
        s.pending_damage,
        data,
        params,
        HOST.last_line_points,
        s.company_sector,
        s.dmg_peak_hp,
        s.dmg_company_loss
    )
end

---Block defensive bomber sorties while allowing recon and fighter missions.
---@param self table
---@param pos table
---@param mission string
---@return any
function V2_BestAI_LaunchAirMission(self, pos, mission)
    local s = ensure_state()
    if not s.disabled and s.mode == 'defend' and HOST.Defense.is_bomber_mission(mission) then
        return nil
    end
    return HOST.orig_launch_air(self, pos, mission)
end

---Switch off competing stock AbilityManager:RequestArtillery while V2 Stage 2 owns attack fire support.
---Falls back to stock automatically on defend mode, V2 error, Historical, or Tutorial battles.
---@param self table
---@param data table?
---@param ... any
---@return any
function V2_BestAI_RequestArtillery(self, data, ...)
    if v2_attack_active() then
        return nil
    end
    return HOST.orig_request_artillery(self, data, ...)
end

---Wrap stock AbilityManager:SortArtilleryTargets to include the two omitted DEMOLITION wire shapes
---(`GRID_PLACE_RAZORWIRE_02` and `GRID_PLACE_BARBWIRE_03`, stock AbilityManager.lua:373-381).
---@param self table
---@param targets table?
---@param style string?
---@param distance number?
---@return table
function V2_BestAI_SortArtilleryTargets(self, targets, style, distance)
    local s = ensure_state()
    if
        not s.disabled
        and is_normal_battle()
        and style == 'DEMOLITION'
        and HOST.Defense
        and type(HOST.Defense.sort_demolition_artillery_targets) == 'function'
    then
        return HOST.Defense.sort_demolition_artillery_targets(
            PGGame,
            Misc,
            self,
            targets,
            distance,
            HOST.orig_sort_artillery_targets
        )
    end
    return HOST.orig_sort_artillery_targets(self, targets, style, distance)
end

---Top-level SaveLoad-safe wrapper for stock `CompanyBehaviors.EngageCombat.CheckForDanger`.
---@param self_beh table?
---@param params table?
---@return boolean?
function V2_BestAI_CheckForDanger(self_beh, params)
    local orig = HOST.orig_cb_check_danger
    if type(orig) ~= 'function' then
        return nil
    end
    if
        not ensure_state().disabled
        and is_normal_battle()
        and HOST.Defense
        and type(HOST.Defense.check_for_danger_fixed) == 'function'
    then
        return HOST.Defense.check_for_danger_fixed(PGGame, Misc, self_beh, params, orig)
    end
    return orig(self_beh, params)
end

---Top-level SaveLoad-safe wrapper for stock `CompanyBehaviors.ControlArea.STATE_IDLE.ENTER`.
---@param self_beh table?
---@param params table?
function V2_BestAI_ControlAreaIdleEnter(self_beh, params)
    local orig = HOST.orig_cb_control_enter
    if type(orig) ~= 'function' then
        return
    end
    if
        not ensure_state().disabled
        and is_normal_battle()
        and HOST.Defense
        and type(HOST.Defense.control_area_enter_fixed) == 'function'
    then
        return HOST.Defense.control_area_enter_fixed(PGGame, Misc, self_beh, params, orig)
    end
    return orig(self_beh, params)
end

local function resolve_defense_targets(ctx, st, bleeding_sectors)
    if st.yielded == true then
        local target_obj, tx, ty =
            HOST.Defense.resolve_yielded_target(ctx.game, st.yielded_trench_id, st.yielded_x, st.yielded_y)
        local rear = HOST.Defense.find_staging_rear(ctx.game, ctx.data, st.yielded_trench_id, tx, ty)
        return target_obj, tx, ty, rear
    end
    local fwd, rear = HOST.Defense.find_threatened_forward_and_rear(ctx, bleeding_sectors)
    if fwd == nil then
        return nil, nil, nil, nil
    end
    local tx, ty = HOST.Defense.target_pos(ctx.game, fwd)
    return fwd, tx, ty, rear
end

local function apply_defense_decision(ctx, s, st, target_obj, tx, ty, rear)
    if st.last_action == 'YIELD_TO_NEXT_LINE' and rear ~= nil then
        local moved = HOST.Defense.withdraw_to_rear(ctx, target_obj, rear)
        HOST.Defense.mark_trench_dangerous(DefenseManager, target_obj, -1)
        notify_witness('on_yield_fallback', moved, st.yielded_trench_id)
    end
    if st.fire_arty and tx ~= nil and ty ~= nil then
        local fired = HOST.Defense.fire_defensive_artillery(ctx, target_obj, tx, ty)
        if fired then
            if st.yielded == true then
                HOST.runtime.core.dispatch(HOST.runtime, s.root, {
                    kind = 'ai_arty_fired',
                    round = 0,
                })
            end
            notify_witness('on_def_arty', st.yielded_trench_id)
        end
    end
    if st.last_action == 'HOLD_REAR_KILLBOX' then
        notify_witness('on_hold_killbox', st.yielded_trench_id)
    end
    if st.last_action == 'COUNTERATTACK' and tx ~= nil and ty ~= nil then
        if target_obj ~= nil then
            HOST.Defense.mark_trench_dangerous(DefenseManager, target_obj, 0)
        end
        local sent = HOST.Defense.launch_counterattack(ctx, target_obj, tx, ty, rear)
        notify_witness('on_counterattack', sent)
    end
end

local function build_attack_ctx(s)
    return attach_runtime_ctx({
        game = PGGame,
        server = PGServer,
        misc = Misc,
        data = AIData,
        defense = HOST.Defense,
        ability_mgr = type(AbilityManager) == 'table' and AbilityManager or nil,
        attack_rule = HOST.AttackRule,
        attack_ticks = s.attack_ticks or 0,
        scouted_ids = s.scouted_ids,
        suppressed_ids = s.suppressed_ids,
        failed_fire_ids = s.failed_fire_ids,
    })
end

local function combine_wave_units(forces)
    local wave = {}
    for i = 1, #forces.tanks do
        wave[#wave + 1] = forces.tanks[i]
    end
    for i = 1, #forces.infantry do
        wave[#wave + 1] = forces.infantry[i]
    end
    return wave
end

local function dispatch_flank_pin_order(ctx, next_st, bats)
    if
        next_st.flank_pin_target_id == nil
        or type(bats) ~= 'table'
        or bats.light == nil
        or type(next_st.flank_pin_support) ~= 'string'
    then
        return false
    end
    local spec = HOST.AttackData.fire_support[next_st.flank_pin_support]
    if not spec then
        return false
    end
    local pin_tgt = {
        id = next_st.flank_pin_target_id,
        x = next_st.flank_pin_target_x,
        y = next_st.flank_pin_target_y,
    }
    return HOST.AttackAdapter.execute_fire_support(ctx, bats.light, spec, pin_tgt)
end

local function record_fire_outcome(s, tgt_id, ok, support_id)
    if support_id == 'smoke' then
        -- Success sets full smoke TTL; failure backs off briefly without poisoning HE fire on tgt_id.
        local ttl = ok and (HOST.AttackData and HOST.AttackData.smoke_ttl_ticks or 28) or 4
        s.smoke_until_tick = (s.attack_ticks or 0) + ttl
        return
    end
    if tgt_id == nil then
        return
    end
    if ok then
        local ttl = HOST.AttackData and HOST.AttackData.suppression_ttl_ticks or 12
        s.suppressed_ids[tgt_id] = (s.attack_ticks or 0) + ttl
        return
    end
    if type(s.failed_fire_ids) ~= 'table' then
        s.failed_fire_ids = {}
    end
    -- Retry refused fire targets after 3 ticks (6 s) once FF clearance or cooldown clears.
    s.failed_fire_ids[tgt_id] = (s.attack_ticks or 0) + 3
end

local function wave_throttle_skip(s, order)
    local has_active = type(s.active_wave_ids) == 'table' and next(s.active_wave_ids) ~= nil
    return order == 'CLOSING_WAVE' and (s.attack_ticks or 0) % 2 ~= 0 and has_active
end

local function effective_wave_cap(base_cap)
    if HOST.cheats.relaxed_limits == true and HOST.cheats_data and HOST.cheats_data.relaxed then
        local rel_cap = HOST.cheats_data.relaxed.max_wave_size or 15
        if base_cap < rel_cap then
            return rel_cap
        end
    end
    return base_cap
end

local function axis_has_wire(enemies, ax, ay)
    if type(enemies) ~= 'table' or type(ax) ~= 'number' or type(ay) ~= 'number' then
        return false
    end
    local classify = HOST.AttackRule and HOST.AttackRule.classify_object or nil
    local r2 = 3600 * 3600
    for i = 1, #enemies do
        local e = enemies[i]
        local kind = e.kind
        if kind == nil and classify and type(e.type_name) == 'string' then
            kind = classify(e.type_name)
        end
        if kind == 'WIRE' and e.destroyed ~= true and type(e.x) == 'number' and type(e.y) == 'number' then
            local dx, dy = e.x - ax, e.y - ay
            if dx * dx + dy * dy <= r2 then
                return true
            end
        end
    end
    return false
end

local function dispatch_wave_order(ctx, s, next_st, forces, order, enemies)
    -- Refresh CLOSING_WAVE every 2 ticks (4 s) so advancing infantry switch to Attack promptly on contact.
    if wave_throttle_skip(s, order) then
        return { order = order, executed = true, sent = 0, support = next_st.last_support }
    end
    local wave = combine_wave_units(forces)
    local axis = {
        id = next_st.axis_id,
        x = next_st.axis_x,
        y = next_st.axis_y,
        kind = next_st.axis_kind,
        has_wire = axis_has_wire(enemies, next_st.axis_x, next_st.axis_y),
        smoked = (s.attack_ticks or 0) < (s.smoke_until_tick or 0),
    }
    local min_w = order == 'CLOSING_WAVE' and 1 or HOST.AttackData.min_wave_size
    local cap = effective_wave_cap(next_st.wave_cap or HOST.AttackData.max_wave_size)
    local visible_refs = HOST.AttackAdapter.collect_visible_enemy_refs(ctx)
    local hq_pos = { x = forces.hq_x or 0, y = forces.hq_y or 0 }
    local retreat_frac = HOST.AttackData.wounded_retreat_hp_frac or 0.25
    local sent, sent_ids, engaged, stormed =
        HOST.AttackAdapter.execute_wave(ctx, wave, axis, min_w, cap, visible_refs, hq_pos, retreat_frac)
    if sent >= min_w then
        s.active_wave_ids = sent_ids
        if (order == 'ADVANCE_WAVE' or s.wave_start_dist == nil) and type(ctx.wave_dist) == 'number' then
            s.wave_start_dist = ctx.wave_dist
        end
    else
        s.active_wave_ids = {}
        s.wave_start_dist = nil
    end
    return {
        order = order,
        executed = sent >= min_w,
        sent = sent,
        engaged = engaged,
        stormed = stormed,
        support = next_st.last_support,
    }
end

local function execute_call_off_order(ctx, s, prev_active_ids, forces, hold_ticks)
    local active = (type(prev_active_ids) == 'table' and next(prev_active_ids) ~= nil) and prev_active_ids
        or s.active_wave_ids
    local pulled = 0
    if (hold_ticks or 1) <= 1 or ((hold_ticks or 1) % 4 == 1) then
        local last_axis = (type(s.last_axis_x) == 'number' and type(s.last_axis_y) == 'number')
                and { x = s.last_axis_x, y = s.last_axis_y }
            or nil
        pulled = HOST.AttackAdapter.execute_call_off_hold(ctx, forces, active, last_axis)
    end
    s.active_wave_ids = {}
    s.wave_start_dist = nil
    s.suppressed_ids = {}
    s.failed_fire_ids = {}
    s.cleared_axis_ids = {}
    s.smoke_until_tick = 0
    return { order = 'CALL_OFF_HOLD', executed = true, called_off = true, pulled = pulled }
end

local function execute_fire_support_order(ctx, s, next_st, forces, bats, tgt, enemies)
    local spec = HOST.AttackData.fire_support[next_st.last_support]
    local bat = HOST.AttackAdapter.select_battery_for_support(bats, next_st.last_support)
    local ok = HOST.AttackAdapter.execute_fire_support(ctx, bat, spec, tgt)
    record_fire_outcome(s, tgt.id, ok, next_st.last_support)
    if next_st.wave_launched == true then
        dispatch_wave_order(ctx, s, next_st, forces, 'CLOSING_WAVE', enemies)
    end
    return { order = 'FIRE_SUPPORT', executed = ok, support = next_st.last_support }
end

local function execute_attack_order(ctx, s, next_st, forces, bats, prev_active_ids, enemies)
    -- Filter shattered (<25%) infantry before HQ scramble so SCRAMBLE_HQ always picks a healthy company.
    HOST.AttackAdapter.retreat_shattered_infantry(ctx, forces, HOST.AttackData.wounded_retreat_hp_frac or 0.25)
    HOST.AttackAdapter.execute_rebalance(ctx, next_st.rebalance_action, forces)
    local order = next_st.last_order
    if order == 'CALL_OFF_HOLD' then
        return execute_call_off_order(ctx, s, prev_active_ids, forces, next_st.hold_ticks)
    end
    if next_st.wave_launched ~= true then
        s.active_wave_ids = {}
        s.wave_start_dist = nil
        if next_st.phase == 'RECON_AXIS' then
            s.suppressed_ids = {}
            s.failed_fire_ids = {}
            s.smoke_until_tick = 0
        end
    end
    local tgt = { id = next_st.last_target_id, x = next_st.last_target_x, y = next_st.last_target_y }
    if order == 'RECON' then
        local ok = HOST.AttackAdapter.execute_recon(
            ctx,
            tgt,
            next_st.last_support or 'scout_infantry',
            forces.infantry[1]
        )
        if ok and tgt.id ~= nil then
            s.scouted_ids[tgt.id] = true
        end
        return { order = order, executed = ok, support = next_st.last_support }
    elseif order == 'FIRE_SUPPORT' then
        return execute_fire_support_order(ctx, s, next_st, forces, bats, tgt, enemies)
    elseif order == 'ADVANCE_WAVE' or order == 'CLOSING_WAVE' then
        local res = dispatch_wave_order(ctx, s, next_st, forces, order, enemies)
        res.flank_pin_fired = dispatch_flank_pin_order(ctx, next_st, bats)
        return res
    elseif order == 'WAVE_ARRIVED' then
        -- Keep pressing into contact after arrival so wave companies engage defenders instead of stalling.
        local res = dispatch_wave_order(ctx, s, next_st, forces, 'CLOSING_WAVE', enemies)
        res.flank_pin_fired = dispatch_flank_pin_order(ctx, next_st, bats)
        res.order = order
        res.arrived = true
        return res
    end
    return { order = order, executed = false }
end

local function count_visible_enemies(enemies)
    local vis = 0
    for i = 1, #enemies do
        if enemies[i].visible == true then
            vis = vis + 1
        end
    end
    return vis
end

local function refresh_damage_probe(ctx, s, companies)
    if type(s.dmg_registered_ids) ~= 'table' then
        s.dmg_registered_ids = {}
    end
    HOST.Defense.ensure_damage_signals(
        ctx.game,
        ctx.data,
        s.dmg_registered_ids,
        V2_BestAI_ObjectDamaged,
        HOST.dmg_signal_handles,
        companies
    )
    if HOST.witness == nil then
        return nil
    end
    local hp_probe = HOST.Defense.probe_company_health(ctx.game, ctx.data, s.hp_probe, companies)
    s.hp_probe = hp_probe
    return hp_probe
end

local function trigger_attack_fallback(reason)
    ensure_state().attack_fallback = true
    notify_witness('on_attack_fallback', reason)
end

local function resolve_vanguard_axis(atk_st, enemies, forces)
    if type(atk_st) == 'table' and atk_st.axis_x ~= nil and atk_st.axis_y ~= nil then
        return { x = atk_st.axis_x, y = atk_st.axis_y }
    end
    local works, spotted = HOST.AttackRule.filter_fog_legal(enemies)
    return HOST.AttackRule.plan_axis(HOST.AttackData, works, forces.hq_x, forces.hq_y, spotted)
end

local function axis_distance(wx, wy, axis)
    if type(axis) ~= 'table' or type(axis.x) ~= 'number' or type(axis.y) ~= 'number' then
        return nil
    end
    local dx, dy = wx - axis.x, wy - axis.y
    return math.sqrt(dx * dx + dy * dy)
end

local function reset_attack_tracking_state(s, clear_axis)
    s.scouted_ids = {}
    s.suppressed_ids = {}
    s.failed_fire_ids = {}
    s.cleared_axis_ids = {}
    s.smoke_until_tick = 0
    if clear_axis == true then
        s.last_axis_x = nil
        s.last_axis_y = nil
    end
    s.active_wave_ids = {}
    s.wave_start_dist = nil
end

local function clear_stale_enemy_flags(enemies)
    for i = 1, #(enemies or {}) do
        local e = enemies[i]
        if type(e) == 'table' then
            e.scouted = nil
            e.suppressed = nil
        end
    end
end

local function reset_stalled_wave_state(s, atk_st, ground, ctx, enemies)
    local stall = HOST.AttackRule.effective_stall_limit(HOST.AttackData, ground)
    if atk_st.wave_launched == true and (atk_st.phase_ticks or 0) >= stall then
        reset_attack_tracking_state(s, false)
        if type(ctx) == 'table' then
            ctx.scouted_ids = s.scouted_ids
            ctx.suppressed_ids = s.suppressed_ids
            ctx.failed_fire_ids = s.failed_fire_ids
        end
        clear_stale_enemy_flags(enemies)
        return true
    end
    return false
end

-- V2_AI_Defense scales 1.0 full company lost as 3.0 loss units; divide to convert to company-equivalents.
local LOSS_UNITS_PER_COMPANY = 3.0

-- Attack call-off losses are computed strictly from polled Get_Company_Health drops and verified dead
-- company handles; ObjectHealthChanged callbacks only signal combat contact (dmg_sig / dmg_sig_hits).
local function compute_attack_tick_losses(s, ctx)
    local _, _, hp_map, alive_ids, _, _, gathered =
        HOST.Defense.read_company_health_map(ctx.game, ctx.data, nil)
    local peaks = update_peak_hp(s, hp_map)
    local cur_refs = index_company_refs(ctx.game, gathered)
    if type(s.company_hp) ~= 'table' then
        s.company_hp = hp_map
        s.company_alive_ids = alive_ids
        HOST.company_refs = cur_refs
        return 0
    end
    local sec_loss, far_loss = HOST.Defense.compute_classified_hp_loss(
        s.company_hp,
        hp_map,
        peaks,
        alive_ids,
        nil,
        nil,
        s.company_alive_ids,
        ctx.game,
        HOST.company_refs
    )
    s.company_hp = hp_map
    s.company_alive_ids = alive_ids
    HOST.company_refs = cur_refs
    local polled = (sec_loss or 0) + (far_loss or 0)
    return math.max(0, polled) / LOSS_UNITS_PER_COMPANY
end

local function count_habit_works(works)
    local wire_n, conc_n = 0, 0
    for i = 1, #works do
        local k = works[i].kind
        if k == 'WIRE' then
            wire_n = wire_n + 1
        elseif k == 'SPUR_MG_CONCRETE' or k == 'SPUR_MORTAR_CONCRETE' or k == 'FORT_TURRET' then
            conc_n = conc_n + 1
        end
    end
    return wire_n, conc_n
end

local function count_close_spotted(spotted, hqx, hqy)
    local close_n = 0
    for i = 1, #spotted do
        local sp = spotted[i]
        local dx = (sp.x or 0) - hqx
        local dy = (sp.y or 0) - hqy
        if dx * dx + dy * dy <= 4200 * 4200 then
            close_n = close_n + 1
        end
    end
    return close_n
end

local function can_observe_habit(s)
    if s.habit_observed == true or (s.attack_ticks or 0) < 2 then
        return false
    end
    local has_deps = HOST.PersonasRule ~= nil and HOST.PersonasData ~= nil and HOST.AttackRule ~= nil
    local has_slot = HOST.runtime ~= nil
        and s.root ~= nil
        and s.root.slots ~= nil
        and s.root.slots.general_personas ~= nil
    return has_deps and has_slot
end

local function maybe_observe_tactical_habit(s, enemies, forces, atk_st)
    if not can_observe_habit(s) then
        return
    end
    local works, spotted = HOST.AttackRule.filter_fog_legal(enemies)
    local wire_n, conc_n = count_habit_works(works)
    local close_n = count_close_spotted(spotted, forces.hq_x or 0, forces.hq_y or 0)
    local tag = HOST.PersonasRule.classify_tactical_habit({
        wire_count = wire_n,
        concrete_count = conc_n,
        close_spotted = close_n,
        battle_losses = atk_st and atk_st.axis_losses or 0,
    })
    if tag ~= 'balanced' then
        HOST.runtime.core.dispatch(HOST.runtime, s.root, {
            kind = 'habit_observe',
            round = 0,
            payload = { habit = tag },
        })
        s.habit_observed = true
    end
end

local function build_attack_payload(ctx, s, atk_st, enemies, forces, assets, wave_x, wave_y, wave_dist, ground)
    maybe_observe_tactical_habit(s, enemies, forces, atk_st)
    local _, speed_mult = HOST.AttackRule.effective_infantry_speed(HOST.AttackData, ground)
    local moving_delta = math.max(15.0, WAVE_MOVING_DELTA * speed_mult)
    local wave_moving = atk_st.wave_launched == true
        and type(s.wave_start_dist) == 'number'
        and type(wave_dist) == 'number'
        and wave_dist <= s.wave_start_dist - moving_delta
    local hq_status = HOST.AttackAdapter.collect_hq_status(ctx.game, ctx.data, enemies, forces)
    local hp_probe = refresh_damage_probe(ctx, s, nil)
    local pend = drain_pending_damage(s)
    local persona_st = slot_data()
    local gp_st = persona_slot_data()
    local persona_mods = nil
    if HOST.PersonasRule and HOST.PersonasData and gp_st then
        persona_mods = HOST.PersonasRule.get_attack_modifiers(HOST.PersonasData, gp_st)
    end
    local attack_losses = compute_attack_tick_losses(s, ctx)
    return {
        era = HOST.AttackAdapter.detect_era(ctx.game, ctx.data and ctx.data.AIPlayer),
        persona_id = persona_st and persona_st.persona_id or nil,
        persona_mods = persona_mods,
        hq_x = forces.hq_x,
        hq_y = forces.hq_y,
        wave_x = wave_x,
        wave_y = wave_y,
        wave_moving = wave_moving,
        supply = HOST.Defense.read_supply(ctx.game, ctx.data),
        ready_infantry = HOST.AttackAdapter.count_healthy_infantry(
            ctx,
            forces,
            HOST.AttackData.wounded_retreat_hp_frac or 0.25
        ),
        ready_tanks = #forces.tanks,
        ready_stormtroopers = forces.stormtroopers,
        attack_losses = attack_losses,
        enemy_objects = enemies,
        cleared_axis_ids = s.cleared_axis_ids,
        assets = assets,
        ground = ground,
        hq_status = hq_status,
        hp_probe = hp_probe,
        dmg_sig_hits = pend.hits or 0,
        visible_enemies = count_visible_enemies(enemies),
        has_can_see = type(ctx.server) == 'table' and type(ctx.server.Can_See_Position) == 'function',
    }
end

local function handle_axis_transition(ctx, s, prev_axis_id, next_st)
    if prev_axis_id == nil or next_st.axis_id == prev_axis_id then
        return
    end
    if type(s.cleared_axis_ids) ~= 'table' then
        s.cleared_axis_ids = {}
    end
    s.smoke_until_tick = 0
    s.wave_start_dist = nil
    s.active_wave_ids = {}
    ctx.wave_dist = axis_distance(ctx.wave_x, ctx.wave_y, { x = next_st.axis_x, y = next_st.axis_y })
    if next_st.empty_handover == true then
        if s.cleared_axis_ids[next_st.axis_id] == true then
            s.cleared_axis_ids = {}
        end
        s.cleared_axis_ids[prev_axis_id] = true
    end
end

local function ensure_ground_bits(game)
    if HOST.ground_bits == nil then
        HOST.ground_bits = HOST.AttackAdapter.discover_ground_bits(game)
    end
    return HOST.ground_bits
end

local function axis_missing_from_enemies(axis_id, enemies)
    for i = 1, #enemies do
        local e = enemies[i]
        if e.id == axis_id and e.destroyed ~= true then
            return false
        end
    end
    return true
end

local function should_annotate_ground(atk_st, enemies, stalled)
    return stalled == true
        or atk_st.axis_id == nil
        or atk_st.phase == 'HOLD_REBUILD'
        or atk_st.hq_push_active == true
        or (atk_st.empty_axis_ticks or 0) >= 2
        or axis_missing_from_enemies(atk_st.axis_id, enemies)
end

local function run_attack_tick_body()
    local s = ensure_state()
    local atk_st = attack_slot_data()
    if not atk_st then
        trigger_attack_fallback('missing_slot')
        return
    end
    -- Snapshot active wave IDs before stall reset so a stall-triggered CALL_OFF_HOLD pulls them back.
    local prev_active_ids = s.active_wave_ids
    s.attack_ticks = (s.attack_ticks or 0) + 1
    local ctx = build_attack_ctx(s)
    local enemies = HOST.AttackAdapter.collect_enemy_snapshot(ctx)
    local forces = HOST.AttackAdapter.collect_attack_forces(ctx.game, ctx.data, HOST.Defense)
    if #enemies == 0 and #forces.infantry == 0 and #forces.tanks == 0 then
        trigger_attack_fallback('empty_snapshot')
        return
    end
    local gbits = ensure_ground_bits(ctx.game)
    ctx.hq_y = forces.hq_y
    local axis_hint = resolve_vanguard_axis(atk_st, enemies, forces)
    local wave_x, wave_y = HOST.AttackAdapter.compute_vanguard_pos(
        ctx.game,
        forces,
        axis_hint,
        HOST.AttackData.min_wave_size,
        HOST.Defense
    )
    local ground = HOST.AttackAdapter.collect_ground_context(
        ctx.game,
        ctx.data,
        forces,
        axis_hint,
        gbits,
        HOST.Defense,
        wave_x,
        wave_y
    )
    local stalled = reset_stalled_wave_state(s, atk_st, ground, ctx, enemies)
    if should_annotate_ground(atk_st, enemies, stalled) then
        HOST.AttackAdapter.annotate_work_ground(
            ctx.game,
            gbits,
            enemies,
            forces.hq_x,
            forces.hq_y,
            HOST.AttackRule
        )
    end
    ctx.wave_x, ctx.wave_y = wave_x, wave_y
    local wave_dist = axis_distance(wave_x, wave_y, axis_hint)
    ctx.wave_dist = wave_dist
    local assets, bats = HOST.AttackAdapter.collect_attack_assets(
        ctx.game,
        ctx.data,
        atk_st.wave_launched,
        HOST.Defense,
        ctx.ability_mgr
    )
    assets.smoke_active = (s.attack_ticks or 0) < (s.smoke_until_tick or 0)
    local prev_axis_id = atk_st.axis_id
    local payload =
        build_attack_payload(ctx, s, atk_st, enemies, forces, assets, wave_x, wave_y, wave_dist, ground)
    HOST.runtime.core.dispatch(HOST.runtime, s.root, {
        kind = 'ai_attack_tick',
        round = 0,
        payload = payload,
    })
    local next_st = attack_slot_data()
    if not next_st then
        trigger_attack_fallback('slot_disabled')
        return
    end
    if type(next_st.axis_x) == 'number' and type(next_st.axis_y) == 'number' then
        s.last_axis_x, s.last_axis_y = next_st.axis_x, next_st.axis_y
    end
    handle_axis_transition(ctx, s, prev_axis_id, next_st)
    local exec = execute_attack_order(ctx, s, next_st, forces, bats, prev_active_ids, enemies)
    if HOST.witness ~= nil then
        payload.polled_hp = s.company_hp
        payload.polled_peak_hp = s.company_peak_hp
    end
    notify_witness('on_attack_decision', payload, next_st, exec, s.attack_ticks, PGServer)
end

local function run_attack_tick()
    if not v2_attack_active() then
        return
    end
    local ok = pcall(run_attack_tick_body)
    if not ok then
        trigger_attack_fallback('runtime_error')
    end
end

local function sync_yield_release_state(s, st, next_st, target_obj, rear)
    if next_st.last_action == 'YIELD_TO_NEXT_LINE' then
        s.yield_rear_id = rear ~= nil and PGGame.Get_Object_ID(rear) or nil
    elseif next_st.yielded ~= true then
        s.yield_rear_id = nil
    end
    if
        st.yielded == true
        and next_st.yielded ~= true
        and next_st.last_action == 'HOLD'
        and target_obj ~= nil
    then
        HOST.Defense.mark_trench_dangerous(DefenseManager, target_obj, 0)
    end
end

---Periodic live tactical AI tick (Stage 1 defence in defend mode, Stage 2 attack in attack mode).
function V2_BestAI_DefenseTick()
    local s = ensure_state()
    if s.disabled or not is_live_battle() then
        return
    end
    if s.mode == 'attack' then
        run_attack_tick()
        return
    end
    if s.mode ~= 'defend' then
        return
    end
    local st = slot_data()
    if not st then
        return
    end
    local ctx = build_ctx()
    ctx.line_points = HOST.Defense.load_line_points(ctx.game, ctx.data)
    HOST.last_line_points = ctx.line_points
    local field_count, field_hp, hp_map, alive_ids, sector_map, unknown_role, gathered =
        HOST.Defense.read_company_health_map(ctx.game, ctx.data, ctx.line_points)
    local hp_probe = refresh_damage_probe(ctx, s, gathered)
    local next_ticks = (st.live_ticks or 0) + 1
    local losses, far_losses, by_sector, sig_hits =
        compute_combat_losses(s, st, hp_map, alive_ids, sector_map, next_ticks, gathered)
    local target_obj, tx, ty, rear = resolve_defense_targets(ctx, st, by_sector)
    if tx == nil or ty == nil then
        return
    end
    local snap = build_defense_snapshot(ctx, s, st, target_obj, tx, ty, rear, {
        field_count = field_count,
        field_hp = field_hp,
        losses = losses,
        far_losses = far_losses,
        sig_hits = sig_hits,
        hp_probe = hp_probe,
        unknown_role = unknown_role,
        next_ticks = next_ticks,
        by_sector = by_sector,
    })
    HOST.runtime.core.dispatch(HOST.runtime, s.root, {
        kind = 'ai_defense',
        round = 0,
        payload = snap,
    })
    local next_st = slot_data()
    if next_st then
        sync_yield_release_state(s, st, next_st, target_obj, rear)
        apply_defense_decision(ctx, s, next_st, target_obj, tx, ty, rear)
        notify_witness('on_decision', snap, slot_data() or next_st)
    end
end

local function install_ability_hooks()
    if type(AbilityManager) ~= 'table' then
        return
    end
    HOST.orig_launch_air = AbilityManager.LaunchAirMission
    AbilityManager.LaunchAirMission = V2_BestAI_LaunchAirMission
    if type(AbilityManager.RequestArtillery) == 'function' then
        HOST.orig_request_artillery = AbilityManager.RequestArtillery
        AbilityManager.RequestArtillery = V2_BestAI_RequestArtillery
    end
    if type(AbilityManager.SortArtilleryTargets) == 'function' then
        HOST.orig_sort_artillery_targets = AbilityManager.SortArtilleryTargets
        AbilityManager.SortArtilleryTargets = V2_BestAI_SortArtilleryTargets
    end
end

local function install_engage_danger_hook()
    local ec = type(CompanyBehaviors.GetEngageCombat) == 'function' and CompanyBehaviors.GetEngageCombat()
        or nil
    if
        not HOST.orig_cb_check_danger
        and type(ec) == 'table'
        and type(ec.CheckForDanger) == 'function'
        and ec.CheckForDanger ~= V2_BestAI_CheckForDanger
    then
        HOST.orig_cb_engage_tbl = ec
        HOST.orig_cb_check_danger = ec.CheckForDanger
        ec.CheckForDanger = V2_BestAI_CheckForDanger
    end
end

local function install_control_area_hook()
    local ca = type(CompanyBehaviors.GetControlArea) == 'function' and CompanyBehaviors.GetControlArea() or nil
    local idle = type(ca) == 'table' and ca.STATE_IDLE or nil
    if
        not HOST.orig_cb_control_enter
        and type(idle) == 'table'
        and type(idle.ENTER) == 'function'
        and idle.ENTER ~= V2_BestAI_ControlAreaIdleEnter
    then
        HOST.orig_cb_control_idle = idle
        HOST.orig_cb_control_enter = idle.ENTER
        idle.ENTER = V2_BestAI_ControlAreaIdleEnter
    end
end

local function install_company_behavior_hooks()
    if type(CompanyBehaviors) ~= 'table' then
        return
    end
    install_engage_danger_hook()
    install_control_area_hook()
end

local function install_hooks()
    if ensure_state().disabled then
        return
    end
    HOST.orig_load_gameplay_data = LoadGameplayData
    LoadGameplayData = V2_BestAI_LoadGameplayData
    if type(PreBattleManager) == 'table' then
        HOST.orig_purchase_trenches = PreBattleManager.PurchaseTrenches
        HOST.orig_supplement = PreBattleManager.Supplement
        PreBattleManager.PurchaseTrenches = V2_BestAI_PurchaseTrenches
        PreBattleManager.Supplement = V2_BestAI_NoOpSupplement
    end
    if type(OffenseManager) == 'table' then
        HOST.orig_offense_init = OffenseManager.Init
        OffenseManager.Init = V2_BestAI_OffenseInit
        if type(OffenseManager.Director) == 'function' then
            HOST.orig_offense_director = OffenseManager.Director
            OffenseManager.Director = V2_BestAI_OffenseDirector
        end
        if type(OffenseManager.ScoutCheck) == 'function' then
            HOST.orig_scout_check = OffenseManager.ScoutCheck
            OffenseManager.ScoutCheck = V2_BestAI_ScoutCheck
        end
        if type(OffenseManager.ReinforcementsAvailable) == 'function' then
            HOST.orig_reinforcements_available = OffenseManager.ReinforcementsAvailable
            OffenseManager.ReinforcementsAvailable = V2_BestAI_ReinforcementsAvailable
        end
        if type(OffenseManager.Attack) == 'function' then
            HOST.orig_offense_attack = OffenseManager.Attack
            OffenseManager.Attack = V2_BestAI_OffenseAttack
        end
        if type(OffenseManager.CoordinateAttackers) == 'function' then
            HOST.orig_coordinate_attackers = OffenseManager.CoordinateAttackers
            OffenseManager.CoordinateAttackers = V2_BestAI_CoordinateAttackers
        end
    end
    if type(DefenseManager) == 'table' then
        if type(DefenseManager.Init) == 'function' then
            HOST.orig_defense_init = DefenseManager.Init
            DefenseManager.Init = V2_BestAI_DefenseInit
        end
        if type(DefenseManager.SpawnDefenders) == 'function' then
            HOST.orig_spawn_defenders = DefenseManager.SpawnDefenders
            DefenseManager.SpawnDefenders = V2_BestAI_SpawnDefenders
        end
        HOST.orig_allocate_defenses = DefenseManager.AllocateDefenses
        DefenseManager.AllocateDefenses = V2_BestAI_AllocateDefenses
        if type(DefenseManager.AllocateTrenches) == 'function' then
            HOST.orig_allocate_trenches = DefenseManager.AllocateTrenches
            DefenseManager.AllocateTrenches = V2_BestAI_AllocateTrenches
        end
    end
    install_company_behavior_hooks()
    install_ability_hooks()
end

local function attach_cheat_witness_hooks(witness)
    local is_tbl = type(witness) == 'table'
    HOST.cheat_vstate.kv_bridge = (is_tbl and type(witness.kv_bridge) == 'table') and witness.kv_bridge or nil
    HOST.cheat_vstate.observer = (is_tbl and type(witness.cheat_observer) == 'function')
            and witness.cheat_observer
        or nil
end

local function normalize_hg_locked(raw_locked)
    local out = {}
    if type(raw_locked) ~= 'table' then
        return out
    end
    local count = 0
    for k, v in pairs(raw_locked) do
        if type(k) == 'string' and v == true then
            out[k] = true
            count = count + 1
            if count >= 16 then
                break
            end
        end
    end
    return out
end

local function is_finite_num(n)
    return type(n) == 'number' and math.abs(n) < math.huge
end

local function normalize_hg_zones(raw_zones)
    local out = {}
    if type(raw_zones) ~= 'table' then
        return out
    end
    for i = 1, #raw_zones do
        if #out >= 16 then
            break
        end
        local z = raw_zones[i]
        if type(z) == 'table' then
            local x, y, r = tonumber(z.x), tonumber(z.y), tonumber(z.radius)
            if is_finite_num(x) and is_finite_num(y) and is_finite_num(r) and r > 0 then
                out[#out + 1] = {
                    cp = type(z.cp) == 'string' and z.cp or '',
                    owner = type(z.owner) == 'string' and z.owner or '',
                    x = x,
                    y = y,
                    radius = r,
                }
            end
        end
    end
    return out
end

local function normalize_hg_regions(raw_regions)
    local out = {}
    if type(raw_regions) ~= 'table' then
        return out
    end
    local count = 0
    for k, v in pairs(raw_regions) do
        if type(k) == 'string' and #k > 0 and v == true and not k:find('_Home', 1, true) then
            out[k] = true
            count = count + 1
            if count >= 16 then
                break
            end
        end
    end
    return out
end

---Receive plain Held Ground context from MapScript via `Send_AI_Function_Call(ai, 'V2_SetHeldGroundContext', ctx)`.
---Stored in volatile `HOST.held_ground` (never inside `V2/Store` -> zero `util.copy` budget cost).
---Clears to `nil` when `ctx` is nil or `ctx.active ~= true`.
---@param ctx table?
---@return boolean
function V2_SetHeldGroundContext(ctx)
    if type(ctx) ~= 'table' or ctx.active ~= true then
        HOST.held_ground = nil
        return false
    end
    HOST.held_ground = {
        active = true,
        locked_cps = normalize_hg_locked(ctx.locked_cps),
        forward_cap_left = math.max(0, math.floor(tonumber(ctx.forward_cap_left) or 0)),
        unlock_in_s = math.max(0, tonumber(ctx.unlock_in_s) or 0),
        zones = normalize_hg_zones(ctx.zones),
        blocked_regions = normalize_hg_regions(ctx.blocked_regions),
    }
    return true
end

---Register custom unit capability rows for third-party mods (safe validation; malformed entries ignored).
---Stored in volatile module registry (never inside `V2/Store`), resetting the per-battle capability cache.
---@param entries table<string, table>
---@return integer
function V2_RegisterUnitTraits(entries)
    if HOST.UnitTraits == nil or type(HOST.UnitTraits.register_traits) ~= 'function' then
        return 0
    end
    reset_trait_cache()
    local added = HOST.UnitTraits.register_traits(entries)
    if added > 0 and type(HOST.UnitTraits.sync_tracked_types) == 'function' and type(AIData) == 'table' then
        HOST.UnitTraits.sync_tracked_types(AIData)
    end
    return added
end

---Register a third-party mod startup hook `fn(UnitTraits, PGGame, ModCompanyData)` run after
---`LoadGameplayData` and on tactical mode activation before `sync_tracked_types(AIData)`.
---@param fn fun(traits: table, game: table, mod_company_data: table?)
---@return boolean
function V2_RegisterUnitTraitsHook(fn)
    if HOST.UnitTraits == nil or type(HOST.UnitTraits.register_startup_hook) ~= 'function' then
        return false
    end
    return HOST.UnitTraits.register_startup_hook(fn)
end

---Expose current volatile Held Ground context (or `nil` when inactive) for tests and diagnostics.
---@return table?
function V2_BestAI_GetHeldGroundContext()
    return HOST.held_ground
end

---Attach an optional witness table (used only by offline tests or sealed TEST kits).
---@param witness table?
---@return boolean
function V2_BestAI_AttachWitness(witness)
    HOST.witness = witness
    attach_cheat_witness_hooks(witness)
    local s = ensure_state()
    if s.mode == 'pending' then
        s.attack_ticks = 0
        s.attack_fallback = false
        reset_attack_tracking_state(s, true)
    end
    HOST.company_refs = {}
    if
        deps_ok
        and Core
        and Store
        and Util
        and Commander
        and CommanderData
        and type(witness) == 'table'
        and type(witness.threshold_overrides) == 'table'
    then
        HOST.runtime = make_runtime(build_runtime_cfg(CommanderData, witness.threshold_overrides))
        s.root = Store.start(HOST.runtime, 0, nil, false)
        HOST.hydrated_root = s.root
        s.company_hp = nil
        s.company_peak_hp = nil
        s.company_sector = nil
        s.company_alive_ids = nil
        s.dmg_registered_ids = {}
        s.dmg_peak_hp = {}
        s.dmg_company_loss = {}
        s.pending_damage = empty_pending_damage()
        s.hp_probe = nil
        s.bleeding_elsewhere = 0
    end
    notify_witness('on_delegate', HOST.stock_ok, HOST.deps_ok)
    return HOST.deps_ok
end

local function refresh_pending_runtime(s)
    if not (deps_ok and Core and Store and Util and Commander and CommanderData and s.mode == 'pending') then
        return
    end
    local overrides = type(HOST.witness) == 'table' and HOST.witness.threshold_overrides or nil
    HOST.runtime = make_runtime(build_runtime_cfg(CommanderData, overrides))
    s.root = Store.start(HOST.runtime, 0, nil, false)
    HOST.hydrated_root = s.root
end

---Override the Stage 5 Design-C trench siting bundle, witness, or options (used by TEST kits to
---attach E1/E2 witnesses and probe options, or by tests replacing the adapter).
---@param siting_data table?
---@param siting_rule table?
---@param siting_adapter table?
---@param witness table?
---@param opts table?
---@return boolean
function V2_BestAI_AttachTrenchSiting(siting_data, siting_rule, siting_adapter, witness, opts)
    if not valid_siting_bundle(siting_data, siting_rule, siting_adapter) then
        HOST.TrenchSiting = nil
        return false
    end
    HOST.TrenchSiting = {
        data = siting_data,
        rule = siting_rule,
        adapter = siting_adapter,
        witness = type(witness) == 'table' and witness or nil,
        opts = type(opts) == 'table' and opts or {},
    }
    refresh_pending_runtime(ensure_state())
    return true
end

---Expose validated Store root for offline Store reload/persistence tests.
---@return table?
function V2_BestAI_StoreRoot()
    return ensure_state().root
end

install_hooks()
