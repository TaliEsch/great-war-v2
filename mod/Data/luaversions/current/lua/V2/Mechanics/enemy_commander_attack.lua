-- Pure deterministic Stage 2 Enemy Commander attack planner and stock passiveness bug fixes.
-- Fair fog-of-war play: reads ONLY StartsPreviouslyRevealed enemy works in fog (never hidden
-- troops or Turret_* guns), scouts revealed works on the planned axis, times suppression to
-- infantry arrival in range, selects the cheapest sufficient artillery from stock XML specs,
-- and launches coordinated multi-company waves across Early/Mid/Late war eras.
---@class V2AttackState: V2RuleState
---@field phase? 'IDLE'|'RECON_AXIS'|'PREP_FIRE'|'LAUNCH_WAVE'|'CLOSING'|'ASSAULT'|'FOLLOW_THROUGH'|'HOLD_REBUILD'
---@field axis_id? integer
---@field axis_x? number
---@field axis_y? number
---@field axis_kind? string
---@field phase_ticks? integer
---@field prep_attempts? integer
---@field recon_done? boolean
---@field wave_launched? boolean
---@field wave_arrived? boolean
---@field wave_cap? integer
---@field empty_axis_ticks? integer
---@field handed_on? boolean
---@field empty_handover? boolean
---@field handed_from_kind? string
---@field handed_to_kind? string
---@field axis_losses? number
---@field stalled_waves? integer
---@field hold_ticks? integer
---@field called_off? boolean
---@field call_off_reason? string
---@field call_off_losses? number
---@field call_off_threshold? number
---@field last_order? string
---@field last_support? string
---@field last_target_id? integer
---@field last_target_x? number
---@field last_target_y? number
---@field rebalance_action? string
---@field hq_push_active? boolean
---@field initial_enemy_cps? integer
---@field failed_axis_id? integer
---@field flank_pin_axis_id? integer
---@field flank_pin_target_id? integer
---@field flank_pin_target_x? number
---@field flank_pin_target_y? number
---@field flank_pin_support? string

---@class V2AttackEvent: V2Event
---@field payload? table

local M = {
    id = 'enemy_commander_attack',
    version = 1,
    events = { ai_attack_tick = true },
}

local STATE_KEYS = {
    phase = 'string',
    axis_id = 'number',
    axis_x = 'number',
    axis_y = 'number',
    axis_kind = 'string',
    phase_ticks = 'number',
    prep_attempts = 'number',
    recon_done = 'boolean',
    wave_launched = 'boolean',
    wave_arrived = 'boolean',
    wave_cap = 'number',
    empty_axis_ticks = 'number',
    handed_on = 'boolean',
    empty_handover = 'boolean',
    handed_from_kind = 'string',
    handed_to_kind = 'string',
    axis_losses = 'number',
    stalled_waves = 'number',
    hold_ticks = 'number',
    called_off = 'boolean',
    call_off_reason = 'string',
    call_off_losses = 'number',
    call_off_threshold = 'number',
    last_order = 'string',
    last_support = 'string',
    last_target_id = 'number',
    last_target_x = 'number',
    last_target_y = 'number',
    rebalance_action = 'string',
    hq_push_active = 'boolean',
    initial_enemy_cps = 'number',
    failed_axis_id = 'number',
    flank_pin_axis_id = 'number',
    flank_pin_target_id = 'number',
    flank_pin_target_x = 'number',
    flank_pin_target_y = 'number',
    flank_pin_support = 'string',
}

local function dist(ax, ay, bx, by)
    local dx = ax - bx
    local dy = ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function contains(haystack, needle)
    return string.find(haystack, needle, 1, true) ~= nil
end

local NON_COMBAT_NEEDLES = {
    'ARTY',
    'ARTILLERY',
    'INVENTORY',
    'ABILITY',
    'SPAWNER',
    'SUPERWEAPON',
    'SPELL',
    'HARDPOINT',
    'PROJECTILE',
    'DECAL',
    'PAWN',
    'DESTROYABLE',
    'INVISIBLE',
    'INDICATOR',
    'EFFECT',
    'VOTER',
    'DUMMY',
}

local CLASSIFY_RULES = {
    { needle = 'TURRET_', kind = 'TURRET_GUN', revealed = false },
    { needle = 'COMPANY_', kind = 'COMPANY', revealed = false },
    { needle = 'CAPTURE_POINT', kind = 'CONTROL_POINT', revealed = true },
    { needle = 'CONTROL_POINT', kind = 'CONTROL_POINT', revealed = true },
    { needle = 'TRENCH_SPUR_MG', concrete = 'SPUR_MG_CONCRETE', kind = 'SPUR_MG', revealed = true },
    { needle = 'TRENCH_SPUR_MORTAR', concrete = 'SPUR_MORTAR_CONCRETE', kind = 'SPUR_MORTAR', revealed = true },
    { needle = 'TRENCH_SPUR_', kind = 'SPUR_SUPPORT', revealed = true },
    { needle = 'FIRING_TRENCH', kind = 'FIRING_TRENCH', revealed = true },
    { needle = 'TRENCH_FIRING', kind = 'FIRING_TRENCH', revealed = true },
    { needle = 'BARBWIRE', kind = 'WIRE', revealed = true },
    { needle = 'RAZORWIRE', kind = 'WIRE', revealed = true },
    { needle = 'RESERVE_BUNKER', kind = 'BUNKER', revealed = true },
    { needle = 'TRENCH_CONNECTOR', kind = 'CONNECTOR', revealed = true },
    { needle = 'FORT_', kind = 'FORT_TURRET', revealed = true },
    { needle = 'TRENCH_HQ', kind = 'HQ', revealed = true },
    { needle = 'HQ_TRENCH', kind = 'HQ', revealed = true },
    { needle = 'COMMAND_TRENCH', kind = 'HQ', revealed = true },
    { needle = 'HQ_0', kind = 'HQ', revealed = true },
}

---Classify a stock XML object name into its fog-visibility & tactical work class.
---StartsPreviouslyRevealed enemy works return `(kind, true)`; LOS-only troops & Turret_* return `(kind, false)`.
---Rejects non-combat inventory/ability/spawner/pawn objects (which sit at `(0, 0)` in stock).
---@param type_name string?
---@return string?, boolean
function M.classify_object(type_name)
    if type(type_name) ~= 'string' or type_name == '' then
        return nil, false
    end
    local u = string.upper(type_name)
    for i = 1, #NON_COMBAT_NEEDLES do
        if contains(u, NON_COMBAT_NEEDLES[i]) then
            return nil, false
        end
    end
    for i = 1, #CLASSIFY_RULES do
        local rule = CLASSIFY_RULES[i]
        if contains(u, rule.needle) then
            local kind = (rule.concrete and contains(u, 'CONCRETE')) and rule.concrete or rule.kind
            return kind, rule.revealed
        end
    end
    return nil, false
end

---True iff an enemy object is readable under Fog of War (either StartsPreviouslyRevealed work or currently visible).
---@param obj table
---@return boolean, string?
function M.is_fog_legal_target(obj)
    if type(obj) ~= 'table' or obj.destroyed == true or type(obj.x) ~= 'number' or type(obj.y) ~= 'number' then
        return false, nil
    end
    local kind, revealed = M.classify_object(obj.type_name)
    if kind == nil then
        return false, nil
    end
    if revealed then
        return true, kind
    end
    return obj.visible == true, kind
