-- Offline end-to-end runtime tests for Held Ground (PR 2).
-- Exercises the real V2_HeldGround tactical runtime + V2_Front_Standing storage +
-- V2_MarchRules module check across Battle 1 -> Campaign return -> Cold reload -> Battle 2,
-- verifying all 6 canonical HG log lines, symmetric human/AI 4-infantry/0-tank relocations,
-- 180 s lockout + early recapture + 0-magnet central CPs, ScorePointValue zero/restore,
-- MapData CP reconciliation, plain-data AI context, and HQ-fall clearing.

local harness, check = dofile('tools/lua/harness.lua')
local mod_root = 'mod/Data/luaversions/current/lua/'
local loader, sandbox = harness(arg and arg[1] or nil)
local function load_mod(rel)
    return loader(mod_root .. rel, sandbox())
end

local Config = load_mod('V2/Config.lua')
local Core = load_mod('V2/Core.lua')
local Store = load_mod('V2/Store.lua')
local Util = load_mod('V2/Util.lua')
local Log = load_mod('V2/Log.lua')
local Carry = load_mod('V2/Mechanics/carry.lua')
local CarryData = load_mod('V2/Mechanics/carryData.lua')
local Depth = load_mod('V2/Mechanics/depth.lua')
local DepthData = load_mod('V2/Mechanics/depthData.lua')
local CampaignFields = load_mod('V2/Mechanics/V2_CampaignFields.lua')
local GroundBook = load_mod('V2/V2_Front_GroundBook.lua')
local Frontier = load_mod('V2/Frontier.lua')
local Standing = load_mod('V2/V2_Front_Standing.lua')
local Settlement = load_mod('V2/Settlement.lua')
local HGData = load_mod('V2/Mechanics/held_groundData.lua')
local HG = load_mod('V2/Mechanics/held_ground.lua')
local HGRuntime = load_mod('V2/V2_HeldGround.lua')
local Parapet = load_mod('V2/Mechanics/parapet.lua')
local ReverseData = load_mod('V2/Mechanics/reverseData.lua')
local Turn = load_mod('V2/Turn.lua')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
local VERDUN_D0 = 'V2_VERDUN_D0_VILLE_DEVANT_CHAUMONT_1916'

