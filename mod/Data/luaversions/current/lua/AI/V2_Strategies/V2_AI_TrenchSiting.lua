-- Stateless game-API adapter for Stage 5 Design-C Tactical Trench Siting.
-- Connects PreBattleManager:PurchaseTrenches to pure V2.Mechanics.trench_siting through
-- V2/Core + V2/Store (zero engine calls inside the mechanic, zero CObjectRef handles in
-- V2/Store), using verified build-17044257 PGGame / PreBattleManager:SpawnAsset APIs,
-- PreBattleManager:GetBaseObjectType normalization, faction-aware artillery/mortar/balloon
-- selection, kept + built CObjectRef collection for AIData.Assets / AIData.MySpurs, and
-- optional E1/E2 TEST witness reporting.

local M = {}

local function safe_call(fn, ...)
    if type(fn) ~= 'function' then
        return false, nil
    end
    return pcall(fn, ...)
end

local function read_opt_num(fn, ...)
    local ok, v = safe_call(fn, ...)
    return ok and tonumber(v) or nil
end

local function read_building_row(game, obj)
    local ok_cls, cls = safe_call(game.Get_Object_Classification, obj)
    if not ok_cls or cls ~= 'Building' then
        return nil
    end
    local _, dead = safe_call(game.Is_Object_In_State, obj, 'Dead')
    if dead == true then
        return nil
    end
    local _, tname = safe_call(game.Get_Object_Type_Name, obj)
    local x = read_opt_num(game.Get_Object_X, obj)
    local y = read_opt_num(game.Get_Object_Y, obj)
    if type(tname) ~= 'string' or x == nil or y == nil then
        return nil
    end
    local facing = read_opt_num(game.Get_Object_Facing, obj) or 0
    local _, owner = safe_call(game.Get_Object_Owner_Player, obj)
    return {
        object_type = tname,
        x = x,
        y = y,
        facing = facing,
        owner = owner,
        dead = false,
        ref = obj,
    }
end

