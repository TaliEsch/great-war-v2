-- Pre-battle support planning for the unified Battle Commander: surplus-only pre-battle
-- bombardment, in-battle undermining disposition (deferred to `FireSupport` + `FireSafety`),
-- weather-gated balloon and AA spur purchases (with dedicated support reserve floor), and
-- split battery siting. Reuses `V2_BattleCmd_Core`. Pure `stds.v2` Lua.

local M = {
    id = 'prebattle_support',
    version = 2,
}

-- Plan pre-battle siege bombardment strictly from surplus Supply above the bombardment floor.
function M.plan_bombardment(ctx, cfg, core)
    local pcfg = cfg.prebattle
    local supply = tonumber(ctx.supply) or 0.0
    local siege_cnt = math.max(0, math.floor(tonumber(ctx.siege_count) or 0))
    local enemy_works = ctx.revealed_enemy_works or {}
    if ctx.is_offense ~= true then
        return { days = 0, cost = 0, reason = 'defense_no_prebattle_bombardment' }
    end
    if not core.has_tech(ctx.techs, pcfg.bombardment_tech) then
        return { days = 0, cost = 0, reason = 'missing_adv_artillery_tech' }
    end
    if siege_cnt <= 0 then
        return { days = 0, cost = 0, reason = 'no_siege_artillery_corps' }
    end
    if core.weather_locked(ctx.weather, cfg.weather_lockouts.artillery) then
        return { days = 0, cost = 0, reason = 'weather_storms_artillery_block' }
    end
    if #enemy_works < pcfg.bombardment_min_enemy_works then
        return { days = 0, cost = 0, reason = 'too_few_revealed_enemy_works' }
    end
    local reserve_floor = tonumber(ctx.bombardment_reserve_floor)
        or tonumber(ctx.reserve_floor)
        or pcfg.bombardment_reserve_floor
    local headroom = supply - reserve_floor
    if supply < pcfg.bombardment_min_supply or headroom < pcfg.bombardment_cost_per_day then
        return { days = 0, cost = 0, reason = 'preserve_reserve_floor' }
    end
    local max_afford = math.floor(headroom / pcfg.bombardment_cost_per_day)
    local days = math.min(pcfg.bombardment_max_days, siege_cnt * pcfg.bombardment_max_per_siege, max_afford)
    if days <= 0 then
        return { days = 0, cost = 0, reason = 'zero_affordable_days' }
    end
    return {
        days = days,
        cost = days * pcfg.bombardment_cost_per_day,
        reason = 'legal_prebattle_siege_bombardment',
    }
end

-- Pre-battle undermining is never queued blind before battle starts; in-battle undermining
-- executes via `FireSupport` + `FireSafety.plan_undermine` once enemy trenches are revealed.
function M.plan_undermine()
    return { place = false, cost = 0, reason = 'undermine_in_battle_only' }
end

local function site_clears_picked(cand, picked, min_sep, core)
    for j = 1, #picked do
        if core.dist(picked[j].x, picked[j].y, cand.x, cand.y) < min_sep then
            return false
        end
    end
    return true
end

local function sort_sites_by_x(candidate_sites)
    local sorted = {}
    for i = 1, #candidate_sites do
        sorted[i] = candidate_sites[i]
    end
    table.sort(sorted, function(a, b)
        if (a.x or 0.0) ~= (b.x or 0.0) then
            return (a.x or 0.0) < (b.x or 0.0)
        end
        return tostring(a.id or '') < tostring(b.id or '')
    end)
    return sorted
end

local function pick_separated_wings(sorted, n, min_sep, core)
    local picked, used = {}, {}
    local lo, hi, take_left = 1, #sorted, true
    while #picked < n and lo <= hi do
        local idx = take_left and lo or hi
        if not used[idx] and (#picked == 0 or site_clears_picked(sorted[idx], picked, min_sep, core)) then
            picked[#picked + 1] = sorted[idx]
            used[idx] = true
        end
        if take_left then
            lo = lo + 1
        else
            hi = hi - 1
        end
        take_left = not take_left
    end
    return picked, used
end

-- Split artillery battery positions left/right across the front so far-flank flags stay in range.
function M.select_split_battery_sites(candidate_sites, count, cfg, core)
    local n = tonumber(count) or 0
    if type(candidate_sites) ~= 'table' or #candidate_sites == 0 or n <= 0 then
        return {}
    end
    local sorted = sort_sites_by_x(candidate_sites)
    local min_sep = cfg.prebattle.battery_split_min_sep_u or 2400.0
    local picked, used = pick_separated_wings(sorted, n, min_sep, core)
    for i = 1, #sorted do
        if #picked >= n then
            break
        end
        if not used[i] then
            picked[#picked + 1] = sorted[i]
            used[i] = true
        end
    end
    return picked
end

local function plan_balloon_purchase(ctx, supply, support_floor, cfg, core)
    local pcfg = cfg.prebattle
    if ctx.has_balloon == true or ctx.balloon_allowed ~= true then
        return false, supply, 'already_owned_or_unavailable'
    end
    if core.weather_locked(ctx.weather, cfg.weather_lockouts.balloon) then
        return false, supply, 'weather_fog_blocks_balloon'
    end
    if supply >= math.max(pcfg.balloon_min_supply, pcfg.balloon_cost + support_floor) then
        return true, supply - pcfg.balloon_cost, 'buy_observation_balloon'
    end
    return false, supply, 'preserve_reserve_floor'
end

-- Unified pre-battle support plan with separate surplus bombardment vs balloon/AA reserve floors.
function M.plan_prebattle(ctx, cfg, core)
    local pcfg = cfg.prebattle
    local bcfg = cfg.balloon
    local supply = tonumber(ctx.supply) or 0.0
    local support_floor = tonumber(ctx.support_reserve_floor)
        or tonumber(ctx.reserve_floor)
        or pcfg.support_reserve_floor
    local bomb = M.plan_bombardment(ctx, cfg, core)
    supply = math.max(0.0, supply - bomb.cost)

    -- Undermining (`UNDERMINE_MOAB_00`) executes in-battle via `FireSupport` + `FireSafety.plan_undermine`
    -- once enemy front trenches are revealed under fair fog, never spending pre-battle Supply blindly.
    local mine = { place = false, cost = 0, reason = 'undermine_in_battle_only' }

    local buy_balloon, sup_after_bal, balloon_reason =
        plan_balloon_purchase(ctx, supply, support_floor, cfg, core)
    supply = sup_after_bal

    local buy_aa, aa_reason = false, 'not_needed'
    local want_aa = ctx.expect_enemy_air == true or ctx.has_balloon == true or buy_balloon
    if core.has_tech(ctx.techs, bcfg.aa_spur_tech) and want_aa then
        if supply >= (bcfg.aa_spur_cost + support_floor) then
            buy_aa = true
            supply = supply - bcfg.aa_spur_cost
            aa_reason = 'screen_balloon_and_front_with_aa'
        else
            aa_reason = 'preserve_reserve_floor'
        end
    end

    local battery_sites =
        M.select_split_battery_sites(ctx.battery_sites, ctx.batteries_to_place or 0, cfg, core)
    return {
        bombardment = bomb,
        undermine = mine,
        buy_balloon = buy_balloon,
        balloon_reason = balloon_reason,
        buy_aa_spur = buy_aa,
        aa_reason = aa_reason,
        battery_sites = battery_sites,
        remaining_supply = supply,
    }
end

return M
