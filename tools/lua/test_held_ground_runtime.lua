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
local Standing = load_mod('V2/V2_Front_Standing.lua')
local Settlement = load_mod('V2/Settlement.lua')
local HGData = load_mod('V2/Mechanics/held_groundData.lua')
local HG = load_mod('V2/Mechanics/held_ground.lua')
local HGRuntime = load_mod('V2/V2_HeldGround.lua')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
local VERDUN_D0 = 'V2_VERDUN_D0_VILLE_DEVANT_CHAUMONT_1916'

local function make_standing_env(logs)
    local cfg = Util.copy(Config)
    cfg.enabled = true
    local ddata = CampaignFields(Util.copy(DepthData))
    return {
        rt = { config = cfg, core = Core, store = Store, util = Util, log = Log },
        depth = Depth,
        depthData = ddata,
        carry = Carry,
        carryData = CarryData,
        ground = GroundBook,
        settlement = Settlement,
        held_ground = HG,
        held_groundData = HGData,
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

local function make_tactical_world(kv_api, field, human_is_f1)
    local p_f1, p_f2, p_env =
        { faction = 'Faction1', team = 1 }, { faction = 'Faction2', team = 2 }, { faction = 'Env' }
    local objects_by_name, objects_by_id = {}, {}
    local magnets, companies = {}, {}
    local orders, ai_calls, hud_lines, attr_history = {}, {}, {}, {}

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
    local cp_a1 = reg_obj({ id = 11, name = 'CAPTURE_POINT_ALLIED_01_000', team = 1, score = 800 })
    local cp_a2 = reg_obj({ id = 12, name = 'CAPTURE_POINT_ALLIED_02_000', team = 1, score = 800 })
    local cp_g1 = reg_obj({ id = 21, name = 'CAPTURE_POINT_GERMAN_01_000', team = 2, score = 800 })
    local cp_g2 = reg_obj({ id = 22, name = 'CAPTURE_POINT_GERMAN_02_000', team = 2, score = 800 })

    local rear_f1 = reg_obj({
        id = 31,
        owner = p_f1,
        x = 500,
        y = -9000,
        mask = 1,
        occ = 0,
        max_occ = 2,
    })
    local rear_f2 = reg_obj({
        id = 32,
        owner = p_f2,
        x = 500,
        y = 9000,
        mask = 2,
        occ = 0,
        max_occ = 2,
    })
    local buildings = { rear_f1, rear_f2 }

    local side_a = {
        PlayerRef = human_is_f1 and p_f1 or p_f2,
        TeamRef = human_is_f1 and 1 or 2,
        CPoints = { CPointsOwned = 2, CPointsMax = 4 },
    }
    local side_b = {
        PlayerRef = human_is_f1 and p_f2 or p_f1,
        TeamRef = human_is_f1 and 2 or 1,
        CPoints = { CPointsOwned = 2, CPointsMax = 4 },
    }
    local f1_ctrl = {
        ControlPointsIds = {
            a1 = { name = cp_a1.name, obj_ref = cp_a1, lost = false },
            a2 = { name = cp_a2.name, obj_ref = cp_a2, lost = false },
        },
    }
    local f2_ctrl = {
        ControlPointsIds = {
            g1 = { name = cp_g1.name, obj_ref = cp_g1, lost = false },
            g2 = { name = cp_g2.name, obj_ref = cp_g2, lost = false },
        },
    }

    local mask_at = {}
    local function set_pos_mask(x, y, mask)
        mask_at[tostring(x) .. ',' .. tostring(y)] = mask
    end
    set_pos_mask(500, -9000, 1)
    set_pos_mask(500, 9000, 2)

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
        hud = {
            add = function(text)
                hud_lines[#hud_lines + 1] = text
                return 'row3'
            end,
            set = function(_, text)
                hud_lines[#hud_lines + 1] = text
            end,
            show = function() end,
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
                return o.states and o.states[st] == true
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
            Get_Trench_Occupation = function(o)
                return o.occ
            end,
            Get_Trench_Max_Occupation = function(o)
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
                o.states = o.states or {}
                o.states[st] = false
            end,
            Add_Object_State = function(o, st)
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
        hud_lines = hud_lines,
        attr_history = attr_history,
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

local function has_log(logs, needle)
    for _, line in ipairs(logs) do
        if line == needle then
            return true
        end
    end
    return false
end

local function test_full_roundtrip_and_six_proving_logs()
    local logs = {}
    local senv = make_standing_env(logs)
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

    -- Campaign return -> consumes df.hg.end into durable state.held_ground
    link1.kv['df.in'] = nil
    link1.set_returned(true)
    local returned, rphase = Standing.resume(senv, link1.api, state, true)
    check(rphase ~= 'load' and rphase ~= 'fresh', 'tactical return detected')
    check(has_log(logs, 'HG store 19:2 count=1 ticket=' .. returned.ticket), 'proving log 2: HG store')
    check(link1.kv['df.hg.end'] == nil, 'df.hg.end consumed')

    -- Cold reload (simulating named save before Battle 2 + full restart with fresh RAM KV)
    local link2 = make_kv_link(9, logs)
    local reloaded, lphase = Standing.resume(senv, link2.api, Util.copy(returned), true)
    check(lphase == 'load', 'cold reload phase')
    Standing.arm(senv, link2.api, reloaded)
    check(type(link2.kv['df.hg.19.2']) == 'string', 'reloaded campaign published df.hg.19.2')

    -- Battle 2 on Verdun 19:2 (previous = 1)
    local b2 =
        make_tactical_world(link2.api, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, true)
    local m_g1 = b2.add_magnet(501, 2000, 4000, 16, b2.p_f2) -- bit 4 = Capturable_Region_German_01
    local m_home = b2.add_magnet(502, 2000, 9500, 2, b2.p_f2) -- bit 1 = Capturable_Region_German_Home
    local d2 = assert(HGRuntime.open(senv, b2.host), 'Battle 2 runtime opens')
    check(d2.active(), 'Battle 2 activated carried flag')
    check(
        has_log(logs, 'HG restore 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 score_zeroed=true'),
        'proving log 3: HG restore'
    )
    check(b2.cp_g1.team == 1 and b2.cp_g1.score == 0, 'CP restored to F1 and ScorePointValue zeroed')
    check(b2.side_a.CPoints.CPointsOwned == 3 and b2.side_b.CPoints.CPointsOwned == 1, 'MapData reconciled')
    check(b2.f2_ctrl.ControlPointsIds.g1.lost == true, 'obj.lost reconciled')
    check(
        has_log(logs, 'HG spawn lock cp=CAPTURE_POINT_GERMAN_01_000 magnets=1 dur=180'),
        'proving log 5: HG spawn lock'
    )
    check(m_g1.states.ReinforcementSpawnMagnet == false and m_g1.owner == b2.p_env, 'flank magnet locked')
    check(m_home.states.ReinforcementSpawnMagnet == true and m_home.owner == b2.p_f2, 'Home magnet untouched')
    check(
        #b2.ai_calls >= 1 and b2.ai_calls[1].fn == 'V2_SetHeldGroundContext',
        'AI context pushed in Pre-Battle'
    )
    check(
        b2.ai_calls[1].ctx.active == true and b2.ai_calls[1].ctx.locked_cps.CAPTURE_POINT_GERMAN_01_000 == true
    )

    -- Limit 1: F1 places 5 infantry + 1 tank inside Capturable_Region_German_01 (bit 4 = 16)
    for i = 1, 5 do
        b2.add_company(100 + i, b2.p_f1, 'INFANTRY', 2100 + i, 4000, 16)
    end
    b2.add_company(106, b2.p_f1, 'COMPANY_BRITISH_TANK_MARK_IV', 2200, 4000, 16, { Armor_Tank = true })
    d2.on_company()
    check(
        has_log(logs, 'HG cap relocate unit=105 type=INFANTRY reason=cap count=4/4'),
        'proving log 4a: 5th infantry cap relocate'
    )
    check(
        has_log(logs, 'HG cap relocate unit=106 type=COMPANY_BRITISH_TANK_MARK_IV reason=tank count=4/4'),
        'proving log 4b: tank relocate'
    )
    check(
        #b2.orders == 2 and b2.orders[1].kind == 'MoveToLocation' and b2.orders[2].kind == 'garrison',
        'zero-loss moves'
    )
    check(b2.hud_lines[#b2.hud_lines]:find('G1 4/4', 1, true), 'HUD displays per-flag 4/4')

    -- Battle 2 live start restores ScorePointValue = 800; 180 ticks unlocks flank magnet
    d2.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS')
    d2.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(b2.cp_g1.score == 800, 'ScorePointValue restored to 800 at BATTLE start')
    for _ = 1, 179 do
        d2.on_tick(1)
    end
    check(m_g1.states.ReinforcementSpawnMagnet == false, 'still locked at 179 s')
    d2.on_tick(1)
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180'),
        'proving log 6: HG spawn unlock'
    )
    check(m_g1.states.ReinforcementSpawnMagnet == true and m_g1.owner == b2.p_f1, 'magnet unlocked for F1')

    -- HQ falls at end of Battle 2 -> clears 19:2 on return
    b2.hq2.team = 1
    d2.on_close()
    check(has_log(logs, 'HG record 19:2 cp=NONE owner=NONE hq_fell=true'), 'HQ fall recorded')
    link2.kv['df.in'] = nil
    link2.set_returned(true)
    local after_hq = Standing.resume(senv, link2.api, reloaded, true)
    check(has_log(logs, 'HG store 19:2 count=0 ticket=' .. after_hq.ticket), 'HQ fall cleared store')
    Standing.arm(senv, link2.api, after_hq)
    check(link2.kv['df.hg.19.2'] == nil, 'cleared field absent from KV')
end

local function test_symmetric_ai_early_recapture_zero_magnet_and_legacy_save()
    local logs = {}
    local senv = make_standing_env(logs)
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
        has_log(logs, 'HG cap relocate unit=205 type=GERMAN_INFANTRY reason=cap count=4/4'),
        'AI 5th inf relocated'
    )
    check(
        has_log(logs, 'HG cap relocate unit=206 type=COMPANY_GERMAN_A7V reason=tank count=4/4'),
        'AI tank relocated'
    )
    check(w.ai_calls[#w.ai_calls].ctx.forward_cap_left == 4, 'AI has 0+4=4 slots left after filling A1')

    -- Early recapture of A1 by F1 at t = 42 s immediately unlocks A1 magnet for F1
    d.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    for _ = 1, 42 do
        d.on_tick(1)
    end
    w.cp_a1.team = 1
    d.on_capture({ CaptureEventType = 'Captured', Object = w.cp_a1 })
    check(
        has_log(logs, 'HG spawn unlock cp=CAPTURE_POINT_ALLIED_01_000 reason=recapture elapsed=42'),
        'early recapture unlock at 42 s'
    )
    check(m_a1.states.ReinforcementSpawnMagnet == true and m_a1.owner == w.p_f1, 'A1 magnet unlocked for F1')
end

test_full_roundtrip_and_six_proving_logs()
test_symmetric_ai_early_recapture_zero_magnet_and_legacy_save()
print('test_held_ground_runtime: PASS')
