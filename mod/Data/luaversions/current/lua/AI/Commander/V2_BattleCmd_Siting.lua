-- Pre-Battle Earthworks, Triangular Depth Siting, Crossing-Fire MGs, Connected Comms,
-- Pre-Battle-Only L1-L3 Tier Upgrades, and Supply Budget Discipline (`new-battle-commander`).
-- Pure `stds.v2` Lua: zero globals, deterministic with SeedRng tie-breaking, XML-grounded arcs.

local M = {}

local function dist(ax, ay, bx, by)
    return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
end

local function make_uf()
    local parent = {}
    local function find(x)
        local p = parent[x]
        if p == nil then
            parent[x] = x
            return x
        end
        while p ~= parent[p] do
            parent[p] = parent[parent[p]]
            p = parent[p]
        end
        return p
    end
    local function union(a, b)
        local ra, rb = find(a), find(b)
        if ra == rb then
            return false
        end
        parent[rb] = ra
        return true
    end
    return { find = find, union = union }
end

local function compute_buckets(data, role, supply)
    local b = data.SUPPLY_BUCKETS[role == 'attack' and 'attack' or 'defend']
    local total = math.max(0, tonumber(supply) or 0)
    local floor_keep = math.min(total, math.max(total * b.reserve_floor_share, b.reserve_floor_min))
    if total < b.reserve_floor_min then
        floor_keep = math.floor(total * 0.50)
    end
    local spendable = math.max(0, total - floor_keep)
    return {
        total = total,
        reserve_floor = floor_keep,
        spendable = spendable,
        earthworks = math.floor(spendable * (b.earthworks_share / math.max(0.01, 1.0 - b.reserve_floor_share))),
        firepower = math.floor(spendable * (b.firepower_share / math.max(0.01, 1.0 - b.reserve_floor_share))),
        upgrades = math.floor(spendable * (b.upgrades_share / math.max(0.01, 1.0 - b.reserve_floor_share))),
    }
end

local function faces_forward_half(core, facing_deg, fwd_y)
    if fwd_y == nil or fwd_y == 0 then
        return true
    end
    return (core.sin_deg(tonumber(facing_deg) or 0.0) * fwd_y) > -0.15
end

local function near_own_flag(cand, own_flags)
    if cand.is_front_flag == true then
        return true
    end
    for i = 1, #(own_flags or {}) do
        if dist(cand.x, cand.y, own_flags[i].x, own_flags[i].y) <= 2800.0 then
            return true
        end
    end
    return false
end

