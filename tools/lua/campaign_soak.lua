-- Short deterministic offline campaign soak driver for Great War V2.
-- Pure Lua 5.1 (no extra runtime dependencies, no game XMLs or private paths).
-- Invoked via `lua5.1 tools/lua/front.lua --soak`: runs under 2 minutes with fixed seeds
-- covering all 261 registered campaign battlefields (all 248 custom maps + 13 stock openings),
-- KV/rule bridge limits, multi-turn Endless campaigns past 1918, reloads, old saves,
-- dense >192 merges, and Yo-Yo recaptures.

local KV_MAX_ENTRIES = 320
local KV_MAX_VAL_BYTES = 16384
local MAX_RECREATE_RULES = 512
local NORTH_ANGLE = 90.022003173828125
local SOUTH_ANGLE = 269.97802734375

local function make_rng(seed)
    local s = seed % 2147483647
    if s <= 0 then
        s = 1
    end
    return {
        next_int = function(lo, hi)
            s = (s * 48271) % 2147483647
            return lo + (s % (hi - lo + 1))
        end,
        chance = function(num, den)
            s = (s * 48271) % 2147483647
            return (s % den) < num
        end,
    }
end

local function date_for_round(round_num)
    local total = 1914 * 12 + 11 + (round_num - 1)
    return math.floor(total / 12), (total % 12) + 1
end