end

---Filter raw enemy objects down to fog-legal revealed works and LOS-spotted units only.
---@param raw_objects table[]?
---@return table[], table[]
function M.filter_fog_legal(raw_objects)
    local works = {}
    local spotted = {}
    if type(raw_objects) ~= 'table' then
        return works, spotted
    end
    for i = 1, #raw_objects do
        local obj = raw_objects[i]
        local legal, kind = M.is_fog_legal_target(obj)
        if legal and kind ~= nil then
            local entry = {
                id = obj.id,
                type_name = obj.type_name,
                kind = kind,
                x = obj.x,
                y = obj.y,
                visible = obj.visible == true,
                scouted = obj.scouted == true,
                suppressed = obj.suppressed == true,
                destroyed = obj.destroyed == true,
                in_cover = obj.in_cover == true or nil,
                approach_water_frac = tonumber(obj.approach_water_frac),
                approach_cover_frac = tonumber(obj.approach_cover_frac),
                is_concrete = kind == 'SPUR_MG_CONCRETE' or kind == 'SPUR_MORTAR_CONCRETE',
            }
            if kind == 'COMPANY' or kind == 'TURRET_GUN' then
                spotted[#spotted + 1] = entry
            elseif not entry.destroyed then
                works[#works + 1] = entry
            end
        end
    end
    return works, spotted
end

---Return true iff `kind` is an attack-axis anchor work (`CONTROL_POINT`, `FIRING_TRENCH`, `SPUR_MG*`, `HQ`).
---@param kind string?
---@return boolean
function M.is_anchor_work(kind)
    return kind == 'CONTROL_POINT'
        or kind == 'FIRING_TRENCH'
        or kind == 'SPUR_MG'
        or kind == 'SPUR_MG_CONCRETE'
        or kind == 'HQ'
end

local function spotted_defender_bonus(work, spotted, radius)
    if type(spotted) ~= 'table' or #spotted == 0 then
        return 0
    end
    local hits = 0
    for i = 1, #spotted do
        local s = spotted[i]
        if s.visible == true and s.destroyed ~= true and dist(work.x, work.y, s.x, s.y) <= radius then
            hits = hits + 1
            if hits >= 3 then
                break
            end
        end
    end
    return hits * 900.0
end

local function neighbor_work_bonus(kind, conc_mult)
    if kind == 'SPUR_MG' or kind == 'SPUR_MORTAR' then
        return 120.0
    end
    if kind == 'SPUR_MG_CONCRETE' or kind == 'SPUR_MORTAR_CONCRETE' then
        return -280.0 * conc_mult
    end
    if kind == 'FORT_TURRET' then
        return -320.0 * conc_mult
    end
    if kind == 'WIRE' then
        return -140.0
    end
    return kind == 'FIRING_TRENCH' and 80.0 or 0.0
end

local function approach_ground_bonus(work, cfg)
    local wf = tonumber(work.approach_water_frac) or 0
    local cf = tonumber(work.approach_cover_frac) or 0
    if wf <= 0 and cf <= 0 then
        return 0
    end
    local w_pen = (type(cfg) == 'table' and tonumber(cfg.water_axis_penalty)) or 900.0
    local c_bon = (type(cfg) == 'table' and tonumber(cfg.cover_axis_bonus)) or 250.0
    return cf * c_bon - wf * w_pen
end

local function axis_priority_score(work, works, hqx, hqy, radius, spotted, persona_mods, failed_axis_id, cfg)
    local pm = type(persona_mods) == 'table' and persona_mods or nil
    local cp_mult = (pm and tonumber(pm.axis_cp_mult)) or 1.0
    local conc_mult = (pm and tonumber(pm.axis_concrete_avoid_mult)) or 1.0
    local d = dist(work.x, work.y, hqx, hqy)
    local score = 10000.0 - d * 0.25 + approach_ground_bonus(work, cfg)
    if work.kind == 'CONTROL_POINT' then
        -- Prioritize uncaptured Control Points over peripheral trenches so breakthroughs chain CP1 -> CP2.
        score = score + 3500.0 * cp_mult
    elseif work.kind == 'FIRING_TRENCH' then
        score = score + 400.0
    end
    score = score + spotted_defender_bonus(work, spotted, radius)
    if failed_axis_id ~= nil and work.id == failed_axis_id then
        -- Strongly penalize a recently called-off axis so the next wave probes a different sector first.
        score = score - 2800.0
    end
    for j = 1, #works do
        local other = works[j]
        if dist(work.x, work.y, other.x, other.y) <= radius then
            score = score + neighbor_work_bonus(other.kind, conc_mult)
        end
    end
    return score
end

---Choose one coherent attack axis from fog-revealed enemy works (prefers Control Points,
---exposed firing trenches, dry approaches, cover staging pockets, and fog-legal spotted defender clusters).
---@param cfg V2AttackCommanderData
---@param works table[]
---@param hqx number
---@param hqy number
---@param spotted table[]?
---@param persona_mods table?
---@param failed_axis_id integer?
---@return table?
function M.plan_axis(cfg, works, hqx, hqy, spotted, persona_mods, failed_axis_id)
    local best = nil
    local best_score = -math.huge
    for i = 1, #works do
        local w = works[i]
        if M.is_anchor_work(w.kind) then
            local sc = axis_priority_score(
                w,
                works,
                hqx,
                hqy,
                cfg.axis_radius,
                spotted,
                persona_mods,
                failed_axis_id,
                cfg
            )
            if sc > best_score then
                best_score = sc
                best = w
            end
        end
    end
    if not best then
        return nil
    end
    return { id = best.id, x = best.x, y = best.y, kind = best.kind }
end

local function recon_priority(kind)
    if kind == 'SPUR_MG_CONCRETE' or kind == 'SPUR_MG' then
        return 1
    end
    if kind == 'SPUR_MORTAR_CONCRETE' or kind == 'SPUR_MORTAR' or kind == 'FORT_TURRET' then
        return 2
    end
    if kind == 'FIRING_TRENCH' then
        return 3
    end
    return 9
end

---Select revealed works on the planned axis to scout (NEVER targets hidden companies).
---@param cfg V2AttackCommanderData
---@param works table[]
---@param axis table
---@param era V2EraSpec
---@param assets table
---@return table?, string?
function M.select_recon_target(cfg, works, axis, era, assets)
    local best = nil
    local best_prio = 99
    local best_d = math.huge
    for i = 1, #works do
        local w = works[i]
        local prio = recon_priority(w.kind)
        local d = dist(w.x, w.y, axis.x, axis.y)
        if not w.scouted and prio < 9 and d <= cfg.axis_radius then
            if prio < best_prio or (prio == best_prio and d < best_d) then
                best, best_prio, best_d = w, prio, d
            end
        end
    end
    if not best then
        return nil, nil
    end
    local asset = 'scout_infantry'
    if era.has_aircraft and assets.recon_air_ready == true then
        asset = 'recon_aircraft'
    elseif assets.balloon_ready == true then
        asset = 'balloon'
    end
    return best, asset
end

local function prep_priority(kind, wire_breach_weight)
    if kind == 'SPUR_MG_CONCRETE' or kind == 'SPUR_MG' then
        return 1
    end
    if kind == 'SPUR_MORTAR_CONCRETE' or kind == 'SPUR_MORTAR' or kind == 'FORT_TURRET' then
        return 2
    end
    if kind == 'TURRET_GUN' or kind == 'COMPANY' then
        return 3
    end
    if kind == 'WIRE' and (wire_breach_weight or 1.0) >= 1.15 then
        return 3.5
    end
    if kind == 'FIRING_TRENCH' then
        return 4
    end
    if kind == 'WIRE' then
        return 5
    end
    return 9
end

---Pick the highest-priority fog-legal fire-support target on the planned axis (spurs first, then sector/wire).
---@param cfg V2AttackCommanderData
---@param works table[]
---@param spotted table[]
---@param axis table
---@param persona_mods table?
---@return table?
function M.select_prep_target(cfg, works, spotted, axis, persona_mods)
    local wire_w = type(persona_mods) == 'table' and tonumber(persona_mods.wire_breach_weight) or 1.0
    local best, best_prio, best_d = nil, 99, math.huge
    local lists = { works, spotted }
    for li = 1, 2 do
        local list = lists[li]
        for i = 1, #list do
            local item = list[i]
            local prio = prep_priority(item.kind, wire_w)
            local d = dist(item.x, item.y, axis.x, axis.y)
            -- HQ pushes need a wider prep envelope (4800u) to suppress rear defenses shielding the HQ.
            local rad = (axis.kind == 'HQ') and 4800.0 or cfg.axis_radius
            if not item.suppressed and not item.destroyed and prio < 9 and d <= rad then
                if prio < best_prio or (prio == best_prio and d < best_d) then
                    best, best_prio, best_d = item, prio, d
                end
            end
        end
    end
    return best
end

---Compute effective infantry advance speed and multiplier under painted water/mud and rain.
---Uses stock additive MaxSpeed modifier stacking (`1.0 - water_pen - rain_pen`, floored at
---`cfg.min_speed_mult`) and never double-counts `MuddyGroundSlow` on dry Rainy Season maps.
---Returns `(speed_u_per_s, mult)`.
---@param cfg V2AttackCommanderData
---@param ground table?
---@return number, number
function M.effective_infantry_speed(cfg, ground)
    local base = math.max(1.0, cfg.infantry_speed)
    if type(ground) ~= 'table' then
        return base, 1.0
    end
    local wf = tonumber(ground.water_frac) or 0
    if wf < 0 then
        wf = 0
    elseif wf > 1 then
        wf = 1
    end
    local in_water = ground.vanguard_in_water == true or (ground.wave_slowed == true and ground.rain ~= true)
    if in_water then
        wf = 1.0
    end
    local water_pen = wf * (1.0 - (cfg.water_speed_mult or 0.50))
    local rain_pen = ground.rain == true and (1.0 - (cfg.rain_speed_mult or 0.75)) or 0
    local min_m = cfg.min_speed_mult or 0.25
    local mult = math.max(min_m, 1.0 - water_pen - rain_pen)
    return base * mult, mult
end

---Scale the wave-stall tick limit inversely with ground/rain speed so wading waves are not
---falsely called off while crossing wide shallow water or rainy mud.
---@param cfg V2AttackCommanderData
---@param ground table?
---@return integer
function M.effective_stall_limit(cfg, ground)
    local base = cfg.wave_stall_ticks or 60
    local _, mult = M.effective_infantry_speed(cfg, ground)
    if mult >= 0.999 then
        return base
    end
    local max_scale = cfg.max_stall_scale or 2.0
    local scale = math.min(max_scale, 1.0 / math.max(0.25, mult))
    return math.floor(base * scale + 0.5)
end

---Check whether a suppression barrage will land in time for advancing infantry entering target range.
---Returns `(should_fire, eta_to_range_s, impact_lead_s)`.
---@param cfg V2AttackCommanderData
---@param wave_x number
---@param wave_y number
---@param target table
---@param support V2FireSupportSpec
---@param ground table?
---@return boolean, number, number
function M.check_barrage_timing(cfg, wave_x, wave_y, target, support, ground)
    local eng_range = cfg.work_ranges[target.kind] or 2400
    local d_target = dist(wave_x, wave_y, target.x, target.y)
    local d_to_range = math.max(0, d_target - eng_range)
    local speed = M.effective_infantry_speed(cfg, ground)
    local eta_to_range_s = d_to_range / speed
    -- Impact lands at t = delay_s; positive impact_lead_s means shells land right before infantry cross into range.
    local impact_lead_s = eta_to_range_s - support.delay_s
    -- Active-engagement fire: once troops are inside engagement range (d_target <= eng_range),
    -- any ready support option (heavy/smoke/siege/bomber) may fire immediately to relieve pinned troops.
    local in_window = d_target <= eng_range
        or (impact_lead_s <= cfg.timing_lead_window_s and impact_lead_s >= cfg.timing_min_before_range_s)
    return in_window, eta_to_range_s, impact_lead_s
end

local function target_needs_kill(target)
    return target.kind == 'SPUR_MG_CONCRETE'
        or target.kind == 'FORT_TURRET'
        or target.kind == 'WIRE'
        or target.must_destroy == true
end

local OPTION_GATES = {
    light_suppress = { asset = 'light_ready' },
    heavy_area = { asset = 'heavy_ready' },
    rolling = { asset = 'rolling_ready', era1 = 'has_rolling' },
    smoke = { asset = 'smoke_ready', era1 = 'has_smoke' },
    airburst = { asset = 'airburst_ready', era1 = 'has_airburst' },
    gas = { asset = 'gas_ready', era1 = 'has_gas' },
    siege = { asset = 'siege_ready', era1 = 'has_siege' },
    bomber_offense = { asset = 'bomber_ready', era1 = 'has_aircraft', era2 = 'has_bombers' },
}

local function option_available(opt, era, supply, assets)
    local gate = OPTION_GATES[opt.id]
    if not gate or supply < opt.cost or assets[gate.asset] ~= true then
        return false
    end
    if opt.id == 'smoke' and assets.smoke_active == true then
        return false
    end
    if gate.era1 and era[gate.era1] ~= true then
        return false
    end
    if gate.era2 and era[gate.era2] ~= true then
        return false
    end
    return true
end

local KILL_SCORERS = {
    smoke = function(target, _, assets)
        if assets.wave_advancing == true and assets.smoke_active ~= true then
            return 1.28
        end
        return target.kind == 'SPUR_MG_CONCRETE' and 0.92 or 0.40
    end,
    heavy_area = function()
        return 1.00
    end,
    siege = function(_, supply)
        return supply >= 600 and 0.90 or 0.35
    end,
    bomber_offense = function(_, supply, _, cfg)
        return supply >= cfg.heavy_plentiful_supply and 0.88 or 0.30
    end,
    airburst = function(_, supply, _, cfg)
        return supply >= cfg.heavy_plentiful_supply and 0.87 or 0.45
    end,
    light_suppress = function()
        return 0.45
    end,
}

local function score_kill_option(opt, target, supply, assets, cfg)
    local fn = KILL_SCORERS[opt.id]
    return fn and fn(target, supply, assets, cfg) or 0.30
end

local PIN_SCORERS = {
    light_suppress = function()
        return 1.00
    end,
    rolling = function(target, _, assets)
        if target.kind == 'FIRING_TRENCH' and assets.wave_advancing == true then
            return 1.04
        end
        return assets.wave_advancing == true and 0.92 or 0.65
    end,
    heavy_area = function(_, plentiful)
        return plentiful and 0.90 or 0.60
    end,
    smoke = function(target, _, assets)
        if assets.wave_advancing == true and assets.smoke_active ~= true then
            return 1.28
        end
        return (target.kind == 'SPUR_MG' or target.kind == 'FIRING_TRENCH') and 0.88 or 0.55
    end,
    airburst = function(_, plentiful)
        return plentiful and 0.72 or 0.30
    end,
    -- Never spend 300 Supply (50x light_suppress) merely to pin a trench.
    bomber_offense = function(_, plentiful)
        return plentiful and 0.45 or 0.15
    end,
    gas = function(target, plentiful)
        return (plentiful and target.kind == 'FIRING_TRENCH') and 0.86 or 0.30
    end,
}

local function score_pin_option(opt, target, supply, assets, cfg)
    local fn = PIN_SCORERS[opt.id]
    if not fn then
        return 0.20
    end
    return fn(target, supply >= cfg.heavy_plentiful_supply, assets)
end

local function apply_cover_fire_adjustment(opt_id, target, sc)
    -- Region_Cover_00 cuts HE/rifle/mortar damage by 25% on infantry but does NOT mitigate
    -- Damage_Artillery_Airburst, gas, or suppression (Company_Effect_Generators.xml:760).
    if target.in_cover ~= true or target.kind ~= 'COMPANY' or sc <= 0 then
        return sc
    end
    if opt_id == 'heavy_area' then
        return sc * 0.80
    end
    if opt_id == 'bomber_offense' then
        return sc * 0.85
    end
    if opt_id == 'light_suppress' then
        return sc + 0.12
    end
    if opt_id == 'gas' then
        return sc + 0.25
    end
    return sc
end

---Score every affordable, ready, era-legal fire-support option by job-done vs Supply cost.
---@param cfg V2AttackCommanderData
---@param target table
---@param era V2EraSpec
---@param supply number
---@param assets table
---@return table[], number
function M.score_fire_options(cfg, target, era, supply, assets)
    local scored = {}
    local best = -1
    if supply < cfg.min_arty_supply then
        return scored, best
    end
    local needs_kill = target_needs_kill(target)
    local order =
        { 'light_suppress', 'heavy_area', 'rolling', 'smoke', 'airburst', 'gas', 'siege', 'bomber_offense' }
    for i = 1, #order do
        local opt = cfg.fire_support[order[i]]
        if opt and option_available(opt, era, supply, assets) then
            local sc = needs_kill and score_kill_option(opt, target, supply, assets, cfg)
                or score_pin_option(opt, target, supply, assets, cfg)
            sc = apply_cover_fire_adjustment(opt.id, target, sc)
            if
                not needs_kill
                and opt.id == 'heavy_area'
                and supply < cfg.heavy_plentiful_supply
                and assets.light_ready ~= true
            then
                sc = 0
            end
            if sc > 0 then
                scored[#scored + 1] = { spec = opt, score = sc }
                if sc > best then
                    best = sc
                end
            end
        end
    end
    return scored, best
end

local function persona_rank(prefs, option_id)
    if type(prefs) ~= 'table' then
        return 999
    end
    for i = 1, #prefs do
        if prefs[i] == option_id then
            return i
        end
    end
    return 999
end

---Select the best affordable era-legal fire-support option, letting a persona pick its
---favourite ONLY within `cfg.persona_margin` (15%) of the top efficiency score.
---@param cfg V2AttackCommanderData
---@param target table
---@param era V2EraSpec
---@param supply number
---@param assets table
---@param persona_id string?
---@return V2FireSupportSpec?, number, number
function M.select_fire_support(cfg, target, era, supply, assets, persona_id)
    local scored, best = M.score_fire_options(cfg, target, era, supply, assets)
    if #scored == 0 or best <= 0 then
        return nil, 0, 0
    end
    local floor = best * (1.0 - (cfg.persona_margin or 0.15))
    local prefs = persona_id and cfg.persona_fire_prefs and cfg.persona_fire_prefs[persona_id] or nil
    local chosen = scored[1]
    local chosen_rank = persona_rank(prefs, chosen.spec.id)
    for i = 1, #scored do
        local cand = scored[i]
        if cand.score >= floor - 1e-9 then
            local rank = persona_rank(prefs, cand.spec.id)
            if
                chosen.score < floor - 1e-9
                or (prefs and rank < chosen_rank)
                or ((not prefs or rank == chosen_rank) and cand.score > chosen.score)
            then
                chosen, chosen_rank = cand, rank
            end
        end
    end
    return chosen.spec, chosen.score, best
end

---Fix stock OffenseManager.lua:464 loop typo (`targets[1]` -> `targets[i]`) and reject 1-by-1 trickles.
---@param targets table[]?
---@param available_infantry integer
---@param min_wave integer
---@return number, boolean
function M.evaluate_coordinated_rush(targets, available_infantry, min_wave)
    if type(targets) ~= 'table' or #targets == 0 then
        return 0, false
    end
    local total = 0
    for i = 1, #targets do
        local v = type(targets[i]) == 'table' and tonumber(targets[i].value) or 0
        total = total + v
    end
    local can_coordinate = available_infantry >= math.max(1, min_wave)
    return total, can_coordinate
end

local function company_state(c)
    if type(c.State) == 'string' then
        return c.State
    end
    return type(c.behaviors) == 'table' and c.behaviors.State or nil
end

---Fix P77e OffenseUpdate/AllocateToTrenches race: keep newly spawned unallocated reserves out of CoordinateAttackers.
---@param companies table[]?
---@param allocated_ids table<integer, boolean>?
---@return table[]
function M.filter_unallocated_spawns(companies, allocated_ids)
    local out = {}
    if type(companies) ~= 'table' then
        return out
    end
    local alloc = type(allocated_ids) == 'table' and allocated_ids or {}
    for i = 1, #companies do
        local c = companies[i]
        if type(c) == 'table' then
            local spawning = company_state(c) == 'STATE_SPAWN' and alloc[c.id] ~= true
            if not spawning then
                out[#out + 1] = c
            end
        end
    end
    return out
end

---Replace dead stock ADJUST_DEFENSE and enforce Threat-Based HQ Defence (0 static idle guards, cap 2 in HQ).
---@param cfg V2AttackCommanderData
---@param snap table
---@return table
function M.select_reactive_rebalance(cfg, snap)
    local hq_garr = snap.hq_garrison or 0
    local hq_threat = snap.hq_threatened == true
    if not hq_threat and hq_garr > 0 and snap.front_screens_approaches == true then
        return { action = 'RELEASE_HQ_GUARD', count = hq_garr, target_sector = snap.threatened_sector }
    end
    if hq_threat then
        if snap.can_intercept_forward == true and snap.intercept_sector ~= nil then
            return { action = 'INTERCEPT_FORWARD', count = 1, target_sector = snap.intercept_sector }
        end
        local slots = math.max(0, cfg.hq_max_garrison - hq_garr)
        if slots > 0 then
            return {
                action = 'SCRAMBLE_HQ',
                count = math.min(slots, snap.available_reserves or 0),
                target_sector = 'HQ',
            }
        end
        return { action = 'HOLD_HQ_CAP', count = 0, target_sector = 'HQ' }
    end
    if snap.threatened_sector ~= nil and (snap.available_reserves or 0) > 0 then
        return { action = 'REINFORCE_SECTOR', count = 1, target_sector = snap.threatened_sector }
    end
    return { action = 'HOLD', count = 0, target_sector = nil }
end

---Validate stored Stage 2 attack state for V2/Core and V2/Store.
---@param state V2AttackState
---@param cfg V2AttackCommanderData
---@param round integer
---@param util V2Util
---@return boolean
function M.valid(state, cfg, round, util)
    if type(state) ~= 'table' or type(cfg) ~= 'table' or round ~= 0 then
        return false
    end
    for k, v in pairs(state) do
        local expect = STATE_KEYS[k]
        if expect == nil or type(v) ~= expect then
            return false
        end
    end
    if state.phase_ticks ~= nil and not util.integer(state.phase_ticks, 0, 1000000) then
        return false
    end
    if state.empty_axis_ticks ~= nil and not util.integer(state.empty_axis_ticks, 0, 1000000) then
        return false
    end
    if
        state.call_off_reason ~= nil
        and state.call_off_reason ~= 'loss'
        and state.call_off_reason ~= 'stall'
        and state.call_off_reason ~= 'collapse'
    then
        return false
    end
    return true
end

local function resolve_era(cfg, era_id)
    if type(era_id) == 'string' and cfg.eras[era_id] ~= nil then
        return cfg.eras[era_id]
    end
    return cfg.eras.mid
end

local function assign_target(next_state, phase, order, support, target)
    next_state.phase = phase
    next_state.last_order = order
    next_state.last_support = support
    next_state.last_target_id = target.id
    next_state.last_target_x = target.x
    next_state.last_target_y = target.y
end

local function try_recon_step(cfg, next_state, works, axis, era, assets)
    if next_state.recon_done then
        return false
    end
    local recon_tgt, recon_asset = M.select_recon_target(cfg, works, axis, era, assets)
    if recon_tgt and next_state.phase_ticks <= cfg.max_recon_ticks then
        assign_target(next_state, 'RECON_AXIS', 'RECON', recon_asset, recon_tgt)
        return true
    end
    next_state.recon_done = true
    next_state.phase_ticks = 0
    return false
end

local function select_wave_kind(era, payload)
    if era.has_stormtroopers and (payload.ready_stormtroopers or 0) > 0 then
        return 'stormtrooper_assault'
    end
    if era.has_tanks and (payload.ready_tanks or 0) > 0 then
        return 'combined_arms'
    end
    return 'infantry_wave'
end

local function try_wave_launch(cfg, next_state, payload, works, axis, era)
    local _, can_coord = M.evaluate_coordinated_rush(works, payload.ready_infantry or 0, cfg.min_wave_size)
    if next_state.wave_launched or not can_coord then
        return false
    end
    next_state.wave_launched = true
    next_state.wave_arrived = false
    local total_mobile = (payload.ready_infantry or 0) + (payload.ready_tanks or 0)
    local reserve = (next_state.hq_push_active == true) and 2 or (cfg.wave_reserve_floor or 4)
    local scaled = math.max(cfg.min_wave_size or 3, total_mobile - reserve)
    next_state.wave_cap = math.min(total_mobile, cfg.max_wave_size or 12, scaled)
    assign_target(next_state, 'LAUNCH_WAVE', 'ADVANCE_WAVE', select_wave_kind(era, payload), axis)
    return true
end

local function try_prep_fire_step(cfg, next_state, payload, works, spotted, axis, era, assets)
    if (next_state.prep_attempts or 0) >= (cfg.max_prep_ticks or 4) then
        return false
    end
    local prep_tgt = M.select_prep_target(cfg, works, spotted, axis, payload.persona_mods)
    if not prep_tgt then
        return false
    end
    local support = M.select_fire_support(cfg, prep_tgt, era, payload.supply or 0, assets, payload.persona_id)
    if not support then
        return false
    end
    local wx = payload.wave_x or payload.hq_x or 0
    local wy = payload.wave_y or payload.hq_y or 0
    if M.check_barrage_timing(cfg, wx, wy, prep_tgt, support, payload.ground) then
        next_state.prep_attempts = (next_state.prep_attempts or 0) + 1
        assign_target(next_state, 'PREP_FIRE', 'FIRE_SUPPORT', support.id, prep_tgt)
        return true
    end
    -- Infantry still outside firing range: start closing so timed suppression lands right on range entry.
    return try_wave_launch(cfg, next_state, payload, works, axis, era)
end

local function find_active_axis(state, works, spotted)
    if state.axis_id == nil then
        return nil
    end
    for i = 1, #works do
        local w = works[i]
        if w.id == state.axis_id and w.destroyed ~= true then
            return { id = w.id, x = w.x, y = w.y, kind = w.kind or state.axis_kind }
        end
    end
    for i = 1, #spotted do
        local s = spotted[i]
        if s.id == state.axis_id and s.visible == true and s.destroyed ~= true then
            return { id = s.id, x = s.x, y = s.y, kind = s.kind or state.axis_kind }
        end
    end
    return nil
end

local function nearest_matching(list, rx, ry, excluded, match_fn)
    local best, best_d = nil, math.huge
    for i = 1, #list do
        local item = list[i]
        if item.destroyed ~= true and not excluded[item.id] and match_fn(item) then
            local d = dist(item.x, item.y, rx, ry)
            if d < best_d then
                best, best_d = item, d
            end
        end
    end
    return best and { id = best.id, x = best.x, y = best.y, kind = best.kind } or nil
end

local function count_enemy_cps(works)
    local n, hq = 0, nil
    for i = 1, #works do
        local w = works[i]
        if w.destroyed ~= true then
            if w.kind == 'CONTROL_POINT' then
                n = n + 1
            elseif w.kind == 'HQ' and hq == nil then
                hq = { id = w.id, x = w.x, y = w.y, kind = 'HQ' }
            end
        end
    end
    return n, hq
end

local function count_hq_blockers(spotted, payload, hq)
    if type(spotted) ~= 'table' then
        return 0
    end
    local wx = payload.wave_x or payload.hq_x or 0
    local wy = payload.wave_y or payload.hq_y or 0
    local mx, my = (wx + hq.x) * 0.5, (wy + hq.y) * 0.5
    local half = dist(wx, wy, hq.x, hq.y) * 0.5 + 1000.0
    local blockers = 0
    for i = 1, #spotted do
        local s = spotted[i]
        if
            s.visible == true
            and s.destroyed ~= true
            and (dist(s.x, s.y, hq.x, hq.y) <= 3200.0 or dist(s.x, s.y, mx, my) <= half)
        then
            blockers = blockers + 1
        end
    end
    return blockers
end

local function can_start_hq_push(cur_cps, init_cps, mob, payload, losses)
    local captured = math.max(0, (init_cps or cur_cps) - cur_cps)
    local breakthrough = cur_cps == 0 or (captured >= 2 and cur_cps <= 1)
    if not breakthrough or losses >= 3.0 then
        return false
    end
    return mob >= 6 or (mob >= 5 and (payload.ready_tanks or 0) >= 1)
end

local function hq_push_odds_good(state, works, spotted, payload, init_cps)
    local cur_cps, hq = count_enemy_cps(works)
    local hq_threat = type(payload.hq_status) == 'table' and payload.hq_status.hq_threatened == true
    if not hq or hq_threat or state.failed_axis_id == hq.id then
        return nil
    end
    local mob = (payload.ready_infantry or 0) + (payload.ready_tanks or 0)
    local losses = state.axis_losses or 0
    if state.hq_push_active == true then
        return (mob >= 4 and losses < 5.0) and hq or nil
    end
    if not can_start_hq_push(cur_cps, init_cps, mob, payload, losses) then
        return nil
    end
    local blockers = count_hq_blockers(spotted, payload, hq)
    return (mob >= math.max(5, blockers * 2)) and hq or nil
end

---Select the farthest non-destroyed enemy Control Point at least `cfg.flank_pin_min_dist` away from
---the active attack axis for a cheap 6-Supply off-axis pinning barrage.
---@param cfg V2AttackCommanderData
---@param works table[]
---@param axis table?
---@return table?
function M.select_flank_pin_target(cfg, works, axis)
    if type(axis) ~= 'table' or type(axis.x) ~= 'number' or type(axis.y) ~= 'number' then
        return nil
    end
    local min_d = cfg.flank_pin_min_dist or 3500.0
    local best, best_d = nil, 0
    for i = 1, #(works or {}) do
        local w = works[i]
        if w.destroyed ~= true and w.kind == 'CONTROL_POINT' and w.id ~= axis.id then
            local d = dist(w.x, w.y, axis.x, axis.y)
            if d >= min_d and d > best_d then
                best, best_d = w, d
            end
        end
    end
    return best
end

local function is_enemy_cp(item)
    return item.kind == 'CONTROL_POINT'
end

local function is_visible_defender(item)
    return item.visible == true
end

local function is_enemy_hq(item)
    return item.kind == 'HQ'
end

local function filter_remaining_works(works, excluded)
    local out = {}
    for i = 1, #works do
        local w = works[i]
        if w.destroyed ~= true and not excluded[w.id] then
            out[#out + 1] = w
        end
    end
    return out
end

---Pick the next objective when handing on from an empty or captured axis:
---(1) nearest remaining enemy Control Point, (2) nearest spotted live defenders,
---(3) enemy HQ or best remaining un-cleared work (sweeping all works except current if exhausted).
---@param cfg V2AttackCommanderData
---@param works table[]
---@param spotted table[]
---@param rx number
---@param ry number
---@param excluded table<any, boolean>
---@return table?
function M.plan_next_axis(cfg, works, spotted, rx, ry, excluded)
    local excl = type(excluded) == 'table' and excluded or {}
    local cp = nearest_matching(works, rx, ry, excl, is_enemy_cp)
    if cp then
        return cp
    end
    local def = nearest_matching(spotted, rx, ry, excl, is_visible_defender)
    if def then
        return def
    end
    local hq = nearest_matching(works, rx, ry, excl, is_enemy_hq)
    if hq then
        return hq
    end
    local rem = filter_remaining_works(works, excl)
    if #rem > 0 then
        return M.plan_axis(cfg, rem, rx, ry, spotted)
    end
    return nil
end

local function axis_has_enemy_contact(cfg, axis, wx, wy, spotted, payload)
    if (payload.dmg_sig_hits or 0) > 0 or (tonumber(payload.attack_losses) or 0) > 0 then
        return true
    end
    local cr = cfg.contact_range or 650.0
    for i = 1, #spotted do
        local s = spotted[i]
        if s.visible == true and s.destroyed ~= true then
            if dist(s.x, s.y, axis.x, axis.y) <= cr or dist(s.x, s.y, wx, wy) <= cr then
                return true
            end
        end
    end
    return false
end

local function build_excluded_axes(payload, current_id)
    local excl = {}
    if type(payload.cleared_axis_ids) == 'table' then
        for k, v in pairs(payload.cleared_axis_ids) do
            if v == true then
                excl[k] = true
            end
        end
    end
    if current_id ~= nil then
        excl[current_id] = true
    end
    return excl
end

local function pick_handover_target(cfg, active, works, spotted, wx, wy, payload)
    local excl = build_excluded_axes(payload, active.id)
    local fresh = M.plan_next_axis(cfg, works, spotted, wx, wy, excl)
    if fresh == nil then
        -- All works were previously swept; retry excluding only the current axis so we never stall forever.
        fresh = M.plan_next_axis(cfg, works, spotted, wx, wy, { [active.id] = true })
    end
    return (fresh ~= nil and fresh.id ~= active.id) and fresh or nil
end

local function empty_axis_limit(cfg, kind)
    if kind == 'CONTROL_POINT' then
        return cfg.empty_cp_ticks or 15
    end
    return cfg.empty_axis_ticks or 3
end

local function try_empty_handover(cfg, state, active, works, spotted, payload)
    if state.wave_arrived ~= true or active == nil then
        return nil, 0
    end
    local wx = payload.wave_x or payload.hq_x or 0
    local wy = payload.wave_y or payload.hq_y or 0
    if dist(wx, wy, active.x, active.y) > (cfg.contact_range or 650.0) then
        return nil, 0
    end
    if axis_has_enemy_contact(cfg, active, wx, wy, spotted, payload) then
        return nil, 0
    end
    local next_empty = (state.empty_axis_ticks or 0) + 1
    if next_empty < empty_axis_limit(cfg, active.kind) then
        return nil, next_empty
    end
    local fresh = pick_handover_target(cfg, active, works, spotted, wx, wy, payload)
    return fresh, fresh ~= nil and 0 or next_empty
end

local function axis_result(
    axis,
    reset,
    captured,
    stalled,
    handed_on,
    empty_ticks,
    hq_switch,
    hq_abort,
    failed_override
)
    return {
        axis = axis,
        reset = reset,
        captured = captured,
        stalled = stalled,
        handed_on = handed_on,
        empty_ticks = empty_ticks,
        hq_switch = hq_switch == true,
        hq_abort = hq_abort == true,
        failed_override = failed_override,
    }
end

local function replan_stale_axis(cfg, state, works, spotted, payload, captured, stalled)
    local rx = payload.hq_x or 0
    local ry = payload.hq_y or 0
    local fresh = nil
    if captured then
        rx = payload.wave_x or rx
        ry = payload.wave_y or ry
        fresh = M.plan_next_axis(cfg, works, spotted, rx, ry, build_excluded_axes(payload, state.axis_id))
    end
    if fresh == nil then
        fresh = M.plan_axis(cfg, works, rx, ry, spotted, payload.persona_mods, state.failed_axis_id)
    end
    local handed = captured and fresh ~= nil and state.axis_id ~= nil and fresh.id ~= state.axis_id
    return axis_result(fresh, captured or stalled, captured, stalled, handed, 0)
end

local function resolve_axis(cfg, state, works, spotted, payload)
    local stall_limit = M.effective_stall_limit(cfg, payload.ground)
    local active = find_active_axis(state, works, spotted)
    local captured = state.axis_id ~= nil and active == nil
    local stalled = state.wave_launched == true and (state.phase_ticks or 0) >= stall_limit
    if not captured and not stalled and active ~= nil then
        local handover_axis, empty_ticks = try_empty_handover(cfg, state, active, works, spotted, payload)
        if handover_axis ~= nil then
            return axis_result(handover_axis, true, false, false, true, 0)
        end
        return axis_result(active, false, false, false, false, empty_ticks)
    end
    return replan_stale_axis(cfg, state, works, spotted, payload, captured, stalled)
end

local function is_hold_rebuilt(cfg, hold_ticks, payload)
    local min_t = cfg.rebuild_min_ticks or 20
    if hold_ticks < min_t then
        return false
    end
    local inf = payload.ready_infantry or 0
    local sup = payload.supply or 0
    local min_inf = cfg.rebuild_min_infantry or 5
    local min_sup = cfg.rebuild_min_supply or 150
    if inf >= min_inf and sup >= min_sup then
        return true
    end
    local max_t = cfg.rebuild_max_ticks or 60
    return hold_ticks >= max_t and inf >= (cfg.min_wave_size or 3)
end

local function make_hold_rebuild_state(
    cfg,
    hold_ticks,
    payload,
    reason,
    co_losses,
    co_threshold,
    failed_id,
    init_cps
)
    local next_state = {
        phase = 'HOLD_REBUILD',
        phase_ticks = hold_ticks,
        prep_attempts = 0,
        recon_done = false,
        wave_launched = false,
        wave_arrived = false,
        wave_cap = nil,
        axis_losses = 0,
        stalled_waves = 0,
        hold_ticks = hold_ticks,
        called_off = true,
        call_off_reason = reason or 'loss',
        call_off_losses = co_losses or 0,
        call_off_threshold = co_threshold or (cfg.call_off_loss_threshold or 5.0),
        last_order = 'CALL_OFF_HOLD',
        initial_enemy_cps = init_cps,
        failed_axis_id = failed_id,
    }
    if type(payload.hq_status) == 'table' then
        local reb = M.select_reactive_rebalance(cfg, payload.hq_status)
        next_state.rebalance_action = reb.action
    end
    return next_state
end

local function wave_collapsed_on_axis(cfg, next_state, payload, losses)
    local min_w = cfg.min_wave_size or 3
    local col_loss = cfg.call_off_collapse_losses or 2.0
    return next_state.wave_launched == true and (payload.ready_infantry or 0) < min_w and losses >= col_loss
end

local function scaled_loss_threshold(cfg, next_state, prev_wave_cap, persona_mods)
    local base_thr = cfg.call_off_loss_threshold or 5.0
    local cap = next_state.wave_cap or prev_wave_cap or 6
    local mult = type(persona_mods) == 'table' and tonumber(persona_mods.call_off_loss_mult) or 1.0
    if mult < 0.90 then
        mult = 0.90
    elseif mult > 1.15 then
        mult = 1.15
    end
    return math.max(base_thr, cap * 0.70) * mult
end

local function should_call_off(cfg, next_state, payload, captured, stalled, prev_wave_cap)
    if captured or (next_state.wave_launched ~= true and not stalled) then
        return nil, 0, 0
    end
    local losses = next_state.axis_losses or 0
    local max_stalls = cfg.call_off_max_stalls or 2
    if stalled and (next_state.stalled_waves or 0) >= max_stalls then
        return 'stall', losses, max_stalls
    end
    local scaled_thr = scaled_loss_threshold(cfg, next_state, prev_wave_cap, payload.persona_mods)
    local eff_thr = next_state.wave_arrived == true and (scaled_thr * 1.5) or scaled_thr
    if losses >= eff_thr then
        return 'loss', losses, eff_thr
    end
    if wave_collapsed_on_axis(cfg, next_state, payload, losses) then
        return 'collapse', losses, cfg.call_off_collapse_losses or 2.0
    end
    return nil, 0, 0
end

local function axis_reached_contact(cfg, wx, wy, axis)
    -- Require true objective contact so a cheap 1-company forward picket cannot lock wave_arrived.
    return dist(wx, wy, axis.x, axis.y) <= (cfg.contact_range or 650.0)
end

local function carry_prev_progress(next_state, state, res)
    if res.hq_switch == true then
        -- Breakthrough HQ switch: preserve already-launched momentum without faking a wave or empty handover.
        next_state.recon_done = true
        next_state.wave_launched = state.wave_launched == true
        next_state.wave_arrived = false
        next_state.wave_cap = state.wave_cap
        return
    end
    if res.handed_on == true and not res.captured then
        -- Empty-axis handover: keep the deployed wave advancing immediately to the new objective.
        next_state.recon_done = true
        next_state.wave_launched = true
        next_state.wave_arrived = false
        next_state.wave_cap = state.wave_cap
        return
    end
    if res.reset then
        return
    end
    next_state.prep_attempts = state.prep_attempts or 0
    next_state.recon_done = state.recon_done == true
    next_state.wave_launched = state.wave_launched == true
    next_state.wave_arrived = state.wave_arrived == true
    next_state.wave_cap = state.wave_cap
end

local function compute_axis_counters(state, res, payload)
    if res.captured or res.handed_on or res.hq_switch or res.hq_abort then
        return 0, 0
    end
    local prev_losses = state.axis_losses or 0
    local prev_stalls = state.stalled_waves or 0
    local delta_loss = math.max(0, tonumber(payload.attack_losses) or 0)
    return prev_losses + delta_loss, prev_stalls + (res.stalled and 1 or 0)
end

local function attach_axis_fields(next_state, state, res)
    local axis = res.axis
    if not axis then
        return
    end
    next_state.axis_id = axis.id
    next_state.axis_x = axis.x
    next_state.axis_y = axis.y
    next_state.axis_kind = axis.kind
    if res.handed_on == true then
        next_state.handed_from_kind = state.axis_kind or 'OTHER'
        next_state.handed_to_kind = axis.kind or 'OTHER'
    end
end

local function init_next_state(state, res, payload)
    local losses, stalls = compute_axis_counters(state, res, payload)
    local next_state = {
        phase = res.reset and 'IDLE' or (state.phase or 'IDLE'),
        phase_ticks = res.reset and 1 or ((state.phase_ticks or 0) + 1),
        prep_attempts = 0,
        recon_done = false,
        wave_launched = false,
        wave_arrived = false,
        wave_cap = nil,
        empty_axis_ticks = res.empty_ticks or 0,
        handed_on = res.handed_on == true,
        empty_handover = res.handed_on == true and not res.captured,
        axis_losses = losses,
        stalled_waves = stalls,
        hold_ticks = 0,
        called_off = false,
        last_order = 'HOLD',
        failed_axis_id = res.failed_override or ((not res.captured) and state.failed_axis_id or nil),
    }
    attach_axis_fields(next_state, state, res)
    carry_prev_progress(next_state, state, res)
    return next_state
end

local function apply_rebalance_status(cfg, next_state, payload)
    if type(payload.hq_status) == 'table' then
        local reb = M.select_reactive_rebalance(cfg, payload.hq_status)
        next_state.rebalance_action = reb.action
    end
end

local function step_launched_wave(cfg, next_state, payload, axis)
    if not next_state.wave_launched then
        next_state.phase = 'PREP_FIRE'
        next_state.last_order = 'WAIT_WAVE'
        return
    end
    local wx = payload.wave_x or payload.hq_x or 0
    local wy = payload.wave_y or payload.hq_y or 0
    if axis_reached_contact(cfg, wx, wy, axis) then
        next_state.wave_arrived = true
        next_state.phase = 'ASSAULT'
        next_state.last_order = 'WAVE_ARRIVED'
    else
        next_state.phase = 'CLOSING'
        next_state.last_order = 'CLOSING_WAVE'
    end
end

local function filter_non_hq_works(works)
    local out = {}
    for i = 1, #works do
        if works[i].kind ~= 'HQ' then
            out[#out + 1] = works[i]
        end
    end
    return out
end

local function plan_non_hq_fallback(cfg, state, works, spotted, payload)
    local non_hq = filter_non_hq_works(works)
    if #non_hq == 0 then
        return nil
    end
    return M.plan_axis(
        cfg,
        non_hq,
        payload.hq_x or 0,
        payload.hq_y or 0,
        spotted,
        payload.persona_mods,
        state.failed_axis_id
    )
end

local function resolve_attack_axis(cfg, state, works, spotted, payload, init_cps)
    local hq_opp = hq_push_odds_good(state, works, spotted, payload, init_cps)
    if hq_opp ~= nil and state.axis_id ~= hq_opp.id then
        return axis_result(hq_opp, true, false, false, false, 0, true), true
    end
    if hq_opp == nil and state.hq_push_active == true and state.axis_kind == 'HQ' then
        local fallback = plan_non_hq_fallback(cfg, state, works, spotted, payload)
        if fallback ~= nil then
            local failed_hq = (state.axis_losses or 0) >= 5.0 and state.axis_id or nil
            return axis_result(fallback, true, false, false, false, 0, false, true, failed_hq), false
        end
    end
    local res = resolve_axis(cfg, state, works, spotted, payload)
    if res.stalled == true and state.axis_kind == 'HQ' then
        res.failed_override = state.axis_id
        return res, false
    end
    local hq_active = hq_opp ~= nil and res.axis ~= nil and res.axis.kind == 'HQ'
    return res, hq_active
end

local function step_hold_rebuild(state, payload, cfg)
    local next_hold = (state.hold_ticks or 0) + 1
    if not is_hold_rebuilt(cfg, next_hold, payload) then
        return true,
            make_hold_rebuild_state(
                cfg,
                next_hold,
                payload,
                state.call_off_reason,
                state.call_off_losses,
                state.call_off_threshold,
                state.failed_axis_id,
                state.initial_enemy_cps
            )
    end
    return false, { failed_axis_id = state.failed_axis_id, initial_enemy_cps = state.initial_enemy_cps }
end

local function apply_hq_push_state(next_state, payload, cfg, init_cps, hq_push_now)
    next_state.initial_enemy_cps = init_cps
    next_state.hq_push_active = hq_push_now
    if hq_push_now and next_state.axis_kind == 'HQ' then
        local mob = (payload.ready_infantry or 0) + (payload.ready_tanks or 0)
        local scaled = math.max(cfg.min_wave_size or 3, mob - 2)
        next_state.wave_cap = math.min(mob, cfg.max_wave_size or 12, scaled)
    end
end

local function is_wave_motion_order(order)
    return order == 'ADVANCE_WAVE' or order == 'CLOSING_WAVE' or order == 'WAVE_ARRIVED'
end

local function apply_flank_pin_order(cfg, state, next_state, payload, works, axis, assets)
    if state.flank_pin_axis_id == axis.id then
        next_state.flank_pin_axis_id = axis.id
        return
    end
    if
        not is_wave_motion_order(next_state.last_order)
        or assets.light_ready ~= true
        or (payload.supply or 0) < (cfg.flank_pin_min_supply or 80)
    then
        return
    end
    local pin_cp = M.select_flank_pin_target(cfg, works, axis)
    if not pin_cp then
        return
    end
    next_state.flank_pin_axis_id = axis.id
    next_state.flank_pin_target_id = pin_cp.id
    next_state.flank_pin_target_x = pin_cp.x
    next_state.flank_pin_target_y = pin_cp.y
    next_state.flank_pin_support = 'light_suppress'
end

local function step_attack(state, payload, cfg)
    assert(type(payload) == 'table', 'missing attack snapshot')
    if state.phase == 'HOLD_REBUILD' then
        local staying, next_or_reset = step_hold_rebuild(state, payload, cfg)
        if staying then
            return next_or_reset, {}
        end
        state = next_or_reset
    end
    local era = resolve_era(cfg, payload.era)
    local works, spotted = M.filter_fog_legal(payload.enemy_objects)
    local init_cps = state.initial_enemy_cps or (count_enemy_cps(works))
    local res, hq_push_now = resolve_attack_axis(cfg, state, works, spotted, payload, init_cps)
    local axis = res.axis
    local next_state = init_next_state(state, res, payload)
    apply_hq_push_state(next_state, payload, cfg, init_cps, hq_push_now)
    apply_rebalance_status(cfg, next_state, payload)
    local co_reason, co_losses, co_thr =
        should_call_off(cfg, next_state, payload, res.captured or res.handed_on, res.stalled, state.wave_cap)
    if co_reason ~= nil then
        return make_hold_rebuild_state(
            cfg,
            1,
            payload,
            co_reason,
            co_losses,
            co_thr,
            next_state.axis_id,
            init_cps
        ),
            {}
    end
    if not axis then
        return next_state, {}
    end
    local assets = type(payload.assets) == 'table' and payload.assets or {}
    if
        try_recon_step(cfg, next_state, works, axis, era, assets)
        or try_prep_fire_step(cfg, next_state, payload, works, spotted, axis, era, assets)
        or try_wave_launch(cfg, next_state, payload, works, axis, era)
    then
        apply_flank_pin_order(cfg, state, next_state, payload, works, axis, assets)
        return next_state, {}
    end
    step_launched_wave(cfg, next_state, payload, axis)
    apply_flank_pin_order(cfg, state, next_state, payload, works, axis, assets)
    return next_state, {}
end

---Pure V2/Core reducer step for `ai_attack_tick` at round 0.
---@param state V2AttackState
---@param event V2AttackEvent
---@param cfg V2AttackCommanderData
---@return V2AttackState, table
function M.step(state, event, cfg)
    assert(event.round == 0, 'tactical attack commander requires round 0')
    return step_attack(state, event.payload, cfg)
end

return M