local function make_standing_env(logs, ai_enabled)
    local cfg = Util.copy(Config)
    cfg.enabled = true
    local ddata = CampaignFields(Util.copy(DepthData))
    local hdata = Util.copy(HGData)
    if ai_enabled ~= nil then
        hdata.ai_context_enabled = ai_enabled == true
    end
    return {
        rt = { config = cfg, core = Core, store = Store, util = Util, log = Log },
        depth = Depth,
        depthData = ddata,
        carry = Carry,
        carryData = CarryData,
        frontier = Frontier,
        ground = GroundBook,
        settlement = Settlement,
        held_ground = HG,
        held_groundData = hdata,
        held_ground_rt = HGRuntime,
        log = function(msg)
            logs[#logs + 1] = msg
            return true
        end,
    }
end

local function make_kv_link(vm_id, logs)
    local kv, rules, returned = {}, {}, false
    return {
        kv = kv,
        rules = rules,
        set_returned = function(flag)
            returned = flag
        end,
        api = {
            Log = function(_, msg)
                logs[#logs + 1] = msg
                return true
            end,
            Get_Info = function()
                return { vm_id = vm_id }
            end,
            Is_Tactical_Return = function()
                return returned
            end,
            Consume_Tactical_Return = function()
                local was = returned
                returned = false
                return was
            end,
            KV_Get = function(k)
                return kv[k]
            end,
            KV_Set = function(k, v)
                kv[k] = v
                return true
            end,
            KV_Del = function(k)
                local had = kv[k] ~= nil
                kv[k] = nil
                return had
            end,
            clear = function()
                for k in pairs(rules) do
                    rules[k] = nil
                end
                return true
            end,
            rule = function(r, d, s, l)
                rules[table.concat({ r, d, s, l or 'override' }, ':')] = true
                return true
            end,
        },
    }
end

local REGION_BITS = {
    [0] = 'Capturable_Region_Allied_Home',
    [1] = 'Capturable_Region_German_Home',
    [2] = 'Capturable_Region_Allied_01',
    [3] = 'Capturable_Region_Allied_02',
    [4] = 'Capturable_Region_German_01',
    [5] = 'Capturable_Region_German_02',
}

local EngineMocks = assert(dofile('tools/lua/engine_mocks.lua'), 'load engine_mocks')

local unexpected_state_queries = {}

local function assert_valid_object_state(st, record)
    local ok, err = pcall(EngineMocks.assert_valid_object_state, st)
    if not ok then
        if record ~= false then
            unexpected_state_queries[#unexpected_state_queries + 1] = tostring(st)
        end
        error(err, 0)
    end
end

local function make_tactical_world(kv_api, field, human_is_f1)
    local p_f1, p_f2, p_env =
        { faction = 'Faction1', team = 1 }, { faction = 'Faction2', team = 2 }, { faction = 'Env' }
    local objects_by_name, objects_by_id = {}, {}
    local magnets, companies = {}, {}
    local orders, ai_calls, attr_history = {}, {}, {}

    local function reg_obj(o)
        if o.name then
            objects_by_name[o.name] = o
        end
        if o.id then
            objects_by_id[o.id] = o
        end
        return o
    end

    local hq1 =
        reg_obj({ id = 1, name = 'PLAYER_COMMAND_TRENCH', team = 1, owner = p_f1, x = 0, y = -10000, mask = 1 })
    local hq2 =
        reg_obj({ id = 2, name = 'GERMAN_COMMAND_TRNCH', team = 2, owner = p_f2, x = 0, y = 10000, mask = 2 })
    local cp_a1 =
        reg_obj({ id = 11, name = 'CAPTURE_POINT_ALLIED_01_000', team = 1, score = 800, x = -2000, y = -4000 })
    local cp_a2 =
        reg_obj({ id = 12, name = 'CAPTURE_POINT_ALLIED_02_000', team = 1, score = 800, x = 0, y = -4000 })
    local cp_g1 =
        reg_obj({ id = 21, name = 'CAPTURE_POINT_GERMAN_01_000', team = 2, score = 800, x = 2000, y = 4000 })
    local cp_g2 =
        reg_obj({ id = 22, name = 'CAPTURE_POINT_GERMAN_02_000', team = 2, score = 800, x = 0, y = 4000 })

    local rear_f1 = reg_obj({
        id = 31,
        owner = p_f1,
        x = 500,
        y = -9000,
        mask = 1,
        states = { CanGarrison = true },
        occ = { [p_f1] = 0, [p_f2] = 0 },
        max_occ = 2,
    })
    local rear_f2 = reg_obj({
        id = 32,
        owner = p_f2,
        x = 500,
        y = 9000,
        mask = 2,
        states = { CanGarrison = true },
        occ = { [p_f1] = 0, [p_f2] = 0 },
        max_occ = 2,
    })
    -- Non-trench Building (e.g. wire/bunker) without CanGarrison; querying occupation must throw if not skipped.
    local wire_f1 = reg_obj({
        id = 33,
        owner = p_f1,
        x = 400,
        y = -9000,
        mask = 1,
        states = {},
        non_trench = true,
    })
    local buildings = { wire_f1, rear_f1, rear_f2 }

    local side_a = {
        PlayerRef = human_is_f1 and p_f1 or p_f2,
        TeamRef = human_is_f1 and 1 or 2,
        CPoints = { CPointsOwned = 3, CPointsMax = 6 },
    }
    local side_b = {
        PlayerRef = human_is_f1 and p_f2 or p_f1,
        TeamRef = human_is_f1 and 2 or 1,
        CPoints = { CPointsOwned = 3, CPointsMax = 6 },
    }
    -- Real stock FAR_20x22_MAP_03 schema: keyed by object name, { obj_ref = ... } with no .name field.
    local f1_ctrl = {
        CommandTrenchIds = {
            PLAYER_COMMAND_TRENCH = { obj_ref = hq1, lost = false },
        },
        ControlPointsIds = {
            CAPTURE_POINT_ALLIED_01_000 = { obj_ref = cp_a1, lost = false },
            CAPTURE_POINT_ALLIED_02_000 = { obj_ref = cp_a2, lost = false },
        },
    }
    local f2_ctrl = {
        CommandTrenchIds = {
            GERMAN_COMMAND_TRNCH = { obj_ref = hq2, lost = false },
        },
        ControlPointsIds = {
            CAPTURE_POINT_GERMAN_01_000 = { obj_ref = cp_g1, lost = false },
            CAPTURE_POINT_GERMAN_02_000 = { obj_ref = cp_g2, lost = false },
        },
    }

    local mask_at = {}
    local function set_pos_mask(x, y, mask)
        mask_at[tostring(x) .. ',' .. tostring(y)] = mask
    end
    set_pos_mask(500, -9000, 1)
    set_pos_mask(500, 9000, 2)
    local capture_handlers, state_handlers, timer_state = {}, {}, { started = 0, stopped = 0, active = false }
    local shown_notices, hidden_notices, removed_works = {}, {}, {}
    local spawn_attempts = { count = 0 }
    local clock_rem = { value = nil }

    local host = {
        link = kv_api,
        locate = function()
            return field
        end,
        human = function(p)
            return p == (human_is_f1 and p_f1 or p_f2)
        end,
        sides_info = function()
            return { side_a = side_a, side_b = side_b, env_player = p_env, controls = { f1_ctrl, f2_ctrl } }
        end,
        set_owner = function(obj, p)
            obj.owner = p
        end,
        -- Sentinel: runtime must never attempt to spawn marker objects even if a host provides the callback.
        spawn_marker = function()
            spawn_attempts.count = spawn_attempts.count + 1
            return nil
        end,
        show_notice = function(text)
            shown_notices[#shown_notices + 1] = { text = text }
            return true
        end,
        hide_notice = function()
            hidden_notices[#hidden_notices + 1] = true
        end,
        remove_work = function(oid)
            removed_works[#removed_works + 1] = oid
            for idx, b in ipairs(buildings) do
                if b.id == oid then
                    table.remove(buildings, idx)
                    break
                end
            end
            return true
        end,
        register_capture = function(ref, fn)
            capture_handlers[ref] = fn
        end,
        register_state = function(ref, fn)
            state_handlers[ref] = fn
        end,
        remaining_time = function()
            return clock_rem.value
        end,
        timers = {
            start_battle_tick = function(fn)
                timer_state.started = timer_state.started + 1
                timer_state.active = true
                timer_state.fn = fn
                return timer_state
            end,
            stop = function(t)
                if t and t.active then
                    t.active = false
                    t.stopped = t.stopped + 1
                end
            end,
        },
        game = {
            Get_Player_Faction = function(p)
                return p.faction
            end,
            Get_Object_By_Name = function(n)
                return objects_by_name[n]
            end,
            Get_Object_By_ID = function(id)
                return objects_by_id[id]
            end,
            Get_Object_ID = function(o)
                return o.id
            end,
            Get_Object_Name = function(o)
                return o.name
            end,
            Get_Object_Type_Name = function(o)
                return o.unit_type or 'OBJECT'
            end,
            Get_Object_Owner_Player = function(o)
                return o.owner
            end,
            Get_Object_X = function(o)
                return o.x
            end,
            Get_Object_Y = function(o)
                return o.y
            end,
            Get_Capture_Point_Owning_Team = function(o)
                return o.team
            end,
            Is_Object_In_State = function(o, st)
                assert_valid_object_state(st)
                return o.states and o.states[st] == true
            end,
            Is_Object_State_String_Valid = function(st)
                return EngineMocks.VALID_OBJECT_STATES[st] == true
            end,
            Create_ObjectSet = function()
                return { items = {} }
            end,
            ObjectSet_Values = function(set)
                local i = 0
                return function()
                    i = i + 1
                    return set.items[i]
                end
            end,
            Collect_Objects_By_Type = function(set, kind)
                if kind == 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT' then
                    for _, m in ipairs(magnets) do
                        set.items[#set.items + 1] = m
                    end
                end
            end,
            Collect_Objects_By_Classification = function(set, cls)
                local src = cls == 'Company' and companies or buildings
                for _, item in ipairs(src) do
                    set.items[#set.items + 1] = item
                end
            end,
            Get_Terrain_Region_Bits_At_Location = function(x, y)
                return mask_at[tostring(x) .. ',' .. tostring(y)] or 0
            end,
            Get_Terrain_Region_Name = function(bit)
                return REGION_BITS[bit]
            end,
            Get_Nearest_Passable_Point = function(_, _, hx, hy)
                return true, hx + 120, hy - 80
            end,
            Get_Trench_Occupation = function(o, p)
                assert(p ~= nil, 'Get_Trench_Occupation requires 2 args (obj, player)')
                assert(not o.non_trench, 'Get_Trench_Occupation called on non-trench Building')
                return type(o.occ) == 'table' and o.occ[p] or 0
            end,
            Get_Trench_Max_Occupation = function(o)
                assert(not o.non_trench, 'Get_Trench_Max_Occupation called on non-trench Building')
                return o.max_occ
            end,
        },
        server = {
            Set_Capture_Point_Owning_Team = function(cp, p)
                cp.team = p.team
            end,
            Set_Object_Attribute = function(o, attr, val)
                o.score = val
                attr_history[#attr_history + 1] = { name = o.name, attr = attr, val = val }
            end,
            Remove_Object_State = function(o, st)
                assert_valid_object_state(st)
                o.states = o.states or {}
                o.states[st] = false
            end,
            Add_Object_State = function(o, st)
                assert_valid_object_state(st)
                o.states = o.states or {}
                o.states[st] = true
            end,
            Order_Company_Garrison_Trench = function(c, tr)
                orders[#orders + 1] = { kind = 'garrison', id = c.id, target = tr.id }
            end,
            Order_Company_With_Target_Position = function(c, ord, x, y)
                orders[#orders + 1] = { kind = ord, id = c.id, x = x, y = y }
            end,
            Send_AI_Function_Call = function(p, fn, ctx)
                ai_calls[#ai_calls + 1] = { player = p, fn = fn, ctx = ctx }
            end,
        },
    }

    return {
        host = host,
        p_f1 = p_f1,
        p_f2 = p_f2,
        p_env = p_env,
        hq1 = hq1,
        hq2 = hq2,
        cp_a1 = cp_a1,
        cp_a2 = cp_a2,
        cp_g1 = cp_g1,
        cp_g2 = cp_g2,
        side_a = side_a,
        side_b = side_b,
        f2_ctrl = f2_ctrl,
        orders = orders,
        ai_calls = ai_calls,
        attr_history = attr_history,
        capture_handlers = capture_handlers,
        state_handlers = state_handlers,
        clock_rem = clock_rem,
        timer_state = timer_state,
        shown_notices = shown_notices,
        hidden_notices = hidden_notices,
        spawn_attempts = spawn_attempts,
        removed_works = removed_works,
        add_building = function(id, owner, unit_type, x, y, mask)
            set_pos_mask(x, y, mask or 0)
            local b = reg_obj({ id = id, owner = owner, unit_type = unit_type, x = x, y = y, states = {} })
            buildings[#buildings + 1] = b
            return b
        end,
        add_magnet = function(id, x, y, mask, owner)
            set_pos_mask(x, y, mask)
            local m =
                reg_obj({ id = id, x = x, y = y, owner = owner, states = { ReinforcementSpawnMagnet = true } })
            magnets[#magnets + 1] = m
            return m
        end,
        add_company = function(id, owner, unit_type, x, y, mask, states)
            set_pos_mask(x, y, mask)
            local c =
                reg_obj({ id = id, owner = owner, unit_type = unit_type, x = x, y = y, states = states or {} })
            companies[#companies + 1] = c
            return c
        end,
    }
end

local function count_log(logs, needle)
    local n = 0
    for _, line in ipairs(logs) do
        if line == needle then
            n = n + 1
        end
    end
    return n
end

local function has_log(logs, needle)
    return count_log(logs, needle) > 0
end

local function stage_trench_return(senv, kv, ticket, region, depth, age, previous)
    local map = assert(Depth.field(senv.depthData, region, depth, age, previous))
    local field = Carry.battle(CarryData, map, age, previous, Util)
    local north = 90.022003173828125
    local rows = {
        Carry.row(1, 'H', 'F1', '001', false, field.homeX, field.homeY, north, 2000, 2000) .. '#',
        Carry.row(2, 'H', 'F2', '001', false, field.awayX, field.awayY, north, 2000, 2000) .. '#',
    }
    local report = {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        age = field.age,
        previous = field.previous,
        count = 2,
        rows = rows,
    }
    local pkt = Carry.encode(report, ticket, field, Util)
    kv['df.field'] = table.concat({ region, depth, age, previous }, ':')
    kv['df.begin'] = pkt
    kv['df.end'] = pkt
end

local function verify_battle2_limits_and_unlock(senv, link2, logs, reloaded)
    -- Battle 2 on Verdun 19:2 (previous = 1)
    local b2 =
        make_tactical_world(link2.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local m_g1 = b2.add_magnet(501, 2000, 4000, 16, b2.p_f2) -- bit 4 = Capturable_Region_German_01
    local m_home = b2.add_magnet(502, 2000, 9500, 2, b2.p_f2) -- bit 1 = Capturable_Region_German_Home
    local d2 = assert(HGRuntime.open(senv, b2.host), 'Battle 2 runtime opens')
    check(d2.active(), 'Battle 2 activated carried flag')
    check(type(b2.capture_handlers[b2.cp_g1]) == 'function', 'per-object capture signal bound to CP')
    check(type(b2.capture_handlers[b2.hq2]) == 'function', 'per-object capture signal bound to HQ')
    check(
        has_log(logs, 'HG restore 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 score_zeroed=true'),
        'proving log 3: HG restore'
    )
    check(b2.cp_g1.team == 1 and b2.cp_g1.score == 0, 'CP restored to F1 and ScorePointValue zeroed')
    check(
        b2.side_a.CPoints.CPointsOwned == 4 and b2.side_b.CPoints.CPointsOwned == 2,
        'MapData reconciled incl. HQs'
    )
    check(b2.f2_ctrl.ControlPointsIds.CAPTURE_POINT_GERMAN_01_000.lost == true, 'obj.lost reconciled')
    check(
        has_log(logs, 'HG spawn lock cp=CAPTURE_POINT_GERMAN_01_000 magnets=1 dur=180'),
        'proving log 5: HG spawn lock'
    )
    check(m_g1.states.ReinforcementSpawnMagnet == false and m_g1.owner == b2.p_env, 'flank magnet locked')
    check(m_home.states.ReinforcementSpawnMagnet == true and m_home.owner == b2.p_f2, 'Home magnet untouched')
    check(
        #b2.ai_calls >= 1 and b2.ai_calls[1].fn == 'V2_SetHeldGroundContext',
        'AI context pushed when enabled'
    )
    check(
        b2.ai_calls[1].ctx.active == true and b2.ai_calls[1].ctx.locked_cps.CAPTURE_POINT_GERMAN_01_000 == true
    )

    -- Limit 1: F1 places 5 infantry + 1 tank inside Capturable_Region_German_01 (bit 4 = 16)
    for i = 1, 5 do
        b2.add_company(100 + i, b2.p_f1, 'INFANTRY', 2100 + i, 4000, 16)
    end
    b2.add_company(106, b2.p_f1, 'COMPANY_BRITISH_TANK_MARK_IV', 2200, 4000, 16)
    d2.on_company()
    -- Consecutive 1 Hz Pre-Battle ticks must NOT spam repeat relocation orders; after 10 s cooldown,
    -- reminder order fires at most once more while HG cap relocate is still logged ONLY ONCE per company.
    for _ = 1, 12 do
        d2.on_tick(1)
    end
    check(
        count_log(logs, 'HG cap relocate unit=105 type=INFANTRY reason=cap count=4/4 order=requested') == 1,
        'proving log 4a: 5th infantry cap relocate logged once'
    )
    check(
        count_log(
            logs,
            'HG cap relocate unit=106 type=COMPANY_BRITISH_TANK_MARK_IV reason=tank count=4/4 order=requested'
        ) == 1,
        'proving log 4b: tank relocate logged once'
    )
    check(
        #b2.orders == 4 and b2.orders[1].kind == 'MoveToLocation' and b2.orders[2].kind == 'garrison',
        'zero-loss moves respect 10 s cooldown without 1 Hz spam'
    )

    -- Battle 2 live start restores ScorePointValue = 800; 180 ticks unlocks flank magnet & stops battle_timer
    d2.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS')
    d2.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(b2.cp_g1.score == 800, 'ScorePointValue restored to 800 at BATTLE start')
    check(b2.timer_state.active == true, 'battle_timer started')
    for _ = 1, 179 do
        d2.on_tick(1)
    end
    check(m_g1.states.ReinforcementSpawnMagnet == false and b2.timer_state.active == true, 'locked at 179 s')
    d2.on_tick(1)
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180'),
        'proving log 6: HG spawn unlock'
    )
    check(m_g1.states.ReinforcementSpawnMagnet == true, 'magnet unlocked')
    check(m_g1.owner == b2.p_f1, 'magnet owned by F1')
    check(b2.timer_state.active == true, 'battle_timer stays active until close')

    -- HQ falls at end of Battle 2 -> clears 19:2 on accepted return
    b2.hq2.team = 1
    d2.on_close()
    check(b2.timer_state.active == false, 'battle_timer inactive after close')
    check(b2.timer_state.stopped == 1, 'battle_timer stopped once on close')
    check(has_log(logs, 'HG record 19:2 cp=NONE owner=NONE hq_fell=true'), 'HQ fall recorded')
    link2.kv['df.in'] = nil
    stage_trench_return(senv, link2.kv, reloaded.ticket, 19, 2, 18, 1)
    link2.set_returned(true)
    local after_hq = Standing.resume(senv, link2.api, reloaded, true)
    check(has_log(logs, 'HG store 19:2 count=0 ticket=' .. after_hq.ticket), 'HQ fall cleared store')
    Standing.arm(senv, link2.api, after_hq)
    check(link2.kv['df.hg.19.2'] == nil, 'cleared field absent from KV')
end

local function test_full_roundtrip_and_six_proving_logs()
    local logs = {}
    local senv = make_standing_env(logs, true)
    local link1 = make_kv_link(2, logs)

    -- Fresh campaign boot -> arms df.in ticket
    local state, phase = Standing.resume(senv, link1.api, nil, false)
    check(phase == 'fresh' and state.version == 3, 'fresh campaign standing')
    Standing.arm(senv, link1.api, state)
    check(link1.kv['df.in'] == state.ticket and link1.kv['df.hg.19.2'] == nil, 'clean fresh KV')

    -- Battle 1 on Verdun 19:2: F1 takes GERMAN_01, both HQs intact, ceasefire close
    -- Simulate Survey consuming df.in at tick 10 before Battle 1 closes, passing host.ticket
    local b1_ticket = link1.kv['df.in']
    link1.kv['df.in'] = nil
    local b1 =
        make_tactical_world(link1.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, true)
    b1.host.ticket = b1_ticket
    local d1 = assert(HGRuntime.open(senv, b1.host), 'Battle 1 runtime opens even after Survey consumed df.in')
    check(not d1.active(), 'Battle 1 has no prior carried flags')
    d1.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    b1.cp_g1.team = 1
    d1.on_capture({ CaptureEventType = 'Captured', Object = b1.cp_g1 })
    d1.on_close()
    check(
        has_log(logs, 'HG record 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 hq_fell=false'),
        'proving log 1: HG record'
    )
    check(type(link1.kv['df.hg.end']) == 'string', 'Battle 1 wrote df.hg.end')

    -- Campaign return (accepted Settlement field) -> consumes df.hg.end into durable state.held_ground
    stage_trench_return(senv, link1.kv, b1_ticket, 19, 2, 17, 0)
    link1.set_returned(true)
    local returned, rphase = Standing.resume(senv, link1.api, state, true)
    check(
        rphase == 'return' and returned.book.fields['19:2'] ~= nil,
        'accepted tactical return with trench book'
    )
    check(has_log(logs, 'HG store 19:2 count=1 ticket=' .. returned.ticket), 'proving log 2: HG store')
    check(link1.kv['df.hg.end'] == nil, 'df.hg.end consumed')

    -- Cold reload (simulating named save before Battle 2 + full restart with fresh RAM KV)
    local link2 = make_kv_link(9, logs)
    local reloaded, lphase = Standing.resume(senv, link2.api, Util.copy(returned), true)
    check(lphase == 'load', 'cold reload phase')
    Standing.arm(senv, link2.api, reloaded)
    check(type(link2.kv['df.hg.b1']) == 'string', 'reloaded campaign published df.hg.b1')

    verify_battle2_limits_and_unlock(senv, link2, logs, reloaded)
end

local function test_symmetric_ai_early_recapture_zero_magnet_and_legacy_save()
    local logs = {}
    local senv = make_standing_env(logs, true)
    local senv_default = make_standing_env(logs, false)
    local link = make_kv_link(5, logs)

    -- Legacy v3 save without held_ground field loads seamlessly
    local legacy = { version = 3, ticket = 'DF_1_1', book = { version = 1, serial = 0, fields = {} } }
    local state, phase = Standing.resume(senv, link.api, legacy, true)
    check(
        phase == 'load' and state.held_ground ~= nil and next(state.held_ground.fields) == nil,
        'legacy save safe'
    )

    -- Seed AI (F2) holding Allied outer 01 (has magnet) + central 02 (0 magnets on 3-flag Verdun d0)
    local pkt = HG.encode_packet(state.ticket, {
        region = 19,
        depth = 1,
        instance = VERDUN_D0,
        previous = 0,
        hq_fell = false,
        flags = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_ALLIED_02_000 = 'F2',
        },
    }, HGData)
    link.kv['df.in'] = state.ticket
    link.kv['df.hg.19.1'] = pkt

    local w =
        make_tactical_world(link.api, { region = 19, depth = 1, instance = VERDUN_D0, previous = 1 }, true)
    local m_a1 = w.add_magnet(601, -2000, -4000, 4, w.p_f1) -- bit 2 = Capturable_Region_Allied_01
    local d = assert(HGRuntime.open(senv, w.host), 'AI carried runtime opens')
    check(has_log(logs, 'HG spawn lock cp=CAPTURE_POINT_ALLIED_01_000 magnets=1 dur=180'), 'AI outer A1 locked')
    check(
        has_log(logs, 'HG spawn lock cp=CAPTURE_POINT_ALLIED_02_000 magnets=0 dur=180'),
        '0-magnet center A2 clean'
    )
    check(w.ai_calls[1].ctx.forward_cap_left == 8, 'AI has 4+4=8 forward slots across 2 carried flags')

    -- AI deploys 5 infantry + 1 A7V at carried A1 -> 5th inf and A7V relocated symmetrically
    for i = 1, 5 do
        w.add_company(200 + i, w.p_f2, 'GERMAN_INFANTRY', -2100 - i, -4000, 4)
    end
    w.add_company(206, w.p_f2, 'COMPANY_GERMAN_A7V', -2200, -4000, 4)
    d.on_company()
    check(
        has_log(logs, 'HG cap relocate unit=205 type=GERMAN_INFANTRY reason=cap count=4/4 order=requested'),
        'AI 5th inf relocated'
    )
    check(
        has_log(logs, 'HG cap relocate unit=206 type=COMPANY_GERMAN_A7V reason=tank count=4/4 order=requested'),
        'AI tank relocated'
    )
    check(w.ai_calls[#w.ai_calls].ctx.forward_cap_left == 4, 'AI has 0+4=4 slots left after filling A1')

    -- Early recapture of A1 by F1 via per-object capture callback at t = 42 s immediately unlocks A1 magnet
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    for _ = 1, 42 do
        d.on_tick(1)
    end
    w.cp_a1.team = 1
    assert(w.capture_handlers[w.cp_a1], 'per-object capture handler present on A1')({
        CaptureEventType = 'Captured',
        Object = w.cp_a1,
    })
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_ALLIED_01_000 reason=recapture elapsed=42'),
        'early recapture unlock at 42 s'
    )
    check(m_a1.states.ReinforcementSpawnMagnet == true and m_a1.owner == w.p_f1, 'A1 magnet unlocked for F1')

    -- Stock surrender (FAR_20x22_MAP_03.lua:2783-2810) flips all CPs and HQs to the victor -> clears flags
    w.hq2.team, w.cp_g1.team, w.cp_g2.team, w.cp_a2.team = 1, 1, 1, 1
    d.on_close()
    check(has_log(logs, 'HG record 19:1 cp=NONE owner=NONE hq_fell=true'), 'stock surrender HQ flip clears')

    -- Default ai_context_enabled=true pushes V2_SetHeldGroundContext; explicit false emits zero AI RPC calls
    local senv_on = make_standing_env(logs)
    local w_on =
        make_tactical_world(link.api, { region = 19, depth = 1, instance = VERDUN_D0, previous = 1 }, true)
    local d_on = assert(HGRuntime.open(senv_on, w_on.host), 'default AI-on runtime opens')
    check(
        d_on.active() and #w_on.ai_calls >= 1 and w_on.ai_calls[1].fn == 'V2_SetHeldGroundContext',
        'default ai_context_enabled=true emits AI RPC'
    )
    local w_off =
        make_tactical_world(link.api, { region = 19, depth = 1, instance = VERDUN_D0, previous = 1 }, true)
    local d_off = assert(HGRuntime.open(senv_default, w_off.host), 'explicit AI-off runtime opens')
    check(d_off.active() and #w_off.ai_calls == 0, 'no AI RPC when ai_context_enabled=false')
end

local function seed_flag_and_trenches(senv)
    local link = make_kv_link(3, {})
    local state = Standing.resume(senv, link.api, nil, false)
    Standing.arm(senv, link.api, state)
    local t1 = state.ticket
    link.kv['df.in'] = nil
    stage_trench_return(senv, link.kv, t1, 19, 2, 17, 0)
    link.kv['df.hg.end'] = HG.encode_packet(t1, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    link.set_returned(true)
    local seeded = Standing.resume(senv, link.api, state, true)
    check(seeded.book.fields['19:2'] ~= nil and seeded.held_ground.fields['19:2'] ~= nil, 'seeded book + flag')
    return seeded
end

local function test_standing_refusal_and_mismatch()
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)

    -- Settlement refusal with valid ticket + hq_fell=true must NOT clear stored flag
    local link_ref = make_kv_link(4, logs)
    link_ref.kv['df.hg.end'] = HG.encode_packet(seeded.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        hq_fell = true,
        flags = {},
    }, HGData)
    link_ref.set_returned(true)
    local after_ref, ref_phase = Standing.resume(senv, link_ref.api, Util.copy(seeded), true)
    check(ref_phase ~= 'return', 'Settlement refused closing')
    check(
        after_ref.book.fields['19:2'] ~= nil and after_ref.held_ground.fields['19:2'] ~= nil,
        'refusal preserved'
    )

    -- Valid ticket + accepted return on 19:2 (previous=1), mismatched df.hg.end must be ignored
    for _, bad in ipairs({
        { region = 19, depth = 1, instance = VERDUN_D0, previous = 1 },
        { region = 19, depth = 2, instance = VERDUN_D0, previous = 1 },
        { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 },
    }) do
        local lm = make_kv_link(6, logs)
        stage_trench_return(senv, lm.kv, seeded.ticket, 19, 2, 18, 1)
        lm.kv['df.hg.end'] = HG.encode_packet(seeded.ticket, {
            region = bad.region,
            depth = bad.depth,
            instance = bad.instance,
            previous = bad.previous,
            hq_fell = true,
            flags = {},
        }, HGData)
        lm.set_returned(true)
        local after_m, mp = Standing.resume(senv, lm.api, Util.copy(seeded), true)
        check(mp == 'return' and after_m.book.fields['19:2'].previous == 1, 'trench history updated')
        check(after_m.held_ground.fields['19:2'] ~= nil, 'mismatched df.hg.end preserved 19:2')
    end
end

local function test_standing_kv_fault_isolation()
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)

    -- Corrupt df.hg.end packet on accepted return must keep trench history and prior flag
    local lc = make_kv_link(7, logs)
    stage_trench_return(senv, lc.kv, seeded.ticket, 19, 2, 18, 1)
    lc.kv['df.hg.end'] = 'not-a-valid-hg-packet'
    lc.set_returned(true)
    local after_c, cp = Standing.resume(senv, lc.api, Util.copy(seeded), true)
    check(cp == 'return' and after_c.book.fields['19:2'].previous == 1, 'corrupt HG kept trenches')
    check(after_c.held_ground.fields['19:2'] ~= nil, 'corrupt HG preserved prior flag')

    -- KV failure on df.hg.end during return and load must never discard trench history
    for _, is_ret in ipairs({ true, false }) do
        local lf = make_kv_link(8, logs)
        if is_ret then
            stage_trench_return(senv, lf.kv, seeded.ticket, 19, 2, 18, 1)
            lf.set_returned(true)
        end
        local raw_get = lf.api.KV_Get
        lf.api.KV_Get = function(k)
            if k == 'df.hg.end' then
                return nil, 'ERR_IO'
            end
            return raw_get(k)
        end
        local after_f = Standing.resume(senv, lf.api, Util.copy(seeded), true)
        check(after_f.book.fields['19:2'] ~= nil, 'KV error on HG kept trenches')
        check(after_f.held_ground.fields['19:2'] ~= nil, 'KV error on HG preserved prior flag')
    end

    -- KV failure on df.hg.* during arm must never disarm Deep Front trenches
    local lp = make_kv_link(10, logs)
    local raw_set = lp.api.KV_Set
    lp.api.KV_Set = function(k, v)
        if k:match('^df%.hg%.') then
            return nil, 'ERR_FULL'
        end
        return raw_set(k, v)
    end
    Standing.arm(senv, lp.api, seeded)
    check(lp.kv['df.g'] ~= nil and lp.kv['df.in'] == seeded.ticket, 'HG publish fault kept DF armed')
end

-- Drive the real V2_MarchOrders.lua adapter timer + object-signal wiring against a synthetic
-- pending-flag clock matching build-17044257 Libs/Timers.lua semantics (pending cleared before
-- callback, so Is_Timer_Active is false on real ticks and true only on rearmed duplicates).
local function make_stock_timer_clock()
    local next_id, active_timers = 0, {}
    local clock = { stopped = 0, timers = active_timers }
    function clock.create()
        next_id = next_id + 1
        return { id = next_id }
    end
    function clock.start(t, rep, sec, fn)
        active_timers[t] = { rep = rep, sec = sec, fn = fn, pending = true }
    end
    function clock.stop(t)
        if active_timers[t] then
            active_timers[t] = nil
            clock.stopped = clock.stopped + 1
        end
    end
    function clock.is_active(t)
        return active_timers[t] ~= nil and active_timers[t].pending == true
    end
    function clock.fire_tick(duplicate)
        for handle, entry in pairs(active_timers) do
            -- Stock engine clears pending entry before callback on a real tick; rearmed duplicate sees pending=true.
            entry.pending = duplicate == true
            entry.fn()
            if active_timers[handle] then
                entry.pending = entry.rep == true
            end
        end
    end
    return clock
end

local function make_march_orders_env(senv, link, w, clock, global_sigs, obj_sigs, on_attach, on_deploy)
    local env = sandbox()
    env.require = function(name)
        if name == 'MapScripts.V2_FirstField' then
            return function(deploy_fn, _, _, _, bind_hg)
                if type(on_deploy) == 'function' then
                    on_deploy(deploy_fn)
                end
                bind_hg({
                    bridge = function()
                        return link.api, w.host.game
                    end,
                    region = function()
                        return w.host.locate().region
                    end,
                    depth_data = function()
                        return senv.depthData
                    end,
                    env = function()
                        return senv
                    end,
                    locate = function()
                        return w.host.locate
                    end,
                    register_cache = function(cb)
                        if type(env._cache_cbs) == 'table' then
                            env._cache_cbs[#env._cache_cbs + 1] = cb
                        end
                    end,
                })
                return function()
                    return true
                end
            end
        elseif name == 'MapScripts.V2_MarchRules' then
            return function()
                return senv
            end
        elseif name == 'V2.V2_HeldGround' then
            return {
                attach = function(spec)
                    on_attach(spec)
                    local attached = HGRuntime.attach(spec)
                    env._attached_hg = attached
                    return attached
                end,
            }
        end
        error('unexpected require: ' .. tostring(name))
    end
    env._cache_cbs = {}
    env.PG = { IsLoad = false }
    env.Main_Load = function() end
    env.MainObjectiveTimerComplete = function() end
    env.CTrenchPauseTimer = function()
        if type(env._stock_pause_tick) == 'function' then
            return env._stock_pause_tick()
        end
    end
    env.GamePhaseStarted_Handler = function(data)
        if type(env._stock_phase) == 'function' then
            return env._stock_phase(data)
        end
    end
    env.Get_Is_Campaign = function()
        return true
    end
    env.Get_Instance_Name = function()
        return w.host.locate().instance
    end
    env.ServerTacticalStrategicScriptEvent_Handler = function() end
    env.Is_Player_Human = w.host.human
    env.Register_Global_Signal = function(sig, fn)
        global_sigs[sig] = fn
        return true
    end
    local next_sig_id, active_obj_sigs = 0, {}
    env._active_obj_sigs = active_obj_sigs
    env._sig_stats = { reg = 0, unreg = 0 }
    env.Register_Object_Signal = function(ref, sig, fn)
        next_sig_id = next_sig_id + 1
        local handle = { id = next_sig_id, ref = ref, sig = sig, fn = fn }
        obj_sigs[ref] = handle
        active_obj_sigs[handle] = true
        env._sig_stats.reg = env._sig_stats.reg + 1
        return handle
    end
    env.Unregister_Object_Signal = function(handle)
        if active_obj_sigs[handle] then
            active_obj_sigs[handle] = nil
            env._sig_stats.unreg = env._sig_stats.unreg + 1
        end
    end
    env.Create_Timer, env.Start_Timer = clock.create, clock.start
    env.Stop_Timer, env.Is_Timer_Active = clock.stop, clock.is_active
    env.MapData = { SideAInfo = w.side_a, SideBInfo = w.side_b, EnvironInfo = { PlayerRef = w.p_env } }
    local ctrls = w.host.sides_info().controls
    env.Faction1Control, env.Faction2Control = ctrls[1], ctrls[2]
    env.PGGame = w.host.game
    env.PGServer = setmetatable({
        Set_Owner_Player = w.host.set_owner,
        Get_Current_Defender_Strategic_Region = function()
            return w.host.locate().region
        end,
        Get_Current_Front_Age = function()
            return w.host.locate().age or 17
        end,
        Get_Current_Front_Battle_Count = function()
            return w.host.locate().previous or 0
        end,
        Create_Object = function()
            w.spawn_attempts.count = w.spawn_attempts.count + 1
            return nil
        end,
    }, { __index = w.host.server })
    env.V2Engine = {
        Get_Native_Recreate_Suppressed = function()
            return false
        end,
        Clear_Work_Veto_Circles = function()
            return w.host.clear_work_veto()
        end,
        Add_Work_Veto_Circle = function(...)
            return w.host.add_work_veto(...)
        end,
        Remove_Structure = w.host.remove_work,
    }
    env.Misc = { ListBoxText_Set_Text = function() end, ListBoxText_Set_Hidden = function() end }
    env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
    return env
end

local function make_verdun_g1_case(serial, with_ai)
    local logs = {}
    local senv = make_standing_env(logs, with_ai)
    local link = make_kv_link(serial, logs)
    local ticket = 'DF_' .. tostring(serial) .. '_1'
    link.kv['df.in'] = ticket
    link.kv['df.hg.19.2'] = HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    local w =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    return logs, senv, link, ticket, w
end

local function test_march_orders_stock_timer_and_fault_logging()
    local logs, senv, link, ticket, w = make_verdun_g1_case(11, false)
    local m_g1 = w.add_magnet(701, 2000, 4000, 16, w.p_f2)
    local clock, obj_sigs, global_sigs = make_stock_timer_clock(), {}, {}
    ---@type table?
    local captured_spec = nil
    local env = make_march_orders_env(senv, link, w, clock, global_sigs, obj_sigs, function(spec)
        captured_spec = spec
    end)

    loader('tools/lua/return/V2_MarchOrders.lua', env)
    local spec = assert(captured_spec, 'V2_MarchOrders bound HG spec')
    check(type(spec.open) == 'function', 'V2_MarchOrders bound HG open')
    local driver = assert(spec.open(senv, link.api, w.host.game, w.host.locate, ticket), 'open ok')
    check(global_sigs.CompanyObjectCreated ~= nil and global_sigs.TrenchObjectCreated ~= nil, 'signals')
    check(obj_sigs[w.cp_g1] and obj_sigs[w.cp_g1].sig == 'ObjectCaptureEvent', 'per-object capture signal')

    driver.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    -- Duplicate rearm callback (Is_Timer_Active == true) must be ignored
    for _ = 1, 5 do
        clock.fire_tick(true)
    end
    check(m_g1.states.ReinforcementSpawnMagnet == false, 'duplicate ticks ignored')
    -- 179 real ticks (Is_Timer_Active == false) keep magnet locked; 180th real tick unlocks; close stops timer
    for _ = 1, 179 do
        clock.fire_tick(false)
    end
    check(m_g1.states.ReinforcementSpawnMagnet == false and clock.stopped == 0, 'still locked at 179 real s')
    clock.fire_tick(false)
    check(m_g1.states.ReinforcementSpawnMagnet == true and clock.stopped == 0, 'real 180th tick unlocked')
    driver.on_close()
    check(clock.stopped == 1, 'battle timer stopped on close')
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180'),
        'V2_MarchOrders synthetic pending-clock timer unlocked at 180 s'
    )

    -- Fault logging once when a callback throws during audit
    local w_err =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local d_err = assert(HGRuntime.open(senv, w_err.host), 'runtime opens before audit fault')
    w_err.host.game.ObjectSet_Values = function()
        error('boom_audit')
    end
    d_err.on_company()
    d_err.on_company()
    local fault_hits = 0
    for _, line in ipairs(logs) do
        if line:find('HG fault audit:', 1, true) then
            fault_hits = fault_hits + 1
        end
    end
    check(fault_hits == 1, 'persistent audit fault logged once')
end

local function verify_paid_turn_gate(d)
    check(d.can_edit_work(2500, 4000) == false and d.can_edit_work(-6000, -6000) == true, 'can_edit_work')
    local shown, declined_why, sold_calls, debit_calls = 0, nil, 0, 0
    local rt = {
        config = { effects = false },
        core = Core,
        store = Store,
        util = Util,
        modules = { { rule = Parapet, data = ReverseData } },
    }
    local p_ref = { id = 1 }
    local turn_driver = Turn.open(true, {
        game = {
            Is_Object_Valid = function()
                return true
            end,
            Get_Object_ID = function(r)
                return r.id
            end,
            Get_Object_By_ID = function(id)
                return id == 1 and p_ref or nil
            end,
            Get_Player_Faction = function()
                return 'Faction1'
            end,
            Get_Player_Currency = function()
                return 500
            end,
            Get_Player_Supply = function()
                return 500
            end,
        },
        human = function()
            return true
        end,
        guard = function()
            return true
        end,
        editable = d.can_edit_work,
        show = function()
            shown = shown + 1
        end,
        declined = function(why)
            declined_why = why
        end,
        sell = function()
            sold_calls = sold_calls + 1
            return true
        end,
        debit = function()
            debit_calls = debit_calls + 1
        end,
    }, {
        player = 1,
        side = 'F1',
        heading = 'north',
        works = {
            [401] = {
                id = 401,
                side = 'F1',
                tag = 'B',
                angle = 269.97802734375,
                x = 2500,
                rawY = 4000,
                flags = '001',
                hp = 800,
                maximum = 800,
                occupied = false,
                connections = '',
            },
        },
    }, Carry, rt)
    turn_driver.select(1, 401)
    check(declined_why == 'held ground' and shown == 0 and sold_calls == 0 and debit_calls == 0, 'turn vetoed')
end

local function test_area_markers_enemy_relocation_nobuild_and_paid_turn_gate()
    local logs = {}
    local senv = make_standing_env(logs, true)
    local link = make_kv_link(12, logs)
    local ticket = 'DF_12_1'
    link.kv['df.in'] = ticket
    -- F1 holds G1 (has magnet) + G2 (0 magnets) on Verdun D1
    link.kv['df.hg.19.2'] = HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = {
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
            CAPTURE_POINT_GERMAN_02_000 = 'F1',
        },
    }, HGData)
    local w =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    w.add_magnet(801, 2300, 4200, 16, w.p_f2) -- G1 flank magnet
    -- Pre-existing carried trench inside G1's 2200u circle must NEVER be deleted by new-work backstop
    w.add_building(401, w.p_f1, 'FIRING_TRENCH_BASIC', 2500, 4000, 0)
    local d = assert(HGRuntime.open(senv, w.host), 'area-rules runtime opens')

    -- Safe Pre-Battle HUD notice shown without spawning any XML marker objects
    check(#w.shown_notices == 1, 'shown 1 Pre-Battle HUD notice')
    check(
        w.shown_notices[1].text == 'Held: no works, 4 infantry, no tanks' and #w.shown_notices[1].text <= 38,
        'Pre-Battle HUD notice shows plain-English held-flag unit limits'
    )
    check(has_log(logs, 'HG notice shown text=Held: no works, 4 infantry, no tanks'), 'HG notice shown logged')
    check(#w.ai_calls >= 1 and #w.ai_calls[1].ctx.zones == 2, 'AI context carries 2 held-ground zones')

    -- Protected restored work (from Deep Front Push.back via protect_work) is NEVER rolled back
    local restored = w.add_building(404, w.p_f1, 'FIRING_TRENCH_BASIC', 2400, 4000, 0)
    d.protect_work(restored)
    d.on_work({ Object = restored })
    check(#w.removed_works == 0, 'Deep Front restored work protected from new-work removal')

    -- Rule (1): non-owner (F2) inf & tank inside G1's 2200u radius (outside painted region) relocated zero-loss
    w.add_company(811, w.p_f2, 'GERMAN_INFANTRY', 3500, 4000, 0)
    w.add_company(812, w.p_f2, 'COMPANY_GERMAN_A7V', 3600, 4000, 0)
    d.on_company()
    check(
        has_log(
            logs,
            'HG cap relocate unit=811 type=GERMAN_INFANTRY reason=enemy_area count=0/0 order=requested'
        ),
        'non-owner infantry relocated'
    )
    check(
        has_log(
            logs,
            'HG cap relocate unit=812 type=COMPANY_GERMAN_A7V reason=enemy_area count=0/0 order=requested'
        ),
        'non-owner tank relocated'
    )
    check(
        #w.orders == 2 and w.orders[1].kind == 'garrison' and w.orders[2].kind == 'MoveToLocation',
        'non-owner inf->trench, tank->HQ'
    )

    -- Rule (2a): illegal NEW work in 2200u removed; initial 401, upgrade 499 & far 403 untouched
    local upgraded = w.add_building(499, w.p_f1, 'FIRING_TRENCH_ADVANCED', 2500.5, 3999.8, 0)
    local illegal_new = w.add_building(402, w.p_f1, 'FIRING_TRENCH_BASIC', 3000, 4000, 0)
    local legal_far = w.add_building(403, w.p_f1, 'FIRING_TRENCH_BASIC', -6000, -6000, 0)
    d.on_work({ Object = upgraded })
    d.on_work({ Object = illegal_new })
    d.on_work({ Object = legal_far })
    check(
        #w.removed_works == 1 and w.removed_works[1] == 402,
        'only illegal new work removed; upgrade preserved'
    )
    check(
        has_log(logs, 'HG nobuild remove id=402 type=FIRING_TRENCH_BASIC cp=CAPTURE_POINT_GERMAN_01_000'),
        'HG nobuild remove logged'
    )
    verify_paid_turn_gate(d)

    for i = 1, 4 do
        w.add_company(830 + i, w.p_f1, 'INFANTRY', 3500 + i, 4000, 16)
    end
    d.on_company()
    check(#w.shown_notices == 1, 'one full flag must not imply both are full')

    -- HUD notice clears cleanly on entering live battle
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(#w.hidden_notices == 1, 'Pre-Battle HUD notice hidden at battle start')
    check(#w.removed_works == 1, 'no extra object removals at battle start')
    check(w.spawn_attempts.count == 0, 'zero marker spawn attempts across full Pre-Battle/Battle lifecycle')
end

local function test_deferred_nobuild_during_deep_front_restore()
    local logs, senv, _, _, w = make_verdun_g1_case(13, true)
    local restoring = true
    w.host.is_restoring = function()
        return restoring
    end
    local d = assert(HGRuntime.open(senv, w.host), 'restoring runtime opens')
    -- HUD notice appears immediately, while script no-build audit waits until host.is_restoring() flips false
    check(#w.shown_notices == 1, 'HUD notice shown while Push.back restores')
    local restored = w.add_building(501, w.p_f1, 'FIRING_TRENCH_BASIC', 2400, 4000, 0)
    d.protect_work(restored)
    local sneaky_new = w.add_building(502, w.p_f1, 'FIRING_TRENCH_BASIC', 2900, 4000, 0)
    d.on_work({ Object = sneaky_new })
    for _ = 1, 20 do
        d.on_tick(1)
    end
    check(#w.removed_works == 0, 'nothing removed while restore is still active')
    -- When Push.back finishes (is_restoring -> false), script no-build arms and sneaky build is removed,
    -- while Deep Front protected work 501 (and any in-place upgrade at its site) stays untouched!
    restoring = false
    d.on_tick(1)
    check(
        #w.removed_works == 1 and w.removed_works[1] == 502,
        'sneaky pre-restore build removed; restored kept'
    )

    -- Closing during PRE_BATTLE clears the HUD notice cleanly
    d.on_close()
    check(#w.hidden_notices == 1, 'on_close hides HUD notice during PRE_BATTLE')
    check(w.spawn_attempts.count == 0, 'zero marker spawn attempts across deferred restore')

    -- Failing HUD notice logs a one-shot fault without breaking cap, magnet lock, no-build, or paid-turn rules
    local logs_fb, senv_fb, _, _, w_fb = make_verdun_g1_case(15, true)
    w_fb.add_magnet(901, 2300, 4200, 16, w_fb.p_f2)
    local attempts = 0
    w_fb.host.show_notice = function()
        attempts = attempts + 1
        error('hud unavailable')
    end
    local d_fb = assert(HGRuntime.open(senv_fb, w_fb.host), 'notice-fault runtime still opens')
    local notice_fault = false
    for _, line in ipairs(logs_fb) do
        if line:find('HG fault notice:', 1, true) then
            notice_fault = true
        end
    end
    check(notice_fault, 'failed HUD notice logged fault once')
    check(d_fb.can_edit_work(2500, 4000) == false, 'paid-turn guard still active on notice fault')
    local sneaky_fb = w_fb.add_building(902, w_fb.p_f1, 'FIRING_TRENCH_BASIC', 2900, 4000, 0)
    d_fb.on_work({ Object = sneaky_fb })
    check(#w_fb.removed_works == 1 and w_fb.removed_works[1] == 902, 'script veto still active on notice fault')
    d_fb.on_tick(1)
    check(attempts == 1, 'failed HUD write is not retried on the next audit')
    d_fb.on_close()
    check(#logs >= 1, 'restore logs recorded')
end

local function verify_restore_latch(serial, trigger, label)
    local _, senv, _, _, w = make_verdun_g1_case(serial, true)
    local rest = true
    w.host.is_restoring = function()
        return rest
    end
    local d = assert(HGRuntime.open(senv, w.host), label .. ' runtime opens')
    trigger(d)
    rest = false
    local work = w.add_building(530 + serial, w.p_f1, 'FIRING_TRENCH_BASIC', 2900, 4000, 0)
    d.on_tick(1)
    d.on_work({ Object = work })
    check(#w.removed_works == 0, label .. ' latches removal off')
    check(d.can_edit_work(2900, 4000) == false, label .. ' keeps passive paid-turn veto')
end

local function test_restore_failure_latches_and_positive_readiness()
    -- Missing ID or missing XY in protect_work latches removal_disabled = true
    verify_restore_latch(16, function(d)
        d.protect_work({ id = nil, x = 2400, y = 4000, unit_type = 'FIRING_TRENCH_BASIC' })
    end, 'missing ID')
    verify_restore_latch(17, function(d)
        d.protect_work({ id = 540, x = nil, y = nil, unit_type = 'FIRING_TRENCH_BASIC' })
    end, 'missing XY')
    -- Uncertain place (nil ref / throw during pending restore) via disable_removal latches removal off
    verify_restore_latch(18, function(d)
        d.disable_removal('uncertain restore placement')
    end, 'uncertain place')

    -- Stopped/closed Deployment (Deployment.stop sets closed=true, step=nil) must NOT latch restored ready:
    -- verify real V2_MarchOrders is_restoring stays true when Deployment reports restored()==false
    local _, senv_s, link_s, ticket_s, w_s = make_verdun_g1_case(19, true)
    local clock_s, obj_s, glob_s = make_stock_timer_clock(), {}, {}
    ---@type table?
    local cap_s = nil
    local env_s = make_march_orders_env(senv_s, link_s, w_s, clock_s, glob_s, obj_s, function(spec)
        cap_s = spec
    end)
    env_s.V2Engine.Get_Native_Recreate_Suppressed = function()
        return true
    end
    loader('tools/lua/return/V2_MarchOrders.lua', env_s)
    local spec_s = assert(cap_s, 'MarchOrders bound spec for stopped-deploy test')
    local d_s = assert(spec_s.open(senv_s, link_s.api, w_s.host.game, w_s.host.locate, ticket_s), 'open ok')
    local work_s = w_s.add_building(550, w_s.p_f1, 'FIRING_TRENCH_BASIC', 2900, 4000, 0)
    d_s.on_tick(1)
    d_s.on_work({ Object = work_s })
    check(#w_s.removed_works == 0, 'V2_MarchOrders never deletes without positive driver.restored()==true')
end

local function test_baseline_failure_latches_removal_and_protects_non_trench()
    -- Case 1: transient Collect failure at open() followed by success later must latch removal OFF,
    -- protecting ALL old works while keeping HUD notice and paid-turn veto active.
    local logs, senv, link, _, w = make_verdun_g1_case(14, true)
    local old_work = w.add_building(601, w.p_f1, 'FIRING_TRENCH_BASIC', 2400, 4000, 0)
    local real_collect = w.host.game.Collect_Objects_By_Classification
    local fail_building = true
    w.host.game.Collect_Objects_By_Classification = function(set, cls)
        if cls == 'Building' and fail_building then
            error('transient_collect_fail')
        end
        return real_collect(set, cls)
    end
    local d = assert(HGRuntime.open(senv, w.host), 'runtime opens despite baseline failure')
    check(
        #w.shown_notices == 1 and w.shown_notices[1].text == 'Held: no works, 4 infantry, no tanks',
        'HUD notice still shown after baseline failure'
    )
    check(d.can_edit_work(2400, 4000) == false, 'passive paid-turn veto stays active')
    -- Collect recovers on later ticks/signals: removal must stay latched OFF so old work 601 is NEVER deleted
    fail_building = false
    d.on_tick(1)
    d.on_work({ Object = old_work })
    local later_new = w.add_building(602, w.p_f1, 'FIRING_TRENCH_BASIC', 2500, 4000, 0)
    d.on_work({ Object = later_new })
    d.on_tick(1)
    check(#w.removed_works == 0, 'latched removal blocks both signal and audit after baseline failure')
    local baseline_fault = false
    for _, line in ipairs(logs) do
        if line:find('HG fault baseline:', 1, true) then
            baseline_fault = true
        end
    end
    check(baseline_fault, 'baseline fault logged')

    -- Case 2: skipped ID during baseline census also latches removal OFF
    local w2 =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local old2 = w2.add_building(611, w2.p_f1, 'FIRING_TRENCH_BASIC', 2400, 4000, 0)
    local bad_id_obj = w2.add_building(612, w2.p_f1, 'FIRING_TRENCH_BASIC', 2450, 4000, 0)
    local real_gid = w2.host.game.Get_Object_ID
    local hide_id = true
    w2.host.game.Get_Object_ID = function(o)
        if hide_id and o == bad_id_obj then
            return nil
        end
        return real_gid(o)
    end
    local d2 = assert(HGRuntime.open(senv, w2.host), 'runtime opens on skipped id')
    hide_id = false
    d2.on_tick(1)
    d2.on_work({ Object = old2 })
    check(#w2.removed_works == 0, 'skipped baseline id latches removal off')

    -- Case 2b: explicit false return from Collect_Objects_By_Classification also latches removal OFF
    local w2b =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local old2b = w2b.add_building(615, w2b.p_f1, 'FIRING_TRENCH_BASIC', 2400, 4000, 0)
    local real_collect2b = w2b.host.game.Collect_Objects_By_Classification
    local ret_false = true
    w2b.host.game.Collect_Objects_By_Classification = function(set, cls)
        if cls == 'Building' and ret_false then
            return false
        end
        return real_collect2b(set, cls)
    end
    local d2b = assert(HGRuntime.open(senv, w2b.host), 'runtime opens on explicit false collect')
    ret_false = false
    d2b.on_tick(1)
    d2b.on_work({ Object = old2b })
    check(#w2b.removed_works == 0, 'explicit false collect latches removal off')

    -- Case 3: healthy baseline still protects non-trench Buildings & logs removal ONLY when remove_work returns true
    local logs3 = {}
    local senv3 = make_standing_env(logs3, true)
    local w3 =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local d3 = assert(HGRuntime.open(senv3, w3.host), 'healthy baseline opens')
    local fort_bldg = w3.add_building(621, w3.p_f1, 'Turret_Fort_Machine_Gun_Allies', 2500, 4000, 0)
    local house_bldg = w3.add_building(622, w3.p_f1, 'HOUSE_FARM_01', 2550, 4000, 0)
    d3.on_work({ Object = fort_bldg })
    d3.on_work({ Object = house_bldg })
    d3.on_tick(1)
    check(#w3.removed_works == 0, 'non-trench buildings never removed')

    local failed_trench = w3.add_building(623, w3.p_f1, 'FIRING_TRENCH_BASIC', 2600, 4000, 0)
    w3.host.remove_work = function()
        return nil
    end
    d3.on_work({ Object = failed_trench })
    check(
        not has_log(logs3, 'HG nobuild remove id=623 type=FIRING_TRENCH_BASIC cp=CAPTURE_POINT_GERMAN_01_000'),
        'non-true remove_work return does not log success'
    )
end

local function test_differing_approach_swapped_roles_and_tank_passable_fallback()
    -- Exercises cross-approach Held Ground returns and fault isolation:
    -- (1) Battle 1 closes on 19:2 from Thionville (prev=0) with A1=F2 & G1=F1 -> cold save/reload ->
    --     Battle 2 enters 19:2 from Metz (prev=0, differing border) -> restores BOTH flags + HG match,
    --     plus tank Get_Nearest_Passable_Point throw fallback + Battle-2 recapture early unlock.
    -- (2) Tie in between (same 19:2 retaining flags, another region 20:2, and 19:2 returning count=0).
    -- (3) Swapped roles (Allied human SideA counter-attacking 19:2 with prev=0).
    -- (4) Wrong ticket logs clear HG skip reason; stars change (19:2 -> 19:3 -> 19:2) permanently drops 19:2.
    local logs, senv, link, ticket = make_verdun_g1_case(33, true)
    link.kv['df.hg.19.2'] = HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
        },
    }, HGData)

    -- 1. Differing approach (Metz->Verdun, previous=0): restores BOTH flags, logs HG match, handles recapture
    local w_metz =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, true)
    w_metz.add_magnet(711, -2100, -4100, 4, w_metz.p_f1)
    w_metz.host.game.Get_Nearest_Passable_Point = function()
        error('engine navmesh error')
    end
    local d_metz = assert(HGRuntime.open(senv, w_metz.host), 'differing approach opens')
    check(d_metz.active(), 'differing approach activates Held Ground')
    check(
        has_log(logs, 'HG match 19:2 prev=0 saved_prev=0 count=2'),
        'logs native and saved battle counts on differing approach'
    )
    check(
        w_metz.cp_a1.team == w_metz.p_f2.team and w_metz.cp_g1.team == w_metz.p_f1.team,
        'restores both A1=F2 and G1=F1 on differing approach'
    )

    -- Tank relocation when Get_Nearest_Passable_Point throws: falls back to HQ (0, 10000) and continues loop
    w_metz.add_company(701, w_metz.p_f2, 'COMPANY_GERMAN_A7V', -2000, -4000, 4)
    w_metz.add_company(702, w_metz.p_f2, 'COMPANY_GERMAN_INFANTRY_REGULAR', 2500, 4000, 16)
    d_metz.on_tick(1)
    check(
        #w_metz.orders == 2
            and w_metz.orders[1].id == 701
            and w_metz.orders[1].kind == 'MoveToLocation'
            and w_metz.orders[1].x == 0
            and w_metz.orders[1].y == 10000
            and w_metz.orders[2].id == 702
            and w_metz.orders[2].kind == 'garrison',
        'Get_Nearest_Passable_Point throw falls back to HQ xy without aborting forward audit'
    )

    -- Battle-2 recapture unlocks flank early
    d_metz.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    d_metz.on_tick(25)
    w_metz.cp_a1.team = w_metz.p_f1.team
    d_metz.on_capture({ CaptureEventType = 'Captured', Object = w_metz.cp_a1 })
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_ALLIED_01_000 reason=recapture elapsed=25'),
        'differing-approach Battle 2 unlocks flank early on recapture'
    )

    -- 2. Swapped roles (Allied human SideA counter-attacking 19:2 with previous=0)
    local logs_swap = {}
    local senv_swap = make_standing_env(logs_swap, true)
    local link_swap = make_kv_link(34, logs_swap)
    link_swap.kv['df.in'] = ticket
    link_swap.kv['df.hg.19.2'] = link.kv['df.hg.19.2']
    local w_swap = make_tactical_world(
        link_swap.api,
        { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 },
        false
    )
    local real_sides = w_swap.host.sides_info
    w_swap.host.sides_info = function()
        local info = real_sides()
        info.side_a, info.side_b = info.side_b, info.side_a
        return info
    end
    local d_swap = assert(HGRuntime.open(senv_swap, w_swap.host), 'swapped roles opens')
    check(
        d_swap.active()
            and has_log(logs_swap, 'HG match 19:2 prev=0 saved_prev=0 count=2')
            and w_swap.cp_a1.team == w_swap.p_f2.team
            and w_swap.cp_g1.team == w_swap.p_f1.team,
        'swapped attacker/defender roles restore both carried flags symmetrically'
    )

    -- 3. Wrong ticket fails closed with explicit HG skip reason
    local logs_bad = {}
    local senv_bad = make_standing_env(logs_bad, true)
    local link_bad = make_kv_link(35, logs_bad)
    link_bad.kv['df.in'] = 'DF_99_1'
    link_bad.kv['df.hg.19.2'] = link.kv['df.hg.19.2']
    local w_bad =
        make_tactical_world(link_bad.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, true)
    local d_bad = assert(HGRuntime.open(senv_bad, w_bad.host), 'wrong ticket opens inactive')
    check(
        not d_bad.active() and has_log(logs_bad, 'HG skip 19:2 reason=bad_packet'),
        'wrong ticket logs clear bad_packet skip reason'
    )
end

local function test_save_reload_tie_in_between_and_stars_change_invalidation()
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)

    -- 1. Save & cold reload (fresh empty KV link, loading=true): republishes df.hg.19.2 under new ticket
    local link_load = make_kv_link(41, logs)
    local reloaded, load_phase = Standing.resume(senv, link_load.api, Util.copy(seeded), true)
    check(load_phase ~= 'return' and reloaded.held_ground.fields['19:2'] ~= nil, 'cold reload preserves 19:2')
    Standing.arm(senv, link_load.api, reloaded)
    check(type(link_load.kv['df.hg.b1']) == 'string', 'cold reload republishes df.hg.b1')
    local w_after_load =
        make_tactical_world(link_load.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, true)
    local d_after_load = assert(HGRuntime.open(senv, w_after_load.host), 'post-reload Metz battle opens')
    check(
        d_after_load.active() and w_after_load.cp_g1.team == w_after_load.p_f1.team,
        'post-reload battle restores 19:2 carried flag cleanly'
    )

    -- 2. Tie in between on 19:2 retaining A1=F2: updates saved record and stays carried
    local link_tie = make_kv_link(42, logs)
    stage_trench_return(senv, link_tie.kv, reloaded.ticket, 19, 2, 18, 1)
    link_tie.kv['df.hg.end'] = HG.encode_packet(reloaded.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    local changed = make_kv_link(76, logs)
    for k, v in pairs(link_tie.kv) do
        changed.kv[k] = v
    end
    changed.api.region_state = function(region)
        return { region = region, depth = 3, holder = 'F1' }
    end
    changed.set_returned(true)
    local retired, phase = Standing.resume(senv, changed.api, Util.copy(reloaded), true)
    check(phase == 'return' and retired.book.fields['19:2'] and not retired.held_ground.fields['19:2'])
    check(has_log(logs, 'HG store 19:2 count=0 ticket=' .. retired.ticket))
    check(not has_log(logs, 'HG store 19:2 count=1 ticket=' .. retired.ticket))

    link_tie.set_returned(true)
    local after_tie, tie_phase = Standing.resume(senv, link_tie.api, Util.copy(reloaded), true)
    check(
        tie_phase == 'return'
            and after_tie.held_ground.fields['19:2'] ~= nil
            and after_tie.held_ground.fields['19:2'].flags.CAPTURE_POINT_ALLIED_01_000 == 'F2',
        'tie in between updates 19:2 closing flags'
    )

    -- 3. Stars change (19:2 -> 19:3 -> 19:2): closing on 19:3 permanently drops 19:2 even without HG packet
    local link_shift = make_kv_link(43, logs)
    stage_trench_return(senv, link_shift.kv, after_tie.ticket, 19, 3, 18, 0)
    link_shift.set_returned(true)
    local after_shift, shift_phase = Standing.resume(senv, link_shift.api, Util.copy(after_tie), true)
    check(
        shift_phase == 'return' and after_shift.held_ground.fields['19:2'] == nil,
        'stars change to 19:3 permanently clears stale 19:2'
    )
    Standing.arm(senv, link_shift.api, after_shift)
    check(
        link_shift.kv['df.hg.b1'] == nil and link_shift.kv['df.hg.19.2'] == nil,
        'df.hg deleted after stars shift'
    )

    -- Returning later to 19:2 sees zero stale carry-over
    local w_return = make_tactical_world(
        link_shift.api,
        { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 },
        true
    )
    local d_return = assert(HGRuntime.open(senv, w_return.host), 'return to 19:2 after stars shift opens')
    check(not d_return.active(), 'returning to 19:2 after 19:3 does not revive stale flags')
end

-- Use the real packaged atlas. A two-star Thionville is Ornes, but the
-- region alone, the prior battle and the calendar cannot establish that.
local function test_field_preview_port()
    local rules = make_standing_env({})
    rules.standing = Standing
    local state = { region = 32, max_stars = 4, cur_stars = 2, depth = 3, holder = 'F2' }
    local handle, response
    local reads = 0
    local frame = {
        assert = assert,
        pcall = pcall,
        type = type,
        tonumber = tonumber,
        PGGame = {
            Get_Instance_Name = function()
                return 'CAMPAIGN_STRATEGIC_ALLIES_01'
            end,
            Get_Campaign_Game_Round = function()
                return 18
            end,
            Register_Network_Message_Handler = function(fn)
                handle = fn
            end,
            Client_Send_Network_Message = function(target, msg, data)
                response = { target, msg, data }
            end,
        },
        V2Engine = {
            Clear_Native_Recreate_Rules = function() end,
            Set_Native_Recreate_Rule = function() end,
            Get_Region_State = function(region)
                reads = reads + 1
                if region == 32 then
                    return state
                end
            end,
        },
        require = function(name)
            if name == 'MapScripts.V2_MarchRules' then
                return function()
                    return rules
                end
            elseif name == 'V2.Mechanics.depthData' then
                return rules.depthData
            elseif name == 'V2.Mechanics.depth' then
                return Depth
            end
            check(name == 'MapScripts.V2_Return')
        end,
    }
    local chunk = assert(loadfile('tools/lua/return/V2_MarchLaunch.lua'))
    setfenv(chunk, frame)
    chunk()
    frame.V2_ReturnRoute('modules', {})
    local post = assert(loadfile('tools/lua/V2_FieldPost.lua'))
    setfenv(post, frame)
    post()
    local msg = 'V2_FIELD_REQUEST'
    handle('V2_STAR_RECOVERY_REQ', '18:32:7')
    for _, bad in ipairs({ false, '17:32:7', '18:032:7', '18:32:7.', '18:32:1000000000', '18:999:7' }) do
        handle(msg, bad)
    end
    check(not response and reads == 0, 'stale or noncanonical selections never reach the engine')
    handle(msg, '18:32:7')
    check(reads == 1 and response and response[1] == true and response[2] == 'V2_FIELD_REPLY')
    check(response[3] == '18:32:7:3', 'echo only the selected request and confirmed depth')
    response = nil
    state.cur_stars = 3
    handle(msg, '18:32:8')
    state.depth, state.region = 2, 19
    handle(msg, '18:32:9')
    state = nil
    handle(msg, '18:32:10')
    check(reads == 4 and not response, 'silence on inconsistent, shifted or unavailable region state')
end

-- Replay the real campaign adapter, not just the region_state test port. In particular,
-- an unavailable read must not leave a packet in the next ticket or erase the trenches.
local function test_march_launch_region_state()
    local logs = {}
    local senv = make_standing_env(logs)
    senv.standing = Standing
    local seeded = seed_flag_and_trenches(senv)
    seeded.held_ground.fields['19:2'].holder = 'F1'
    local function resume(serial, reader, keep)
        local lk = make_kv_link(serial, logs)
        local frame = {
            V2Engine = {
                Clear_Native_Recreate_Rules = lk.api.clear,
                Set_Native_Recreate_Rule = lk.api.rule,
                Get_Region_State = reader,
            },
            require = function(name)
                if name == 'MapScripts.V2_MarchRules' then
                    return function()
                        return senv
                    end
                end
                check(name == 'MapScripts.V2_Return')
            end,
            assert = assert,
            pcall = pcall, -- No PGGame: a missing preview handler must leave Standing intact.
        }
        local chunk = assert(loadfile('tools/lua/return/V2_MarchLaunch.lua'))
        setfenv(chunk, frame)
        chunk()
        local post = assert(loadfile('tools/lua/V2_FieldPost.lua'))
        setfenv(post, frame)
        post()
        local rules = frame.V2_ReturnRoute('modules', lk.api)
        local next_state = rules.resume(rules, lk.api, Util.copy(seeded), true)
        Standing.arm(rules, lk.api, next_state)
        check(next_state.book.fields['19:2'] ~= nil, 'regional check must not erase works')
        check((next_state.held_ground.fields['19:2'] ~= nil) == keep, 'campaign book at ' .. serial)
        check((lk.kv['df.hg.b1'] ~= nil) == keep, 'campaign publication at ' .. serial)
    end
    local reads = 0
    resume(71, function(region)
        check(region == 19)
        reads = reads + 1
        return { region = region, depth = 2, max_stars = 4, cur_stars = 3, faction = 'ALLIED', holder = 'F1' }
    end, true)
    check(reads == 1, 'read only the region with held flags')
    resume(72, function()
        return { region = 19, depth = 2, holder = 'F2' }
    end, false)
    resume(73, function()
        return nil, 'ERR_UNAVAILABLE'
    end, false)
    check(has_log(logs, 'HG drop 19:2 reason=probe_error'))
    resume(74, nil, true)
    resume(75, function()
        return { region = 20, depth = 2, holder = 'F1' }
    end, false)
end

local function test_autoresolve_holder_and_quiet_star_retirement()
    -- Exercises saved-book retirement on auto-resolve depth shifts, quiet star shifts, and holder
    -- changes (never resurrected after save/load, trench history preserved) while ties keep flags.
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)
    seeded.held_ground.fields['19:2'].holder = 'F1'

    local function resume_with_state(saved_state, serial, cur_depth, cur_holder)
        local lk = make_kv_link(serial, logs)
        lk.api.region_state = function(reg)
            if reg == 19 then
                return { region = reg, depth = cur_depth, holder = cur_holder }
            end
            return { region = reg, depth = 2, holder = 'F1' }
        end
        local next_saved, ph = Standing.resume(senv, lk.api, Util.copy(saved_state), true)
        Standing.arm(senv, lk.api, next_saved)
        return next_saved, lk, ph
    end

    -- 1. Auto tie (depth=2, holder=F1 unchanged): keeps 19:2 in saved book + publishes df.hg.b1
    local after_tie, lk_tie = resume_with_state(seeded, 51, 2, 'F1')
    check(
        after_tie.held_ground.fields['19:2'] ~= nil
            and type(lk_tie.kv['df.hg.b1']) == 'string'
            and after_tie.book.fields['19:2'] ~= nil,
        'auto tie keeps 19:2 in saved book and trench history'
    )

    -- 2. Auto win (19:2 -> 19:3) then auto back (19:3 -> 19:2) + save/load: permanently retired
    local after_win, lk_win = resume_with_state(after_tie, 52, 3, 'F1')
    check(
        after_win.held_ground.fields['19:2'] == nil
            and lk_win.kv['df.hg.b1'] == nil
            and after_win.book.fields['19:2'] ~= nil
            and has_log(logs, 'HG drop 19:2 reason=depth_changed'),
        'auto win drops 19:2 from saved book while keeping trench history'
    )
    local after_back, lk_back = resume_with_state(after_win, 53, 2, 'F1')
    check(
        after_back.held_ground.fields['19:2'] == nil and lk_back.kv['df.hg.b1'] == nil,
        'return to 19:2 after save/load cannot resurrect retired flag'
    )

    -- 3. Auto loss (19:2 -> 19:1) and quiet star change (19:2 -> 19:4): permanently retire 19:2
    local after_loss = resume_with_state(seeded, 54, 1, 'F1')
    check(after_loss.held_ground.fields['19:2'] == nil, 'auto loss permanently retires 19:2')
    local after_quiet = resume_with_state(seeded, 55, 4, 'F1')
    check(after_quiet.held_ground.fields['19:2'] == nil, 'quiet star change permanently retires 19:2')

    -- 4. Change of holder (F1 -> F2) + flip back (F2 -> F1) after save/load: permanently retired
    local after_flip, lk_flip = resume_with_state(seeded, 56, 2, 'F2')
    check(
        after_flip.held_ground.fields['19:2'] == nil
            and lk_flip.kv['df.hg.b1'] == nil
            and after_flip.book.fields['19:2'] ~= nil
            and has_log(logs, 'HG drop 19:2 reason=holder_changed'),
        'holder change retires 19:2 from saved book while keeping trench history'
    )
    local after_flip_back = resume_with_state(after_flip, 57, 2, 'F1')
    check(after_flip_back.held_ground.fields['19:2'] == nil, 'holder flip-back cannot resurrect 19:2')

    -- 5. Direct tactical holder_mismatch check (even without strategic region_state probe)
    local logs_hm = {}
    local senv_hm = make_standing_env(logs_hm, true)
    local lk_hm = make_kv_link(58, logs_hm)
    lk_hm.kv['df.in'] = 'DF_58_1'
    lk_hm.kv['df.hg.19.2'] = HG.encode_packet('DF_58_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = 'F1',
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    local w_hm = make_tactical_world(
        lk_hm.api,
        { region = 19, depth = 2, instance = VERDUN_D1, previous = 0, defender = 'Faction2_Strategic' },
        true
    )
    local d_hm = assert(HGRuntime.open(senv_hm, w_hm.host), 'holder mismatch opens inactive')
    check(
        not d_hm.active() and has_log(logs_hm, 'HG skip 19:2 reason=holder_mismatch'),
        'tactical holder_mismatch fails closed with explicit skip log'
    )
end

local function test_decision_freeze_late_retake_duplicate_early_and_fallback()
    -- 1. Decision-time freeze protects against late post-decision recapture + duplicate/early callbacks
    local logs = {}
    local senv = make_standing_env(logs)
    local link = make_kv_link(61, logs)
    local fresh_state = Standing.resume(senv, link.api, nil, false)
    Standing.arm(senv, link.api, fresh_state)
    local ticket = fresh_state.ticket
    link.kv['df.in'] = nil
    local w =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, false)
    w.host.ticket = ticket
    w.clock_rem.value = 4
    local d = assert(HGRuntime.open(senv, w.host), 'Battle 1 opens for decision freeze test')

    -- Early callback during PRE_BATTLE must be ignored and logged
    d.on_decision('timer_complete')
    check(
        has_log(logs, 'HG freeze skip 19:2 reason=early phase=PRE_BATTLE') and link.kv['df.hg.end'] == nil,
        'early pre-battle decision callback is skipped without freezing'
    )

    -- Live battle: flip A1->F2 and G1->F1 at t=41, rem=4; freeze at t=45, rem=0
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    d.on_tick(41)
    w.cp_a1.team = w.p_f2.team
    w.cp_g1.team = w.p_f1.team
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_a1 })
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_g1 })
    check(
        has_log(logs, 'HG capture 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 t=41 rem=4 frozen=false')
            and has_log(logs, 'HG capture 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 t=41 rem=4 frozen=false')
            and link.kv['df.hg.end'] == nil,
        'live captures log battle/remaining time and wait for decision before writing df.hg.end'
    )
    d.on_tick(4)
    w.clock_rem.value = 0
    d.on_decision('timer_complete')
    check(
        has_log(logs, 'HG freeze 19:2 reason=timer_complete count=2 t=45 rem=0')
            and w.timer_state.active == false
            and w.timer_state.stopped == 1,
        'decision freezes count=2 at 00:00 and stops battle_timer'
    )
    local frozen_pkt = link.kv['df.hg.end']
    check(type(frozen_pkt) == 'string', 'decision writes frozen df.hg.end')

    -- Late hostile recapture of A1 during post-decision cease-fire/results screen + duplicate callback
    w.cp_a1.team = w.p_f1.team
    w.clock_rem.value = nil
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_a1 })
    d.on_decision('player_state:PlayerLost')
    check(
        has_log(logs, 'HG capture 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F1 t=45 rem=na frozen=true')
            and link.kv['df.hg.end'] == frozen_pkt,
        'late post-decision recapture is logged frozen=true and never overwrites df.hg.end'
    )

    -- on_close persists ONLY frozen snapshot without re-reading live CPs; Strategic stores count=2
    d.on_close()
    check(
        has_log(logs, 'HG close 19:2 frozen=true fallback=false count=2') and link.kv['df.hg.end'] == frozen_pkt,
        'on_close preserves frozen snapshot instead of re-reading late live CPs'
    )
    stage_trench_return(senv, link.kv, ticket, 19, 2, 17, 0)
    link.set_returned(true)
    local saved_after = Standing.resume(senv, link.api, fresh_state, true)
    check(
        has_log(logs, 'HG store 19:2 count=2 ticket=' .. saved_after.ticket)
            and saved_after.held_ground.fields['19:2'].flags.CAPTURE_POINT_ALLIED_01_000 == 'F2'
            and saved_after.held_ground.fields['19:2'].flags.CAPTURE_POINT_GERMAN_01_000 == 'F1',
        'Strategic stores both decision-time flags despite post-decision A1 recapture'
    )

    -- 2. Unobserved ending (e.g. human Cease Fire without state signal): honest fallback=true
    local logs_fb = {}
    local senv_fb = make_standing_env(logs_fb)
    local link_fb = make_kv_link(62, logs_fb)
    link_fb.kv['df.in'] = 'DF_62_1'
    local w_fb =
        make_tactical_world(link_fb.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, false)
    local d_fb = assert(HGRuntime.open(senv_fb, w_fb.host), 'unobserved fallback opens')
    d_fb.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    w_fb.cp_g1.team = w_fb.p_f1.team
    d_fb.on_close()
    check(
        has_log(logs_fb, 'HG close 19:2 frozen=false fallback=true count=1')
            and has_log(logs_fb, 'HG record 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 hq_fell=false')
            and type(link_fb.kv['df.hg.end']) == 'string',
        'unobserved ending falls back honestly with fallback=true without dropping flags'
    )

    -- 3. Terminal player states (ObjectStateChanged): WaitingForCeaseFire / Removed ignored; Added freezes
    local logs_ps = {}
    local senv_ps = make_standing_env(logs_ps)
    local link_ps = make_kv_link(63, logs_ps)
    link_ps.kv['df.in'] = 'DF_63_1'
    local w_ps =
        make_tactical_world(link_ps.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, false)
    local d_ps = assert(HGRuntime.open(senv_ps, w_ps.host), 'player state test opens')
    d_ps.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    w_ps.cp_a1.team = w_ps.p_f2.team
    local on_p = assert(w_ps.state_handlers[w_ps.p_f2], 'ObjectStateChanged bound on player')
    on_p({ Object = w_ps.p_f2, State = 'WaitingForCeaseFire', ChangeType = 'Added' })
    on_p({ Object = w_ps.p_f2, State = 'PlayerSurrendered', ChangeType = 'Removed' })
    on_p({ Object = w_ps.p_env, State = 'PlayerSurrendered', ChangeType = 'Added' })
    on_p({ Object = { id = 99999 }, State = 'PlayerLost', ChangeType = 'Added' })
    check(
        link_ps.kv['df.hg.end'] == nil,
        'non-terminal, Removed, and non-combatant player states do not freeze'
    )
    on_p({ Object = w_ps.p_f2, State = 'PlayerSurrendered', ChangeType = 'Added' })
    w_ps.cp_a1.team = w_ps.p_f1.team
    d_ps.on_close()
    check(
        has_log(logs_ps, 'HG freeze 19:2 reason=player_state:PlayerSurrendered count=1 t=0 rem=na')
            and has_log(logs_ps, 'HG close 19:2 frozen=true fallback=false count=1'),
        'PlayerSurrendered Added freezes immediately and protects against late recapture'
    )
end

local function test_unpackable_freeze_leaves_close_fallback()
    local logs = {}
    local senv = make_standing_env(logs)
    local link = make_kv_link(65, logs)
    link.kv['df.in'] = 'DF_65_1'
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }
    local w = make_tactical_world(link.api, field, false)
    local d = assert(HGRuntime.open(senv, w.host), 'unpackable freeze test opens')
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    w.cp_g1.team = w.p_f1.team
    field.previous = -1 -- invalid_previous at decision -> pkt == nil
    d.on_decision('timer_complete')
    d.on_decision('timer_complete')
    local skip_hits = 0
    for _, line in ipairs(logs) do
        if line == 'HG freeze skip 19:2 reason=unpackable phase=BATTLE' then
            skip_hits = skip_hits + 1
        end
    end
    check(skip_hits == 1, 'unpackable freeze logs skip once and leaves frozen=false')
    check(link.kv['df.hg.end'] == nil, 'unpackable freeze writes no empty/corrupt packet')
    field.previous = 0
    d.on_close()
    check(
        has_log(logs, 'HG close 19:2 frozen=false fallback=true count=1'),
        'on_close fallback saves owners after unpackable decision'
    )
    check(type(link.kv['df.hg.end']) == 'string', 'close fallback writes valid df.hg.end')
end

local function test_march_orders_decision_wrapper_and_same_vm_cleanup()
    local logs, senv, link, ticket, w = make_verdun_g1_case(64, false)
    local clock, obj_sigs, global_sigs = make_stock_timer_clock(), {}, {}
    local stock_calls, stock_args, freeze_before_stock = 0, {}, false
    local main_timer = clock.create()
    clock.start(main_timer, false, 45, function() end)
    ---@type table?
    local captured_spec = nil
    local env = make_march_orders_env(senv, link, w, clock, global_sigs, obj_sigs, function(spec)
        captured_spec = spec
    end)
    env.MapData.MainTimer = main_timer
    env.Get_Timer_Remaining_Time = function(t)
        return t == main_timer and 0 or nil
    end
    env.MainObjectiveTimerComplete = function(a, b)
        stock_calls = stock_calls + 1
        stock_args = { a, b }
        freeze_before_stock = has_log(logs, 'HG freeze 19:2 reason=timer_complete count=1 t=45 rem=0')
        return 'done', (b or 0) + 1
    end
    local chunk = assert(loadfile('tools/lua/return/V2_MarchOrders.lua'))
    setfenv(chunk, env)
    chunk()
    assert(captured_spec ~= nil, 'V2_MarchOrders captured HG spec')

    -- Open Battle 1 driver, advance to BATTLE, deactivate MainTimer as stock does before callback
    local d1 = assert(captured_spec.open(senv, link.api, w.host.game, w.host.locate, ticket))
    d1.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    d1.on_tick(45)
    clock.stop(main_timer)
    local r1, r2 = env.MainObjectiveTimerComplete('arg1', 6)
    check(
        stock_calls == 1
            and stock_args[1] == 'arg1'
            and stock_args[2] == 6
            and r1 == 'done'
            and r2 == 7
            and freeze_before_stock
            and env.MapData.MainTimer == main_timer,
        'MainObjectiveTimerComplete freezes before stock, forwards args/returns, and makes zero writes'
    )

    -- Even if observer throws, stock MainObjectiveTimerComplete is still called exactly once
    local d2 = assert(captured_spec.open(senv, link.api, w.host.game, w.host.locate, ticket))
    check(
        has_log(logs, 'HG close 19:2 frozen=true fallback=false count=1'),
        'reopen closes prior same-VM driver'
    )
    d2.on_decision = function()
        error('simulated observer fault')
    end
    local r3, r4 = env.MainObjectiveTimerComplete('arg2', 9)
    check(
        stock_calls == 2 and stock_args[1] == 'arg2' and r3 == 'done' and r4 == 10,
        'observer error still calls stock MainObjectiveTimerComplete exactly once'
    )
    d2.on_close()
end

local function make_hud_spy()
    local spy = { row1 = nil, row2 = nil, visible = nil, calls = 0, hide_calls = 0 }
    local misc = {
        ListBoxText_Set_Text = function(box, row, text, translate)
            check(
                box == 'designerTextListBox' and translate == (text:find('^TEXT_V2_FIELD_') ~= nil),
                'exact designerTextListBox contract'
            )
            spy.calls = spy.calls + 1
            if row == 'designerTextListBoxrow1' then
                spy.row1 = text
            elseif row == 'designerTextListBoxrow2' then
                spy.row2 = text
            elseif row == 'designerTextListBoxrow3' then
                spy.row3 = text
            else
                error('unexpected HUD row: ' .. tostring(row))
            end
        end,
        ListBoxText_Set_Hidden = function(group, hidden)
            check(
                group == 'designerTextGroup' and type(hidden) == 'boolean',
                'exact designerTextGroup contract'
            )
            spy.visible = not hidden
            if hidden then
                spy.hide_calls = spy.hide_calls + 1
            end
        end,
    }
    return spy, misc
end

local function make_hud_march_case(field, has_flag, human_is_f1, human_on_side_b)
    local logs = {}
    local senv = make_standing_env(logs, false)
    local link = make_kv_link(30, logs)
    local ticket = 'DF_HUD_1'
    link.kv['df.in'] = ticket
    if has_flag then
        local key = HG.kv_key(field.region, field.depth, HGData)
        link.kv[key] = HG.encode_packet(ticket, {
            region = field.region,
            depth = field.depth,
            instance = field.instance,
            previous = 0,
            hq_fell = false,
            flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        }, HGData)
    end
    local w = make_tactical_world(link.api, field, human_is_f1)
    local clock, global_sigs, obj_sigs = make_stock_timer_clock(), {}, {}
    local captured_spec, captured_deploy = nil, nil
    local env = make_march_orders_env(senv, link, w, clock, global_sigs, obj_sigs, function(spec)
        captured_spec = spec
    end, function(deploy_fn)
        captured_deploy = deploy_fn
    end)
    if human_on_side_b then
        env.MapData.SideAInfo, env.MapData.SideBInfo = env.MapData.SideBInfo, env.MapData.SideAInfo
    end
    local spy, misc = make_hud_spy()
    env.Misc = misc
    loader('tools/lua/return/V2_MarchOrders.lua', env)
    return {
        env = env,
        senv = senv,
        link = link,
        w = w,
        clock = clock,
        ticket = ticket,
        spec = assert(captured_spec, 'captured spec'),
        deploy_fn = assert(captured_deploy, 'captured deploy'),
        engine = env.V2Engine,
        spy = spy,
        misc = misc,
        global_sigs = global_sigs,
        obj_sigs = obj_sigs,
        logs = logs,
    }
end

local function run_march_offer_with_hud(c, field, attacking)
    local captured_notice = nil
    c.senv.deployment = {
        open = function(_, _, host)
            captured_notice = host.notice
            return {
                tick = function() end,
                answer = function() end,
                selection = function() end,
                close = function() end,
            }
        end,
    }
    local p_att = attacking and c.w.side_a.PlayerRef or c.w.side_b.PlayerRef
    local p_def = attacking and c.w.side_b.PlayerRef or c.w.side_a.PlayerRef
    local mhost = {
        guard = function()
            return true
        end,
        role = function()
            return p_att, p_def, attacking
        end,
        game = c.w.host.game,
        link = c.link.api,
        locate = c.w.host.locate,
    }
    local drv = assert(c.deploy_fn(c.senv, mhost, { target = field, standing = false }), 'deploy driver')
    return drv, assert(captured_notice, 'captured march notice')
end

local held_limit = 'Held: no works, 4 infantry, no tanks'
local held_verdun = held_limit .. ' | Attacking Verdun: Bois des Caures'

local function held_limit_case(mode, ours, attacker)
    local field = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    local c = make_hud_march_case(field, true, ours and not attacker, attacker)
    if attacker then
        -- P233f: a German human held A1, the French AI held G1.
        c.link.kv[HG.kv_key(19, 2, HGData)] = HG.encode_packet(c.ticket, {
            region = 19,
            depth = 2,
            instance = VERDUN_D1,
            previous = 0,
            hq_fell = false,
            flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2', CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        }, HGData)
    end
    if mode == 'accent' then
        local data = c.senv.depthData
        data.sites[data.routes[19].sites[2]].title = 'Test: Étrépilly'
    end
    return c
end

local function test_held_limit_before_fifth_order()
    local full = 'Held: 4/4 infantry, no works or tanks'
    for _, mode in ipairs({ 'human', 'opponent', 'accent', 'attacker' }) do
        local ours = mode ~= 'opponent'
        local attacker = mode == 'attacker'
        local c = held_limit_case(mode, ours, attacker)
        local d = assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
        local start = assert(c.spy.row1, 'opening limit')
        local calls = c.spy.calls
        local last
        for i = 1, 4 do
            if attacker then
                last = c.w.add_company(600 + i, c.w.p_f2, 'PIONEERS', -2100 - i, -4000, 0)
            else
                last = c.w.add_company(600 + i, c.w.p_f1, 'INFANTRY', 2100 + i, 4000, 16)
            end
            d.on_company()
            if i < 4 or not ours then
                check(c.spy.calls == calls and c.spy.row1 == start, 'no early warning or enemy count')
            end
        end
        local expected = mode == 'accent' and 'TEXT_V2_FIELD_DEFEND_19_2_FULL'
            or (attacker and full .. ' | Attacking Verdun: Bois des Caures')
            or (ours and full .. ' | Defending Verdun: Bois des Caures' or start)
        check(c.spy.row1 == expected and not c.spy.row2, 'warn on fourth company, before paying for fifth')
        calls = c.spy.calls
        d.on_tick(1)
        check(c.spy.calls == calls, 'unchanged limit does not repaint')
        last.x, last.y = -7000, -7000
        d.on_tick(1)
        check(c.spy.row1 == start, 'ordinary limit returns when a forward slot opens')
        d.on_close()
        check(not c.spy.visible, 'no lingering deployment notice')
    end
end

local function test_march_orders_held_hud_contract()
    -- Survey supplies field.defender; field.holder identifies a retaken sector.
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    -- 1) 1 restored flag, custom field, held-only: limit on row 1, row 2 untouched for stock goal, hides at Begin
    local c1 = make_hud_march_case(verdun, true, false)
    local d1 = assert(c1.spec.open(c1.senv, c1.link.api, c1.w.host.game, c1.w.host.locate, c1.ticket))
    check(
        c1.spy.row1 == held_verdun and c1.spy.row2 == nil and c1.spy.visible == true,
        'held-only custom field puts limit on row 1 and leaves row 2 to stock objective'
    )
    -- Late stock objective rewrite on row 2 must leave row 1 intact
    c1.misc.ListBoxText_Set_Text(
        'designerTextListBox',
        'designerTextListBoxrow2',
        'Capture ALL Control Points to Secure Region (3/6)',
        false
    )
    check(
        c1.spy.row1 == held_verdun
            and c1.spy.row2 == 'Capture ALL Control Points to Secure Region (3/6)'
            and c1.spy.visible == true,
        'late stock row 2 write preserves Held limit on row 1'
    )
    d1.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c1.spy.visible == false, 'held-only HUD hides at Begin')
    check(c1.w.spawn_attempts.count == 0, 'V2_MarchOrders makes zero Create_Object attempts')

    -- 2) 0 restored flags on custom field: HUD completely untouched
    local c0 = make_hud_march_case(verdun, false, false)
    local d0 = assert(c0.spec.open(c0.senv, c0.link.api, c0.w.host.game, c0.w.host.locate, c0.ticket))
    check(c0.spy.calls == 0 and c0.spy.visible == nil, 'no restored flags leaves HUD untouched')
    d0.on_close()

    -- 3) 1 restored flag on stock field, held-only: limit on row 1, row 2 untouched for stock goal, hides at Begin
    local stock_field = {
        region = 32,
        depth = 1,
        instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
        previous = 0,
        defender = 'Faction2_Strategic',
    }
    local c3 = make_hud_march_case(stock_field, true, true)
    local d3 = assert(c3.spec.open(c3.senv, c3.link.api, c3.w.host.game, c3.w.host.locate, c3.ticket))
    check(
        c3.spy.row1 == 'Held: no works, 4 infantry, no tanks' and c3.spy.row2 == nil and c3.spy.visible == true,
        'held-only stock field puts limit on row 1 and leaves row 2 to stock objective'
    )
    d3.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c3.spy.visible == false, 'held-only stock HUD hides at Begin')
end

local function test_held_before_native_title()
    local field = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    for _, mode in ipairs({ 'stock', 'missing', 'fault' }) do
        local c = make_hud_march_case(field, true, false)
        local data = c.senv.depthData
        data.sites[data.routes[19].sites[2]].title = 'Test: Étrépilly'
        if mode ~= 'stock' then
            local write = c.misc.ListBoxText_Set_Text
            c.misc.ListBoxText_Set_Text = function(box, id, ...)
                if id == 'designerTextListBoxrow1' and (...) == 'TEXT_V2_FIELD_ATTACK_19_2_HELD' then
                    if mode == 'missing' then
                        return false
                    end
                    error('title unavailable')
                end
                write(box, id, ...)
            end
        end
        local d = assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
        local expected = mode == 'stock' and 'TEXT_V2_FIELD_ATTACK_19_2_HELD' or held_limit
        check(c.spy.row3 == nil and c.spy.row2 == nil, 'neither stock goal nor timer touched')
        check(c.spy.visible and c.spy.row1 == expected, 'translated line or standalone limit')
        d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
        check(c.spy.visible == false, 'close even when translation unavailable')
    end
    for _, first in ipairs({ true, false }) do
        local c = make_hud_march_case(field, true, false)
        c.env.Phase01_ObjectiveObjects.Bonus_01 = { Obj = 'designerTextListBoxrow1' }
        c.engine.Get_Native_Recreate_Suppressed = function()
            return false
        end
        local function held()
            return assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
        end
        if first then
            -- A survey before the human is known can only show the rule.
            c.env.MapData.SideAInfo = nil
        end
        local d = first and held()
        if first then
            check(c.spy.row1 == held_limit, 'wait for reliable role')
        end
        local driver = c.deploy_fn(c.senv, {
            guard = function()
                return true
            end,
            role = function()
                return c.w.p_f2, c.w.p_f1, true
            end,
        }, { target = field, standing = true })
        if first then
            check(not driver, 'no competing native title while held')
        else
            check(driver and c.spy.row1 == 'Attacking Verdun: Bois des Caures', 'first native title')
            d = held()
            driver.close()
        end
        check(c.spy.visible and c.spy.row1 == held_verdun, 'limit takes priority')
        check(c.spy.row2 == nil, 'stock objective untouched')
        check(c.spy.row3 == nil, 'field and limit share first row without timer')
        c.misc.ListBoxText_Set_Text('designerTextListBox', 'designerTextListBoxrow3', '30:00', false)
        d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
        check(c.spy.visible == false, 'no title after Begin')
        check(c.spy.row3 == '30:00', 'Begin leaves the timer to stock')
    end
end

local function test_march_orders_held_march_hud()
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    local stock_field = {
        region = 32,
        depth = 1,
        instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
        previous = 0,
        defender = 'Faction2_Strategic',
    }
    -- 4) Custom field WITH live March offer on row2: Held keeps row1 even after March closes
    local c4 = make_hud_march_case(verdun, true, false)
    local d4 = assert(c4.spec.open(c4.senv, c4.link.api, c4.w.host.game, c4.w.host.locate, c4.ticket))
    local m4, show4 = run_march_offer_with_hud(c4, verdun, true)
    show4('Orders')
    check(
        c4.spy.row1 == held_verdun and c4.spy.row2 == 'Orders' and c4.spy.visible == true,
        'live March offer stays on row2 while Held limit stays on row1'
    )
    m4.close()
    check(
        c4.spy.row1 == held_verdun and c4.spy.row2 == '' and c4.spy.visible == true,
        'closing March clears stale row2 and keeps Held limit on row1 during Pre-Battle'
    )
    d4.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c4.spy.visible == false, 'combined custom HUD hides at Begin')

    -- Losing the only held flag before selecting a trench must not erase
    -- the field title bound for March or let its first notice revive the limit.
    local lost = make_hud_march_case(verdun, true, false)
    local held =
        assert(lost.spec.open(lost.senv, lost.link.api, lost.w.host.game, lost.w.host.locate, lost.ticket))
    local march, select_trench = run_march_offer_with_hud(lost, verdun, true)
    check(lost.spy.row1 == held_verdun and lost.spy.visible, 'held before first selection')
    lost.w.cp_g1.team = lost.w.p_f2.team
    held.on_capture({ CaptureEventType = 'Captured', Object = lost.w.cp_g1 })
    check(not lost.spy.visible, 'last flag flipped before selecting a trench')
    select_trench('Orders')
    check(
        lost.spy.visible and lost.spy.row1 == 'Attacking Verdun: Bois des Caures' and lost.spy.row2 == 'Orders',
        'March first selection after flag loss restores just the field title'
    )
    march.close()
    check(not lost.spy.visible, 'no carried limit after closing March')

    -- 5) Stock field WITH live March offer on row2: Held keeps row1 during and after March close
    local c5 = make_hud_march_case(stock_field, true, true)
    local d5 = assert(c5.spec.open(c5.senv, c5.link.api, c5.w.host.game, c5.w.host.locate, c5.ticket))
    local m5, show5 = run_march_offer_with_hud(c5, stock_field, true)
    show5('Orders')
    check(
        c5.spy.row1 == 'Held: no works, 4 infantry, no tanks'
            and c5.spy.row2 == 'Orders'
            and c5.spy.visible == true,
        'stock field with live March offer keeps Held limit on row1 and March on row2'
    )
    m5.close()
    check(
        c5.spy.row1 == 'Held: no works, 4 infantry, no tanks' and c5.spy.row2 == '' and c5.spy.visible == true,
        'closing March on stock field clears stale row2 and keeps Held limit on row1'
    )
    d5.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c5.spy.visible == false, 'combined stock HUD hides at Begin')
end

local function test_march_orders_held_title_both_seats()
    -- Both human seats (SideA/SideB) and both roles (Attacking/Defending) with field.attacker == nil:
    -- bind_march on stock_field sets nil title, then spec.open computes held_title, and hiding Held
    -- while March stays open reveals state.title on row1.
    local stock_field = {
        region = 32,
        depth = 1,
        instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
        previous = 0,
        defender = 'Faction2_Strategic',
    }
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    local thionville_d1 = {
        region = 32,
        depth = 2,
        instance = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916',
        previous = 0,
        defender = 'Faction2_Strategic',
    }
    local retaken = {}
    for k, v in pairs(verdun) do
        retaken[k] = v
    end
    retaken.holder = 'Faction2_Strategic'
    local seat_cases = {
        { field = retaken, human_f1 = true, want = 'Attacking Verdun: Bois des Caures' },
        { field = retaken, human_f1 = false, want = 'Defending Verdun: Bois des Caures' },
        { field = verdun, human_f1 = false, want = 'Attacking Verdun: Bois des Caures' },
        { field = verdun, human_f1 = true, want = 'Defending Verdun: Bois des Caures' },
        { field = thionville_d1, human_f1 = true, want = 'Attacking Thionville: Bezonvaux' },
        { field = thionville_d1, human_f1 = false, want = 'Defending Thionville: Bezonvaux' },
    }
    for _, sc in ipairs(seat_cases) do
        for _, on_b in ipairs({ false, true }) do
            local cs = make_hud_march_case(sc.field, true, sc.human_f1, on_b)
            local ms, show_s = run_march_offer_with_hud(cs, stock_field, true)
            show_s('Orders')
            local ds = assert(cs.spec.open(cs.senv, cs.link.api, cs.w.host.game, cs.w.host.locate, cs.ticket))
            check(cs.spy.row1 == held_limit .. ' | ' .. sc.want, 'held limit on row1 before hide')
            check(
                cs.spy.row3 == nil and cs.spy.row2 == 'Orders',
                'March, Held and heading coexist for both seats'
            )
            ds.on_phase('GAME_PHASE_TACTICAL_BATTLE')
            check(
                cs.spy.row1 == sc.want and cs.spy.row2 == 'Orders' and cs.spy.visible == true,
                'held_title matches actual human seat/role (' .. sc.want .. ', sideB=' .. tostring(on_b) .. ')'
            )
            ms.close()
            check(cs.spy.visible == false, 'March close hides after Held hide')
        end
    end
    -- Also verify SideAInfo == nil still checks SideBInfo (fixed index loop, no ipairs hole stop)
    local cn = make_hud_march_case(verdun, true, false, true)
    cn.env.MapData.SideAInfo = nil
    local mn, show_n = run_march_offer_with_hud(cn, stock_field, true)
    show_n('Orders')
    local dn = assert(cn.spec.open(cn.senv, cn.link.api, cn.w.host.game, cn.w.host.locate, cn.ticket))
    dn.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(
        cn.spy.row1 == 'Attacking Verdun: Bois des Caures' and cn.spy.row2 == 'Orders',
        'nil SideAInfo still resolves human player from SideBInfo'
    )
    mn.close()
end

local function veto_spy(host)
    local spy = { circles = {}, adds = 0, clears = 0 }
    host.clear_work_veto = function()
        spy.clears = spy.clears + 1
        if spy.no_clear then
            return nil, 'ERR_UNAVAILABLE'
        end
        spy.circles = {}
        return true
    end
    host.add_work_veto = function(x, y, r, mask)
        if spy.legacy_3arg and mask ~= nil then
            return nil, 'ERR_ARG_COUNT: Add_Work_Veto_Circle expects 3 arguments'
        end
        spy.adds = spy.adds + 1
        spy.circles[#spy.circles + 1] = { x = x, y = y, r = r, region_mask = mask }
        return true, #spy.circles
    end
    return spy
end

local function open_veto_case(c)
    return assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
end

local function test_work_veto_lifetime()
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }
    for _, seat in ipairs({ true, false }) do
        local c = make_hud_march_case(field, true, seat)
        local spy = veto_spy(c.w.host)
        c.engine.Clear_Work_Veto_Circles = c.w.host.clear_work_veto
        c.engine.Add_Work_Veto_Circle = c.w.host.add_work_veto
        c.link.kv['df.hg.19.2'] = HG.encode_packet(c.ticket, {
            region = 19,
            depth = 2,
            instance = VERDUN_D1,
            previous = 0,
            hq_fell = false,
            flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1', CAPTURE_POINT_ALLIED_01_000 = 'F2' },
        }, HGData)
        -- A flank magnet can lie well beyond its flag. The terrain bit still
        -- blocks a paid turn, but must not add a third native circle.
        c.w.add_magnet(501, -13100, 3400, 16, c.w.p_f2)
        local d = open_veto_case(c)
        check(not d.can_edit_work(-13100, 3400) and d.can_edit_work(-13099, 3400))
        check(spy.clears == 1 and spy.adds == 2 and #spy.circles == 2, 'two carried CPs only')
        check(has_log(c.logs, 'HG work veto count=2 radius=2200 sectors=2'))
        local seen = {}
        for _, zone in ipairs(spy.circles) do
            check(zone.r == 2200 and zone.y == zone.x * 2, 'actual CP centre and radius')
            seen[zone.x] = true
            check(not d.can_edit_work(zone.x + 2200, zone.y) and d.can_edit_work(zone.x + 2201, zone.y))
        end
        check(seen[-2000] and seen[2000], 'both owners')
        d.on_tick(1)
        d.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS')
        check(spy.adds == 2 and spy.clears == 1, 'registration not duplicated')
        d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
        check(#spy.circles == 0 and spy.clears == 2, 'released at combat start')
        d.on_close()
        check(spy.clears == 2)
    end
    local empty = make_hud_march_case(field, false, true)
    local spy = veto_spy(empty.w.host)
    empty.engine.Clear_Work_Veto_Circles = empty.w.host.clear_work_veto
    empty.engine.Add_Work_Veto_Circle = empty.w.host.add_work_veto
    local d = open_veto_case(empty)
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    d.on_close()
    check(spy.clears == 0 and spy.adds == 0, 'no veto API on a fresh field')
end

local function test_work_veto_restore()
    local logs, senv, _, _, w = make_verdun_g1_case(49, false)
    local spy = veto_spy(w.host)
    ---@type boolean?
    local busy = true
    w.host.is_restoring = function()
        return busy
    end
    local d = assert(HGRuntime.open(senv, w.host))
    d.on_tick(1)
    busy = nil
    d.on_tick(1)
    check(spy.adds == 0 and spy.clears == 0, 'pending or unreadable restoration stays clear')
    busy = false
    d.on_tick(1)
    check(spy.adds == 1 and spy.clears == 1, 'restoration complete')
    spy.no_clear = true
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(has_log(logs, 'HG fault veto_clear: no confirmation'))
    spy.no_clear = false
    d.on_close()
    check(spy.clears == 3 and #spy.circles == 0, 'retry failed release on close')
end

local function test_veto_rollback()
    for _, fault in ipairs({ 'throw', 'refuse', 'count', 'clear', 'missing' }) do
        local logs, senv, link, ticket, w = make_verdun_g1_case(50, false)
        link.kv['df.hg.19.2'] = HG.encode_packet(ticket, {
            region = 19,
            depth = 2,
            instance = VERDUN_D1,
            previous = 0,
            hq_fell = false,
            flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1', CAPTURE_POINT_ALLIED_01_000 = 'F2' },
        }, HGData)
        local spy = veto_spy(w.host)
        spy.no_clear = fault == 'clear'
        if fault == 'missing' then
            w.cp_g1.x = nil
        end
        local add = w.host.add_work_veto
        w.host.add_work_veto = function(...)
            local success, n = add(...)
            if n == 2 then
                if fault == 'throw' then
                    error('fault after write')
                end
                if fault == 'refuse' then
                    return nil, 'ERR_FULL'
                end
                if fault == 'count' then
                    return true, 1
                end
            end
            return success, n
        end
        local d = assert(HGRuntime.open(senv, w.host))
        d.on_tick(1)
        check(d.active() and #spy.circles == 0, 'no partial veto on ' .. fault)
        local reason = 'veto_add: CAPTURE_POINT_GERMAN_01_000'
        if fault == 'missing' then
            reason = 'veto_position: CAPTURE_POINT_GERMAN_01_000'
        elseif fault == 'clear' then
            reason = 'veto_clear: no confirmation'
        end
        check(has_log(logs, 'HG fault ' .. reason), table.concat(logs, ';'))
        for _, line in ipairs(logs) do
            check(not line:find('HG work veto count=', 1, true))
        end
        check(not d.can_edit_work(-2000, -4000), 'paid-turn backstop still works')
        d.on_close()
    end
end

local function test_missing_suppression_receipt()
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }
    local c = make_hud_march_case(field, true, false)
    local spy = veto_spy(c.w.host)
    c.engine.Clear_Work_Veto_Circles = c.w.host.clear_work_veto
    c.engine.Add_Work_Veto_Circle = c.w.host.add_work_veto
    local unavailable = true
    c.engine.Get_Native_Recreate_Suppressed = function()
        if not unavailable then
            return false
        end
        return nil, 'ERR_UNAVAILABLE'
    end
    check(not c.deploy_fn(c.senv, {}, { target = field, standing = true }))
    check(has_log(c.logs, 'DF unknown restoration 19:2'))
    local d = open_veto_case(c)
    local work = c.w.add_building(551, c.w.p_f1, 'FIRING_TRENCH_BASIC', 2900, 4000, 0)
    d.on_tick(1)
    d.on_work({ Object = work })
    check(spy.clears == 0 and #c.w.removed_works == 0, 'unknown receipt cannot arm veto or remove works')
    unavailable = false
    d.on_tick(1)
    check(spy.adds == 1, 'confirmed native fill enables work veto')
    d.on_close()
end

local function test_relief_completion_before_veto()
    local field = { region = 19, depth = 1, instance = VERDUN_D0, previous = 1 }
    local c = make_hud_march_case(field, true, true)
    local spy = veto_spy(c.w.host)
    c.engine.Clear_Work_Veto_Circles = c.w.host.clear_work_veto
    c.engine.Add_Work_Veto_Circle = c.w.host.add_work_veto
    c.engine.Get_Native_Recreate_Suppressed = function()
        return true
    end
    local filled, ready = 0, false
    c.senv.deployment = {
        open = function()
            filled = filled + 1
            return {
                restored = function()
                    return ready
                end,
                tick = function() end,
                close = function() end,
            }
        end,
    }
    local entry = { filled = true }
    local driver = assert(c.deploy_fn(c.senv, {
        guard = function()
            return true
        end,
        role = function()
            return c.w.p_f1, c.w.p_f2, true
        end,
        game = c.w.host.game,
        link = c.link.api,
        entry = entry,
    }, { target = field, standing = true, relief = true }))
    local d = open_veto_case(c)
    d.on_tick(1)
    check(filled == 0 and spy.adds == 0 and entry.deferred, 'deferred stock fill')
    driver.tick()
    d.on_tick(1)
    check(filled == 1 and spy.adds == 0, 'no veto during placement')
    ready = true
    d.on_tick(1)
    check(spy.adds == 1 and #spy.circles == 1, 'relief wrapper forwards restoration receipt')
    d.on_close()
    driver.close()
    check(#spy.circles == 0, 'released on direct close before combat')
end

local function test_march_orders_show_held_rollback()
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        attacker = 'Faction2_Strategic',
        defender = 'Faction1_Strategic',
    }
    -- 6) show_held render() throw rolls back state.title & state.held so March close hides cleanly at Begin
    local c6 = make_hud_march_case(verdun, true, false)
    local real_set_text = c6.misc.ListBoxText_Set_Text
    local fail_once = true
    c6.misc.ListBoxText_Set_Text = function(...)
        if fail_once then
            fail_once = false
            error('hud_set_text_failed')
        end
        return real_set_text(...)
    end
    local d6 = assert(
        c6.spec.open(c6.senv, c6.link.api, c6.w.host.game, c6.w.host.locate, c6.ticket),
        'open held ground'
    )
    local saw_fault = false
    for _, line in ipairs(c6.logs) do
        if line:find('HG fault notice:', 1, true) then
            saw_fault = true
        end
    end
    check(saw_fault and c6.spy.visible == nil, 'failed show_held logs fault and leaves group hidden')
    local m6, show6 = run_march_offer_with_hud(c6, verdun, true)
    show6('Orders')
    check(
        c6.spy.row1 == 'Attacking Verdun: Bois des Caures'
            and c6.spy.row2 == 'Orders'
            and c6.spy.visible == true,
        'rolled-back show_held does not replace custom heading during later March offer'
    )
    m6.close()
    check(c6.spy.visible == false, 'March close hides HUD instead of leaking stale held text into battle')
    d6.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c6.spy.visible == false and c6.w.spawn_attempts.count == 0, 'battle stays hidden with zero spawns')
end

local function test_dated_opening_flags()
    local logs = {}
    local env = make_standing_env(logs)
    local site = env.depthData.sites.opening
    local function visit(saved, age, previous, wanted, holder, mismatch)
        local map = assert(Depth.field(env.depthData, 32, 1, age, previous))
        local field = Carry.battle(CarryData, map, age, previous, Util)
        local link = make_kv_link(20, logs)
        local ticket = 'DF_7_2'
        local raw = HG.encode_packet(ticket, {
            region = 32,
            depth = 1,
            instance = saved,
            previous = 0,
            holder = holder or 'F2',
            hq_fell = false,
            flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        }, HGData)
        link.kv['df.in'], link.kv['df.hg.32.1'] = ticket, raw
        if mismatch then
            field.instance = site.instance
        end
        local w = make_tactical_world(link.api, field, true)
        local driver = assert(HGRuntime.open(env, w.host))
        check(driver.active() == wanted and w.cp_g1.team == (wanted and 1 or 2), 'opening ' .. saved)
        check(link.kv['df.hg.32.1'] == raw, 'ticket still names original appearance')
        driver.on_close()
    end
    visit(site.early, 12, 0, true)
    visit(site.instance, 15, 2, true)
    visit(site.late, 0, 0, true)
    visit(site.early, 18, 2, false, 'F1')
    visit(site.early, 18, 2, false, 'F2', true)
    visit(VERDUN_D0, 18, 2, false)
    visit(site.early .. '_1917', 18, 2, false)
end

-- The armies have traded places at Chateau-Thierry. The French return
-- to their captured German flag on a later appearance of the same field.
local function test_retaken_approach_flags()
    local logs = {}
    local env = make_standing_env(logs)
    local site = env.depthData.sites.chateauthierrya
    local survey = load_mod('V2/Survey.lua')
    local field = survey.locate(env, {
        field = function()
            return {
                fresh = true,
                campaign = true,
                confirmed = true,
                region = 16,
                depth = 1,
                year = 1916,
                age = 17,
                previous = 2,
                instance = site.late,
                attacker = 'Faction1_Strategic',
                defender = 'Faction2_Strategic',
            }
        end,
    })
    local function visit(saved, holder, wanted)
        local link = make_kv_link(21, logs)
        local ticket = 'DF_8_3'
        local raw = HG.encode_packet(ticket, {
            region = 16,
            depth = 1,
            instance = saved,
            previous = 1,
            holder = holder,
            hq_fell = false,
            flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        }, HGData)
        link.kv['df.in'], link.kv['df.hg.16.1'] = ticket, raw
        local w = make_tactical_world(link.api, field, false)
        local driver = assert(HGRuntime.open(env, w.host))
        check(driver.active() == wanted and w.cp_g1.team == (wanted and 1 or 2), 'retaken ' .. saved)
        driver.on_phase('GAME_PHASE_TACTICAL_BATTLE')
        driver.on_close()
        local closing = assert(HG.decode_packet(link.kv['df.hg.end'], ticket, HGData))
        check(closing.holder == 'F2' and closing.instance == site.late, 'current owner and appearance')
        check((closing.flags.CAPTURE_POINT_GERMAN_01_000 == 'F1') == wanted, 'actual flag at close')
        check(link.kv['df.hg.16.1'] == raw, 'prior closing appearance intact')
    end
    visit(site.instance, 'F2', true)
    visit(site.instance, 'F1', false)
    visit(site.parent, 'F2', false)
    visit(env.depthData.sites.soissonsa.instance, 'F2', false)
end

local function test_prebattle_queued_restore_capture_keeps_hud_notice()
    -- P233d/P233e regression: engine dispatches ObjectCaptureEvent asynchronously after
    -- restore_carried_cps() returns (still in PRE_BATTLE, t=0 rem=na), and stock's capture
    -- handler rewrites designerTextListBoxrow2 with the CP goal text. Keeping the held limit
    -- on row 1 leaves row 2 to stock so neither the queued capture nor late row-2 writes hide it.
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        defender = 'Faction1_Strategic',
    }
    local c = make_hud_march_case(verdun, true, false)
    c.link.kv['df.hg.19.2'] = HG.encode_packet(c.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2', CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    local d = assert(
        c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket),
        'open two-flag held ground'
    )
    check(
        c.spy.visible == true and c.spy.row1 == held_verdun and c.spy.row2 == nil,
        'initial Pre-Battle HUD puts plural limit on row 1 and leaves row 2 to stock'
    )
    -- Replay queued async ObjectCaptureEvent callbacks AND stock's late row-2 objective write
    for _, cp_name in ipairs({ 'CAPTURE_POINT_ALLIED_01_000', 'CAPTURE_POINT_GERMAN_01_000' }) do
        local cp = assert(c.w.host.game.Get_Object_By_Name(cp_name), 'carried CP ref')
        local reg = assert(c.obj_sigs[cp], 'registered capture signal')
        check(reg.sig == 'ObjectCaptureEvent', 'registered ObjectCaptureEvent')
        reg.fn({ CaptureEventType = 'Captured', Object = cp })
    end
    c.misc.ListBoxText_Set_Text(
        'designerTextListBox',
        'designerTextListBoxrow2',
        'Capture ALL Control Points to Secure Region (3/6)',
        false
    )
    check(
        has_log(c.logs, 'HG capture 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 t=0 rem=na frozen=false')
            and has_log(
                c.logs,
                'HG capture 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 t=0 rem=na frozen=false'
            ),
        'replayed P233d/e async restoration capture logs match real step4 lines'
    )
    check(
        c.spy.visible == true
            and c.spy.row1 == held_verdun
            and c.spy.row2 == 'Capture ALL Control Points to Secure Region (3/6)',
        'queued PRE_BATTLE ObjectCaptureEvent and late stock row-2 write keep row-1 limit visible'
    )
    d.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS')
    local cp_a1 = assert(c.w.host.game.Get_Object_By_Name('CAPTURE_POINT_ALLIED_01_000'), 'A1 ref')
    c.obj_sigs[cp_a1].fn({ CaptureEventType = 'Captured', Object = cp_a1 })
    check(c.spy.visible == true, 'EVENTS-phase capture also keeps Pre-Battle HUD visible')
    local m, show_offer = run_march_offer_with_hud(c, verdun, true)
    show_offer('Orders')
    check(
        c.spy.row1 == held_verdun and c.spy.row2 == 'Orders' and c.spy.visible == true,
        'live March offer stays on row 2 while Held limit stays on row 1'
    )
    m.close()
    check(
        c.spy.row1 == held_verdun and c.spy.row2 == '' and c.spy.visible == true,
        'closing March clears stale row 2 and keeps Held limit on row 1 during Pre-Battle'
    )
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(c.spy.visible == false, 'Begin battle hides Held Ground HUD cleanly')
    -- Strict ObjectStateIndexType mock control: unknown state names (e.g. Armor_Tank) must be refused
    local ok_bad, err_bad = pcall(assert_valid_object_state, 'Armor_Tank', false)
    check(
        not ok_bad and tostring(err_bad):find('unknown ObjectStateIndexType: Armor_Tank', 1, true) ~= nil,
        'strict state validator refuses unknown ObjectStateIndexType Armor_Tank'
    )
end

local function open_carried_a1_f2(logs)
    local senv = make_standing_env(logs, false)
    local link = make_kv_link(90, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }
    link.kv['df.in'] = 'DF_90_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_90_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    local w = make_tactical_world(link.api, field, false)
    local d = assert(HGRuntime.open(senv, w.host), 'carried A1=F2 battle opens')
    for i = 1, 5 do
        w.add_company(900 + i, w.p_f2, 'COMPANY_INFANTRY_GERMAN', -2100 - i, -4000, 4)
    end
    w.add_company(906, w.p_f2, 'COMPANY_GERMAN_A7V', -2200, -4000, 4)
    return w, d
end

local function test_relocate_order_no_target_and_recovery()
    local logs = {}
    local w, d = open_carried_a1_f2(logs)
    w.host.remove_work(32)
    local orig_by_name = w.host.game.Get_Object_By_Name
    local hide_hq = true
    w.host.game.Get_Object_By_Name = function(n)
        if hide_hq and n == 'GERMAN_COMMAND_TRNCH' then
            return nil
        end
        return orig_by_name(n)
    end

    d.on_company()
    for _ = 1, 12 do
        d.on_tick(1)
    end
    local inf_prefix = 'HG cap relocate unit=905 type=COMPANY_INFANTRY_GERMAN reason=cap count=4/4 '
    local tank_prefix = 'HG cap relocate unit=906 type=COMPANY_GERMAN_A7V reason=tank count=4/4 '
    check(count_log(logs, inf_prefix .. 'order=no_target') == 1, 'infantry logs no_target once without HQ/rear')
    check(count_log(logs, tank_prefix .. 'order=no_target') == 1, 'tank logs no_target once without HQ')
    check(#w.orders == 0, 'zero orders issued when no legal target exists')

    -- Once a legal rear trench and HQ exist, next cooldown tick requests orders and logs requested once.
    local rear = w.add_building(950, w.p_f2, 'FIRING_TRENCH_BASIC', 6000, 6000, 0)
    rear.states = { CanGarrison = true }
    rear.occ = { [w.p_f1] = 0, [w.p_f2] = 0 }
    rear.max_occ = 2
    hide_hq = false
    for _ = 1, 10 do
        d.on_tick(1)
    end
    check(count_log(logs, inf_prefix .. 'order=requested') == 1, 'infantry logs requested once target appears')
    check(count_log(logs, tank_prefix .. 'order=requested') == 1, 'tank logs requested once HQ appears')
    check(
        #w.orders == 2
            and w.orders[1].kind == 'MoveToLocation'
            and w.orders[2].kind == 'garrison'
            and w.orders[2].target == 950,
        'orders sent once targets appear'
    )
end

local function run_relocate_outcome_case(garrison_fn, move_fn, want_status, label)
    local logs = {}
    local w, d = open_carried_a1_f2(logs)
    w.host.server.Order_Company_Garrison_Trench = garrison_fn
    w.host.server.Order_Company_With_Target_Position = move_fn
    d.on_company()
    local inf_line = 'HG cap relocate unit=905 type=COMPANY_INFANTRY_GERMAN reason=cap count=4/4 order='
        .. want_status
    local tank_line = 'HG cap relocate unit=906 type=COMPANY_GERMAN_A7V reason=tank count=4/4 order='
        .. want_status
    check(count_log(logs, inf_line) == 1, label .. ': infantry order=' .. want_status)
    check(count_log(logs, tank_line) == 1, label .. ': tank order=' .. want_status)
end

local function test_relocate_order_rejected_errored_and_requested()
    run_relocate_outcome_case(nil, nil, 'rejected', 'missing order API')
    run_relocate_outcome_case(function()
        return false
    end, function()
        return false
    end, 'rejected', 'explicit false return')
    run_relocate_outcome_case(function()
        error('garrison failed')
    end, function()
        error('move failed')
    end, 'errored', 'order pcall error')
    run_relocate_outcome_case(function()
        return nil
    end, function()
        return nil
    end, 'requested', 'void nil return (unknown delivery)')
    run_relocate_outcome_case(function()
        return true
    end, function()
        return true
    end, 'requested', 'truthy return never claims delivery')
end

test_dated_opening_flags()
local function make_tactical_ai_vm(faction_name, start_supply, trench_cost, region_bits_at, region_name_of)
    local env = sandbox()
    local cur = start_supply
    local spawned = {}
    local function req_mod(name)
        if name == 'AI.TGWAI' then
            return true
        end
        return loader(mod_root .. name:gsub('%.', '/') .. '.lua', sandbox())
    end
    env.require = req_mod
    env.AIData = {
        AIPlayer = 1,
        OffensiveMode = false,
        Assets = { DefensiveTrenches = {}, ARTILLERY_HEAVY = {}, ARTILLERY_LIGHT = {}, SPUR = {} },
        MySpurs = {},
    }
    local function noop(...)
        return ...
    end
    env.InitializeAI = noop
    env.LoadGameplayData = noop
    env.OffenseManager = { Init = noop, Director = noop, ScoutCheck = noop, CoordinateAttackers = noop }
    env.DefenseManager = { AllocateDefenses = noop, AllocateTrenches = noop }
    env.AbilityManager = { LaunchAirMission = noop, RequestArtillery = noop }
    env.Misc = {
        IsObjectValid = function()
            return true
        end,
        GetObjectsInRadius = function()
            return {}
        end,
    }
    env.PreBattleManager = {
        PurchaseTrenches = function(...)
            return 0, ...
        end,
        Supplement = function()
            return 0
        end,
        GetBaseObjectType = function(_, asset)
            return asset
        end,
        SpawnAsset = function(_, _, asset)
            if cur < trench_cost then
                return nil
            end
            cur = cur - trench_cost
            local pos = asset.Position or { X = 0, Y = 0 }
            local obj = { x = pos.X, y = pos.Y, kind = asset.ObjectType, facing = asset.Facing or 0 }
            spawned[#spawned + 1] = obj
            return obj
        end,
    }
    env.PGGame = {
        Get_Player_Currency = function()
            return cur
        end,
        Get_Player_Faction = function()
            return faction_name
        end,
        Get_Object_Type_Cost = function()
            return trench_cost
        end,
        Get_Default_Attribute_Value = function(_, attr)
            if attr == 'TACTICALPRICE' then
                return trench_cost
            end
            return 0
        end,
        Get_Campaign_Date_Year = function()
            return 1916
        end,
        Get_Is_Campaign = function()
            return true
        end,
        Is_Object_In_State = function()
            return false
        end,
        Can_Build_Object_Type = function()
            return true
        end,
        Player_Has_Technology = function()
            return false
        end,
        Create_ObjectSet = function()
            return { items = {} }
        end,
        Collect_Objects_In_Range_Of_Point = function() end,
        ObjectSet_Values = function(set)
            local i = 0
            return function()
                i = i + 1
                return set.items[i]
            end
        end,
        Get_Object_Classification = function()
            return 'Building'
        end,
        Get_Object_Type_Name = function(o)
            return o.kind or 'FIRING_TRENCH_BASIC'
        end,
        Get_Object_X = function(o)
            return o.x
        end,
        Get_Object_Y = function(o)
            return o.y
        end,
        Get_Object_Facing = function(o)
            return o.facing or 0
        end,
        Get_Object_Owner_Player = function()
            return 1
        end,
        Get_Terrain_Region_Bits_At_Location = function(x, y)
            if type(region_bits_at) == 'function' then
                return region_bits_at(x, y)
            end
            return 0
        end,
        Get_Terrain_Region_Name = function(bit)
            if type(region_name_of) == 'function' then
                return region_name_of(bit)
            end
            return nil
        end,
        Is_Timer_Active = function()
            return false
        end,
        Stop_Timer = function() end,
    }
    env.PGServer = {
        Get_Current_Front_Age = function()
            return 1
        end,
        Get_Current_Front_Battle_Count = function()
            return 0
        end,
    }
    loader(mod_root .. 'AI/V2_BestAI_Tactical.lua', env)
    env.LoadGameplayData('AI.data.DefaultData')
    return env, spawned
end

local function verify_sender_to_receiver_seat(spec)
    local layout = {
        {
            ObjectType = 'FIRING_TRENCH_BASIC',
            Position = { X = spec.sector_x, Y = spec.sector_y },
            Facing = spec.facing,
        },
        {
            ObjectType = 'FIRING_TRENCH_BASIC',
            Position = { X = spec.circle_x, Y = spec.circle_y },
            Facing = spec.facing,
        },
        {
            ObjectType = 'FIRING_TRENCH_BASIC',
            Position = { X = spec.safe_x, Y = spec.safe_y },
            Facing = spec.facing,
        },
    }
    local function reg_bits(x, y)
        if x == spec.sector_x and y == spec.sector_y then
            return 2 ^ spec.sector_bit
        end
        return 2 ^ spec.adj_bit
    end
    local function reg_name(bit)
        if bit == spec.sector_bit then
            return spec.sector_name
        end
        if bit == spec.adj_bit then
            return spec.adj_name
        end
        return nil
    end
    local function count_blocked_and_safe(spawns)
        local blocked, safe = 0, 0
        for i = 1, #spawns do
            local s = spawns[i]
            if s.x == spec.safe_x and s.y == spec.safe_y then
                safe = safe + 1
            else
                blocked = blocked + 1
            end
        end
        return blocked, safe
    end
    -- Control run without Held Ground proves the AI picks a blocked candidate first (outer-sector/circle).
    local ctrl_env, ctrl_spawns = make_tactical_ai_vm(spec.ai_faction, 100, 40, reg_bits, reg_name)
    ctrl_env.PreBattleManager:PurchaseTrenches(1, 100, layout)
    local ctrl_blk, ctrl_safe = count_blocked_and_safe(ctrl_spawns)
    check(
        ctrl_blk == 1 and ctrl_safe == 0,
        spec.label .. ': control picks blocked first (blk=' .. ctrl_blk .. ' safe=' .. ctrl_safe .. ')'
    )

    -- Live Held Ground sender -> real V2_BestAI_Tactical receiver via default ai_context_enabled=true.
    local logs = {}
    local senv = make_standing_env(logs)
    local link = make_kv_link(91, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }
    link.kv['df.in'] = 'DF_91_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_91_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { [spec.cp_name] = spec.cp_owner },
    }, HGData)
    local w = make_tactical_world(link.api, field, spec.human_is_f1)
    local ai_env, ai_spawns = make_tactical_ai_vm(spec.ai_faction, 100, 40, reg_bits, reg_name)
    local delivered = 0
    w.host.server.Send_AI_Function_Call = function(player, fn, ctx)
        local expected_ai = spec.human_is_f1 and w.p_f2 or w.p_f1
        check(player == expected_ai and fn == 'V2_SetHeldGroundContext', spec.label .. ': target AI RPC')
        delivered = delivered + 1
        return ai_env[fn](ctx)
    end
    local d = assert(HGRuntime.open(senv, w.host), spec.label .. ': Held Ground opens')
    check(d.active() and delivered >= 1, spec.label .. ': sender delivered context by default')
    local stored = ai_env.V2_BestAI_GetHeldGroundContext()
    check(
        type(stored) == 'table'
            and stored.active == true
            and #stored.zones == 1
            and stored.zones[1].cp == spec.cp_name
            and stored.zones[1].x == spec.cp_x
            and stored.zones[1].y == spec.cp_y
            and stored.zones[1].radius == 2200
            and stored.blocked_regions[spec.sector_name] == true,
        spec.label .. ': receiver stored exact carried zone and sector'
    )
    ai_env.PreBattleManager:PurchaseTrenches(1, 100, layout)
    local hg_blk, hg_safe = count_blocked_and_safe(ai_spawns)
    check(hg_blk == 0 and hg_safe == 1, spec.label .. ': AI skips outer-sector + circle and builds legal site')
end

local function test_sender_to_ai_receiver_both_seats_and_veto_fallback()
    verify_sender_to_receiver_seat({
        label = 'seat1 F1-human/F2-AI',
        human_is_f1 = true,
        ai_faction = 'Faction2',
        cp_name = 'CAPTURE_POINT_GERMAN_01_000',
        cp_owner = 'F1',
        cp_x = 2000,
        cp_y = 4000,
        sector_x = -800,
        sector_y = 4000,
        sector_bit = 23,
        sector_name = 'Capturable_Region_German_01',
        circle_x = 4100,
        circle_y = 4000,
        safe_x = 6000,
        safe_y = 6500,
        adj_bit = 24,
        adj_name = 'Capturable_Region_German_02',
        facing = 270,
    })
    verify_sender_to_receiver_seat({
        label = 'seat2 F2-human/F1-AI',
        human_is_f1 = false,
        ai_faction = 'Faction1',
        cp_name = 'CAPTURE_POINT_ALLIED_01_000',
        cp_owner = 'F2',
        cp_x = -2000,
        cp_y = -4000,
        sector_x = 800,
        sector_y = -4000,
        sector_bit = 20,
        sector_name = 'Capturable_Region_Allied_01',
        circle_x = -4100,
        circle_y = -4000,
        safe_x = -6000,
        safe_y = -6500,
        adj_bit = 21,
        adj_name = 'Capturable_Region_Allied_02',
        facing = 90,
    })

    -- Even if AI RPC delivery throws, native work veto remains authoritative and clears cleanly at Battle.
    local logs = {}
    local senv = make_standing_env(logs)
    local link = make_kv_link(92, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }
    link.kv['df.in'] = 'DF_92_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_92_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    local w = make_tactical_world(link.api, field, false)
    local spy = veto_spy(w.host)
    w.host.server.Send_AI_Function_Call = function()
        error('simulated AI RPC delivery failure')
    end
    local d = assert(HGRuntime.open(senv, w.host), 'Held Ground still opens when AI RPC errors')
    check(d.active(), 'Held Ground stays active after AI RPC error')
    check(
        #spy.circles == 1
            and spy.circles[1].x == -2000
            and spy.circles[1].y == -4000
            and spy.circles[1].r == 2200
            and spy.circles[1].region_mask == 4,
        'authoritative native work veto + sector mask still armed despite AI RPC delivery failure'
    )
    check(d.can_edit_work(-2000, -4000) == false, 'paid-turn gate still blocks inside carried circle')
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(#spy.circles == 0 and spy.clears >= 2, 'native work veto still clears cleanly on Battle start')
end

local function make_ct_d2_seam_world(logs, legacy_3arg)
    local senv = make_standing_env(logs, false)
    local link = make_kv_link(93, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }
    link.kv['df.in'] = 'DF_93_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_93_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    local w = make_tactical_world(link.api, field, true)
    -- Chateau-Thierry d2 (lead 12:28): G1 at (-1800, -5320) bit 23; G2 bit 24; German_Home bit 27.
    w.cp_g1.x, w.cp_g1.y = -1800, -5320
    local ct_names = {
        [23] = 'Capturable_Region_German_01',
        [24] = 'Capturable_Region_German_02',
        [27] = 'Capturable_Region_German_Home',
    }
    local ct_bits = {
        ['-4280,-5320'] = 2 ^ 23,
        ['360,-5320'] = 2 ^ 24,
        ['520,-5320'] = 2 ^ 24,
        ['-1800,-5920'] = 2 ^ 27,
        ['-1800,-9000'] = 2 ^ 27,
    }
    w.host.game.Get_Terrain_Region_Name = function(bit)
        return ct_names[bit]
    end
    w.host.game.Get_Terrain_Region_Bits_At_Location = function(x, y)
        return ct_bits[tostring(x) .. ',' .. tostring(y)] or 0
    end
    local spy = veto_spy(w.host)
    spy.legacy_3arg = legacy_3arg == true
    local d = assert(HGRuntime.open(senv, w.host), 'CT d2 seam battle opens')
    return w, d, spy
end

local function test_chateau_thierry_d2_seam_and_schema6_fallback()
    -- Schema-7 4-arg sector+circle veto on exact Chateau-Thierry d2 seam (lead 12:28)
    local logs = {}
    local w, d, spy = make_ct_d2_seam_world(logs, false)
    check(has_log(logs, 'HG work veto count=1 radius=2200 sectors=1'), 'schema-7 logs sectors=1')
    check(
        #spy.circles == 1
            and spy.circles[1].x == -1800
            and spy.circles[1].y == -5320
            and spy.circles[1].r == 2200
            and spy.circles[1].region_mask == (2 ^ 23),
        'native veto passes exact G1 bit 23 only (never G2 bit 24 or German_Home bit 27)'
    )
    check(not d.can_edit_work(-4280, -5320), '(-4280,-5320) G1 sector-only blocked')
    check(not d.can_edit_work(360, -5320), '(+360,-5320) G2 circle-only blocked')
    check(d.can_edit_work(520, -5320), '(+520,-5320) G2 outside both legal')
    check(not d.can_edit_work(-1800, -5920), '(-1800,-5920) German_Home inside 2200u circle work-vetoed')
    check(d.can_edit_work(-1800, -9000), '(-1800,-9000) German_Home outside 2200u circle legal')

    -- German HQ unit deployment in German_Home at (-1800,-5920) stays safe/exempt from relocation
    w.add_company(970, w.p_f2, 'COMPANY_INFANTRY_GERMAN', -1800, -5920, 2 ^ 27)
    d.on_company()
    check(#w.orders == 0, 'German_Home HQ unit deployment never relocated by nearby G1 work circle')
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(#spy.circles == 0 and spy.clears >= 2, 'CT d2 veto cleared at Begin')

    -- Schema-6 3-arg fallback on ERR_ARG_COUNT keeps circle veto active cleanly with sectors=0
    local logs6 = {}
    local _, d6, spy6 = make_ct_d2_seam_world(logs6, true)
    check(has_log(logs6, 'HG work veto count=1 radius=2200 sectors=0'), 'schema-6 fallback logs sectors=0')
    check(
        #spy6.circles == 1 and spy6.circles[1].r == 2200 and spy6.circles[1].region_mask == nil,
        'schema-6 fallback arms 3-arg circle veto cleanly'
    )
    d6.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(#spy6.circles == 0, 'schema-6 fallback clears at Begin')
end

local function test_ai_receiver_malformed_blocked_regions()
    local ai_env = make_tactical_ai_vm('Faction2', 100, 40)
    -- Non-table blocked_regions degrades cleanly to an empty table.
    check(
        ai_env.V2_SetHeldGroundContext({ active = true, blocked_regions = 'invalid' }) == true,
        'malformed non-table blocked_regions accepted with empty table'
    )
    local s_bad = ai_env.V2_BestAI_GetHeldGroundContext()
    check(
        type(s_bad) == 'table' and type(s_bad.blocked_regions) == 'table' and next(s_bad.blocked_regions) == nil,
        'non-table blocked_regions normalizes to empty'
    )

    -- Mixed *_Home, empty/non-string keys, non-boolean values, and >16 valid entries.
    local raw = {
        Capturable_Region_German_Home = true,
        Capturable_Region_Allied_Home = true,
        [''] = true,
        [42] = true,
        Capturable_Region_German_02 = false,
        Capturable_Region_Allied_02 = 1,
        Capturable_Region_Allied_03 = 'true',
    }
    for i = 1, 18 do
        raw[string.format('Capturable_Region_Valid_%02d', i)] = true
    end
    check(
        ai_env.V2_SetHeldGroundContext({ active = true, blocked_regions = raw }) == true,
        'mixed blocked_regions normalized cleanly'
    )
    local stored = ai_env.V2_BestAI_GetHeldGroundContext()
    local regs = stored and stored.blocked_regions or {}
    check(regs.Capturable_Region_German_Home == nil, 'German_Home rejected by normalize_hg_regions')
    check(regs.Capturable_Region_Allied_Home == nil, 'Allied_Home rejected by normalize_hg_regions')
    check(regs[''] == nil and regs[42] == nil, 'empty and numeric keys rejected')
    check(
        regs.Capturable_Region_German_02 == nil
            and regs.Capturable_Region_Allied_02 == nil
            and regs.Capturable_Region_Allied_03 == nil,
        'false and non-boolean values rejected'
    )
    local count = 0
    for k, v in pairs(regs) do
        check(
            type(k) == 'string' and k:find('^Capturable_Region_Valid_') == 1 and v == true,
            'only valid non-Home true entries survive: ' .. tostring(k)
        )
        count = count + 1
    end
    check(count == 16, 'normalize_hg_regions enforces 16-entry cap (got ' .. tostring(count) .. ')')
    check(ai_env.V2_SetHeldGroundContext(nil) == false, 'nil clears receiver context')
    check(ai_env.V2_BestAI_GetHeldGroundContext() == nil, 'cleared receiver returns nil')
end

local function has_nobuild_state(obj)
    return type(obj) == 'table' and type(obj.states) == 'table' and obj.states.V2_HeldGroundNoBuild == true
end

local function test_nobuild_state_lifecycle_and_owner_flip()
    local logs = {}
    local senv = make_standing_env(logs, true)
    local link = make_kv_link(94, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 1, age = 17 }
    link.kv['df.in'] = 'DF_94_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_94_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
        },
    }, HGData)
    local w = make_tactical_world(link.api, field, false)
    local m_a1 = w.add_magnet(941, -2000, -4000, 4, w.p_f1)
    local spy = veto_spy(w.host)
    ---@type any
    local saved_setup = nil
    w.host.save_setup_state = function(v)
        saved_setup = v
    end
    w.host.read_setup_state = function()
        return saved_setup
    end
    local d = assert(HGRuntime.open(senv, w.host), 'nobuild state lifecycle opens')
    check(has_nobuild_state(w.cp_a1), 'A1 marked with V2_HeldGroundNoBuild')
    check(has_nobuild_state(w.cp_g1), 'G1 marked with V2_HeldGroundNoBuild')
    check(not has_nobuild_state(w.cp_a2), 'uncarried A2 unmarked')
    check(not has_nobuild_state(w.hq_f1), 'Allied HQ unmarked')
    check(not has_nobuild_state(w.hq_f2), 'German HQ unmarked')
    check(#spy.circles == 2, '2 server veto circles armed')
    check(not d.can_edit_work(-2000, -4000), 'A1 blocked for paid turn')
    check(not d.can_edit_work(2000, 4000), 'G1 blocked for paid turn')
    check(has_log(logs, 'HG nobuild state count=2'), 'logs nobuild state count=2')
    local snap1 = assert(type(saved_setup) == 'table' and saved_setup, 'plain setup snapshot persisted')
    check(snap1.version == 1, 'setup snapshot version=1')
    check(#snap1.cps == 2, 'setup snapshot carries 2 CPs')

    -- Live ownership flip on A1 during setup clears BOTH UI state and server veto for A1 only
    w.cp_a1.team = w.p_f1.team
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_a1 })
    check(not has_nobuild_state(w.cp_a1), 'A1 UI state cleared on flip')
    check(has_nobuild_state(w.cp_g1), 'G1 UI state preserved on A1 flip')
    check(#spy.circles == 1, 'server veto reduced to 1 circle')
    check(spy.circles[1].x == 2000, 'remaining server veto belongs to G1')
    check(d.can_edit_work(-2000, -4000) == true, 'A1 unblocked for paid turn')
    check(d.can_edit_work(2000, 4000) == false, 'G1 still blocked for paid turn')
    check(w.cp_a1.score == 800, 'A1 score restored to 800 on flip')
    check(m_a1.states.ReinforcementSpawnMagnet == true, 'A1 magnet unlocked on flip')
    local snap2 = assert(type(saved_setup) == 'table' and saved_setup, 'setup snapshot preserved')
    check(#snap2.cps == 1, 'setup snapshot trimmed to 1 CP')
    check(snap2.cps[1].cp == 'CAPTURE_POINT_GERMAN_01_000', 'remaining snapshot CP is G1')

    -- Flipping the last carried CP (G1) clears all vetoes, hides notice, and wipes snapshot
    w.cp_g1.team = w.p_f2.team
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_g1 })
    check(not has_nobuild_state(w.cp_g1), 'G1 UI state cleared on last flip')
    check(#spy.circles == 0, 'all server vetoes cleared on last flip')
    check(d.can_edit_work(2000, 4000) == true, 'G1 unblocked on last flip')
    check(w.cp_g1.score == 800, 'G1 score restored to 800 on last flip')
    check(#w.hidden_notices >= 1, 'HUD notice hidden on last flip')
    check(saved_setup == nil, 'setup snapshot wiped on last flip')
    d.on_close()
end

local function test_nobuild_state_skipped_when_unregistered()
    -- Kits that do not ship V2_HeldGroundState.xml (e.g. march.py) must never emit unknown-state calls.
    local logs = {}
    local senv = make_standing_env(logs, false)
    local link = make_kv_link(95, logs)
    local field = { region = 19, depth = 2, instance = VERDUN_D1, previous = 0, age = 17 }
    link.kv['df.in'] = 'DF_95_1'
    link.kv['df.hg.19.2'] = HG.encode_packet('DF_95_1', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    local w = make_tactical_world(link.api, field, true)
    local spy = veto_spy(w.host)
    local saved_setup = nil
    w.host.save_setup_state = function(v)
        saved_setup = v
    end
    w.host.read_setup_state = function()
        return saved_setup
    end
    w.host.is_campaign = function()
        return true
    end
    w.host.is_pre_battle = function()
        return true
    end
    w.host.live_region = function()
        return 19
    end
    w.host.live_instance = function()
        return VERDUN_D1
    end
    w.host.live_age = function()
        return 17
    end
    w.host.live_previous = function()
        return 0
    end
    w.host.game.Is_Object_State_String_Valid = function(st)
        return st ~= 'V2_HeldGroundNoBuild' and EngineMocks.VALID_OBJECT_STATES[st] == true
    end
    local orig_add, orig_rm = w.host.server.Add_Object_State, w.host.server.Remove_Object_State
    local bad_calls = 0
    w.host.server.Add_Object_State = function(o, st)
        if st == 'V2_HeldGroundNoBuild' then
            bad_calls = bad_calls + 1
            error('unknown ObjectStateIndexType: ' .. tostring(st))
        end
        return orig_add(o, st)
    end
    w.host.server.Remove_Object_State = function(o, st)
        if st == 'V2_HeldGroundNoBuild' then
            bad_calls = bad_calls + 1
            error('unknown ObjectStateIndexType: ' .. tostring(st))
        end
        return orig_rm(o, st)
    end
    local d = assert(HGRuntime.open(senv, w.host), 'opens cleanly without V2_HeldGroundState.xml')
    check(bad_calls == 0 and #spy.circles == 1 and type(saved_setup) == 'table', 'open skips state safely')
    d.on_close(true)
    local r = assert(HGRuntime.on_setup_load(senv, w.host), 'setup reload works without V2_HeldGroundState.xml')
    check(bad_calls == 0 and #spy.circles == 1, 'reload skips state safely while arming server veto')
    r.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    r.on_close(false)
    check(bad_calls == 0 and #spy.circles == 0, 'zero unknown V2_HeldGroundNoBuild calls across full lifecycle')
end

local function verify_setup_load_abort_and_negatives(c, spy, persisted, verdun)
    -- 4) Abort via On_Before_Cache_Tactical clears reloaded state cleanly without duplicate signal binds
    c.env.V2_HeldGround_SetupState = persisted
    c.env.Main_Load()
    check(has_nobuild_state(c.w.cp_g1) and #spy.circles == 1, 're-armed before abort')
    c.env._cache_cbs[1]()
    check(
        not has_nobuild_state(c.w.cp_g1) and #spy.circles == 0 and c.env.V2_HeldGround_SetupState == nil,
        'abort/close callback clears V2_HeldGroundNoBuild, vetoes, and setup global'
    )

    -- 5) Fresh-VM negative reload: open was NEVER called in this VM, yet stale setup state forces HUD hide
    local cf = make_hud_march_case(verdun, false, false)
    local spy_f = veto_spy(cf.w.host)
    cf.w.cp_g1.states = { V2_HeldGroundNoBuild = true }
    cf.env.MapData.MainTimer = {}
    cf.env.PG.IsLoad = true
    cf.env.V2_HeldGround_SetupState = persisted
    cf.env.Main_Load()
    check(
        not has_nobuild_state(cf.w.cp_g1)
            and #spy_f.circles == 0
            and cf.env.V2_HeldGround_SetupState == nil
            and cf.spy.hide_calls >= 1
            and cf.spy.visible == false
            and has_log(cf.logs, 'HG reload skip reason=not_pre_battle'),
        'fresh-VM post-Begin reload forces explicit HUD hide and clears stale state'
    )

    -- 6) Changed live CP ownership refuses reload re-apply
    cf.env.MapData.MainTimer = nil
    cf.w.cp_g1.team = cf.w.p_f2.team
    cf.w.cp_g1.states.V2_HeldGroundNoBuild = true
    cf.env.V2_HeldGround_SetupState = persisted
    cf.env.Main_Load()
    check(
        not has_nobuild_state(cf.w.cp_g1)
            and #spy_f.circles == 0
            and has_log(cf.logs, 'HG reload skip reason=owner_mismatch'),
        'changed live CP ownership refuses reload re-apply'
    )
end

local function make_reload_g1_case(verdun, human_is_f1, magnet_id)
    local c = make_hud_march_case(verdun, false, human_is_f1)
    local m = c.w.add_magnet(magnet_id, 2000, 4000, 16, c.w.p_env)
    m.states = { ReinforcementSpawnMagnet = false }
    c.w.cp_g1.team = c.w.p_f1.team
    c.w.cp_g1.score = 0
    veto_spy(c.w.host)
    return c, m
end

local function verify_reloaded_battle_direct_begin_and_recapture(verdun, persisted)
    -- Simulates real V2_FirstField direct Begin without PRE_BATTLE_EVENTS: stock_phase invokes
    -- V2_HeldGround.attach().on_phase('GAME_PHASE_TACTICAL_BATTLE', false) -> open_driver(true) -> open_hg.
    local c2, m2 = make_reload_g1_case(verdun, false, 952)
    local locate_calls = 0
    c2.spec.locate = function()
        return function()
            locate_calls = locate_calls + 1
            assert(not c2.env.PG.IsLoad, 'FirstField locate must never run on PG_Load')
            return verdun
        end
    end
    c2.env._stock_phase = function(data)
        c2.env._attached_hg.on_phase(data.PhaseName, false)
    end
    c2.env.PG.IsLoad = true
    c2.env.V2_HeldGround_SetupState = persisted
    c2.env.Main_Load()
    check(c2.env._sig_stats.reg == 0, 'fresh-VM Main_Load adds zero duplicate object signal handles')
    -- Calling persisted global signal dispatchers on reload driver must be a safe no-op.
    c2.env.V2_HeldGround_OnCompany()
    c2.env.V2_HeldGround_OnWork({})
    -- Direct jump to GAME_PHASE_TACTICAL_BATTLE (no PRE_BATTLE_EVENTS) must NOT kill reload driver.
    c2.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    check(locate_calls == 0, 'open_hg returns early on PG_Load without invoking FirstField locate')
    check(c2.w.cp_g1.score == 800, 'direct-Begin reloaded battle restores ScorePointValue=800')
    for _ = 1, 20 do
        c2.clock.fire_tick(false)
    end
    c2.w.cp_g1.team = c2.w.p_f2.team
    c2.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c2.w.cp_g1 })
    check(
        m2.states.ReinforcementSpawnMagnet == true
            and m2.owner == c2.w.p_f2
            and has_log(c2.logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=recapture elapsed=20'),
        'direct-Begin reloaded battle survives FirstField phase forward and unlocks magnet on recapture'
    )
    c2.env._cache_cbs[1]()
    check(c2.clock.stopped == 1, 'reloaded battle stops timer cleanly on close')
end

local function test_march_orders_setup_load_idempotence_abort_and_negatives()
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        age = 17,
        defender = 'Faction1_Strategic',
    }
    -- 1) Open fresh battle -> capture V2_HeldGround_SetupState -> simulate RAM wipe + load with PG.IsLoad=true
    local c = make_hud_march_case(verdun, true, false)
    local m_g1 = c.w.add_magnet(951, 2000, 4000, 16, c.w.p_f2)
    local spy = veto_spy(c.w.host)
    local d1 = assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
    local open_regs = c.env._sig_stats.reg
    check(has_nobuild_state(c.w.cp_g1), 'fresh open marks CP')
    check(c.w.cp_g1.score == 0, 'fresh open zeros CP score')
    check(m_g1.states.ReinforcementSpawnMagnet == false, 'fresh open locks flank magnet')
    check(open_regs > 0, 'fresh open registers top-level object signal dispatchers once')
    check(c.obj_sigs[c.w.cp_g1].fn == c.env.V2_HeldGround_OnCapture, 'uses top-level capture dispatcher')
    check(c.obj_sigs[c.w.p_f1].fn == c.env.V2_HeldGround_OnState, 'uses top-level state dispatcher')
    check(c.global_sigs.CompanyObjectCreated == c.env.V2_HeldGround_OnCompany, 'top-level company dispatcher')
    check(c.global_sigs.TrenchObjectCreated == c.env.V2_HeldGround_OnWork, 'top-level work dispatcher')
    local persisted = c.env.V2_HeldGround_SetupState
    check(type(persisted) == 'table', 'setup global saved')
    check(persisted.version == 1, 'setup global version=1')
    check(#persisted.cps == 1, 'setup global carries 1 CP')
    check(#spy.circles == 1, 'fresh veto armed')
    -- Simulate save-load into a fresh tactical VM: clear RAM vetoes, ObjectStates, HUD, and set PG.IsLoad=true
    c.w.cp_g1.states.V2_HeldGroundNoBuild = nil
    c.w.host.clear_work_veto()
    c.spy.visible = false
    c.spy.row1 = nil
    c.env._stock_phase = function(data)
        c.env._attached_hg.on_phase(data.PhaseName, false)
    end
    c.env.PG.IsLoad = true
    c.env.V2_HeldGround_SetupState = persisted
    c.env.Main_Load()
    check(has_nobuild_state(c.w.cp_g1), 'Main_Load re-applies V2_HeldGroundNoBuild on G1')
    check(not has_nobuild_state(c.w.cp_a1), 'Main_Load leaves uncarried A1 unmarked')
    check(#spy.circles == 1, 'Main_Load re-arms 1 veto circle')
    check(spy.circles[1].region_mask == 16, 'Main_Load re-arms G1 sector mask')
    check(c.spy.row1 == held_limit, 'Main_Load restores HUD notice without stale role')
    check(c.spy.visible == true, 'Main_Load shows HUD notice')
    check(#c.env._cache_cbs == 1, 'Main_Load registers 1 cache callback')
    check(c.env._sig_stats.reg == open_regs, 'Main_Load adds zero duplicate object signal handles')
    check(c.env._sig_stats.unreg == 0, 'same-VM reload handover preserves persisted object signals')
    check(has_log(c.logs, 'HG reload restore 19:2 count=1 states=1'), 'logs HG reload restore')

    -- 2) Twice-invoked Main_Load is idempotent with zero duplicate signals or vetoes
    c.env.Main_Load()
    check(has_nobuild_state(c.w.cp_g1), 'twice-invoked Main_Load keeps G1 marked')
    check(#spy.circles == 1, 'twice-invoked Main_Load keeps single veto circle')
    check(#c.env._cache_cbs == 1, 'twice-invoked Main_Load keeps single cache callback')
    check(c.env._sig_stats.reg == open_regs, 'twice-invoked Main_Load adds zero duplicate signals')
    check(c.env.V2_HeldGround_SetupState ~= nil, 'setup global preserved across reload')

    -- 3) Direct Begin through FirstField phase forward restores ScorePointValue=800 and unlocks magnet at 180s
    c.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    check(not has_nobuild_state(c.w.cp_g1), 'Begin clears V2_HeldGroundNoBuild')
    check(#spy.circles == 0, 'Begin clears vetoes')
    check(c.spy.visible == false, 'Begin hides HUD notice')
    check(
        type(c.env.V2_HeldGround_SetupState) == 'table' and c.env.V2_HeldGround_SetupState.phase == 'BATTLE',
        'Begin transitions snapshot to BATTLE phase for mid-battle reload'
    )
    check(c.w.cp_g1.score == 800, 'Begin restores ScorePointValue=800')
    check(m_g1.states.ReinforcementSpawnMagnet == false, 'magnet stays locked at Begin')
    for _ = 1, 179 do
        c.clock.fire_tick(false)
    end
    check(m_g1.states.ReinforcementSpawnMagnet == false, 'reloaded magnet still locked at 179 s')
    c.clock.fire_tick(false)
    check(m_g1.states.ReinforcementSpawnMagnet == true, 'reloaded magnet unlocks at 180 s')
    check(m_g1.owner == c.w.p_f1, 'reloaded magnet owner restored to CP owner')
    check(
        has_log(c.logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180'),
        'logs 180 s timer unlock on reloaded battle'
    )
    verify_reloaded_battle_direct_begin_and_recapture(verdun, persisted)
    verify_setup_load_abort_and_negatives(c, spy, persisted, verdun)
    d1.on_close()
end

local function test_march_orders_saveable_timer_and_selection_signals()
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        age = 17,
        defender = 'Faction1_Strategic',
    }
    local c = make_hud_march_case(verdun, true, false)
    local reg_order, unreg_handles = {}, {}
    local next_gid = 0
    c.env.Register_Global_Signal = function(sig, fn)
        next_gid = next_gid + 1
        local handle = { gid = next_gid, sig = sig, fn = fn }
        c.global_sigs[sig] = fn
        reg_order[sig] = handle
        return handle
    end
    c.env.Unregister_Global_Signal = function(handle)
        unreg_handles[#unreg_handles + 1] = handle
    end

    -- Battle timer must bind the load-time top-level global callback so SaveLoad preserves it.
    veto_spy(c.w.host)
    local d1 = assert(c.spec.open(c.senv, c.link.api, c.w.host.game, c.w.host.locate, c.ticket))
    d1.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    local timer_handle, timer_entry = next(c.clock.timers)
    check(
        timer_handle ~= nil
            and timer_entry ~= nil
            and type(c.env.V2_HeldGround_OnBattleTick) == 'function'
            and timer_entry.fn == c.env.V2_HeldGround_OnBattleTick,
        'battle timer uses load-time top-level global V2_HeldGround_OnBattleTick'
    )
    -- Restored stale timer handle after reload must stop itself cleanly without error.
    local stale = c.clock.create()
    c.clock.start(stale, true, 1.0, c.env.V2_HeldGround_OnBattleTick)
    local stopped_before = c.clock.stopped
    c.env.V2_HeldGround_OnBattleTick(nil, stale)
    check(c.clock.stopped == stopped_before + 1 and c.clock.timers[stale] == nil, 'stale battle timer retires')
    d1.on_close()

    -- Selection signals must bind load-time top-level globals and unregister on close.
    check(type(c.env.V2_March_OnSelect) == 'function', 'V2_March_OnSelect is top-level global')
    check(type(c.env.V2_March_OnUnselect) == 'function', 'V2_March_OnUnselect is top-level global')
    local drv = run_march_offer_with_hud(c, verdun, true)
    check(c.global_sigs.ObjectSelected == c.env.V2_March_OnSelect, 'ObjectSelected binds top-level global')
    check(
        c.global_sigs.ObjectUnselected == c.env.V2_March_OnUnselect,
        'ObjectUnselected binds top-level global'
    )
    drv.close()
    check(
        #unreg_handles == 2
            and unreg_handles[1] == reg_order.ObjectSelected
            and unreg_handles[2] == reg_order.ObjectUnselected,
        'MarchOrders unregisters both global selection handles on close'
    )

    -- Deploy failure must also unregister both global selection handles.
    unreg_handles = {}
    c.senv.deployment = {
        open = function()
            error('forced deploy failure')
        end,
    }
    local mhost = {
        guard = function()
            return true
        end,
        role = function()
            return c.w.side_a.PlayerRef, c.w.side_b.PlayerRef, true
        end,
        game = c.w.host.game,
        link = c.link.api,
        locate = c.w.host.locate,
    }
    local ok_fail = pcall(c.deploy_fn, c.senv, mhost, { target = verdun, standing = false })
    check(not ok_fail and #unreg_handles == 2, 'MarchOrders unregisters selection handles on deploy error')

    -- V2_Field timers must bind top-level global V2_FieldTick instead of an anonymous closure.
    local fenv = sandbox()
    local ftimers, fstopped = {}, {}
    fenv.require = function() end
    fenv.MapData = { SideAInfo = { TeamRef = 1 }, SideBInfo = { TeamRef = 2 } }
    fenv.Faction1Control = { ControlPointsIds = {} }
    fenv.Faction2Control = { ControlPointsIds = {} }
    fenv.Misc = { ListBoxText_Set_Text = function() end, ListBoxText_Set_Hidden = function() end }
    fenv.SetObjectiveText = function() end
    fenv.GamePhaseStarted_Handler = function(_) end
    fenv.VictoryCPCheck = function(_) end
    fenv.MainObjectiveTimerComplete = function() end
    fenv.ServerTacticalStrategicScriptEvent_Handler = function(_) end
    fenv.Create_Timer = function()
        return { id = #ftimers + 1 }
    end
    fenv.Start_Timer = function(t, _, _, fn)
        ftimers[#ftimers + 1] = { t = t, fn = fn }
    end
    fenv.Stop_Timer = function(t)
        fstopped[t] = true
    end
    local install_field = loader(mod_root .. 'MapScripts/V2_Field.lua', fenv)
    install_field({
        base = 'TEST',
        tag = 'TEST',
        intro = 'Test',
        begin = function(f)
            f.update = function() end
            f.after(5, function() end)
        end,
    })
    fenv.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    check(
        type(fenv.V2_FieldTick) == 'function'
            and #ftimers >= 2
            and ftimers[1].fn == fenv.V2_FieldTick
            and ftimers[2].fn == fenv.V2_FieldTick,
        'V2_Field timers use load-time top-level global V2_FieldTick'
    )
    local orphan = { id = 99 }
    fenv.V2_FieldTick(nil, orphan)
    check(fstopped[orphan] == true, 'V2_FieldTick stops unrecognized restored timer handles')
end

local function test_prebattle_reload_keeps_cap_work_removal_and_closing_packet()
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 2,
        age = 17,
        defender = 'Faction1_Strategic',
    }
    -- 1) Fresh battle opens and writes V2_HeldGround_SetupState (including ticket/previous/holder)
    local c1 = make_hud_march_case(verdun, true, true)
    veto_spy(c1.w.host)
    local d1 = assert(c1.spec.open(c1.senv, c1.link.api, c1.w.host.game, c1.w.host.locate, c1.ticket))
    local saved = assert(c1.env.V2_HeldGround_SetupState, 'fresh open writes setup state')
    check(
        saved.ticket == c1.ticket and saved.previous == 2 and saved.holder == 'F1',
        'setup state stores ticket'
    )
    d1.on_close(true)

    -- 2) Fresh VM reloads during Pre-Battle: cap, new-work removal, Pre-Battle ticks,
    -- 180 s lockout without double-tick, decision freeze, and df.hg.end must all work.
    local c2, m2 = make_reload_g1_case(verdun, true, 955)
    c2.w.add_building(501, c2.w.p_f1, 'FIRING_TRENCH_BASIC_ALLIES', 2000, 4000, 16)
    c2.env.PG.IsLoad = true
    c2.env.V2_HeldGround_SetupState = saved
    c2.env.Main_Load()

    -- Deploy 6 infantry + 1 tank onto carried G1 -> 2 excess infantry + 1 tank relocated!
    for i = 1, 6 do
        c2.w.add_company(600 + i, c2.w.p_f1, 'COMPANY_INFANTRY_FRENCH', 2000, 4000, 16)
    end
    c2.w.add_company(607, c2.w.p_f1, 'COMPANY_TANK_BRITISH_MARK_IV', 2000, 4000, 16)
    c2.env.V2_HeldGround_OnCompany()
    check(#c2.w.orders == 3, 'Pre-Battle reload enforces 4-infantry/0-tank cap on CompanyObjectCreated')

    -- Build a new illegal trench inside carried G1 after reload -> removed on Pre-Battle pause tick
    -- while baseline work 501 stays protected.
    c2.w.add_building(502, c2.w.p_f1, 'FIRING_TRENCH_BASIC_ALLIES', 2200, 4100, 16)
    c2.env.CTrenchPauseTimer()
    check(
        #c2.w.removed_works == 1 and c2.w.removed_works[1] == 502,
        'Pre-Battle reload removes illegal new work on CTrenchPauseTimer while preserving baseline'
    )

    -- Enter battle: CTrenchPauseTimer firing alongside V2_HeldGround_OnBattleTick must NEVER double-tick
    -- battle_elapsed (magnet must stay locked through 179 s and unlock only at 180 s).
    c2.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    for _ = 1, 179 do
        c2.env.CTrenchPauseTimer()
        c2.clock.fire_tick(false)
    end
    check(m2.states.ReinforcementSpawnMagnet == false, 'CTrenchPauseTimer does not double-tick battle lockout')
    c2.clock.fire_tick(false)
    check(
        m2.states.ReinforcementSpawnMagnet == true
            and has_log(c2.logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180'),
        'reloaded battle unlocks magnet at exact 180 s despite concurrent CTrenchPauseTimer'
    )

    -- Recapture G1 back to F2, freeze via MainObjectiveTimerComplete, verify post-freeze capture
    -- cannot overwrite df.hg.end, and close with frozen=true fallback=false.
    c2.w.cp_g1.team = c2.w.p_f2.team
    c2.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c2.w.cp_g1 })
    c2.env.MainObjectiveTimerComplete()
    check(
        has_log(c2.logs, 'HG freeze 19:2 reason=timer_complete count=0 t=180 rem=na'),
        'reloaded battle freezes closing ownership at MainObjectiveTimerComplete'
    )
    c2.w.cp_g1.team = c2.w.p_f1.team
    c2.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c2.w.cp_g1 })
    c2.env._cache_cbs[1]()
    local raw_end = c2.link.kv['df.hg.end']
    local pkt =
        assert(raw_end and HG.decode_packet(raw_end, c1.ticket, HGData), 'reload writes valid df.hg.end')
    check(
        pkt.region == 19
            and pkt.depth == 2
            and pkt.previous == 2
            and pkt.count == 0
            and not pkt.hq_fell
            and has_log(c2.logs, 'HG close 19:2 frozen=true fallback=false count=0'),
        'reloaded battle persists frozen df.hg.end without late recapture overwrite'
    )

    -- 3) Legacy save without ticket/previous/holder still loads cleanly and resolves ticket via df.in!
    local legacy_saved = {
        version = 1,
        active = true,
        phase = 'PRE_BATTLE',
        region = saved.region,
        depth = saved.depth,
        instance = saved.instance,
        side_a = saved.side_a,
        side_b = saved.side_b,
        cps = saved.cps,
    }
    local c3 = make_hud_march_case(verdun, false, true)
    c3.w.cp_g1.team = c3.w.p_f1.team
    c3.w.cp_g1.score = 0
    veto_spy(c3.w.host)
    c3.env.PG.IsLoad = true
    c3.env.V2_HeldGround_SetupState = legacy_saved
    c3.env.Main_Load()
    c3.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    c3.w.cp_g2.team = c3.w.p_f1.team
    c3.env._cache_cbs[1]()
    local raw_legacy = c3.link.kv['df.hg.end']
    local pkt_legacy =
        assert(raw_legacy and HG.decode_packet(raw_legacy, c3.ticket, HGData), 'legacy reload writes df.hg.end')
    check(
        pkt_legacy.count == 2 and pkt_legacy.flags.CAPTURE_POINT_GERMAN_02_000 == 'F1',
        'legacy setup reload carries new captures cleanly into df.hg.end'
    )
end

local function test_packed_hg_buckets_and_headroom()
    local logs = {}
    local senv = make_standing_env(logs)
    local book = HG.apply_snapshot(nil, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = 'F1',
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData, Util)
    book = HG.apply_snapshot(book, {
        region = 32,
        depth = 1,
        instance = 'FAR_20X25_MAP_02_000_ALLIED_1916',
        previous = 0,
        holder = 'F2',
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData, Util)
    local link = make_kv_link(99, logs)
    link.kv['df.hg.19.2'] = 'stale-legacy'
    HGRuntime.standing_publish(senv, link.api, 'DF_PK_1', book)
    check(link.kv['df.hg.19.2'] == nil, 'packed publish clears stale legacy key')
    check(type(link.kv['df.hg.b1']) == 'string' and link.kv['df.hg.b2'] == nil, 'two regions fit in df.hg.b1')

    -- Tactical open() reads carried flags directly from packed df.hg.b1.
    link.kv['df.in'] = 'DF_PK_1'
    local w =
        make_tactical_world(link.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local drv = assert(HGRuntime.open(senv, w.host))
    check(drv.active() and w.cp_a1.team == w.p_f2.team, 'open reads carried flags from df.hg.b1')

    -- Headroom cap: when <= 9 free slots remain, standing_publish pauses cleanly without filling KV.
    local store, count = {}, 0
    for i = 1, 311 do
        store['bg.' .. i] = 'v'
        count = count + 1
    end
    local cap_link = {
        KV_Get = function(k)
            return store[k], nil
        end,
        KV_Set = function(k, v)
            if store[k] == nil and count >= 320 then
                return nil, 'ERR_KV_REJECTED'
            end
            if store[k] == nil then
                count = count + 1
            end
            store[k] = v
            return true, nil
        end,
        KV_Del = function(k)
            if store[k] ~= nil then
                store[k] = nil
                count = count - 1
            end
            return true, nil
        end,
    }
    HGRuntime.standing_publish(senv, cap_link, 'DF_PK_2', book)
    check(store['df.hg.b1'] == nil and count == 311, 'HG publish preserves >= 10 spare KV slots')
end

local function test_soak02_prebattle_reload_closing_applied_on_return()
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)
    check(seeded.held_ground.fields['19:2'] ~= nil, 'seeded carried flag on 19:2')

    -- Simulate Pre-Battle reload: PG_Load skips Survey (no df.field/df.begin/df.end), while
    -- reloaded Held Ground runs the battle where defender recaptures G1 (count=0) and writes df.hg.end.
    local verdun = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        age = 18,
        defender = 'Faction1_Strategic',
    }
    local c1 = make_hud_march_case(verdun, true, false)
    c1.link.kv['df.in'] = seeded.ticket
    c1.link.kv['df.hg.19.2'] = HG.encode_packet(seeded.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = 'F1',
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    veto_spy(c1.w.host)
    local d1 = assert(c1.spec.open(c1.senv, c1.link.api, c1.w.host.game, c1.w.host.locate, seeded.ticket))
    local saved = assert(c1.env.V2_HeldGround_SetupState, 'prebattle snapshot')
    d1.on_close(true)

    local c2 = make_reload_g1_case(verdun, false, 961)
    c2.env.PG.IsLoad = true
    c2.env.V2_HeldGround_SetupState = saved
    c2.env.Main_Load()
    c2.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    -- Defender F2 recaptures G1 -> zero carried flags left
    c2.w.cp_g1.team = c2.w.p_f2.team
    c2.env.MainObjectiveTimerComplete()
    c2.env._cache_cbs[1]()
    local raw_end = assert(c2.link.kv['df.hg.end'], 'reloaded battle wrote df.hg.end')

    -- Strategic return with Is_Tactical_Return=true and NO Survey df.field (PG.IsLoad skipped Survey):
    local lr = make_kv_link(112, logs)
    lr.kv['df.hg.end'] = raw_end
    lr.set_returned(true)
    local after, phase = Standing.resume(senv, lr.api, Util.copy(seeded), true)
    check(phase:match('no closing record'), 'Survey skipped df.field on reload')
    check(
        after.held_ground.fields['19:2'] == nil,
        'SOAK-02: recaptured flag on Pre-Battle reload must be cleared on strategic return'
    )
    check(after.book.fields['19:2'] ~= nil, 'trench book preserved on Pre-Battle reload return')

    -- Positive case: new flag captured after Pre-Battle reload persists on strategic return
    local c3 = make_reload_g1_case(verdun, false, 963)
    c3.env.PG.IsLoad = true
    c3.env.V2_HeldGround_SetupState = saved
    c3.env.Main_Load()
    c3.env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    c3.w.cp_a1.team = c3.w.p_f2.team
    c3.env.MainObjectiveTimerComplete()
    c3.env._cache_cbs[1]()
    local lr2 = make_kv_link(113, logs)
    lr2.kv['df.hg.end'] = assert(c3.link.kv['df.hg.end'], 'reload wrote df.hg.end')
    lr2.set_returned(true)
    local after2 = Standing.resume(senv, lr2.api, Util.copy(seeded), true)
    local f19 = after2.held_ground.fields['19:2']
    check(
        f19 ~= nil and f19.flags.CAPTURE_POINT_ALLIED_01_000 == 'F2',
        'SOAK-02: newly captured flag after Pre-Battle reload persists on strategic return'
    )
end

local function test_soak03_midbattle_save_load_restores_driver_magnets_and_closing()
    local field = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 3,
        age = 18,
        defender = 'Faction1_Strategic',
    }
    local c1 = make_hud_march_case(field, true, true)
    veto_spy(c1.w.host)
    local opened =
        assert(c1.spec.open(c1.senv, c1.link.api, c1.w.host.game, c1.w.host.locate, c1.ticket), 'open b1')
    opened.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    -- Fight for 45 seconds before saving mid-battle
    for _ = 1, 45 do
        c1.clock.fire_tick(false)
    end
    local battle_saved = c1.env.V2_HeldGround_SetupState
    check(type(battle_saved) == 'table' and battle_saved.phase == 'BATTLE', 'SOAK-03: battle snapshot saved')

    -- Cold-reload mid-battle (MainTimer ~= nil => is_pre_battle() == false)
    local c2, m2 = make_reload_g1_case(field, true, 962)
    c2.env.MapData.MainTimer = {}
    c2.env.PG.IsLoad = true
    c2.env.V2_HeldGround_SetupState = Util.copy(battle_saved)
    c2.env.Main_Load()
    check(not has_nobuild_state(c2.w.cp_g1), 'mid-battle reload does not re-apply Pre-Battle state')
    check(m2.states.ReinforcementSpawnMagnet == false, 'magnet starts still locked at t=45s')
    -- Remaining 135 s (not full 180 s) unlocks the magnet!
    for _ = 1, 134 do
        c2.clock.fire_tick(false)
    end
    check(m2.states.ReinforcementSpawnMagnet == false, 'still locked at t=179s')
    c2.clock.fire_tick(false)
    check(
        m2.states.ReinforcementSpawnMagnet == true,
        'SOAK-03: magnet unlocks at t=180s after mid-battle reload'
    )
    -- Closing after mid-battle reload writes valid df.hg.end and clears snapshot
    c2.env.MainObjectiveTimerComplete()
    c2.env._cache_cbs[1]()
    local raw_end = c2.link.kv['df.hg.end']
    check(type(raw_end) == 'string' and HG.decode_packet(raw_end, c1.ticket, HGData) ~= nil, 'writes df.hg.end')
    check(c2.env.V2_HeldGround_SetupState == nil, 'battle snapshot cleared on close')

    -- Sub-case B: mid-battle reload + immediate recapture unlocks magnet right away
    local c3, m3 = make_reload_g1_case(field, true, 964)
    c3.env.MapData.MainTimer = {}
    c3.env.PG.IsLoad = true
    c3.env.V2_HeldGround_SetupState = Util.copy(battle_saved)
    c3.env.Main_Load()
    check(m3.states.ReinforcementSpawnMagnet == false, 'magnet locked before recapture')
    c3.w.cp_g1.team = c3.w.p_f2.team
    c3.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c3.w.cp_g1 })
    check(
        m3.states.ReinforcementSpawnMagnet == true,
        'SOAK-03: recapture unlocks magnet after mid-battle reload'
    )
end

local function make_return_launch_env(senv, lk, get_region_state, register_signal)
    local state = { frame_fn = nil }
    local env_rt = {
        PG = { IsLoad = false },
        PGGame = {
            Get_Instance_Name = function()
                return 'CAMPAIGN_STRATEGIC_ALLIES_01'
            end,
        },
        PG_Import = function(name)
            check(name == 'Libs.FrameUpdate', 'expected FrameUpdate import')
            return {
                Get_Registered_Funcs = function()
                    return state.frame_fn and { [state.frame_fn] = true } or {}
                end,
                Register_Function = function(fn)
                    state.frame_fn = fn
                end,
                Unregister_Function = function(fn)
                    if state.frame_fn == fn then
                        state.frame_fn = nil
                    end
                end,
            }
        end,
        Register_Global_Signal = register_signal,
        V2Engine = {
            Log = lk.api.Log,
            Get_Info = lk.api.Get_Info,
            Is_Tactical_Return = lk.api.Is_Tactical_Return,
            Consume_Tactical_Return = lk.api.Consume_Tactical_Return,
            KV_Get = lk.api.KV_Get,
            KV_Set = lk.api.KV_Set,
            KV_Del = lk.api.KV_Del,
            Set_Native_Recreate = function()
                return true
            end,
            Clear_Native_Recreate_Rules = lk.api.clear,
            Set_Native_Recreate_Rule = lk.api.rule,
            Get_Region_State = get_region_state,
        },
        require = function(name)
            if name == 'MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01' then
                return true
            end
            if name == 'MapScripts.V2_Return' then
                local c = assert(loadfile('tools/lua/return/V2_Return.lua'))
                setfenv(c, getfenv(2))
                return c()
            end
            if name == 'MapScripts.V2_MarchRules' then
                return function()
                    return senv
                end
            end
            if name == 'V2.Config' then
                return { enabled = true }
            end
            error('unexpected require: ' .. tostring(name))
        end,
        Main = function() end,
        print = function() end,
        assert = assert,
        error = error,
        ipairs = ipairs,
        next = next,
        pairs = pairs,
        pcall = pcall,
        select = select,
        string = string,
        table = table,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
    }
    local chunk = assert(loadfile('tools/lua/return/V2_MarchLaunch.lua'))
    setfenv(chunk, env_rt)
    chunk()
    return env_rt, state
end

local function test_soak02_reload_closing_negative_rejections()
    local logs = {}
    local senv = make_standing_env(logs)
    local seeded = seed_flag_and_trenches(senv)
    local function try_return(raw_end, seq)
        local lr = make_kv_link(seq, logs)
        lr.kv['df.hg.end'] = raw_end
        lr.set_returned(true)
        local after, phase = Standing.resume(senv, lr.api, Util.copy(seeded), true)
        check(phase:match('no closing record') ~= nil, 'negative case has no Survey df.field')
        return after
    end

    local untagged = HG.encode_packet(seeded.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        holder = 'F1',
        hq_fell = false,
        flags = {},
    }, HGData)
    check(
        try_return(untagged, 121).held_ground.fields['19:2'] ~= nil,
        'untagged closing packet rejected when field == nil'
    )

    local wrong_ticket = HG.encode_packet('DF_WRONG_TICKET', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        holder = 'F1',
        hq_fell = false,
        flags = {},
        reloaded = true,
    }, HGData)
    check(
        try_return(wrong_ticket, 122).held_ground.fields['19:2'] ~= nil,
        'wrong-ticket reload closing packet rejected when field == nil'
    )

    local bad_surface = HG.encode_packet(seeded.ticket, {
        region = 99,
        depth = 9,
        instance = 'UNKNOWN_LEAF',
        previous = 1,
        holder = 'F1',
        hq_fell = false,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        reloaded = true,
    }, HGData)
    local after_bad = try_return(bad_surface, 123)
    check(
        after_bad.held_ground.fields['19:2'] ~= nil and after_bad.held_ground.fields['99:9'] == nil,
        'unknown-surface reload closing packet rejected when field == nil'
    )
end

local function test_soak03_two_flag_recapture_retake_and_zero_carried_reload()
    local field = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 3,
        age = 18,
        defender = 'Faction1_Strategic',
    }
    -- 2-flag battle: recapture G1 early, then retake G1 before saving mid-battle
    local c1 = make_hud_march_case(field, false, true)
    c1.link.kv['df.hg.19.2'] = HG.encode_packet(c1.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 2,
        holder = 'F1',
        hq_fell = false,
        flags = {
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
            CAPTURE_POINT_GERMAN_02_000 = 'F1',
        },
    }, HGData)
    local m1_g1 = c1.w.add_magnet(971, 2000, 4000, 16, c1.w.p_env)
    local m1_g2 = c1.w.add_magnet(972, 0, 4000, 32, c1.w.p_env)
    veto_spy(c1.w.host)
    local opened =
        assert(c1.spec.open(c1.senv, c1.link.api, c1.w.host.game, c1.w.host.locate, c1.ticket), 'open 2-flag')
    opened.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(
        m1_g1.states.ReinforcementSpawnMagnet == false and m1_g2.states.ReinforcementSpawnMagnet == false,
        'both magnets locked at Begin'
    )
    for _ = 1, 30 do
        c1.clock.fire_tick(false)
    end
    c1.w.cp_g1.team = c1.w.p_f2.team
    c1.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c1.w.cp_g1 })
    check(
        m1_g1.states.ReinforcementSpawnMagnet == true and m1_g2.states.ReinforcementSpawnMagnet == false,
        'recaptured G1 unlocks immediately while G2 stays locked'
    )
    -- Retake G1 back to F1 before mid-battle save: snapshot must still exclude unlocked G1!
    c1.w.cp_g1.team = c1.w.p_f1.team
    c1.env.V2_HeldGround_OnCapture({ CaptureEventType = 'Captured', Object = c1.w.cp_g1 })
    local saved2 = assert(c1.env.V2_HeldGround_SetupState, '2-flag battle snapshot')
    check(
        #saved2.cps == 1 and saved2.cps[1].cp == 'CAPTURE_POINT_GERMAN_02_000',
        'battle snapshot persists only still-locked G2 after G1 early recapture and retake'
    )

    local c2 = make_hud_march_case(field, false, true)
    c2.senv.held_groundData.ai_context_enabled = true
    local m2_g1 = c2.w.add_magnet(973, 2000, 4000, 16, c2.w.p_f1)
    local m2_g2 = c2.w.add_magnet(974, 0, 4000, 32, c2.w.p_env)
    m2_g1.states.ReinforcementSpawnMagnet = true
    m2_g2.states.ReinforcementSpawnMagnet = false
    c2.w.cp_g1.team = c2.w.p_f1.team
    c2.w.cp_g2.team = c2.w.p_f1.team
    veto_spy(c2.w.host)
    c2.env.MapData.MainTimer = {}
    c2.env.PG.IsLoad = true
    c2.env.V2_HeldGround_SetupState = Util.copy(saved2)
    c2.env.Main_Load()
    check(
        m2_g1.states.ReinforcementSpawnMagnet == true and m2_g2.states.ReinforcementSpawnMagnet == false,
        'mid-battle reload keeps G1 unlocked and G2 locked'
    )
    local ai_call = c2.w.ai_calls[#c2.w.ai_calls]
    check(
        ai_call ~= nil
            and ai_call.fn == 'V2_SetHeldGroundContext'
            and ai_call.ctx.active == true
            and ai_call.ctx.locked_cps.CAPTURE_POINT_GERMAN_02_000 == true
            and not ai_call.ctx.locked_cps.CAPTURE_POINT_GERMAN_01_000,
        'mid-battle reload pushes AI context with only G2 locked'
    )
    check(has_log(c2.logs, 'HG reload restore 19:2 count=1 states=0'), 'logs retained live-locked count=1')
    for _ = 1, 150 do
        c2.clock.fire_tick(false)
    end
    check(m2_g2.states.ReinforcementSpawnMagnet == true, 'G2 unlocks at t=180s after reload')

    -- 0-carried-flag battle: mid-battle reload captures a flag after reload and writes :R df.hg.end
    local c0 = make_hud_march_case(field, false, true)
    veto_spy(c0.w.host)
    local d0 = assert(c0.spec.open(c0.senv, c0.link.api, c0.w.host.game, c0.w.host.locate, c0.ticket), 'open 0')
    d0.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    local snap0 = assert(c0.env.V2_HeldGround_SetupState, '0-flag battle snapshot')
    check(snap0.phase == 'BATTLE' and #snap0.cps == 0, '0-carried-flag battle saves empty cps BATTLE snapshot')
    local cr = make_hud_march_case(field, false, true)
    veto_spy(cr.w.host)
    cr.env.MapData.MainTimer = {}
    cr.env.PG.IsLoad = true
    cr.env.V2_HeldGround_SetupState = Util.copy(snap0)
    cr.env.Main_Load()
    check(has_log(cr.logs, 'HG reload restore 19:2 count=0 states=0'), 'logs count=0 on 0-flag reload')
    cr.w.cp_g1.team = cr.w.p_f1.team
    cr.env.MainObjectiveTimerComplete()
    cr.env._cache_cbs[1]()
    local dec = HG.decode_packet(cr.link.kv['df.hg.end'], c0.ticket, HGData)
    check(
        dec ~= nil and dec.reloaded == true and dec.flags.CAPTURE_POINT_GERMAN_01_000 == 'F1',
        '0-carried-flag mid-battle reload persists post-reload flag capture in df.hg.end'
    )
end

local function test_soak04_round_advance_reconciles_autoresolve_before_quiet_recovery()
    local logs = {}
    local senv = make_standing_env(logs)
    senv.standing = Standing
    local seeded = seed_flag_and_trenches(senv)
    local reg_depth, reg_holder = 2, 'F1'
    local lk = make_kv_link(115, logs)
    local signals = {}
    local env_rt, state = make_return_launch_env(senv, lk, function(rid)
        if rid == 19 then
            return {
                region = 19,
                depth = reg_depth,
                max_stars = 4,
                cur_stars = 5 - reg_depth,
                holder = reg_holder,
            }
        end
        return { region = rid, depth = 1, max_stars = 4, cur_stars = 4, holder = 'F2' }
    end, function(kind, fn)
        signals[kind] = (signals[kind] or 0) + 1
        signals['fn_' .. kind] = fn
        return kind
    end)
    -- Boot with saved state containing carried 19:2 flag
    env_rt.PG.IsLoad = true
    env_rt.V2_ReturnState = Util.copy(seeded)
    env_rt.Main()
    assert(state.frame_fn, 'frame registered')()
    check(
        signals.ServerStrategicGameRoundAdvanced == 1
            and type(signals.fn_ServerStrategicGameRoundAdvanced) == 'function',
        'SOAK-04: V2_Return registered ServerStrategicGameRoundAdvanced reconciliation hook'
    )
    check(env_rt.V2_ReturnState.held_ground.fields['19:2'] ~= nil and lk.kv['df.hg.b1'] ~= nil, '19:2 active')
    -- Auto-resolve moves 19:2 -> 19:3, then round advances (before quiet recovery returns 19:3 -> 19:2)
    reg_depth = 3
    signals.fn_ServerStrategicGameRoundAdvanced()
    check(
        env_rt.V2_ReturnState.held_ground.fields['19:2'] == nil and lk.kv['df.hg.b1'] == nil,
        'SOAK-04: stale 19:2 retired on round advance before quiet recovery'
    )
    check(env_rt.V2_ReturnState.book.fields['19:2'] ~= nil, 'trench book preserved during HG reconcile')

    -- Subsequent reload with hg_signals=true does not duplicate signal registrations;
    -- ownership change also retires carried flags immediately before quiet recovery.
    reg_depth, reg_holder = 2, 'F1'
    local seeded2 = Util.copy(seeded)
    seeded2.hg_signals = true
    lk.kv['df.in'] = nil
    env_rt.V2_ReturnState = seeded2
    env_rt.Main()
    assert(state.frame_fn, 'frame registered on reload')()
    check(lk.kv['df.in'] == env_rt.V2_ReturnState.ticket, 'reload armed df.in ticket')
    check(signals.ServerStrategicGameRoundAdvanced == 1, 'no duplicate signal registration on reload')
    reg_holder = 'F2'
    signals.fn_ServerStrategicRegionOwnershipChanged()
    check(
        env_rt.V2_ReturnState.held_ground.fields['19:2'] == nil and lk.kv['df.hg.b1'] == nil,
        'SOAK-04: ownership change signal retires stale carried flag immediately'
    )
end

local function test_soak04_reconcile_guards_and_signal_partial_registration()
    local logs = {}
    local senv = make_standing_env(logs)
    senv.standing = Standing
    local seeded = seed_flag_and_trenches(senv)
    local reg_depth, reg_holder = 2, 'F1'
    local lk = make_kv_link(118, logs)
    local counts, fns, mode = {}, {}, 'partial'
    local env_rt, state = make_return_launch_env(senv, lk, function(rid)
        if rid == 19 then
            return { region = 19, depth = reg_depth, holder = reg_holder }
        end
        return { region = rid, depth = 1, holder = 'F2' }
    end, function(kind, fn)
        counts[kind] = (counts[kind] or 0) + 1
        fns[kind] = fn
        if mode == 'partial' then
            if kind == 'ServerStrategicRegionOwnershipChanged' then
                return nil
            end
            if kind == 'ServerAITurnStart' then
                error('signal busy')
            end
        end
        return 'handle_' .. kind
    end)

    -- Partial registration: 1st succeeds, 2nd returns nil, 3rd throws -> only 1st recorded
    env_rt.PG.IsLoad = true
    env_rt.V2_ReturnState = Util.copy(seeded)
    env_rt.Main()
    assert(state.frame_fn, 'frame registered')()
    local sigs = env_rt.V2_ReturnState.hg_signals
    check(
        type(sigs) == 'table'
            and sigs.ServerStrategicGameRoundAdvanced == true
            and sigs.ServerStrategicRegionOwnershipChanged == nil
            and sigs.ServerAITurnStart == nil,
        'partial signal registration records only signals with truthy handle'
    )
    -- Next reload retries only failed signals without duplicating the 1st
    mode = 'ok'
    lk.kv['df.in'] = nil
    env_rt.Main()
    assert(state.frame_fn, 'frame registered on retry')()
    check(lk.kv['df.in'] == env_rt.V2_ReturnState.ticket, 'retry reload armed df.in ticket')
    check(
        counts.ServerStrategicGameRoundAdvanced == 1
            and counts.ServerStrategicRegionOwnershipChanged == 2
            and counts.ServerAITurnStart == 2,
        'retry registers only previously failed signals without duplicating registered ones'
    )

    -- Reconcile must bail when Is_Tactical_Return() == true or V2_ReturnPending ~= nil and preserve df.hg.end
    local pending_end = HG.encode_packet(env_rt.V2_ReturnState.ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        holder = 'F1',
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
        reloaded = true,
    }, HGData)
    lk.kv['df.hg.end'] = pending_end
    lk.set_returned(true)
    reg_depth = 3
    fns.ServerStrategicGameRoundAdvanced()
    check(
        lk.kv['df.hg.end'] == pending_end and env_rt.V2_ReturnState.held_ground.fields['19:2'] ~= nil,
        'V2_ReturnReconcile preserves df.hg.end when Is_Tactical_Return is true'
    )
    -- Direct standing_reconcile also refuses when df.hg.end is present or df.in mismatches
    local lk_reg = {
        KV_Get = lk.api.KV_Get,
        KV_Set = lk.api.KV_Set,
        KV_Del = lk.api.KV_Del,
        region_state = function()
            return { region = 19, depth = 3, holder = 'F1' }
        end,
    }
    check(
        HGRuntime.standing_reconcile(senv, lk_reg, env_rt.V2_ReturnState) == false
            and lk.kv['df.hg.end'] == pending_end,
        'standing_reconcile refuses while df.hg.end exists and never deletes it'
    )
    lk.kv['df.hg.end'] = nil
    local old_in = lk.kv['df.in']
    lk.kv['df.in'] = 'OTHER_TICKET'
    check(
        HGRuntime.standing_reconcile(senv, lk_reg, env_rt.V2_ReturnState) == false,
        'standing_reconcile refuses when df.in does not match state.ticket'
    )
    lk.kv['df.in'] = old_in
    lk.kv['df.hg.end'] = pending_end
    -- Pending frame guard: V2_ReturnPending ~= nil also blocks reconcile even if Is_Tactical_Return=false
    env_rt.Main()
    lk.set_returned(false)
    fns.ServerStrategicGameRoundAdvanced()
    check(
        lk.kv['df.hg.end'] == pending_end and env_rt.V2_ReturnState.held_ground.fields['19:2'] ~= nil,
        'V2_ReturnReconcile bails when V2_ReturnPending ~= nil'
    )
    -- Now let tactical return execute on frame: consumes df.hg.end cleanly!
    reg_depth = 2
    lk.set_returned(true)
    assert(state.frame_fn, 'pending frame executes')()
    local f19 = env_rt.V2_ReturnState.held_ground.fields['19:2']
    check(
        lk.kv['df.hg.end'] == nil and f19 ~= nil and f19.flags.CAPTURE_POINT_ALLIED_01_000 == 'F2',
        'deferred tactical return consumes unharmed df.hg.end on V2_ReturnFrame'
    )
end

test_retaken_approach_flags()
test_full_roundtrip_and_six_proving_logs()
test_relief_completion_before_veto()
test_missing_suppression_receipt()
test_work_veto_lifetime()
test_work_veto_restore()
test_veto_rollback()
test_symmetric_ai_early_recapture_zero_magnet_and_legacy_save()
test_standing_refusal_and_mismatch()
test_standing_kv_fault_isolation()
test_march_orders_stock_timer_and_fault_logging()
test_area_markers_enemy_relocation_nobuild_and_paid_turn_gate()
test_deferred_nobuild_during_deep_front_restore()
test_restore_failure_latches_and_positive_readiness()
test_baseline_failure_latches_removal_and_protects_non_trench()
test_differing_approach_swapped_roles_and_tank_passable_fallback()
test_save_reload_tie_in_between_and_stars_change_invalidation()
test_field_preview_port()
test_march_launch_region_state()
test_autoresolve_holder_and_quiet_star_retirement()
test_decision_freeze_late_retake_duplicate_early_and_fallback()
test_unpackable_freeze_leaves_close_fallback()
test_march_orders_decision_wrapper_and_same_vm_cleanup()
test_held_limit_before_fifth_order()
test_march_orders_held_hud_contract()
test_held_before_native_title()
test_march_orders_held_march_hud()
test_march_orders_held_title_both_seats()
test_march_orders_show_held_rollback()
test_prebattle_queued_restore_capture_keeps_hud_notice()
test_relocate_order_no_target_and_recovery()
test_relocate_order_rejected_errored_and_requested()
test_sender_to_ai_receiver_both_seats_and_veto_fallback()
test_chateau_thierry_d2_seam_and_schema6_fallback()
test_ai_receiver_malformed_blocked_regions()
test_nobuild_state_lifecycle_and_owner_flip()
test_nobuild_state_skipped_when_unregistered()
test_march_orders_setup_load_idempotence_abort_and_negatives()
test_march_orders_saveable_timer_and_selection_signals()
test_prebattle_reload_keeps_cap_work_removal_and_closing_packet()
test_packed_hg_buckets_and_headroom()
test_soak02_prebattle_reload_closing_applied_on_return()
test_soak02_reload_closing_negative_rejections()
test_soak03_midbattle_save_load_restores_driver_magnets_and_closing()
test_soak03_two_flag_recapture_retake_and_zero_carried_reload()
test_soak04_round_advance_reconciles_autoresolve_before_quiet_recovery()
test_soak04_reconcile_guards_and_signal_partial_registration()
check(
    #unexpected_state_queries == 0,
    'zero unknown ObjectStateIndexType queries during runtime suite: '
        .. table.concat(unexpected_state_queries, ',')
)
print('test_held_ground_runtime: PASS')