local function make_env(req, logs, scar_date)
    local cfg = req('V2.Util').copy(req('V2.Config'))
    cfg.enabled = true
    local depth_data = req('V2.Mechanics.depthData')
    req('V2.Mechanics.V2_CampaignFields')(depth_data)
    return {
        rt = {
            config = cfg,
            core = req('V2.Core'),
            store = req('V2.Store'),
            util = req('V2.Util'),
            log = req('V2.Log'),
        },
        log = function(msg)
            if #logs < 2000 then
                logs[#logs + 1] = tostring(msg)
            end
            return true
        end,
        depth = req('V2.Mechanics.depth'),
        depthData = depth_data,
        carry = req('V2.Mechanics.carry'),
        carryData = req('V2.Mechanics.carryData'),
        frontier = req('V2.Frontier'),
        recover = req('V2.Recover'),
        push = req('V2.Push'),
        ground = req('V2.V2_Front_GroundBook'),
        settlement = req('V2.Settlement'),
        standing = req('V2.V2_Front_Standing'),
        held_ground = req('V2.Mechanics.held_ground'),
        held_groundData = req('V2.Mechanics.held_groundData'),
        held_ground_rt = req('V2.V2_HeldGround'),
        scars = req('V2.Mechanics.scars'),
        scarsData = req('V2.Mechanics.scarsData'),
        scars_rt = req('V2.V2_Scars'),
        scar_date = scar_date,
    }
end

local function make_bridge(vm_id, region_reader)
    local kv, rules, rule_set = {}, {}, {}
    local kv_count, peak_kv, peak_rules, rejected_kv, rejected_rules = 0, 0, 0, 0, 0
    local returned = false

    local api = {}
    function api.Log()
        return true, nil
    end
    function api.Get_Info()
        return { vm_id = vm_id }, nil
    end
    function api.Is_Tactical_Return()
        return returned, nil
    end
    function api.Consume_Tactical_Return()
        local was = returned
        returned = false
        return was, nil
    end
    function api.KV_Get(key)
        if type(key) ~= 'string' or #key == 0 or #key > 64 then
            return nil, 'ERR_KV_REJECTED'
        end
        return kv[key], nil
    end
    function api.KV_Set(key, val)
        if type(key) ~= 'string' or #key == 0 or #key > 64 then
            rejected_kv = rejected_kv + 1
            return nil, 'ERR_KV_REJECTED'
        end
        if type(val) ~= 'string' or #val > KV_MAX_VAL_BYTES then
            rejected_kv = rejected_kv + 1
            return nil, 'ERR_ARG_VALUE'
        end
        if kv[key] == nil then
            if kv_count >= KV_MAX_ENTRIES then
                rejected_kv = rejected_kv + 1
                return nil, 'ERR_KV_REJECTED'
            end
            kv_count = kv_count + 1
            if kv_count > peak_kv then
                peak_kv = kv_count
            end
        end
        kv[key] = val
        return true, nil
    end
    function api.KV_Del(key)
        if type(key) ~= 'string' or #key == 0 or #key > 64 then
            return nil, 'ERR_KV_REJECTED'
        end
        local existed = kv[key] ~= nil
        if existed then
            kv[key] = nil
            kv_count = kv_count - 1
        end
        return existed, nil
    end
    function api.clear()
        rules, rule_set = {}, {}
        return true, nil
    end
    function api.rule(region, depth, side, leaf)
        if side ~= 'ALLIED' and side ~= 'GERMAN' then
            rejected_rules = rejected_rules + 1
            return nil, 'ERR_ARG_VALUE'
        end
        local k = tostring(region) .. ':' .. tostring(depth) .. ':' .. side .. ':' .. tostring(leaf or '*')
        if rule_set[k] then
            rejected_rules = rejected_rules + 1
            return nil, 'ERR_DUPLICATE'
        end
        if #rules >= MAX_RECREATE_RULES then
            rejected_rules = rejected_rules + 1
            return nil, 'ERR_RULES_FULL'
        end
        rule_set[k] = true
        rules[#rules + 1] = { region = region, depth = depth, side = side, leaf = leaf }
        if #rules > peak_rules then
            peak_rules = #rules
        end
        return true, nil
    end
    if region_reader then
        api.region_state = region_reader
    end

    return {
        api = api,
        kv = kv,
        set_returned = function(flag)
            returned = flag == true
        end,
        clear_kv = function()
            for k in pairs(kv) do
                kv[k] = nil
            end
            kv_count = 0
        end,
        stats = function()
            return {
                kv = kv_count,
                peak_kv = peak_kv,
                rules = #rules,
                peak_rules = peak_rules,
                rejected_kv = rejected_kv,
                rejected_rules = rejected_rules,
            }
        end,
    }
end

-- Replay control verifying stand-ins match real build-17044257 C++ KV/rule limits
-- and non-caching require behaviour before running soak workloads.
local function verify_standin_controls(check, make_req)
    local req = make_req()
    local c1, c2 = req('V2.Config'), req('V2.Config')
    check(c1 ~= c2, 'non-caching require must return distinct module tables')

    local box = make_bridge(10)
    for i = 1, KV_MAX_ENTRIES do
        local ok, err = box.api.KV_Set('k' .. tostring(i), 'v')
        check(ok == true and err == nil, '320th KV entry must succeed')
    end
    local over_ok, over_err = box.api.KV_Set('k321', 'v')
    check(over_ok == nil and over_err == 'ERR_KV_REJECTED', '321st KV entry must reject')
    box.api.KV_Del('k1')
    local max_ok = box.api.KV_Set('big', string.rep('x', KV_MAX_VAL_BYTES))
    check(max_ok == true, '16384-byte KV value must succeed')
    local big_ok, big_err = box.api.KV_Set('big', string.rep('x', KV_MAX_VAL_BYTES + 1))
    check(big_ok == nil and big_err == 'ERR_ARG_VALUE', '16385-byte KV value must reject')

    for i = 1, MAX_RECREATE_RULES do
        local ok = box.api.rule((i % 90) + 1, ((i % 4) + 1), 'ALLIED', 'L' .. tostring(i))
        check(ok == true, '512th recreate rule must succeed')
    end
    local r_ok, r_err = box.api.rule(1, 1, 'ALLIED', 'OVER')
    check(r_ok == nil and r_err == 'ERR_RULES_FULL', '513th recreate rule must reject')
end

local function make_field_report(carry, field, works_per_side)
    local rows = {
        carry.row(1, 'H', 'F1', '001', false, field.homeX, field.homeY, NORTH_ANGLE, 2000, 2000) .. '#',
        carry.row(2, 'H', 'F2', '001', false, field.awayX, field.awayY, NORTH_ANGLE, 2000, 2000) .. '#',
    }
    local f1_y = field.homeY > 0 and 1220 or -1980
    local f2_y = field.homeY > 0 and -1980 or 1220
    local function add_line(side, tag, y, ang)
        local placed = 0
        for col = -4, 4 do
            if placed >= works_per_side then
                break
            end
            local x = col * 1920 + 20
            local near_hq = (math.abs(x - field.homeX) < 100 and math.abs(y - field.homeY) < 100)
                or (math.abs(x - field.awayX) < 100 and math.abs(y - field.awayY) < 100)
            if not near_hq and math.abs(x) + 962 < field.clearX then
                local id = #rows + 1
                rows[id] = carry.row(id, tag, side, '001', false, x, y, ang, 800, 800) .. '#'
                placed = placed + 1
            end
        end
    end
    add_line('F1', 'B03', f1_y, NORTH_ANGLE)
    add_line('F2', 'B', f2_y, SOUTH_ANGLE)
    return {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    }
end

local function battle_field(env, rid, dep, age, prev)
    local m = assert(env.depth.field(env.depthData, rid, dep, age, prev))
    return env.carry.battle(env.carryData, m, age, prev, env.rt.util), m
end

local function sorted_region_ids(routes)
    local out = {}
    for rid in pairs(routes) do
        out[#out + 1] = rid
    end
    table.sort(out)
    return out
end

local function seed_atlas_latest(env, state, rid, dep, route, f)
    if state.hg_count < 60 then
        state.hg_book = env.held_ground.apply_snapshot(state.hg_book, {
            region = rid,
            depth = dep,
            instance = f.instance,
            previous = 1,
            holder = route.defender == 'Faction1_Strategic' and 'F1' or 'F2',
            hq_owners = env.held_groundData.hq_objects,
            cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        }, env.held_groundData, env.rt.util)
        state.hg_count = state.hg_count + 1
    end
    if state.scar_count < 48 then
        local g = assert(
            env.scars.new_grid(rid, dep, f.frame or 'wide', env.scarsData, { era = 1918, last_month = 40 }),
            'atlas scar grid'
        )
        g = env.scars.record_battle(g, {
            { x = 0, y = 0, weight = 4, in_wood = true },
            { x = 1600, y = 0, weight = 4, in_wood = false },
        }, {}, env.scarsData, { month = 40 })
        assert(
            env.scars.apply_closing_record(
                state.scar_book,
                rid,
                dep,
                g,
                'A:' .. rid .. ':' .. dep,
                env.scarsData
            ),
            'atlas scar apply'
        )
        state.scar_count = state.scar_count + 1
    end
end

local function seed_atlas_region(env, sess, state, rid)
    local route = env.depthData.routes[rid]
    local depths = {}
    for d in pairs(route.sites) do
        depths[#depths + 1] = d
    end
    table.sort(depths)
    for _, dep in ipairs(depths) do
        local f = battle_field(env, rid, dep, 18, 1)
        local rep = make_field_report(env.carry, f, 4)
        sess.record(f, { opening = rep, report = rep })
        state.total = state.total + 1
        local site = env.depthData.sites[route.sites[dep]]
        if not (site and (site.stock or site.early or site.late)) then
            state.custom = state.custom + 1
        end
        if dep == 1 and #depths >= 2 and #state.samples < 12 then
            state.samples[#state.samples + 1] = f
        end
        if dep == depths[#depths] then
            seed_atlas_latest(env, state, rid, dep, route, f)
        end
    end
end

local function make_atlas_reader(env)
    return function(rid)
        local rt = env.depthData.routes[rid]
        local max_d = 1
        for d in pairs(rt.sites) do
            if d > max_d then
                max_d = d
            end
        end
        return {
            region = rid,
            depth = max_d,
            max_stars = rt.maximum,
            cur_stars = math.max(1, rt.maximum - max_d + 1),
            holder = rt.defender,
        }
    end
end

-- Stage 1: Verify all 261 registered campaign battlefields (all 248 custom maps + 13 stock)
-- fit in Standing + HeldGround + Scars under the real 320-KV / 16 KiB / 512-rule bridge.
local function run_atlas_248_sweep(check, make_req)
    local req = make_req()
    local logs = {}
    local env = make_env(req, logs, { round = 40, year = 1918, month = 3 })
    local rids = sorted_region_ids(env.depthData.routes)
    local sess = env.ground.open(env)
    local state = {
        hg_book = nil,
        scar_book = env.scars.open_book(nil, env.scarsData),
        total = 0,
        custom = 0,
        hg_count = 0,
        scar_count = 0,
        samples = {},
    }
    for _, rid in ipairs(rids) do
        seed_atlas_region(env, sess, state, rid)
    end
    check(state.total >= 261 and state.custom >= 248, 'expected all 248+ custom / 261 total battlefields')
    local box = make_bridge(501, make_atlas_reader(env))
    local saved = {
        version = 3,
        ticket = 'DF_500_1',
        book = sess.save(),
        held_ground = state.hg_book,
        scars = env.scars.save_book(state.scar_book, env.scarsData),
    }
    local resumed, phase = env.standing.resume(env, box.api, saved, true)
    check(phase == 'load' and resumed.version == 3, '261-field standing.resume failed')
    env.standing.arm(env, box.api, resumed)
    local st = box.stats()
    check(box.kv['df.in'] == resumed.ticket and box.kv['df.g'] ~= nil, '261-field arm missing df.in/df.g')
    check(st.kv <= KV_MAX_ENTRIES - 16, '261-field arm must preserve >= 16 spare KV slots')
    check(st.rules > 0 and st.rules <= MAX_RECREATE_RULES, 'recreate rules out of bounds')
    check(st.rejected_kv == 0 and st.rejected_rules == 0, '261-field arm rejected bridge writes')
    for _, sf in ipairs(state.samples) do
        local plan, why = env.standing.plan(env, box.api, resumed.ticket, sf)
        check(
            plan ~= nil and plan.count > 0,
            'standing.plan failed on ' .. sf.region .. ':' .. sf.depth .. ': ' .. tostring(why)
        )
    end
    return {
        routes = #rids,
        fields = state.total,
        custom = state.custom,
        peak_kv = st.peak_kv,
        peak_rules = st.peak_rules,
    }
end

local function step_strategic_ai_reducers(check, req, state, round, year, month, seat_inst, rng)
    local Core = req('V2.Core')
    local Store = req('V2.Store')
    local Util = req('V2.Util')
    local StratRule = req('V2.Mechanics.enemy_commander_strategic')
    local StratData = req('V2.Mechanics.enemy_commander_strategicData')
    local PersonasRule = req('V2.Mechanics.general_personas')
    local PersonasData = req('V2.Mechanics.general_personasData')
    local CheatsRule = req('V2.Mechanics.ai_cheats')
    local CheatsData = req('V2.Mechanics.ai_cheatsData')
    local StarRecovery = req('V2.Mechanics.star_recovery')
    local noop = function() end
    local rt = {
        config = {
            schema = 3,
            log_prefix = 'soak ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 3,
            max_round = 1000,
        },
        core = Core,
        store = Store,
        util = Util,
        log = { result = noop, candidate = noop, ignored = noop, event = noop },
        modules = {
            { rule = StratRule, data = StratData },
            { rule = PersonasRule, data = PersonasData },
            { rule = CheatsRule, data = CheatsData },
        },
    }
    if state.ai_root == nil then
        state.ai_root = Store.start(rt, 0, nil, false)
        Core.dispatch(rt, state.ai_root, {
            kind = 'persona_select',
            round = 0,
            payload = {
                seed = 1916 + round * 7,
                turn_index = round,
                scope = 'adaptive_campaign',
                exclude_prev = false,
            },
        })
    else
        state.ai_root = Store.start(rt, 0, Util.copy(state.ai_root), true)
    end
    Core.dispatch(rt, state.ai_root, {
        kind = 'strat_cashflow',
        round = 0,
        payload = { gross = 600, gold = 3000 + rng.next_int(0, 2000), chunk = 1000, round = round },
    })
    Core.dispatch(rt, state.ai_root, {
        kind = 'strat_heat',
        round = 0,
        payload = { attacked = { 19, 32, 16, 20 } },
    })
    Core.dispatch(rt, state.ai_root, {
        kind = 'habit_observe',
        round = 0,
        payload = { habit = rng.chance(1, 2) and 'aggression' or 'defense' },
    })
    local rows = {
        { region_id = 19, cur_stars = 2, max_stars = 4, attacked = false, surrounded = false },
        { region_id = 32, cur_stars = 3, max_stars = 4, attacked = true, surrounded = false },
    }
    local wire = assert(StarRecovery.encode_snapshot(round, year, month, rows), 'star_recovery encode')
    local dec = assert(StarRecovery.decode_snapshot(wire), 'star_recovery decode')
    check(dec.round == round, 'star_recovery round mismatch')
    local disp = StarRecovery.compute_next_star(rows[1], year, month, round, seat_inst)
    check(disp.show == true, 'star_recovery must forecast non-surrounded region at year ' .. tostring(year))
end

local function stage_battle_return(env, box, ticket, field, carry_flag, reload_only, with_scar)
    local rep = make_field_report(env.carry, field, 5)
    if not reload_only then
        box.api.KV_Set('df.field', table.concat({ field.region, field.depth, field.age, field.previous }, ':'))
        local enc = assert(env.carry.encode(rep, ticket, field, env.rt.util))
        box.api.KV_Set('df.begin', enc)
        box.api.KV_Set('df.end', enc)
    end
    local flags = carry_flag and { CAPTURE_POINT_GERMAN_01_000 = 'F1' } or {}
    local hg_wire = env.held_ground.encode_packet(ticket, {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        previous = field.previous,
        holder = field.defender == 'Faction1_Strategic' and 'F1' or 'F2',
        hq_fell = false,
        flags = flags,
        reloaded = reload_only == true,
    }, env.held_groundData)
    box.api.KV_Set('df.hg.end', hg_wire)
    if with_scar and not reload_only then
        local g = assert(env.scars.new_grid(field.region, field.depth, field.frame or 'wide', env.scarsData, {
            era = 1918,
            last_month = 20,
        }))
        g = env.scars.record_battle(g, {
            { x = 0, y = 0, weight = 4, in_wood = true },
            { x = 0, y = 0, weight = 4, in_wood = true },
            { x = 0, y = 0, weight = 4, in_wood = true },
        }, {}, env.scarsData, { month = 20 })
        local sc_pkt = assert(env.scars.encode_grid(g, env.scarsData))
        local sc_wire = assert(env.scars_rt.encode_kv(ticket, sc_pkt, env.scarsData, 'delta'))
        box.api.KV_Set('df.sc.end', sc_wire)
    end
    box.set_returned(true)
end

local function init_campaign_regions(env, pool, start_year)
    local regions = {}
    for _, rid in ipairs(pool) do
        local rt = assert(env.depthData.routes[rid], 'missing soak route')
        regions[rid] = {
            region = rid,
            depth = 1,
            max_stars = rt.maximum,
            cur_stars = rt.maximum,
            holder = rt.defender,
            age = start_year == 1914 and 1 or 17,
            previous = 0,
            attacked = false,
        }
    end
    local function read_region(rid)
        local r = regions[rid]
        if r then
            return {
                region = r.region,
                depth = r.depth,
                max_stars = r.max_stars,
                cur_stars = r.cur_stars,
                holder = r.holder,
            }
        end
        local rt = env.depthData.routes[rid]
        return {
            region = rid,
            depth = 1,
            max_stars = rt and rt.maximum or 4,
            cur_stars = rt and rt.maximum or 4,
            holder = rt and rt.defender or 'Faction2_Strategic',
        }
    end
    return regions, read_region
end

local function step_campaign_battle(ctx, rid, step)
    local r = ctx.regions[rid]
    r.attacked = true
    if ctx.rng.chance(1, 4) then
        ctx.auto = ctx.auto + 1
        if r.cur_stars > 1 then
            r.cur_stars = r.cur_stars - 1
            r.depth = r.max_stars - r.cur_stars + 1
        else
            r.holder = r.holder == 'Faction1_Strategic' and 'Faction2_Strategic' or 'Faction1_Strategic'
            r.cur_stars = 1
            r.depth = r.max_stars
        end
        ctx.env.held_ground_rt.standing_reconcile(ctx.env, ctx.box.api, ctx.saved)
        return
    end
    ctx.manual = ctx.manual + 1
    local f = battle_field(ctx.env, rid, r.depth, r.age, r.previous)
    local reload_only = ctx.rng.chance(1, 5)
    local carry_flag = ctx.rng.chance(1, 2)
    stage_battle_return(ctx.env, ctx.box, ctx.saved.ticket, f, carry_flag, reload_only, step <= 12)
    if reload_only then
        ctx.reloads = ctx.reloads + 1
    end
    r.previous = r.previous + 1
    if not carry_flag and r.cur_stars > 1 and ctx.rng.chance(1, 2) then
        r.cur_stars = r.cur_stars - 1
        r.depth = r.max_stars - r.cur_stars + 1
    end
    ctx.vm_id = ctx.vm_id + 1
    local next_box = make_bridge(ctx.vm_id, ctx.read_region)
    for k, v in pairs(ctx.box.kv) do
        next_box.api.KV_Set(k, v)
    end
    next_box.set_returned(true)
    ctx.box = next_box
    ctx.env.scar_date = { round = ctx.round, year = ctx.year, month = ctx.month }
    ctx.saved = ctx.env.standing.resume(ctx.env, ctx.box.api, ctx.env.rt.util.copy(ctx.saved), true)
    ctx.env.standing.arm(ctx.env, ctx.box.api, ctx.saved)
end

local function advance_campaign_turn(check, ctx)
    ctx.round = ctx.round + 1
    ctx.year, ctx.month = date_for_round(ctx.round)
    for _, reg in pairs(ctx.regions) do
        reg.age = reg.age + 1
        if not reg.attacked and reg.cur_stars < reg.max_stars then
            reg.cur_stars = reg.cur_stars + 1
            reg.depth = reg.max_stars - reg.cur_stars + 1
        end
        reg.attacked = false
    end
    ctx.env.held_ground_rt.standing_reconcile(ctx.env, ctx.box.api, ctx.saved)
    ctx.env.scar_date = { round = ctx.round, year = ctx.year, month = ctx.month }
    ctx.env.scars_rt.standing_quiet(ctx.env, ctx.box.api, ctx.saved, false, false)
    if ctx.saved.held_ground and ctx.saved.held_ground.fields then
        for addr, rec in pairs(ctx.saved.held_ground.fields) do
            local live = ctx.regions[rec.region]
            if live then
                local live_side = live.holder == 'Faction1_Strategic' and 'F1' or 'F2'
                check(rec.depth == live.depth, 'stale HG depth on ' .. addr)
                check(rec.holder == live_side, 'stale HG holder on ' .. addr)
            end
        end
    end
end

-- Stage 2: Fixed-seed Endless campaigns crossing Dec 1918 into 1920+ with manual battles,
-- :R reload returns, auto-resolve + quiet recovery + standing_reconcile, cold reloads, and AI reducers.
local function run_endless_campaign(check, make_req, spec)
    local rng = make_rng(spec.seed)
    local req = make_req()
    local round = spec.start_year == 1914 and 1 or 18
    local year, month = date_for_round(round)
    local env = make_env(req, {}, { round = round, year = year, month = month })
    local pool = { 16, 19, 20, 32, 33, 40, 41, 61, 88, 91 }
    local regions, read_region = init_campaign_regions(env, pool, spec.start_year)
    local vm_id = 700 + spec.seed
    local box = make_bridge(vm_id, read_region)
    local saved = env.standing.resume(env, box.api, nil, false)
    env.standing.arm(env, box.api, saved)
    local ctx = {
        env = env,
        rng = rng,
        regions = regions,
        read_region = read_region,
        vm_id = vm_id,
        box = box,
        saved = saved,
        round = round,
        year = year,
        month = month,
        manual = 0,
        auto = 0,
        reloads = 0,
    }
    local ai_state, peak_kv = { ai_root = nil }, 0
    local seat_inst = 'CAMPAIGN_STRATEGIC_'
        .. (spec.seat == 'ALLIED' and 'ALLIES_' or 'CENTRAL_POWERS_')
        .. (spec.start_year == 1914 and '00' or '01')

    for step = 1, spec.turns do
        step_campaign_battle(ctx, pool[rng.next_int(1, #pool)], step)
        advance_campaign_turn(check, ctx)
        if step % 15 == 0 then
            ctx.vm_id = ctx.vm_id + 1
            ctx.box = make_bridge(ctx.vm_id, read_region)
            env.scar_date = { round = ctx.round, year = ctx.year, month = ctx.month }
            ctx.saved = env.standing.resume(env, ctx.box.api, env.rt.util.copy(ctx.saved), true)
            env.standing.arm(env, ctx.box.api, ctx.saved)
            step_strategic_ai_reducers(check, req, ai_state, ctx.round, ctx.year, ctx.month, seat_inst, rng)
        end
        local st = ctx.box.stats()
        check(st.rejected_kv == 0 and st.rejected_rules == 0, 'bridge write rejected in ' .. spec.name)
        if st.peak_kv > peak_kv then
            peak_kv = st.peak_kv
        end
    end

    local sc_year = ctx.saved.scars and ctx.saved.scars.date and ctx.saved.scars.date.year
    check(ctx.year >= 1920, spec.name .. ' must run past 1918 into 1920+')
    check(
        sc_year ~= nil and sc_year >= 1920,
        spec.name .. ': Scars date froze before 1920: ' .. tostring(sc_year)
    )
    return {
        name = spec.name,
        round = ctx.round,
        year = ctx.year,
        manual = ctx.manual,
        auto = ctx.auto,
        reloads = ctx.reloads,
        peak_kv = peak_kv,
    }
end

local function run_yoyo_check(check, env)
    local yoyo_sess = env.ground.open(env)
    local yoyo_battles, yoyo_plans = 0, 0
    for _, rid in ipairs({ 32, 19, 16, 20 }) do
        local rt = assert(env.depthData.routes[rid], 'missing yoyo route')
        for cycle = 1, 3 do
            for dep = 1, rt.maximum do
                local age = 17 + cycle * 4 + dep
                local prev = (cycle - 1) * rt.maximum + dep - 1
                local f = battle_field(env, rid, dep, age, prev)
                if cycle > 1 then
                    local plan, why = env.ground.plan(env, yoyo_sess, f)
                    check(
                        plan ~= nil and plan.report.count > 0,
                        'yoyo plan failed on ' .. rid .. ':' .. dep .. ': ' .. tostring(why)
                    )
                    yoyo_plans = yoyo_plans + 1
                end
                local rep = make_field_report(env.carry, f, 4)
                yoyo_sess.record(f, { opening = rep, report = rep })
                yoyo_battles = yoyo_battles + 1
            end
        end
    end
    check(yoyo_battles >= 48 and yoyo_plans >= 32, 'expected >= 48 Yo-Yo depth battles and >= 32 plans')
    return yoyo_battles
end

-- Stage 3: Targeted checks for legacy v1/v2 saves, dense >192 cross-depth merges, and Yo-Yo recaptures.
local function run_targeted_endurance_checks(check, make_req)
    local req = make_req()
    local logs = {}
    local env = make_env(req, logs, { round = 25, year = 1916, month = 12 })

    -- 1) Legacy v2 save + orphan tactical return recover cleanly without bricking the campaign.
    local old_box = make_bridge(901)
    old_box.set_returned(true)
    old_box.api.KV_Set('df.field', '32:1:17:0')
    local migrated = env.standing.resume(env, old_box.api, { version = 2, ticket = 'DF_1_1', older = {} }, true)
    check(
        migrated.version == 3 and not old_box.api.Is_Tactical_Return(),
        'legacy v2 orphan return must migrate cleanly'
    )
    env.standing.arm(env, old_box.api, migrated)
    check(old_box.kv['df.in'] == migrated.ticket, 'migrated campaign must arm df.in')

    -- 2) Dense >192 cross-depth strip merge trims cleanly without wiping either army.
    local f1 = battle_field(env, 32, 1, 17, 0)
    local f2 = battle_field(env, 32, 2, 18, 1)
    local t2 = battle_field(env, 32, 2, 19, 2)
    local function dense_report(field, f1_ys, f2_ys, cap)
        local rows = {
            env.carry.row(1, 'H', 'F1', '001', false, field.homeX, field.homeY, NORTH_ANGLE, 2000, 2000) .. '#',
            env.carry.row(2, 'H', 'F2', '001', false, field.awayX, field.awayY, NORTH_ANGLE, 2000, 2000) .. '#',
        }
        local function fill(ys, side, tag, ang)
            for _, y in ipairs(ys) do
                for x = -10540, 10580, 1920 do
                    local hq = (math.abs(x - field.homeX) < 100 and math.abs(y - field.homeY) < 100)
                        or (math.abs(x - field.awayX) < 100 and math.abs(y - field.awayY) < 100)
                    if #rows < cap and not hq and math.abs(x) + 962 < field.clearX then
                        rows[#rows + 1] = env.carry.row(#rows + 1, tag, side, '001', false, x, y, ang, 800, 800)
                            .. '#'
                    end
                end
            end
        end
        fill(f1_ys, 'F1', 'B03', NORTH_ANGLE)
        fill(f2_ys, 'F2', 'B', SOUTH_ANGLE)
        return {
            region = field.region,
            depth = field.depth,
            instance = field.instance,
            age = field.age,
            previous = field.previous,
            count = #rows,
            rows = rows,
        }
    end
    local r1 = dense_report(f1, { -9980 }, { 9220, 10820, 12420, 14020 }, 120)
    local r2 = dense_report(
        f2,
        { -6780, -5180, -3580, -1980, -380 },
        { 1220, 2820, 4420, 6020, 7620, 9220, 10820, 12420 },
        155
    )
    local sess = env.ground.open(env)
    sess.record(f2, { opening = r2, report = r2 })
    sess.record(f1, { opening = r1, report = r1 })
    local merged, why = env.ground.plan(env, sess, t2)
    check(merged ~= nil and merged.report.count == 192, 'dense >192 merge failed: ' .. tostring(why))

    -- 3) Yo-Yo multi-depth recapture across wide, custom, compact, and standard regions.
    return run_yoyo_check(check, env)
end

return function(check, make_req, clock)
    local t0 = clock()
    verify_standin_controls(check, make_req)
    local atlas = run_atlas_248_sweep(check, make_req)
    local specs = {
        { name = 'allied_1916_s101', seed = 101, seat = 'ALLIED', start_year = 1916, turns = 65 },
        { name = 'german_1916_s202', seed = 202, seat = 'GERMAN', start_year = 1916, turns = 65 },
        { name = 'allied_1914_s303', seed = 303, seat = 'ALLIED', start_year = 1914, turns = 75 },
        { name = 'german_1914_s404', seed = 404, seat = 'GERMAN', start_year = 1914, turns = 75 },
    }
    local runs = {}
    for _, spec in ipairs(specs) do
        runs[#runs + 1] = run_endless_campaign(check, make_req, spec)
    end
    local yoyo_n = run_targeted_endurance_checks(check, make_req)
    local elapsed = clock() - t0
    return string.format(
        'campaign_soak: PASS (%.2fs, %d routes / %d fields / %d custom, peak_kv=%d/320,'
            .. ' peak_rules=%d/512, %d campaigns, %d yoyo)',
        elapsed,
        atlas.routes,
        atlas.fields,
        atlas.custom,
        atlas.peak_kv,
        atlas.peak_rules,
        #runs,
        yoyo_n
    )
end