local function score_trench_site(core, data, cand, ctx, existing_sectors, tier)
    local sec = core.build_sector(data, cand.id, 'trench', cand.x, cand.y, cand.facing, tier)
    if not sec then
        return 0.0, nil
    end
    local score = 0.0
    local fronts = ctx.front_targets or {}
    for i = 1, #fronts do
        local ft = fronts[i]
        if core.sector_covers_point(sec, ft.x, ft.y) then
            score = score + 10.0
            local with_cand = {}
            for j = 1, #existing_sectors do
                with_cand[j] = existing_sectors[j]
            end
            with_cand[#with_cand + 1] = sec
            if not core.distinct_angles_cover(existing_sectors, ft.x, ft.y, 20.0) then
                if core.distinct_angles_cover(with_cand, ft.x, ft.y, 20.0) then
                    score = score + 14.0
                end
            end
        end
    end
    local exits = ctx.forest_exits or {}
    for i = 1, #exits do
        if core.sector_covers_point(sec, exits[i].x, exits[i].y) then
            score = score + 12.0
        end
    end
    if near_own_flag(cand, ctx.own_flags) and faces_forward_half(core, cand.facing, ctx.fwd_y) then
        score = score + 8.0
    end
    if cand.is_diagonal then
        score = score + 3.0
    end
    if cand.is_rear_junction then
        score = score + 4.0
    end
    return score, sec
end

local function pick_covering_trenches(data, core, rng, trench_cands, ctx, budget, sectors, tier)
    local chosen = {}
    local spent = 0
    local used = {}
    local price = data.TRENCH_TIERS[1].price
    while spent + price <= budget do
        local scored = {}
        for i = 1, #trench_cands do
            local c = trench_cands[i]
            if not used[c.id] then
                local sc, sec = score_trench_site(core, data, c, ctx, sectors, tier)
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec }
                end
            end
        end
        if #scored == 0 then
            break
        end
        local pick = core.pick_near_best(rng, scored, data.TIE_EQUIVALENCE_BAND)
        if not pick then
            break
        end
        used[pick.cand.id] = true
        spent = spent + price
        sectors[#sectors + 1] = pick.sector
        chosen[#chosen + 1] = {
            kind = 'trench',
            id = pick.cand.id,
            obj_type = pick.cand.obj_type or data.TRENCH_TIERS[1].prefix,
            x = pick.cand.x,
            y = pick.cand.y,
            facing = pick.cand.facing,
            is_rear_junction = pick.cand.is_rear_junction == true,
            is_front_flag = pick.cand.is_front_flag == true,
            cost = price,
            reason = 'triangular_covering_fire',
        }
    end
    return chosen, spent
end

local function pick_connected_comms(comm_cands, existing_links, budget, valid_trench_ids)
    local uf = make_uf()
    for i = 1, #existing_links do
        uf.union(existing_links[i][1], existing_links[i][2])
    end
    local chosen = {}
    local spent = 0
    for i = 1, #comm_cands do
        local c = comm_cands[i]
        local price = tonumber(c.price) or 2
        local endpoints_ok = valid_trench_ids == nil
            or (valid_trench_ids[c.a_id] == true and valid_trench_ids[c.b_id] == true)
        if c.a_id ~= nil and c.b_id ~= nil and endpoints_ok and spent + price <= budget then
            if uf.union(c.a_id, c.b_id) then
                spent = spent + price
                chosen[#chosen + 1] = {
                    kind = 'comm',
                    id = c.id,
                    obj_type = c.obj_type or 'COMMUNICATION_TRENCH_00',
                    x = c.x,
                    y = c.y,
                    facing = c.facing or 0,
                    a_id = c.a_id,
                    b_id = c.b_id,
                    cost = price,
                    reason = 'connect_trench_components_no_dead_end',
                }
            end
        end
    end
    return chosen, spent
end

local function score_mg_site(core, data, cand, ctx, mg_sectors)
    local kind = cand.weapon_kind or 'spur_mg'
    local sec = core.build_sector(data, cand.id, kind, cand.x, cand.y, cand.facing, 1)
    if not sec then
        return 0.0, nil
    end
    local score = 0.0
    local gaps = ctx.wire_gaps or {}
    for i = 1, #gaps do
        local g = gaps[i]
        if core.sector_covers_point(sec, g.x, g.y) then
            score = score + 15.0
            local with_cand = {}
            for j = 1, #mg_sectors do
                with_cand[j] = mg_sectors[j]
            end
            with_cand[#with_cand + 1] = sec
            if not core.distinct_angles_cover(mg_sectors, g.x, g.y, 20.0) then
                if core.distinct_angles_cover(with_cand, g.x, g.y, 20.0) then
                    score = score + 20.0
                end
            end
        end
    end
    local exits = ctx.forest_exits or {}
    for i = 1, #exits do
        if core.sector_covers_point(sec, exits[i].x, exits[i].y) then
            score = score + 18.0
        end
    end
    if cand.is_rear_oblique then
        score = score + 6.0
    end
    return score, sec
end

local function separated_from(cand, placed, min_spacing)
    for i = 1, #placed do
        if dist(cand.x, cand.y, placed[i].x, placed[i].y) < min_spacing then
            return false
        end
    end
    return true
end

local function pick_mgs(data, core, rng, mg_cands, ctx, mg_budget, all_sectors)
    local chosen = {}
    local mg_sectors = {}
    local placed_mgs = {}
    local used_mg = {}
    local spent = 0
    while true do
        local scored = {}
        for i = 1, #mg_cands do
            local c = mg_cands[i]
            local price = tonumber(c.price) or 30
            if not used_mg[c.id] and spent + price <= mg_budget and separated_from(c, placed_mgs, 600) then
                local sc, sec = score_mg_site(core, data, c, ctx, mg_sectors)
                if sc > 0 then
                    scored[#scored + 1] = { cand = c, score = sc, sector = sec, price = price }
                end
            end
        end
        if #scored == 0 then
            break
        end
        local pick = core.pick_near_best(rng, scored, data.TIE_EQUIVALENCE_BAND)
        if not pick then
            break
        end
        used_mg[pick.cand.id] = true
        spent = spent + pick.price
        mg_sectors[#mg_sectors + 1] = pick.sector
        all_sectors[#all_sectors + 1] = pick.sector
        placed_mgs[#placed_mgs + 1] = pick.cand
        chosen[#chosen + 1] = {
            kind = 'mg',
            id = pick.cand.id,
            obj_type = pick.cand.obj_type or 'TRENCH_SPUR_MG_VICKERS_01',
            x = pick.cand.x,
            y = pick.cand.y,
            facing = pick.cand.facing,
            cost = pick.price,
            reason = 'crossfire_gap_or_forest_exit',
        }
    end
    return chosen, mg_sectors, spent
end

local function pick_mortars(mortars, budget, chosen)
    local spent = 0
    for i = 1, #mortars do
        local m = mortars[i]
        local price = tonumber(m.price) or 30
        if spent + price <= budget then
            spent = spent + price
            chosen[#chosen + 1] = {
                kind = 'mortar',
                id = m.id,
                obj_type = m.obj_type or 'TRENCH_SPUR_MORTAR_STOKES',
                x = m.x,
                y = m.y,
                facing = m.facing or 0,
                cost = price,
                reason = 'indirect_suppression_behind_cover',
            }
        end
    end
    return spent
end

local function wire_is_covered(core, mg_sectors, all_sectors, wx, wy)
    for j = 1, #mg_sectors do
        if core.sector_covers_point(mg_sectors[j], wx, wy) then
            return true
        end
    end
    return #mg_sectors == 0 and core.distinct_angles_cover(all_sectors, wx, wy, 15.0)
end

local function pick_wires(core, profile, wires, mg_sectors, all_sectors, budget, chosen)
    local spent = 0
    for i = 1, #wires do
        local w = wires[i]
        local price = tonumber(w.price) or (profile.razorwire and 15 or 7)
        if spent + price <= budget and wire_is_covered(core, mg_sectors, all_sectors, w.x, w.y) then
            spent = spent + price
            local suffix = string.match(tostring(w.obj_type or ''), '(_%d%d)$') or '_00'
            local prefix = profile.razorwire and 'GRID_PLACE_RAZORWIRE' or 'GRID_PLACE_BARBWIRE'
            chosen[#chosen + 1] = {
                kind = 'wire',
                id = w.id,
                obj_type = prefix .. suffix,
                x = w.x,
                y = w.y,
                facing = w.facing or 0,
                cost = price,
                reason = 'wire_strictly_inside_live_arc',
            }
        end
    end
    return spent
end

local function pick_firepower(data, core, profile, rng, cands, ctx, budget, all_sectors)
    local mg_budget = profile.mortar and math.floor(budget * 0.65) or budget
    local chosen, mg_sectors, spent = pick_mgs(data, core, rng, cands.mgs or {}, ctx, mg_budget, all_sectors)
    if profile.mortar then
        spent = spent + pick_mortars(cands.mortars or {}, budget - spent, chosen)
    end
    if profile.wire then
        spent = spent
            + pick_wires(core, profile, cands.wires or {}, mg_sectors, all_sectors, budget - spent, chosen)
    end
    return chosen, spent
end

local function pick_prebattle_upgrades(data, profile, placed_trenches, upgrade_budget)
    local target_tier = profile.trench_tier or 1
    if target_tier <= 1 or upgrade_budget <= 0 then
        return {}, 0
    end
    local delta_cost = data.TRENCH_TIERS[target_tier].price - data.TRENCH_TIERS[1].price
    local ordered = {}
    for i = 1, #placed_trenches do
        local tr = placed_trenches[i]
        -- Upgrade central rear junction before 3rd front trench, then front-flag keystones.
        local prio = (tr.is_rear_junction and 3) or (tr.is_front_flag and 2) or 1
        ordered[#ordered + 1] = { tr = tr, prio = prio }
    end
    table.sort(ordered, function(a, b)
        if a.prio ~= b.prio then
            return a.prio > b.prio
        end
        return (a.tr.id or 0) < (b.tr.id or 0)
    end)
    local upgrades = {}
    local spent = 0
    for i = 1, #ordered do
        if spent + delta_cost <= upgrade_budget then
            spent = spent + delta_cost
            upgrades[#upgrades + 1] = {
                kind = 'upgrade_trench',
                id = ordered[i].tr.id,
                to_tier = target_tier,
                obj_type = data.TRENCH_TIERS[target_tier].prefix,
                cost = delta_cost,
                reason = ordered[i].prio == 3 and 'rear_junction_keystone' or 'front_flag_keystone',
            }
        end
    end
    return upgrades, spent
end

-- Check combined-arms affordability (Exam A10): refuse elite-only buy that leaves 0 support.
function M.select_combined_force(budget, options)
    local valid = {}
    for i = 1, #options do
        local opt = options[i]
        if (opt.total_cost or 0) <= budget and opt.has_infantry and opt.has_support then
            valid[#valid + 1] = opt
        end
    end
    if #valid == 0 then
        return nil, 'no_viable_combined_arms_package'
    end
    table.sort(valid, function(a, b)
        return (a.score or 0) > (b.score or 0)
    end)
    return valid[1], 'viable_combined_arms_within_budget'
end

local function collect_built_trench_ids(trenches, ctx)
    local built_ids = {}
    for i = 1, #trenches do
        built_ids[trenches[i].id] = true
    end
    for i = 1, #(ctx.existing_sectors or {}) do
        if ctx.existing_sectors[i].id ~= nil then
            built_ids[ctx.existing_sectors[i].id] = true
        end
    end
    for i = 1, #(ctx.existing_links or {}) do
        built_ids[ctx.existing_links[i][1]] = true
        built_ids[ctx.existing_links[i][2]] = true
    end
    return built_ids
end

function M.plan_prebattle(data, core, profile, role, supply, candidates, ctx)
    ctx = type(ctx) == 'table' and ctx or {}
    candidates = type(candidates) == 'table' and candidates or {}
    local rng = core.new_rng(ctx.seed or 1917)
    local buckets = compute_buckets(data, role, supply)
    if type(core.feature_enabled) == 'function' and not core.feature_enabled(data, 'prebattle_siting') then
        return {
            trenches = {},
            comms = {},
            firepower = {},
            upgrades = {},
            total_spent = 0,
            remaining_supply = buckets.total,
            reserve_floor = buckets.reserve_floor,
        }
    end
    local all_sectors = {}
    for i = 1, #(ctx.existing_sectors or {}) do
        all_sectors[i] = ctx.existing_sectors[i]
    end
    local trenches, t_spent = pick_covering_trenches(
        data,
        core,
        rng,
        candidates.trenches or {},
        ctx,
        buckets.earthworks,
        all_sectors,
        profile.trench_tier or 1
    )
    local built_ids = collect_built_trench_ids(trenches, ctx)
    local comm_budget = math.max(0, buckets.earthworks - t_spent)
    local comms, c_spent =
        pick_connected_comms(candidates.comms or {}, ctx.existing_links or {}, comm_budget, built_ids)
    local fp_budget = buckets.firepower + math.max(0, comm_budget - c_spent)
    local firepower, f_spent = pick_firepower(data, core, profile, rng, candidates, ctx, fp_budget, all_sectors)
    local upg_budget = buckets.upgrades + math.max(0, fp_budget - f_spent)
    local upgrades, u_spent = pick_prebattle_upgrades(data, profile, trenches, upg_budget)
    local total_spent = t_spent + c_spent + f_spent + u_spent
    return {
        trenches = trenches,
        comms = comms,
        firepower = firepower,
        upgrades = upgrades,
        total_spent = total_spent,
        remaining_supply = buckets.total - total_spent,
        reserve_floor = buckets.reserve_floor,
    }
end

local function pick_opening_axis_xy(enemy_flags, own_hq)
    local best, best_score = nil, -1e18
    for i = 1, #(enemy_flags or {}) do
        local fl = enemy_flags[i]
        local d_hq = own_hq and dist(fl.x, fl.y, own_hq.x, own_hq.y) or 0.0
        local edge = math.abs(fl.x or 0) >= 2000.0 and 1200.0 or 0.0
        local sc = edge - d_hq * 0.25
        if sc > best_score then
            best_score, best = sc, fl
        end
    end
    if best then
        return best.x, best.y
    end
    local hy = own_hq and own_hq.y or -8000.0
    return 0.0, hy < 0 and 4500.0 or -4500.0
end

local function allocate_trench_slots(ordered, used, rem_budget, role_tag, max_take, out)
    local taken = 0
    for i = 1, #ordered do
        if rem_budget <= 0 or taken >= max_take then
            break
        end
        local tr = ordered[i]
        local avail = math.max(0, (tr.free_slots or 0) - (used[tr.id] or 0))
        if avail > 0 then
            local want = math.min(avail, rem_budget, max_take - taken)
            if want > 0 then
                used[tr.id] = (used[tr.id] or 0) + want
                rem_budget = rem_budget - want
                taken = taken + want
                out[#out + 1] = {
                    trench_id = tr.id,
                    x = tr.x,
                    y = tr.y,
                    slots = want,
                    role_tag = role_tag,
                }
            end
        end
    end
    return rem_budget
end

local function collect_sorted_firing_trenches(own_trenches, ref_x, ref_y, want_front)
    local list = {}
    for i = 1, #(own_trenches or {}) do
        local tr = own_trenches[i]
        if
            not tr.is_comm
            and (tr.free_slots or 0) > 0
            and (want_front == nil or (tr.is_front == true) == want_front)
        then
            list[#list + 1] = tr
        end
    end
    table.sort(list, function(a, b)
        local da = dist(a.x, a.y, ref_x, ref_y)
        local db = dist(b.x, b.y, ref_x, ref_y)
        if math.abs(da - db) < 1e-3 then
            return (a.id or 0) < (b.id or 0)
        end
        return da < db
    end)
    return list
end

local function plan_attack_deployment_slots(own_trenches, opts, max_cos)
    local ax, ay = pick_opening_axis_xy(opts.enemy_flags, opts.own_hq)
    local out, used, rem = {}, {}, max_cos
    local front = collect_sorted_firing_trenches(own_trenches, ax, ay, true)
    local wave1_cap = math.min(8, math.max(4, max_cos - math.min(2, #(opts.own_flags or {}))))
    rem = allocate_trench_slots(front, used, rem, 'wave1', wave1_cap, out)
    local flags = opts.own_flags or {}
    for f = 1, #flags do
        if rem <= 0 then
            break
        end
        local near_f = collect_sorted_firing_trenches(own_trenches, flags[f].x, flags[f].y, nil)
        rem = allocate_trench_slots(near_f, used, rem, 'flag_guard', 1, out)
    end
    local rear = collect_sorted_firing_trenches(own_trenches, ax, ay, false)
    rem = allocate_trench_slots(rear, used, rem, 'support', rem, out)
    local any_left = collect_sorted_firing_trenches(own_trenches, ax, ay, nil)
    allocate_trench_slots(any_left, used, rem, 'support', rem, out)
    return out
end

local function plan_defence_deployment_slots(own_trenches, opts, max_cos)
    local out, used, rem = {}, {}, max_cos
    local flags = opts.own_flags or {}
    for f = 1, #flags do
        if rem <= 0 then
            break
        end
        local near_f = collect_sorted_firing_trenches(own_trenches, flags[f].x, flags[f].y, nil)
        local in_rad = {}
        for i = 1, #near_f do
            if dist(near_f[i].x, near_f[i].y, flags[f].x, flags[f].y) <= 2800.0 then
                in_rad[#in_rad + 1] = near_f[i]
            end
        end
        rem = allocate_trench_slots(#in_rad > 0 and in_rad or near_f, used, rem, 'flag_guard', 2, out)
    end
    local cx, cy = 0.0, opts.own_hq and opts.own_hq.y or 0.0
    local front = collect_sorted_firing_trenches(own_trenches, cx, cy, true)
    rem = allocate_trench_slots(front, used, rem, 'front_line', rem, out)
    local rear = collect_sorted_firing_trenches(own_trenches, cx, cy, false)
    allocate_trench_slots(rear, used, rem, 'support', rem, out)
    return out
end

-- Role-ordered direct pre-battle trench slot assignment (Wave 1 / flag guards / supports).
function M.plan_deployment_slots(role, own_trenches, opts)
    opts = type(opts) == 'table' and opts or {}
    local max_cos = math.max(0, math.floor(tonumber(opts.max_companies) or 0))
    if max_cos <= 0 or #(own_trenches or {}) == 0 then
        return {}
    end
    if role == 'attack' then
        return plan_attack_deployment_slots(own_trenches, opts, max_cos)
    end
    return plan_defence_deployment_slots(own_trenches, opts, max_cos)
end

local function is_better_entrance(d, eid, best_d, best)
    if d < best_d then
        return true
    end
    return best ~= nil and math.abs(d - best_d) < 1e-3 and (eid or 0) < (best.id or 0)
end

-- Dynamic owner-side REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT selection (actual map count).
function M.pick_reinforce_entrance(entrances, target_xy, fallback_xy)
    local ref = target_xy or fallback_xy or { x = 0, y = 0 }
    local rx, ry = ref.x or 0, ref.y or 0
    local best, best_d = nil, 1e18
    for i = 1, #(entrances or {}) do
        local e = entrances[i]
        if e and e.x ~= nil and e.y ~= nil then
            local d = dist(e.x, e.y, rx, ry)
            if is_better_entrance(d, e.id, best_d, best) then
                best_d, best = d, e
            end
        end
    end
    if best then
        return { id = best.id, x = best.x, y = best.y, from_magnet = true }
    end
    local fb = fallback_xy or ref
    return { id = nil, x = fb.x or 0, y = fb.y or 0, from_magnet = false }
end

return M
