-- Unified 4-layer Battle Commander Shell (`new-battle-commander` OpenSpec).
-- Pure `stds.v2` Lua: owns BattlePlan -> SectorCmd -> GroupCmd -> UnitExec lifecycle,
-- single-owner UnitRegistry enforcement, fog-strict IntelStore, FieldMap rebuild on Save/Load,
-- objective ceasefire evaluation, and pluggable Step 2 (Defence) / Step 3 (Attack) modules.

local M = {}

local function record_decision(cmd, line)
    local cap = cmd.data.MAX_LOG_HISTORY or 200
    if #cmd.decisions >= cap then
        table.remove(cmd.decisions, 1)
    end
    cmd.decisions[#cmd.decisions + 1] = line
end

local function rebuild_field_map(cmd, snapshot)
    local core = cmd.core
    local fmap = core.new_field_map(cmd.data)
    local trenches = type(snapshot.trenches) == 'table' and snapshot.trenches or {}
    for i = 1, #trenches do
        local tr = trenches[i]
        core.field_add_trench(fmap, tr.id, tr.x, tr.y, tr.facing, tr.tier, tr.is_comm)
        if not tr.is_comm then
            local sec = core.build_sector(cmd.data, tr.id, 'trench', tr.x, tr.y, tr.facing, tr.tier)
            if sec then
                fmap.sectors[#fmap.sectors + 1] = sec
            end
        end
    end
    local links = type(snapshot.links) == 'table' and snapshot.links or {}
    for i = 1, #links do
        core.field_connect(fmap, links[i][1], links[i][2])
    end
    local weapons = type(snapshot.weapons) == 'table' and snapshot.weapons or {}
    for i = 1, #weapons do
        local w = weapons[i]
        local sec = core.build_sector(cmd.data, w.id, w.kind, w.x, w.y, w.facing, w.tier)
        if sec then
            fmap.sectors[#fmap.sectors + 1] = sec
        end
    end
    fmap.smoke = type(snapshot.smoke) == 'table' and snapshot.smoke or {}
    cmd.field_map = fmap
end

local function nearest_own_trench(comp, own_trenches, reserved_slots)
    local best = nil
    local best_d2 = 1e18
    for i = 1, #own_trenches do
        local tr = own_trenches[i]
        local avail = (tr.free_slots or 1) - (reserved_slots[tr.id] or 0)
        if not tr.is_comm and avail > 0 then
            local d2 = (tr.x - comp.x) ^ 2 + (tr.y - comp.y) ^ 2
            if d2 < best_d2 then
                best_d2 = d2
                best = tr
            end
        end
    end
    return best
end

local function step_shell_company(cmd, c, own_trenches, reserved_slots, now_s)
    local core = cmd.core
    if not core.reg_owner(cmd.registry, c.id) then
        core.reg_transfer(
            cmd.registry,
            c.id,
            'default',
            'garrison_shell',
            'GARRISON',
            now_s,
            'initial_own',
            true
        )
    end
    local idle_or_threat = c.under_fire == true or c.occupied_trench_id == nil
    if c.occupied_trench_id == nil and core.reg_can_issue(cmd.registry, c.id, 'garrison_shell') then
        local tr = nearest_own_trench(c, own_trenches, reserved_slots)
        if tr and type(cmd.issue_order) == 'function' then
            cmd.issue_order(c.id, 'enter_trench', tr.id, tr.x, tr.y)
            reserved_slots[tr.id] = (reserved_slots[tr.id] or 0) + 1
            return 1, idle_or_threat
        end
    end
    return 0, idle_or_threat
end

local function default_shell_orders(cmd, ctx, snapshot, now_s)
    local core = cmd.core
    local companies = type(snapshot.own_companies) == 'table' and snapshot.own_companies or {}
    local own_trenches = type(snapshot.own_trenches) == 'table' and snapshot.own_trenches or {}
    local live_set = {}
    local reserved_slots = {}
    local issued = 0
    local has_idle_or_threat = false
    for i = 1, #companies do
        local c = companies[i]
        if c.valid ~= false then
            live_set[c.id] = true
            local n, flag = step_shell_company(cmd, c, own_trenches, reserved_slots, now_s)
            issued = issued + n
            has_idle_or_threat = has_idle_or_threat or flag
        end
    end
    core.reg_prune_dead(cmd.registry, live_set)
    if issued > 0 then
        local line =
            core.format_decision(now_s, cmd.side, 'group', 'GARRISON_COVER', issued, 'stage_in_own_trenches')
        record_decision(cmd, line)
        ctx.log(line)
        ctx.note_valid_order(now_s)
    end
    return {
        issued_valid_order = issued > 0,
        has_idle_or_threat = has_idle_or_threat,
    }
end

function M.should_ceasefire(data, elapsed_s, live_companies, corps_stock, supply, own_flags, enemy_flags)
    local cfg = data.CEASEFIRE
    if (tonumber(elapsed_s) or 0) < cfg.min_elapsed_s then
        return false, 'too_early_never_habit'
    end
    local own_f = tonumber(own_flags)
    local foe_f = tonumber(enemy_flags)
    if own_f == nil or foe_f == nil then
        return false, 'unknown_flag_score'
    end
    if own_f >= foe_f then
        return false, 'ahead_or_tied_on_flags'
    end
    local live = tonumber(live_companies) or 0
    local res = tonumber(corps_stock) or 0
    local sup = tonumber(supply) or 0
    if live <= cfg.max_live_companies and res <= cfg.max_reserve_companies and sup < cfg.min_supply_floor then
        return true, 'exhausted_force_and_supply'
    end
    return false, 'combat_power_remaining'
end

local function init_support_state(sup)
    if type(sup) == 'table' and type(sup.fire_support) == 'table' then
        return sup.fire_support.new_state()
    end
    return nil
end

local function init_diplomacy_state(mod)
    if type(mod) == 'table' and type(mod.new_state) == 'function' then
        return mod.new_state()
    end
    return nil
end

local function hydrate_subsystems(cmd, saved)
    if type(cmd.diplomacy_rpc) == 'table' and type(cmd.diplomacy_rpc.hydrate_state) == 'function' then
        cmd.diplomacy_state = cmd.diplomacy_rpc.hydrate_state(saved.diplomacy)
        cmd.surrender_disabled = cmd.diplomacy_state.surrender_disabled == true
    end
    if type(cmd.support) == 'table' and type(cmd.support.fire_support) == 'table' then
        cmd.support_state = cmd.support.fire_support.hydrate_state(saved.support)
    end
end

function M.new(data, core, opts)
    opts = type(opts) == 'table' and opts or {}
    local cmd = {
        data = data,
        core = core,
        side = tostring(opts.side or 'def'),
        role = tostring(opts.role or 'defend'),
        seed = tonumber(opts.seed) or 1917,
        difficulty = tostring(opts.difficulty or 'Normal'),
        difficulty_index = tonumber(opts.difficulty_index) or 2,
        features = type(opts.features) == 'table' and opts.features or nil,
        rng = core.new_rng(opts.seed or 1917),
        intel = core.new_intel(data),
        field_map = core.new_field_map(data),
        registry = core.new_registry(data),
        -- Injected shared `V2_AI_UnitTraits` module (single unit-trait source across the mod).
        unit_traits = opts.unit_traits,
        defence_ops = opts.defence_ops,
        diplomacy_rpc = opts.diplomacy_rpc,
        tank_coord = opts.tank_coord,
        rpc_api = opts.rpc_api,
        diplomacy_state = init_diplomacy_state(opts.diplomacy_rpc),
        fire_desk = core.new_fire_desk(data),
        support = opts.support,
        support_state = init_support_state(opts.support),
        profile = core.build_capability_profile(data, opts.own_techs, opts.enemy_techs, opts.difficulty),
        decisions = {},
        posture = opts.role == 'attack' and 'STEP_ASSAULT' or 'HOLD_IN_DEPTH',
        last_plan_t = -1e9,
        rebuilt_count = 0,
        snapshot_fn = opts.snapshot_fn,
        vision_fn = opts.vision_fn,
        issue_order = opts.issue_order,
        issue_fire = opts.issue_fire,
        run_fire_support = opts.run_fire_support,
        issue_reinforce = opts.issue_reinforce,
        issue_ceasefire = opts.issue_ceasefire,
        issue_endgame = opts.issue_endgame,
        on_prebattle_fn = opts.on_prebattle_fn,
        on_deploy_fn = opts.on_deploy_fn,
        step_plugin = opts.step_plugin,
        should_ceasefire = M.should_ceasefire,
    }

    function cmd.on_init(ctx)
        local line =
            core.format_decision(0, cmd.side, 'plan', 'INIT_' .. cmd.posture, 0, 'level_' .. cmd.profile.level)
        record_decision(cmd, line)
        ctx.log(line)
    end

    function cmd.on_prebattle(ctx, manager, player, supply, layout)
        if type(cmd.on_prebattle_fn) == 'function' then
            return cmd.on_prebattle_fn(cmd, ctx, manager, player, supply, layout)
        end
        local budget = type(supply) == 'number' and supply or (type(player) == 'number' and player or 0)
        local line =
            core.format_decision(0, cmd.side, 'plan', 'PREBATTLE_READY', 0, 'supply_' .. tostring(budget))
        record_decision(cmd, line)
        ctx.log(line)
        return 0
    end

    function cmd.on_deploy(ctx, trenches)
        if type(cmd.on_deploy_fn) == 'function' then
            return cmd.on_deploy_fn(cmd, ctx, trenches)
        end
        local line = core.format_decision(0, cmd.side, 'plan', 'DEPLOY_READY', 0, 'shell_default')
        record_decision(cmd, line)
        ctx.log(line)
    end

    function cmd.on_battle_start(ctx)
        if type(cmd.snapshot_fn) == 'function' then
            local snap = cmd.snapshot_fn(ctx.now)
            if type(snap) == 'table' then
                rebuild_field_map(cmd, snap)
            end
        end
        local line = core.format_decision(ctx.now, cmd.side, 'plan', 'BATTLE_START', 0, cmd.posture)
        record_decision(cmd, line)
        ctx.log(line)
    end

    function cmd.on_tick(ctx, dt, needs_rebuild)
        local snap = type(cmd.snapshot_fn) == 'function' and cmd.snapshot_fn(ctx.now) or {}
        if needs_rebuild or next(cmd.field_map.trenches) == nil then
            rebuild_field_map(cmd, snap)
            if needs_rebuild then
                cmd.rebuilt_count = cmd.rebuilt_count + 1
            end
        end
        if type(snap.raw_enemies) == 'table' and type(cmd.vision_fn) == 'function' then
            core.intel_update(cmd.intel, ctx.now, snap.observer_id or 0, snap.raw_enemies, cmd.vision_fn)
        end
        if type(cmd.step_plugin) == 'function' then
            return cmd.step_plugin(cmd, ctx, snap, dt)
        end
        return default_shell_orders(cmd, ctx, snap, ctx.now)
    end

    function cmd.on_rpc(ctx, name, rpc_data)
        local rpc_on = type(core.feature_enabled) == 'function'
            and core.feature_enabled(cmd.data, 'gap11_difficulty_rpcs', cmd.features)
        if
            rpc_on
            and type(cmd.diplomacy_rpc) == 'table'
            and type(cmd.diplomacy_rpc.handle_rpc) == 'function'
        then
            cmd.diplomacy_rpc.handle_rpc(cmd, name, rpc_data, ctx.now, cmd.rpc_api)
        elseif name == 'AIReturnToDefense' then
            cmd.posture = 'HOLD_IN_DEPTH'
        elseif name == 'AIContinueAttacking' then
            cmd.posture = 'STEP_ASSAULT'
        end
        local line = core.format_decision(ctx.now, cmd.side, 'plan', 'RPC_' .. tostring(name), 0, cmd.posture)
        record_decision(cmd, line)
        ctx.log(line)
    end

    local function build_merged_fire_requests(support_ctx)
        local merged_reqs = {}
        local dipl = cmd.diplomacy_rpc
        local boost_fn = (
            type(dipl) == 'table'
            and type(core.feature_enabled) == 'function'
            and core.feature_enabled(cmd.data, 'gap11_difficulty_rpcs', cmd.features)
            and type(dipl.boost_fire_priority) == 'function'
        )
                and dipl.boost_fire_priority
            or nil
        local function append_req(req)
            if boost_fn ~= nil and type(req) == 'table' then
                local copy = {}
                for k, v in pairs(req) do
                    copy[k] = v
                end
                local base_p = copy.priority
                    or (cmd.data.FIRE_PRIORITY and cmd.data.FIRE_PRIORITY[copy.kind])
                    or 10
                copy.priority = boost_fn(cmd, base_p, copy.target_name or copy.obj_type, copy.target_id)
                merged_reqs[#merged_reqs + 1] = copy
            else
                merged_reqs[#merged_reqs + 1] = req
            end
        end
        for i = 1, #cmd.fire_desk.requests do
            append_req(cmd.fire_desk.requests[i])
        end
        if type(support_ctx.requests) == 'table' then
            for i = 1, #support_ctx.requests do
                append_req(support_ctx.requests[i])
            end
        end
        return merged_reqs
    end

    function cmd.step_fire_support(support_ctx)
        local sup = cmd.support
        if type(sup) ~= 'table' or type(sup.fire_support) ~= 'table' then
            return {}
        end
        if cmd.support_state == nil then
            cmd.support_state = sup.fire_support.new_state()
        end
        local merged_reqs = build_merged_fire_requests(support_ctx)
        core.fire_clear(cmd.fire_desk)
        local call_ctx = {}
        for k, v in pairs(support_ctx) do
            call_ctx[k] = v
        end
        call_ctx.requests = merged_reqs
        call_ctx.intel = cmd.intel
        local mods = { core = core, safety = sup.safety, air = sup.air }
        local ok_fs, cmds = pcall(sup.fire_support.step_desk, cmd.support_state, call_ctx, sup.cfg, mods)
        if not ok_fs or type(cmds) ~= 'table' then
            local got = not ok_fs and tostring(cmds) or type(cmds)
            record_decision(cmd, 'stop reason=fire_desk_error need=table got=' .. got)
            return {}
        end
        return cmds
    end

    function cmd.commit_fire_results(now_s, cmds, results)
        local sup = cmd.support
        if type(sup) ~= 'table' or type(sup.fire_support) ~= 'table' or cmd.support_state == nil then
            return 0
        end
        return sup.fire_support.commit_results(cmd.support_state, now_s, cmds, results, sup.cfg, core)
    end

    local function export_reg_owners(reg)
        local out = {}
        local owners = type(reg) == 'table' and reg.owners or nil
        if type(owners) ~= 'table' then
            return out
        end
        for uid, rec in pairs(owners) do
            if type(rec) == 'table' then
                out[uid] = {
                    sector_id = rec.sector_id,
                    group_id = rec.group_id,
                    role = rec.role,
                    since_t = tonumber(rec.since_t) or 0,
                    target_id = rec.target_id,
                    lock_until_t = tonumber(rec.lock_until_t) or 0,
                    reason = tostring(rec.reason or 'assigned'),
                }
            end
        end
        return out
    end

    local function export_order_failures(all)
        if type(all) ~= 'table' then
            return nil
        end
        local out = {}
        for uid, st in pairs(all) do
            if type(st) == 'table' and type(st.blocked) == 'table' then
                local blk = {}
                for tid, exp in pairs(st.blocked) do
                    if type(exp) == 'number' then
                        blk[tid] = exp
                    end
                end
                if next(blk) ~= nil then
                    out[uid] = { counts = {}, blocked = blk, api_fail = {} }
                end
            end
        end
        return next(out) ~= nil and out or nil
    end

    function cmd.feature_metadata()
        if type(core.describe_features) == 'function' then
            return core.describe_features(cmd.data)
        end
        return { names = {}, defaults = {}, effective = {} }
    end

    function cmd.export_state()
        local out = {
            side = cmd.side,
            role = cmd.role,
            seed = cmd.seed,
            rng_state = cmd.rng.state,
            difficulty = cmd.difficulty,
            difficulty_index = cmd.difficulty_index,
            posture = cmd.posture,
            last_plan_t = cmd.last_plan_t,
            last_reinforce_t = cmd.last_reinforce_t,
            retake_cooldowns = cmd.retake_cooldowns,
            reg_owners = export_reg_owners(cmd.registry),
            order_failures = export_order_failures(cmd.order_failures),
            features = cmd.feature_metadata(),
        }
        if
            type(cmd.diplomacy_rpc) == 'table'
            and type(cmd.diplomacy_rpc.export_state) == 'function'
            and cmd.diplomacy_state
        then
            out.diplomacy = cmd.diplomacy_rpc.export_state(cmd.diplomacy_state)
        end
        if type(cmd.support) == 'table' and type(cmd.support.fire_support) == 'table' and cmd.support_state then
            out.support = cmd.support.fire_support.export_state(cmd.support_state)
        end
        return out
    end

    local function restore_cooldown_map(tbl)
        if type(tbl) ~= 'table' then
            return nil
        end
        local out = {}
        for k, v in pairs(tbl) do
            out[k] = tonumber(v) or -999
        end
        return out
    end

    local function hydrate_runtime_tables(saved)
        cmd.field_map = core.new_field_map(cmd.data)
        cmd.intel = core.new_intel(cmd.data)
        cmd.registry = core.new_registry(cmd.data)
        if type(saved.reg_owners) == 'table' then
            cmd.registry.owners = export_reg_owners({ owners = saved.reg_owners })
        end
        cmd.order_failures = nil
        if type(saved.order_failures) == 'table' then
            cmd.order_failures = export_order_failures(saved.order_failures)
        end
        cmd.fire_desk = core.new_fire_desk(cmd.data)
    end

    function cmd.hydrate_state(saved)
        if type(saved) ~= 'table' then
            return false
        end
        cmd.side = tostring(saved.side or cmd.side)
        cmd.role = tostring(saved.role or cmd.role)
        cmd.seed = tonumber(saved.seed) or cmd.seed
        cmd.rng = core.restore_rng(saved.rng_state or cmd.seed)
        cmd.difficulty = tostring(saved.difficulty or cmd.difficulty)
        cmd.difficulty_index = tonumber(saved.difficulty_index) or cmd.difficulty_index
        cmd.posture = tostring(saved.posture or cmd.posture)
        cmd.last_plan_t = tonumber(saved.last_plan_t) or -1e9
        cmd.last_reinforce_t = tonumber(saved.last_reinforce_t) or nil
        local restored_cd = restore_cooldown_map(saved.retake_cooldowns)
        if restored_cd then
            cmd.retake_cooldowns = restored_cd
        end
        cmd.profile.cadence_mult = cmd.data.DIFFICULTY_CADENCE[cmd.difficulty] or 1.0
        hydrate_runtime_tables(saved)
        hydrate_subsystems(cmd, saved)
        return true
    end

    return cmd
end

return M