local function collect_objects_in_range(game, map_radius)
    local objs = {}
    if
        type(game) ~= 'table'
        or type(game.Create_ObjectSet) ~= 'function'
        or type(game.Collect_Objects_In_Range_Of_Point) ~= 'function'
    then
        return objs
    end
    local ok_set, set = pcall(game.Create_ObjectSet)
    if not ok_set or not set then
        return objs
    end
    if not pcall(game.Collect_Objects_In_Range_Of_Point, set, 0, 0, map_radius or 30000) then
        return objs
    end
    if type(game.ObjectSet_Values) == 'function' then
        for obj in game.ObjectSet_Values(set) do
            objs[#objs + 1] = obj
        end
    elseif type(game.ObjectSet_As_Table) == 'function' then
        local ok_t, tbl = pcall(game.ObjectSet_As_Table, set)
        if ok_t and type(tbl) == 'table' then
            for i = 1, #tbl do
                objs[#objs + 1] = tbl[i]
            end
        end
    end
    return objs
end

local function read_existing_works(game, map_radius)
    local out = {}
    local objs = collect_objects_in_range(game, map_radius)
    for i = 1, #objs do
        local row = read_building_row(game, objs[i])
        if row then
            out[#out + 1] = row
        end
    end
    return out
end

local function side_from_existing_hq(existing, player, is_hq_fn)
    if type(is_hq_fn) ~= 'function' then
        return nil
    end
    for i = 1, #existing do
        local w = existing[i]
        if w.owner == player and is_hq_fn(w.object_type) then
            return (w.y or 0) >= 0 and 'NORTH' or 'SOUTH'
        end
    end
    return nil
end

local function side_from_layout(layout)
    if type(layout) ~= 'table' or #layout == 0 then
        return nil
    end
    local sum_y, cnt = 0, 0
    for i = 1, #layout do
        local pos = layout[i] and layout[i].Position
        if type(pos) == 'table' and tonumber(pos.Y) then
            sum_y, cnt = sum_y + pos.Y, cnt + 1
        end
    end
    return cnt > 0 and ((sum_y / cnt) >= 0 and 'NORTH' or 'SOUTH') or nil
end

---Infer `'NORTH'` or `'SOUTH'` from AI HQ/existing works or candidate layout coordinates.
---@param existing table[]
---@param player any
---@param layout table[]?
---@param is_hq_fn function?
---@return string
function M.detect_side(existing, player, layout, is_hq_fn)
    return side_from_existing_hq(existing, player, is_hq_fn) or side_from_layout(layout) or 'NORTH'
end

local function normalize_entry(pbm, has_base, entry)
    if type(entry) ~= 'table' then
        return nil
    end
    local ok, base = true, entry
    if has_base then
        ok, base = pcall(pbm.GetBaseObjectType, pbm, entry)
    end
    return (ok and type(base) == 'table') and base or entry
end

---Normalize raw stock PreBattleManager layout entries through `PreBattleManager:GetBaseObjectType`.
---@param pbm table?
---@param layout table[]?
---@return table[]
function M.normalize_layout(pbm, layout)
    if type(layout) ~= 'table' then
        return {}
    end
    local has_base = type(pbm) == 'table' and type(pbm.GetBaseObjectType) == 'function'
    local out = {}
    if #layout > 0 then
        for i = 1, #layout do
            local item = normalize_entry(pbm, has_base, layout[i])
            if item then
                out[#out + 1] = item
            end
        end
    else
        for _, entry in pairs(layout) do
            local item = normalize_entry(pbm, has_base, entry)
            if item then
                out[#out + 1] = item
            end
        end
    end
    return out
end

local function notify_attempt(witness, ev)
    if type(witness) == 'table' and type(witness.on_structure_attempt) == 'function' then
        pcall(witness.on_structure_attempt, ev)
    end
end

local function make_request_wrapper(game, pbm, witness)
    return function(player, obj_type, x, y, facing, _, from_persist, is_e1_probe)
        if type(pbm) ~= 'table' or type(pbm.SpawnAsset) ~= 'function' then
            return nil, nil
        end
        local before_sup = read_opt_num(game.Get_Player_Currency, player)
        local asset = {
            ObjectType = obj_type,
            Position = { X = x, Y = y },
            Facing = facing,
        }
        local ok, obj = safe_call(pbm.SpawnAsset, pbm, player, asset, from_persist == true)
        local after_sup = read_opt_num(game.Get_Player_Currency, player)
        local created = ok and obj ~= nil
        notify_attempt(witness, {
            object_type = obj_type,
            req_x = x,
            req_y = y,
            req_facing = facing,
            accepted = created,
            is_e1_probe = is_e1_probe == true,
            before_supply = before_sup,
            after_supply = after_sup,
            created_x = created and read_opt_num(game.Get_Object_X, obj) or nil,
            created_y = created and read_opt_num(game.Get_Object_Y, obj) or nil,
            created_facing = created and read_opt_num(game.Get_Object_Facing, obj) or nil,
        })
        if created then
            local spent = (before_sup ~= nil and after_sup ~= nil) and math.max(0, before_sup - after_sup)
                or nil
            return obj, spent
        end
        return nil, nil
    end
end

local function read_front_age(server, gd)
    local n = read_opt_num(server.Get_Current_Front_Age)
    if n ~= nil then
        return math.max(0, math.floor(n))
    end
    return math.max(0, math.floor(tonumber(gd.FrontAge) or 0))
end

local function read_campaign_year(game)
    local n = read_opt_num(game.Get_Campaign_Date_Year)
    if n ~= nil and n >= 1914 and n <= 1920 then
        return math.floor(n)
    end
    return 1916
end

local function read_is_foggy(game, player)
    local states = {
        'TacticalFOWRevealRangeDecrease',
        'BlizzardFOWRevealRangeDecrease',
        'TacticalHeavyFogLockout',
    }
    for i = 1, #states do
        local ok, active = safe_call(game.Is_Object_In_State, player, states[i])
        if ok and active == true then
            return true
        end
    end
    return false
end

local function read_tactical_price(game, obj_type)
    local ok, val = safe_call(game.Get_Default_Attribute_Value, obj_type, 'TACTICALPRICE', 0)
    local n = ok and tonumber(val) or nil
    if n ~= nil and n > 0 then
        return math.floor(n)
    end
    return nil
end

local function can_build_check(game, player, obj_type)
    if type(game.Can_Player_Build_Structure) ~= 'function' then
        return true
    end
    local ok, v = safe_call(game.Can_Player_Build_Structure, player, obj_type)
    return ok and v == true
end

local function read_faction(game, player)
    local ok, f = safe_call(game.Get_Player_Faction, player)
    if ok and type(f) == 'string' and f ~= '' then
        return f
    end
    return 'Faction2'
end

local function has_tech(game, player, state_name)
    local ok, v = safe_call(game.Is_Object_In_State, player, state_name)
    return ok and v == true
end

---Run one intentional out-of-bounds E1 refusal probe using verified stock `'FIRING_TRENCH_BASIC'`.
---@param request_fn function
---@param player any
---@param obj_type string?
function M.run_e1_probe(request_fn, player, obj_type)
    request_fn(player, obj_type or 'FIRING_TRENCH_BASIC', 999999, 999999, 270, false, false, true)
end

local function is_light_arty_name(obj_type)
    local u = string.upper(tostring(obj_type or ''))
    return string.find(u, 'LIGHT', 1, true) ~= nil or string.find(u, 'FRENCH_75', 1, true) ~= nil
end

local function record_asset_ref(refs, cat, obj_type, obj)
    if obj == nil then
        return
    end
    if cat == 'TRENCH' then
        refs.trenches[#refs.trenches + 1] = obj
    elseif cat == 'ARTY_HEAVY' then
        refs.arty_heavy[#refs.arty_heavy + 1] = obj
    elseif cat == 'ARTY_LIGHT' then
        refs.arty_light[#refs.arty_light + 1] = obj
    elseif cat == 'ARTY' then
        local target = is_light_arty_name(obj_type) and refs.arty_light or refs.arty_heavy
        target[#target + 1] = obj
    elseif cat == 'SPUR' or cat == 'BALLOON' then
        refs.spurs[#refs.spurs + 1] = obj
    end
end

local function seed_kept_refs(existing, player, side, siting_rule)
    local refs = { trenches = {}, arty_heavy = {}, arty_light = {}, spurs = {} }
    for i = 1, #existing do
        local w = existing[i]
        if not w.dead and w.owner == player and w.ref ~= nil then
            local cat = siting_rule.classify_existing(w.object_type)
            if cat ~= 'TRENCH' or siting_rule.is_facing_enemy(w.facing, side) then
                record_asset_ref(refs, cat, w.object_type, w.ref)
            end
        end
    end
    return refs
end

local function resolve_runtime(ctx, siting_rule, siting_data)
    if type(ctx.runtime) == 'table' and type(ctx.root) == 'table' then
        return ctx.runtime, ctx.root
    end
    assert(
        type(ctx.core) == 'table' and type(ctx.store) == 'table' and type(ctx.util) == 'table',
        'V2_AI_TrenchSiting requires V2/Core + V2/Store runtime'
    )
    local runtime = {
        config = {
            schema = 3,
            log_prefix = 'V2 siting ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 4,
            max_round = 500,
        },
        core = ctx.core,
        store = ctx.store,
        util = ctx.util,
        log = {
            result = function() end,
            candidate = function() end,
            ignored = function() end,
            event = function() end,
        },
        modules = { { rule = siting_rule, data = siting_data } },
    }
    return runtime, ctx.store.start(runtime, 0, nil, false)
end

local function resolve_candidate_prices(game, siting_rule, slot_data, cand)
    if type(cand) ~= 'table' then
        return nil, nil, nil, nil
    end
    local ph = slot_data.phase
    local target_type = cand.object_type
    if ph == 'ARTY_HEAVY' then
        target_type = slot_data.heavy_arty_type
    elseif ph == 'ARTY_LIGHT' then
        target_type = slot_data.light_arty_type
    elseif ph == 'BALLOON' then
        target_type = slot_data.balloon_type
    end
    local price = read_tactical_price(game, target_type)
    local raw_mortar = ph == 'SPUR' and (cand.mortar_type or slot_data.mortar_type) or nil
    local mortar_type = raw_mortar and siting_rule.with_rotation_suffix(raw_mortar, cand.object_type) or nil
    local mortar_price = mortar_type and read_tactical_price(game, mortar_type) or nil
    return price, mortar_price, target_type, mortar_type
end

local function execute_proposal(ses, prop, built)
    local obj, actual_cost =
        ses.request_fn(ses.player, prop.object_type, prop.x, prop.y, prop.facing, prop.add_pop, false, false)
    local accepted = obj ~= nil
    if accepted then
        ses.rule.board_record_built(ses.board, prop, ses.data)
        record_asset_ref(ses.refs, prop.cat, prop.object_type, obj)
        built[#built + 1] = {
            id = prop.id,
            cat = prop.cat,
            object_type = prop.object_type,
            x = prop.x,
            y = prop.y,
            facing = prop.facing,
            zone = prop.zone,
            flank = prop.flank,
            cost = actual_cost or prop.price,
            v0 = prop.v0,
            v1 = prop.v1,
            ref = obj,
        }
    end
    ses.runtime.core.dispatch(ses.runtime, ses.root, {
        kind = 'siting_result',
        round = 0,
        payload = { accepted = accepted, actual_cost = actual_cost },
    })
end

local function active_slot_data(slot)
    if slot and not slot.disabled then
        return slot.data
    end
    return nil
end

local function run_siting_loop(ses)
    local runtime, root, siting_rule = ses.runtime, ses.root, ses.rule
    local game, player = ses.ctx.game, ses.player
    local built = {}
    local slot = root.slots[siting_rule.id]
    for _ = 1, 512 do
        local sd = active_slot_data(slot)
        if not sd or sd.phase == 'DONE' then
            break
        end
        local cand, dd = siting_rule.select_next_candidate(sd, ses.board, ses.pool, ses.data)
        local price, mortar_price, target_type, mortar_type =
            resolve_candidate_prices(game, siting_rule, sd, cand)
        runtime.core.dispatch(runtime, root, {
            kind = 'siting_propose',
            round = 0,
            payload = {
                candidate = cand,
                price = price,
                mortar_price = mortar_price,
                live_supply = read_opt_num(game.Get_Player_Currency, player) or 0,
                voter_ok = cand == nil or can_build_check(game, player, target_type),
                mortar_voter_ok = mortar_type == nil or can_build_check(game, player, mortar_type),
                double_dig_skipped = dd,
            },
        })
        sd = active_slot_data(slot)
        if sd and sd.proposal ~= nil then
            execute_proposal(ses, sd.proposal, built)
        end
    end
    return built
end

local function build_start_payload(ctx, player, board, side, faction, ftypes, o)
    local game, server = ctx.game, ctx.server
    local gd = type(ctx.data) == 'table' and ctx.data or {}
    local front_age = read_front_age(server, gd)
    local offensive = gd.OffensiveMode == true
    local displaced = o.displaced
    if displaced == nil then
        displaced = (not offensive) and (front_age >= 1) and (board.kept_firing == 0)
    end
    return {
        side = side,
        seed = o.seed or 1916,
        supply = math.max(0, math.floor(read_opt_num(game.Get_Player_Currency, player) or 0)),
        front_age = front_age,
        year = read_campaign_year(game),
        offensive = offensive,
        foggy = read_is_foggy(game, player),
        displaced = displaced,
        kept_firing = board.kept_firing,
        kept_belts = board.kept_belts,
        kept_flanks = board.kept_flanks,
        persona_id = o.persona_id,
        faction = faction,
        heavy_arty_type = ftypes.heavy_arty,
        light_arty_type = ftypes.light_arty,
        mortar_type = ftypes.mortar,
        balloon_type = ftypes.balloon,
        mortars_ok = has_tech(game, player, 'TECH_TWAR_IndirectWeapon_1'),
    }
end

local function build_stats(final_sd, game, player)
    return {
        start_supply = final_sd.start_supply,
        end_supply = read_opt_num(game.Get_Player_Currency, player) or 0,
        prebattle_budget = final_sd.prebattle_budget,
        spent = final_sd.spent,
        kept_firing = final_sd.kept_firing,
        refused_calls = final_sd.refused_calls,
        attempted_calls = final_sd.attempted_calls,
        double_dig_prevented = final_sd.double_dig_prevented,
        by_cat = final_sd.by_cat,
        by_zone = final_sd.by_zone,
    }
end

local function resolve_nobuild_bits(game, nobuild_regions)
    local bits = {}
    if
        type(game) ~= 'table'
        or type(nobuild_regions) ~= 'table'
        or next(nobuild_regions) == nil
        or type(game.Get_Terrain_Region_Bits_At_Location) ~= 'function'
        or type(game.Get_Terrain_Region_Name) ~= 'function'
    then
        return bits
    end
    for i = 0, 31 do
        local ok, name = pcall(game.Get_Terrain_Region_Name, i)
        if ok and type(name) == 'string' and nobuild_regions[name] == true then
            bits[#bits + 1] = i
        end
    end
    return bits
end

local function in_nobuild_region(game, x, y, bits)
    if type(x) ~= 'number' or type(y) ~= 'number' then
        return false
    end
    local ok, mask = pcall(game.Get_Terrain_Region_Bits_At_Location, x, y)
    if not ok or type(mask) ~= 'number' then
        return false
    end
    -- Get_Terrain_Region_Bits_At_Location returns a signed 32-bit bitmask (BUG-028).
    local u = mask < 0 and (mask + 4294967296) or mask
    for i = 1, #bits do
        if (math.floor(u / (2 ^ bits[i])) % 2) == 1 then
            return true
        end
    end
    return false
end

local function filter_nobuild_regions(game, pool_list, nobuild_regions)
    local bits = resolve_nobuild_bits(game, nobuild_regions)
    if #bits == 0 then
        return pool_list
    end
    local out = {}
    for i = 1, #pool_list do
        local cand = pool_list[i]
        if type(cand) == 'table' and not in_nobuild_region(game, cand.x, cand.y, bits) then
            out[#out + 1] = cand
        end
    end
    return out
end

---Execute Stage 5 Design-C siting routed through `V2/Core` + `V2/Store`.
---Returns `(built, stats, refs)` where `refs` holds kept + newly created `CObjectRef` handles
---for populating `AIData.Assets` and `AIData.MySpurs` (never stored in `V2/Store`).
---@param siting_rule table
---@param siting_data V2TrenchSitingData
---@param ctx table
---@param player any
---@param templates_or_pool table[]
---@param opts table?
---@return table[], table, table
function M.run(siting_rule, siting_data, ctx, player, templates_or_pool, opts)
    assert(
        type(ctx) == 'table' and type(ctx.pbm) == 'table' and type(ctx.pbm.SpawnAsset) == 'function',
        'V2_AI_TrenchSiting requires PreBattleManager:SpawnAsset'
    )
    local o = type(opts) == 'table' and opts or {}
    local request_fn = make_request_wrapper(ctx.game, ctx.pbm, o.witness)
    if o.run_e1_probe == true then
        M.run_e1_probe(request_fn, player, o.e1_probe_type)
    end
    local existing = read_existing_works(ctx.game, 30000)
    local is_pool = o.is_candidate_pool == true
    local norm_input = is_pool and templates_or_pool or M.normalize_layout(ctx.pbm, templates_or_pool)
    local side = o.side or M.detect_side(existing, player, norm_input, siting_rule.is_hq_type)
    local faction = o.faction or read_faction(ctx.game, player)
    local ftypes = siting_rule.resolve_faction_types(siting_data, faction, o)
    local raw_pool = is_pool and templates_or_pool
        or siting_rule.merge_template_pool({ norm_input }, side, ftypes)
    local pool_list = filter_nobuild_regions(ctx.game, raw_pool, o.nobuild_regions)
    local board = siting_rule.init_board(existing, player, side, siting_data, o.nobuild_zones)
    local refs = seed_kept_refs(existing, player, side, siting_rule)
    local runtime, root = resolve_runtime(ctx, siting_rule, siting_data)
    runtime.core.dispatch(runtime, root, {
        kind = 'siting_start',
        round = 0,
        payload = build_start_payload(ctx, player, board, side, faction, ftypes, o),
    })
    local sd = active_slot_data(root.slots[siting_rule.id])
    assert(type(sd) == 'table', 'trench_siting slot disabled')
    local built = run_siting_loop({
        runtime = runtime,
        root = root,
        rule = siting_rule,
        data = siting_data,
        ctx = ctx,
        player = player,
        board = board,
        pool = siting_rule.prepare_pool(pool_list, o.seed or 1916, sd.jitter),
        request_fn = request_fn,
        refs = refs,
    })
    return built, build_stats(root.slots[siting_rule.id].data, ctx.game, player), refs
end

return M
