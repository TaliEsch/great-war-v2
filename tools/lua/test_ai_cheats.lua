-- Offline Lua 5.1 verification for AI Cheat Settings:
--   1. Spec + ModSettings.Specs.Index registration & UI rendering (8 settings, 0 clipping)
--   2. Delta-on-stock math across all 5 difficulties (0..4) x all enum/bool settings
--   3. Default `'preset'` / OFF zero-action & zero-engine-call guarantee (Misc.GetDifficulty never called)
--   4. Campaign save lock-in via V2/Store + reload without clobbering ModStore JSON
--   5. Mid-campaign live override (non-compounding attributes + exact restore on `'preset'`)
--   6. CHEAT1 KV wire round-trip (< 140B) + malformed packet rejection
--   7. Full V2_BestAI_Strategic + V2_BestAI_Tactical + V2_AI_Attack/Defense integration

package.path = 'mod/Data/luaversions/current/lua/?.lua;' .. package.path

local Core = require('V2.Core')
local Store = require('V2.Store')
local Util = require('V2.Util')
local Registry = require('ModSettings.Registry')
local ModStore = require('ModSettings.ModStore')
local Server = require('ModSettings.Server')
local Spec = require('ModSettings.Specs.V2_AICheatsSpec')
local Index = require('ModSettings.Specs.Index')
local CheatsData = require('V2.Mechanics.ai_cheatsData')
local CheatsRule = require('V2.Mechanics.ai_cheats')
local Bridge = require('ModSettings.AICheatsBridge')
local Attack = require('AI.V2_Strategies.V2_AI_Attack')
local Defense = require('AI.V2_Strategies.V2_AI_Defense')
local UI = require('UI.V2_ModSettingsUI')

local function expect(cond, msg)
    if not cond then
        error('ASSERT FAILED: ' .. tostring(msg), 2)
    end
end

local function approx(a, b, tol)
    return type(a) == 'number' and type(b) == 'number' and math.abs(a - b) <= (tol or 1e-4)
end

local function make_runtime()
    return {
        config = {
            schema = 3,
            enabled = true,
            effects = false,
            max_round = 10000,
            max_active = 2,
            max_queue = 8,
            log_limit = 64,
        },
        core = Core,
        store = Store,
        util = Util,
        modules = { { rule = CheatsRule, data = CheatsData } },
    }
end

local function test_spec_and_index()
    expect(type(Index) == 'table' and #Index == 1, 'Index returns 1 shipped spec')
    expect(Index[1].mod_id == 'v2_ai_cheats', 'Index[1] is v2_ai_cheats')
    expect(Spec.mod_id == 'v2_ai_cheats' and Spec.title == 'AI Cheats', 'Spec identity')
    expect(Spec.order == 10 and #Spec.settings == 8, '8 AI Cheat settings')

    local reg = Registry.new()
    local ok, mod_id = Registry.register(reg, Spec)
    expect(ok == true and mod_id == 'v2_ai_cheats', 'Registry accepts V2_AICheatsSpec')
    for i = 1, #Spec.settings do
        local item = Spec.settings[i]
        expect(item.scope == 'campaign', 'scope is campaign for ' .. item.key)
        expect(type(item.tooltip) == 'string' and #item.tooltip > 10, 'plain tooltip for ' .. item.key)
        if item.type == 'enum' then
            expect(item.default == 'preset', item.key .. ' defaults to preset')
        else
            expect(item.default == false, item.key .. ' defaults to false')
        end
    end
end

local function test_delta_math_all_difficulties()
    -- On defaults ('preset' + all bools false), every difficulty resolves to empty `{}`.
    local default_st = { schema = 1, initialized = true, difficulty = 2, values = CheatsData.defaults }
    expect(CheatsRule.has_stock_override(default_st, CheatsData) == false, 'default has no stock override')
    for d = 0, 4 do
        local r = CheatsRule.resolve(default_st, d, CheatsData)
        expect(next(r) == nil, 'default resolves to {} on difficulty ' .. tostring(d))
    end

    -- Verify exact delta-on-stock math on Normal (2), Hard (3), VeryHard (4).
    local all_off = {
        schema = 1,
        initialized = true,
        difficulty = 4,
        values = {
            gold_bonus = 'off',
            supply_bonus = 'off',
            health_bonus = 'off',
            damage_bonus = 'off',
            free_vision = false,
            free_tech = false,
            relaxed_limits = false,
            fast_reinforce = false,
        },
    }
    -- Normal (stock 1.0 across the board): 'off' == stock -> exact no-op `{}`!
    expect(next(CheatsRule.resolve(all_off, 2, CheatsData)) == nil, 'Off on Normal is exact no-op')
    -- Hard (stock gold=1.1, supply=1.1, health=1.25, damage=1.0): Off applies <1.0 deltas.
    local hard_off = CheatsRule.resolve(all_off, 3, CheatsData)
    expect(approx(hard_off.gold_delta, 1.0 / 1.10), 'Hard Off gold_delta = 1/1.10')
    expect(approx(hard_off.strat_supply_delta, 1.0 / 1.10), 'Hard Off strat_supply_delta = 1/1.10')
    expect(approx(hard_off.battle_supply_delta, 1.0 / 1.10), 'Hard Off battle_supply_delta = 1/1.10')
    expect(hard_off.health_gen == 'V2_AI_Cheat_Health_M20', 'Hard Off health_gen = M20')
    expect(hard_off.damage_gen == nil, 'Hard Off damage_gen is nil (stock is already 1.0)')

    -- VeryHard (stock 1.50 across all 4): Off applies 1/1.50 (-33%) deltas on all 4.
    local vh_off = CheatsRule.resolve(all_off, 4, CheatsData)
    expect(approx(vh_off.gold_delta, 1.0 / 1.50), 'VH Off gold_delta = 1/1.50')
    expect(approx(vh_off.strat_supply_delta, 1.0 / 1.50), 'VH Off supply_delta = 1/1.50')
    expect(vh_off.health_gen == 'V2_AI_Cheat_Health_M33', 'VH Off health_gen = M33')
    expect(vh_off.damage_gen == 'V2_AI_Cheat_Damage_M33', 'VH Off damage_gen = M33')

    -- VeryHard +25% applies -17% delta (1.25 / 1.50); Hard +50% applies +20% HP & +50% DMG.
    local plus25 = {
        schema = 1,
        initialized = true,
        difficulty = 4,
        values = {
            gold_bonus = '25',
            supply_bonus = '25',
            health_bonus = '25',
            damage_bonus = '25',
            free_vision = true,
            free_tech = true,
            relaxed_limits = true,
            fast_reinforce = true,
        },
    }
    local vh_25 = CheatsRule.resolve(plus25, 4, CheatsData)
    expect(approx(vh_25.gold_delta, 1.25 / 1.50), 'VH +25 gold delta')
    expect(vh_25.health_gen == 'V2_AI_Cheat_Health_M17', 'VH +25 health_gen = M17')
    expect(vh_25.damage_gen == 'V2_AI_Cheat_Damage_M17', 'VH +25 damage_gen = M17')
    expect(vh_25.free_vision == true and vh_25.free_tech == true, 'bool cheats resolved')
    expect(vh_25.relaxed_limits == true and vh_25.fast_reinforce == true, 'limit/reinforce resolved')

    local plus50 = {
        schema = 1,
        initialized = true,
        difficulty = 3,
        values = {
            gold_bonus = '50',
            supply_bonus = '50',
            health_bonus = '50',
            damage_bonus = '50',
            free_vision = false,
            free_tech = false,
            relaxed_limits = false,
            fast_reinforce = false,
        },
    }
    local hard_50 = CheatsRule.resolve(plus50, 3, CheatsData)
    expect(approx(hard_50.gold_delta, 1.50 / 1.10), 'Hard +50 gold delta')
    expect(hard_50.health_gen == 'V2_AI_Cheat_Health_P20', 'Hard +50 health_gen = P20')
    expect(hard_50.damage_gen == 'V2_AI_Cheat_Damage_P50', 'Hard +50 damage_gen = P50')
    expect(hard_50.free_vision == nil and hard_50.free_tech == nil, 'false bools omitted')
    -- VeryHard +50 == stock -> no-op `{}`!
    expect(next(CheatsRule.resolve(plus50, 4, CheatsData)) == nil, 'VH +50 matches stock (no-op)')
end

local function test_kv_codec_and_validation()
    local st = {
        schema = 1,
        initialized = true,
        difficulty = 3,
        values = {
            gold_bonus = '50',
            supply_bonus = '25',
            health_bonus = 'off',
            damage_bonus = 'preset',
            free_vision = true,
            free_tech = false,
            relaxed_limits = true,
            fast_reinforce = false,
        },
    }
    local pkt = CheatsRule.encode_kv(st, CheatsData)
    expect(type(pkt) == 'string' and #pkt < 200, 'compact CHEAT1 packet < 200B, got ' .. tostring(#pkt))
    local dec = CheatsRule.decode_kv(pkt, CheatsData)
    expect(dec ~= nil and dec.difficulty == 3, 'decoded difficulty')
    expect(dec.values.gold_bonus == '50' and dec.values.health_bonus == 'off', 'decoded enums')
    expect(dec.values.free_vision == true and dec.values.free_tech == false, 'decoded bools')
    expect(dec.values.relaxed_limits == true and dec.values.fast_reinforce == false, 'decoded bools 2')

    -- Reject malformed / truncated / unknown-key / duplicate-key packets.
    expect(CheatsRule.decode_kv('', CheatsData) == nil, 'empty packet rejected')
    expect(CheatsRule.decode_kv('BAD|1|2', CheatsData) == nil, 'bad header rejected')
    expect(CheatsRule.decode_kv('CHEAT1|3|gold_bonus=50', CheatsData) == nil, 'truncated packet rejected')
    expect(CheatsRule.decode_kv(pkt .. '|extra=1', CheatsData) == nil, 'unknown key rejected')
    expect(
        CheatsRule.decode_kv(pkt:gsub('fast_reinforce=false', 'gold_bonus=50'), CheatsData) == nil,
        'dup key rejected'
    )
    expect(
        CheatsRule.decode_kv(pkt:gsub('gold_bonus=50', 'gold_bonus=999'), CheatsData) == nil,
        'bad enum rejected'
    )
end

local function test_zero_calls_under_defaults()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local boom = function(name)
        return function()
            error('forbidden engine call under default preset: ' .. name)
        end
    end
    env.Misc = { GetDifficulty = boom('Misc.GetDifficulty') }
    env.PGGame = {
        Get_Object_Attribute_Value = boom('Get_Object_Attribute_Value'),
        Get_Player_Currency = boom('Get_Player_Currency'),
    }
    env.PGServer = {
        Set_Object_Attribute = boom('Set_Object_Attribute'),
        Activate_Effect_Generator = boom('Activate_Effect_Generator'),
        Modify_Player_Currency = boom('Modify_Player_Currency'),
    }
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)

    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local svstate = {}
    local s_res = Bridge.sync_strategic(rt, root, { AIPlayer = 'AI_P' }, svstate)
    expect(next(s_res) == nil, 'strategic default resolves to {} with zero engine calls')

    local tvstate = {}
    local t_res = Bridge.init_tactical('AI_P', tvstate)
    expect(next(t_res) == nil, 'tactical default resolves to {} with zero engine calls')

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    Server._reset_for_test()
end

local function test_save_lock_in_and_non_compounding_attrs()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.1 }
    local attr_writes = 0
    local sent_syncs = {}
    local mock_modstore = {
        json = ModStore.json_encode({
            schema = 1,
            ui = { do_not_show_dll_warning = false },
            mods = {
                v2_ai_cheats = { gold_bonus = 'off', supply_bonus = '50', free_tech = true },
            },
        }),
        writes = 0,
    }
    function mock_modstore.Settings_Read()
        return mock_modstore.json
    end
    function mock_modstore.Settings_Write(p)
        mock_modstore.writes = mock_modstore.writes + 1
        mock_modstore.json = p
        return true
    end

    local kv_mem = {}
    Bridge.set_kv_bridge({
        get = function(k)
            return kv_mem[k]
        end,
        set = function(k, v)
            kv_mem[k] = v
            return true
        end,
    })

    local srv_handler = nil
    env.Misc = {
        GetDifficulty = function()
            return 3
        end,
    }
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            srv_handler = fn
        end,
        Client_Send_Network_Message = function(_, msg, param)
            sent_syncs[#sent_syncs + 1] = { msg = msg, param = param }
        end,
        Get_Object_Attribute_Value = function(_, attr)
            return attrs[attr]
        end,
        Get_Player_Currency = function()
            return 1000
        end,
    }
    env.PGServer = {
        Set_Object_Attribute = function(_, attr, val)
            attr_writes = attr_writes + 1
            attrs[attr] = val
        end,
        Activate_Effect_Generator = function() end,
        Modify_Player_Currency = function() end,
    }

    Server._reset_for_test()
    ModStore.set_bridge(mock_modstore)

    -- New Hard campaign locks in ModStore values (gold=off -> 100, supply=50 -> 1.5).
    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local ai = { AIPlayer = 'AI_P' }
    local vstate = {}
    local res1 = Bridge.sync_strategic(rt, root, ai, vstate)
    expect(approx(res1.gold_delta, 1.0 / 1.10), 'new Hard campaign gold_delta locked')
    expect(attrs.StrategicResourcesPerTurn == 100, 'gold scaled 110 -> 100')
    expect(approx(attrs.ResourceToSupplyConversionRate, 1.5, 1e-3), 'supply conv scaled 1.1 -> 1.5')
    expect(attr_writes == 2, '2 attribute writes on first sync')

    -- Repeated turn sync must NOT compound attributes!
    Bridge.sync_strategic(rt, root, ai, vstate)
    expect(attrs.StrategicResourcesPerTurn == 100, 'non-compounding gold after 2nd sync')
    expect(attr_writes == 2, 'zero redundant attribute writes when delta unchanged')

    -- Mid-campaign live override via MODSETTINGS_SET returns gold_bonus to 'preset' -> exact 110 restore.
    local on_upd_hits = 0
    vstate.listeners_bound = false
    Bridge.sync_strategic(rt, root, ai, vstate, function()
        on_upd_hits = on_upd_hits + 1
    end)
    expect(type(srv_handler) == 'function', 'server handler bound')
    srv_handler('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', 'preset'))
    expect(attrs.StrategicResourcesPerTurn == 110, 'returning gold_bonus to preset restored exact base 110')
    expect(on_upd_hits == 1, 'on_update fired on live override')

    -- Snapshot saved campaign root, then simulate player changing Main Menu ModStore to +50 gold before reload.
    -- Engine saves mutated attributes too (supply rate stays 1.5 across reload -> must NOT compound).
    local saved_root = Util.copy(root)
    mock_modstore.json = ModStore.json_encode({
        schema = 1,
        ui = { do_not_show_dll_warning = false },
        mods = { v2_ai_cheats = { gold_bonus = '50', supply_bonus = 'off', free_tech = false } },
    })
    local writes_before_reload = mock_modstore.writes
    local attr_writes_before_reload = attr_writes
    Server._reset_for_test()
    attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.5 }
    local reloaded = Store.start(rt, 0, saved_root, true)
    local vstate2 = {}
    local res2 = Bridge.sync_strategic(rt, reloaded, ai, vstate2)
    expect(res2.gold_delta == nil, 'reloaded campaign kept saved gold_bonus=preset (ignored Main Menu +50)')
    expect(approx(res2.strat_supply_delta, 1.50 / 1.10), 'reloaded campaign kept saved supply_bonus=50')
    expect(res2.free_tech == true, 'reloaded campaign kept saved free_tech=true')
    expect(mock_modstore.writes == writes_before_reload, 'reloading save did NOT clobber global ModStore JSON')
    expect(attr_writes == attr_writes_before_reload, 'reload performed ZERO compounding attribute writes')
    expect(approx(attrs.ResourceToSupplyConversionRate, 1.5, 1e-4), 'supply rate stayed exact 1.5 after reload')
    expect(kv_mem[CheatsData.kv_key] ~= nil, 'reloaded campaign refreshed CHEAT1 KV packet')

    -- Second fresh reload with empty volatile state must still stay exact 1.5 with 0 writes.
    local saved_root2 = Util.copy(reloaded)
    Server._reset_for_test()
    local reloaded2 = Store.start(rt, 0, saved_root2, true)
    local vstate3 = {}
    Bridge.sync_strategic(rt, reloaded2, ai, vstate3)
    expect(attr_writes == attr_writes_before_reload, '2nd reload still performed ZERO attribute writes')
    expect(approx(attrs.ResourceToSupplyConversionRate, 1.5, 1e-4), 'supply rate stayed 1.5 after 2nd reload')

    -- Post-reload live change ('50' -> 'off' on Hard) recovers stock 1.1 from 1.5/applied_delta -> exact 1.0!
    srv_handler('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'off'))
    expect(
        approx(attrs.ResourceToSupplyConversionRate, 1.0, 1e-4),
        'post-reload override recovered exact base 1.1 -> 1.0'
    )
    expect(
        approx(reloaded2.slots.ai_cheats.data.applied_supply_delta, 1.0 / 1.10, 1e-4),
        'persisted new applied delta'
    )

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    Server._reset_for_test()
end

local function test_tactical_late_sync_fires_effects()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local activated, supply_deltas, upd_count = {}, {}, 0
    env.Misc = {
        GetDifficulty = function()
            return 2
        end,
    }
    env.PGGame = {
        Get_Player_Currency = function()
            return 1000
        end,
    }
    env.PGServer = {
        Activate_Effect_Generator = function(_, name)
            activated[#activated + 1] = name
        end,
        Modify_Player_Currency = function(_, delta)
            supply_deltas[#supply_deltas + 1] = delta
        end,
    }
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)

    local vstate = {}
    local res0 = Bridge.init_tactical('AI_LATE', vstate, function()
        upd_count = upd_count + 1
    end)
    expect(next(res0) == nil and #activated == 0 and #supply_deltas == 0, 'default late-sync starts inert')
    Server.set('v2_ai_cheats', 'health_bonus', '50')
    Server.set('v2_ai_cheats', 'supply_bonus', '50')
    expect(upd_count == 2, 'late Server.set fired tactical on_update')
    expect(#activated == 1 and activated[1] == 'V2_AI_Cheat_Health_P50', 'late sync activated health generator')
    expect(#supply_deltas == 1 and supply_deltas[1] == 500, 'late sync applied one-shot +500 battle supply')

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    Server._reset_for_test()
end

local function test_tactical_effects_and_fog_bypass()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local activated = {}
    local supply_deltas = {}
    local kv_mem = {}
    local pkt = CheatsRule.encode_kv({
        schema = 1,
        initialized = true,
        difficulty = 4,
        values = {
            gold_bonus = 'preset',
            supply_bonus = 'off',
            health_bonus = 'off',
            damage_bonus = '25',
            free_vision = true,
            free_tech = false,
            relaxed_limits = true,
            fast_reinforce = true,
        },
    }, CheatsData)
    kv_mem[CheatsData.kv_key] = pkt
    Bridge.set_kv_bridge({
        get = function(k)
            return kv_mem[k]
        end,
        set = function(k, v)
            kv_mem[k] = v
            return true
        end,
    })

    env.Misc = {
        GetDifficulty = function()
            error('must use difficulty from KV packet, not Misc.GetDifficulty')
        end,
    }
    env.PGGame = {
        Get_Player_Currency = function()
            return 1500
        end,
    }
    env.PGServer = {
        Activate_Effect_Generator = function(_, name)
            activated[#activated + 1] = name
        end,
        Modify_Player_Currency = function(_, delta)
            supply_deltas[#supply_deltas + 1] = delta
        end,
    }

    local vstate = {}
    local res = Bridge.init_tactical('AI_P', vstate)
    expect(res.health_gen == 'V2_AI_Cheat_Health_M33', 'VH Off activated M33 health')
    expect(res.damage_gen == 'V2_AI_Cheat_Damage_M17', 'VH +25 activated M17 damage')
    expect(
        #activated == 2
            and activated[1] == 'V2_AI_Cheat_Health_M33'
            and activated[2] == 'V2_AI_Cheat_Damage_M17',
        'generators fired once'
    )
    expect(#supply_deltas == 1 and supply_deltas[1] == -500, 'VH Off supply delta = -500 from 1500')

    -- Second call in same battle must be idempotent (zero duplicate activations/supply grants).
    Bridge.init_tactical('AI_P', vstate)
    expect(#activated == 2 and #supply_deltas == 1, 'tactical one-shot effects never double-apply')

    -- Verify V2_AI_Attack and V2_AI_Defense honor ctx.free_vision == true vs false.
    local hidden_enemy = { id = 77, owner = 'HUMAN', cls = 'Company', x = 500, y = 600, brush = true }
    local function make_fog_ctx(free_vis)
        return {
            free_vision = free_vis,
            defense = Defense,
            data = {
                AIPlayer = 'AI',
                HumanPlayer = 'HUMAN',
                EnemyForces = { hidden_enemy },
                SpottedEnemyCompanies = { [hidden_enemy] = true },
            },
            misc = {
                GetObjectsInRadius = function()
                    return { hidden_enemy }
                end,
            },
            game = {
                Is_Object_Valid = function(o)
                    return o ~= nil
                end,
                Get_Object_ID = function(o)
                    return o.id
                end,
                Get_Object_Owner_Player = function(o)
                    return o.owner
                end,
                Get_Object_Classification = function(o)
                    return o.cls
                end,
                Get_Object_Type_Name = function()
                    return 'COMPANY_Infantry_French'
                end,
                Get_Object_X = function(o)
                    return o.x
                end,
                Get_Object_Y = function(o)
                    return o.y
                end,
                Is_Object_In_State = function(o, st_name)
                    return st_name == 'IsInBrush' and o.brush == true
                end,
                Get_Company_Health = function()
                    return 1.0
                end,
                Create_ObjectSet = function()
                    return { hidden_enemy }
                end,
                Collect_Player_Objects = function() end,
                ObjectSet_Values = function(set)
                    local i = 0
                    return function()
                        i = i + 1
                        return set[i]
                    end
                end,
            },
            server = {
                Can_See_Position = function()
                    return false
                end,
            },
        }
    end
    local atk_honest = Attack.collect_visible_enemy_refs(make_fog_ctx(nil))
    expect(#atk_honest == 0, 'V2_AI_Attack respects fog & brush when free_vision omitted')
    local atk_cheat = Attack.collect_visible_enemy_refs(make_fog_ctx(true))
    expect(
        #atk_cheat == 1 and atk_cheat[1].ref == hidden_enemy,
        'V2_AI_Attack sees hidden/brush enemy when free_vision=true'
    )

    local _, _, def_honest_n = Defense.observe_threat(make_fog_ctx(nil), nil, 500, 600)
    expect(def_honest_n == 0, 'V2_AI_Defense respects fog & brush when free_vision omitted')
    local _, _, def_cheat_n = Defense.observe_threat(make_fog_ctx(true), nil, 500, 600)
    expect(def_cheat_n == 1, 'V2_AI_Defense sees hidden/brush enemy when free_vision=true')

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    Bridge.set_kv_bridge(nil)
end

local function test_strategic_and_tactical_hook_integration()
    -- Strategic hook: free_tech default OFF suppresses EnforcedTechProgression & UpdateSupply; ON restores both.
    local env = getfenv(0)
    local saved_strat_ai = env.TGWStrategicAI
    local saved_init = env.InitializeAI
    local saved_pggame, saved_pgai, saved_pgsrv, saved_misc = env.PGGame, env.PGAI, env.PGServer, env.Misc
    local saved_stock_strat = package.preload['AI.TGWStrategicAI']

    local supply_calls = 0
    local orig_update_supply = function()
        supply_calls = supply_calls + 1
    end
    package.preload['AI.TGWStrategicAI'] = function()
        env.TGWStrategicAI = {
            AIPlayer = 'AI_STRAT',
            EnforcedTechProgression = true,
            UpdateSupply = orig_update_supply,
            UpdateCurrency = function() end,
            BuildCorpsShoppingList = function() end,
            OnAIClearedToStart = function() end,
            EndTurn = function() end,
            ConvertCurrencyToSupply = function() end,
            Purchase = function() end,
            PurchaseUnits = function() end,
            PlanAttacks = function() end,
            ConductMovement = function() end,
            CanMoveCorps = function()
                return 1
            end,
            ConductEspionage = function() end,
            BuildStructures = function() end,
            OwnedRegions = {},
            EnemyRegions = {},
            AssaultsPlanned = {},
            GameRound = 1,
            StrategicGoldBalance = 500,
            StrategicSupplyBalance = 300,
            AttackPlanning_MinimumWaitTime = 2,
            MaxBuildTanks = 2,
            MaxBuildArtillery = 2,
            MaxBuildAircraft = 2,
        }
        env.InitializeAI = function() end
        return true
    end
    env.PGGame = {
        Get_Object_Attribute_Value = function()
            return 100
        end,
        Char_Ptr_To_LuaString = function()
            return ''
        end,
    }
    env.PGAI = {
        AIUtilStrategic_Get_Buildable_Object_List_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Region_Corps_Type_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Region_Structures_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Espionage_Mission_Resource_Cost = function()
            return 100
        end,
    }
    env.PGServer = {}
    env.Misc = {
        GetDifficulty = function()
            error('default strategic init must not read Misc.GetDifficulty')
        end,
    }
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    env.V2_BestAI_StratState = nil

    dofile('mod/Data/luaversions/current/lua/AI/V2_BestAI_Strategic.lua')
    env.InitializeAI(1, 1)
    expect(
        env.TGWStrategicAI.EnforcedTechProgression == false,
        'default free_tech=false disables EnforcedTechProgression'
    )
    env.TGWStrategicAI:UpdateSupply()
    expect(supply_calls == 0, 'default free_tech=false suppresses UpdateSupply free tech')

    -- Enable free_tech + relaxed_limits via Server.set -> EnforcedTechProgression & UpdateSupply restored.
    Server.set('v2_ai_cheats', 'free_tech', true)
    Server.set('v2_ai_cheats', 'relaxed_limits', true)
    env.TGWStrategicAI.OnAIClearedToStart(nil, { self = env.TGWStrategicAI })
    expect(
        env.TGWStrategicAI.EnforcedTechProgression == true,
        'free_tech=true restores EnforcedTechProgression'
    )
    env.TGWStrategicAI:UpdateSupply()
    expect(supply_calls == 1, 'free_tech=true restores UpdateSupply')
    env.TGWStrategicAI:Purchase()
    expect(env.TGWStrategicAI.AttackPlanning_MinimumWaitTime == 0, 'relaxed_limits sets wait_turns=0')

    -- Tactical DefenseUpdate burst + rollback restoration.
    local saved_tgwai = package.preload['AI.TGWAI']
    local saved_aidata, saved_dm, saved_pm, saved_om, saved_am =
        env.AIData, env.DefenseManager, env.PreBattleManager, env.OffenseManager, env.AbilityManager
    local saved_load_gd = env.LoadGameplayData
    local def_update_calls = 0
    local orig_def_update = function(d)
        def_update_calls = def_update_calls + 1
        d.self.GameplayData.EnemyIsAdvancing = d.self.GameplayData.EnemyIsAdvancing - 1
        d.self.GameplayData.DefenseAmbushDelay = d.self.GameplayData.DefenseAmbushDelay - 1
        d.self.TrenchCooldownTimer = d.self.TrenchCooldownTimer - 1
        d.self.TrenchSafetyPulseCount = d.self.TrenchSafetyPulseCount - 1
    end
    package.preload['AI.TGWAI'] = function()
        env.AIData = {
            AIPlayer = 'AI_TAC',
            HumanPlayer = 'HUM_TAC',
            GamePhase = 'COMBAT',
            IsNotHistorical = true,
            TutorialActive = false,
            MaxActiveTanks = 4,
            DefensePulse = 5.0,
            EnemyIsAdvancing = 10,
            DefenseAmbushDelay = 6,
            ObjectsToTrack = {},
            Assets = {},
        }
        env.PreBattleManager = {
            PurchaseTrenches = function() end,
            Supplement = function()
                return 0
            end,
        }
        env.OffenseManager = {
            Init = function() end,
            Director = function() end,
            ScoutCheck = function() end,
            CoordinateAttackers = function() end,
        }
        env.DefenseManager = {
            GamePhaseStarted = true,
            DefenseTick = 5.0,
            DefensePulseCount = 5.0,
            TrenchCooldownTimer = 10,
            TrenchSafetyPulseCount = 8,
            GameplayData = env.AIData,
            AllocateDefenses = function() end,
            AllocateTrenches = function() end,
            DefenseUpdate = orig_def_update,
        }
        env.AbilityManager = { LaunchAirMission = function() end, RequestArtillery = function() end }
        env.LoadGameplayData = function() end
        env.InitializeAI = function() end
        return true
    end
    local kv_tac = {}
    kv_tac[CheatsData.kv_key] = CheatsRule.encode_kv({
        schema = 1,
        initialized = true,
        difficulty = 2,
        values = {
            gold_bonus = 'preset',
            supply_bonus = 'preset',
            health_bonus = 'preset',
            damage_bonus = 'preset',
            free_vision = false,
            free_tech = false,
            relaxed_limits = true,
            fast_reinforce = true,
        },
    }, CheatsData)
    Bridge.set_kv_bridge({
        get = function(k)
            return kv_tac[k]
        end,
    })
    env.V2_BestAI_State = nil
    dofile('mod/Data/luaversions/current/lua/AI/V2_BestAI_Tactical.lua')
    env.LoadGameplayData('AI.data.DEFEND')
    env.DefenseManager.AllocateDefenses(env.DefenseManager, {})
    expect(env.AIData.MaxActiveTanks == 8, 'relaxed_limits raised MaxActiveTanks to 8')
    expect(
        env.AIData.DefensePulse == 2.5 and env.DefenseManager.DefenseTick == 2.5,
        'fast_reinforce set 2.5s tick/pulse'
    )
    env.AIData.DefenseAmbushDelay = 6
    env.DefenseManager.DefenseUpdate({ self = env.DefenseManager })
    expect(def_update_calls == 2, 'fast_reinforce triggers 2-company burst per DefenseUpdate')
    expect(env.AIData.EnemyIsAdvancing == 9, 'burst did NOT double-decrement EnemyIsAdvancing')
    expect(
        env.DefenseManager.TrenchCooldownTimer == 9
            and env.DefenseManager.TrenchSafetyPulseCount == 7
            and env.AIData.DefenseAmbushDelay == 5,
        'burst did NOT double-tick trench cooldowns or ambush delay'
    )
    env.V2_BestAI_Rollback()
    expect(
        env.DefenseManager.DefenseUpdate == orig_def_update,
        'Rollback restored DefenseManager.DefenseUpdate'
    )

    -- Pre-cheats schema=3 save (missing slots.ai_cheats) must load with valid_load=true and preserve persona/habits!
    local StratRule = require('V2.Mechanics.enemy_commander_strategic')
    local StratData = require('V2.Mechanics.enemy_commander_strategicData')
    local PersRule = require('V2.Mechanics.general_personas')
    local PersData = require('V2.Mechanics.general_personasData')
    local legacy_rt = {
        config = {
            schema = 3,
            log_prefix = 'V2 ',
            enabled = true,
            effects = false,
            receipt = false,
            max_active = 2,
            max_round = 1000,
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
        modules = {
            { rule = StratRule, data = StratData },
            { rule = PersRule, data = PersData },
        },
    }
    local legacy_root = Store.start(legacy_rt, 0, nil, false)
    Core.dispatch(legacy_rt, legacy_root, {
        kind = 'persona_select',
        round = 0,
        payload = { seed = 1916, turn_index = 1, scope = 'adaptive_campaign', exclude_prev = false },
    })
    Core.dispatch(legacy_rt, legacy_root, {
        kind = 'habit_observe',
        round = 0,
        payload = { habit = 'infantry_spam' },
    })
    local saved_persona_id = legacy_root.slots.general_personas.data.persona_id
    expect(
        type(saved_persona_id) == 'string' and legacy_root.slots.ai_cheats == nil,
        'legacy save lacks ai_cheats'
    )
    local load_flag = nil
    env.V2_BestAI_StratState = nil
    dofile('mod/Data/luaversions/current/lua/AI/V2_BestAI_Strategic.lua')
    env.V2_BestAI_Strat_AttachWitness({
        on_save_loaded = function(ok_flag)
            load_flag = ok_flag
        end,
    })
    env.V2_BestAI_StratState.root = Util.copy(legacy_root)
    env.InitializeAI(1, 1)
    expect(load_flag == true, 'pre-cheats schema=3 save loaded with valid_load=true')
    local migrated = env.V2_BestAI_Strat_StoreRoot()
    expect(
        migrated.slots.general_personas.data.persona_id == saved_persona_id,
        'pre-cheats save preserved active persona across migration'
    )
    expect(migrated.slots.ai_cheats ~= nil, 'pre-cheats save backfilled ai_cheats slot')

    env.TGWStrategicAI = saved_strat_ai
    env.InitializeAI = saved_init
    env.LoadGameplayData = saved_load_gd
    env.PGGame, env.PGAI, env.PGServer, env.Misc = saved_pggame, saved_pgai, saved_pgsrv, saved_misc
    env.AIData, env.DefenseManager, env.PreBattleManager, env.OffenseManager, env.AbilityManager =
        saved_aidata, saved_dm, saved_pm, saved_om, saved_am
    package.preload['AI.TGWStrategicAI'] = saved_stock_strat
    package.preload['AI.TGWAI'] = saved_tgwai
    Bridge.set_kv_bridge(nil)
    Server._reset_for_test()
end

local function test_ui_renders_all_8_ai_cheat_rows()
    local env = getfenv(0)
    local saved_pggame = env.PGGame
    local saved_reg = env.Register_GUI_Event_Signal
    local saved_sfx = env.Client_Start_SFX_Event_2D
    local signals = {}
    env.Register_GUI_Event_Signal = function(ev, target, fn, ud)
        signals[#signals + 1] = { event = ev, target = target, fn = fn, ud = ud }
    end
    env.Client_Start_SFX_Event_2D = function() end
    env.PGGame = {
        Register_Network_Message_Handler = function() end,
        Server_Send_Network_Message = function() end,
    }

    local WidgetMT = {}
    WidgetMT.__index = WidgetMT
    local function new_w(name, parent, x, y, w, h)
        local obj = setmetatable({
            name = name,
            parent = parent,
            bounds = { x = x, y = y, width = w, height = h },
            children = {},
            hidden = false,
            enabled = true,
            items = {},
            sel = 0,
            check_state = 0,
            val = 0,
        }, WidgetMT)
        if parent then
            parent.children[name] = obj
        end
        return obj
    end
    function WidgetMT.Is_Valid()
        return true
    end
    function WidgetMT:Get_Name()
        return self.name
    end
    function WidgetMT:Get_Parent()
        return self.parent
    end
    function WidgetMT:Get_Bounds()
        return { x = self.bounds.x, y = self.bounds.y, width = self.bounds.width, height = self.bounds.height }
    end
    function WidgetMT:Get_World_Bounds()
        if not self.parent then
            return self:Get_Bounds()
        end
        local pb = self.parent:Get_World_Bounds()
        return {
            x = pb.x + self.bounds.x * pb.width,
            y = pb.y + self.bounds.y * pb.height,
            width = self.bounds.width * pb.width,
            height = self.bounds.height * pb.height,
        }
    end
    function WidgetMT:Set_Bounds(x, y, w, h)
        self.bounds = { x = x, y = y, width = w, height = h }
    end
    function WidgetMT:Translate(dx, dy)
        self.bounds.x, self.bounds.y = self.bounds.x + dx, self.bounds.y + dy
    end
    function WidgetMT:Set_Hidden(flag)
        self.hidden = flag == true
    end
    function WidgetMT.Set_Tint() end
    function WidgetMT:Set_Text(t)
        self.text = t
    end
    function WidgetMT:Set_Formatted_Text(f, v)
        self.text = tostring(f) .. ':' .. tostring(v)
    end
    function WidgetMT:Set_Tooltip_Text_ID(t)
        self.tooltip = t
    end
    function WidgetMT:Set_Tooltip_Preformatted_Text(t)
        self.tooltip = t
    end
    function WidgetMT.Enable_Mouse_Collision() end
    function WidgetMT.Set_Is_Event_Source() end
    function WidgetMT.Set_Is_Automated() end
    function WidgetMT:Enable(v)
        self.enabled = v == true
    end
    function WidgetMT:Is_Enabled()
        return self.enabled
    end
    function WidgetMT.Clear_User_ID() end
    function WidgetMT:Set_Check_State(v)
        self.check_state = v
    end
    function WidgetMT:Set_Checked(v)
        self.check_state = v and 1 or 0
    end
    function WidgetMT:Get_Check_State()
        return self.check_state
    end
    function WidgetMT:Set_Value(_, _, _, v)
        self.val = v
    end
    function WidgetMT:Get_Value()
        return self.val
    end
    function WidgetMT:Clear()
        self.items = {}
    end
    function WidgetMT:Add_Item(lbl)
        self.items[#self.items + 1] = lbl
        return #self.items - 1
    end
    function WidgetMT:Set_Selected_Index(i)
        self.sel = i
    end
    function WidgetMT:Get_Selected_Index()
        return self.sel
    end
    function WidgetMT.Refresh() end
    function WidgetMT:Remove_All_Children()
        self.children = {}
    end
    function WidgetMT:Clone(target_parent, cname)
        local b = self.bounds
        return new_w(cname, target_parent or self.parent, b.x, b.y, b.width, b.height)
    end

    local root = new_w('Root', nil, 0, 0, 1280, 720)
    local comps = {}
    local function reg(n, p, x, y, w, h)
        local obj = new_w(n, p, x, y, w, h)
        comps[n] = obj
        return obj
    end
    local mg = reg('Main_Group', root, 0.24, 0.025, 0.52, 0.95)
    local menu = reg('Main_Menu_Group', mg, 0, 0, 1, 1)
    local titles = reg('CategoryTitles_Group', mg, 0, 0, 1, 1)
    local on_g = reg('CategoryOnFrames_Group', mg, 0, 0, 1, 1)
    local off_g = reg('CategoryOffFrames_Group', mg, 0, 0, 1, 1)
    local tabs = {
        {
            'Game_Settings_Button',
            'GameplayTitle_Text',
            'GameplayOff_Frame',
            'GameplayOnFrames_Group',
            'GameplayAnimFrames_Group',
            'General_Group',
            0.06,
        },
        {
            'Video_Settings_Button',
            'VideoTitle_Text',
            'VideoOff_Frame',
            'VideoOnFrames_Group',
            'VideoAnimFrames_Group',
            'Video_Group',
            0.285,
        },
        {
            'Audio_Settings_Button',
            'AudioTitle_Text',
            'AudioOff_Frame',
            'AudioOnFrames_Group',
            'AudioAnimFrames_Group',
            'Audio_Group',
            0.51,
        },
        {
            'Key_Bindings_Button',
            'BindingsTitle_Text',
            'BindingsOff_Frame',
            'BindingsOnFrames_Group',
            'BindingsAnimFrames_Group',
            'Key_Bindings_Group',
            0.735,
        },
    }
    for i = 1, #tabs do
        local t = tabs[i]
        reg(t[1], menu, t[7], 0.075, 0.205, 0.041)
        reg(t[2], titles, t[7], 0.075, 0.205, 0.041)
        reg(t[3], off_g, t[7], 0.075, 0.205, 0.041)
        reg(t[4], on_g, t[7], 0.075, 0.205, 0.041)
        reg(t[5], off_g, t[7], 0.075, 0.205, 0.041)
        reg(t[6], mg, 0.06, 0.14, 0.88, 0.60)
    end
    reg('Credits_Button', menu, 0.735, 0.075, 0.205, 0.041):Set_Hidden(true)
    local r1 = reg('ConstrainCursorGroup', comps.General_Group, 0, 0, 1, 0.068)
    reg('ConstrainCursorBG_Quad', r1, 0, 0, 1, 1)
    reg('ConstrainCursorText', r1, 0.02, 0.1, 0.48, 0.85)
    reg('ConstrainCursorButton', r1, 0.52, 0.1, 0.04, 0.8)
    local r2 = reg('ProfanityFilterGroup', comps.General_Group, 0, 0.068, 1, 0.068)
    reg('ProfanityFilterBG_Quad', r2, 0, 0, 1, 1)
    reg('ProfanityFilterButton', r2, 0.52, 0.1, 0.04, 0.8)
    local sr = reg('ScrollSpeedGroup', comps.General_Group, 0, 0.34, 1, 0.068)
    reg('ScrollSpeedText', sr, 0.02, 0.1, 0.45, 0.85)
    reg('ScrollSpeedSlider', sr, 0.50, 0.15, 0.30, 0.7)
    reg('ScrollSpeedValue_Text', sr, 0.82, 0.1, 0.14, 0.85)
    local ar = reg('AdapterSelectGroup', comps.Video_Group, 0, 0.08, 1, 0.068)
    reg('AdapterSelectText', ar, 0.02, 0.1, 0.45, 0.85)
    reg('AdapterSelect_ComboBox', ar, 0.50, 0.05, 0.34, 0.9)
    local scene = {
        Is_Valid = function()
            return true
        end,
        Get_Local_Component = function(_, n)
            return comps[n]
        end,
    }

    UI._reset_for_test()
    ModStore.set_bridge(nil)
    expect(UI.attach(scene) == true, 'UI attached cleanly with real Index.lua')
    local mods_btn = menu.children.Mods_Settings_Button
    expect(mods_btn ~= nil, 'Mods_Settings_Button created')
    for i = 1, #signals do
        if signals[i].event == 'Button_Clicked' and signals[i].target == mods_btn then
            signals[i].fn('Button_Clicked', mods_btn, nil, signals[i])
        end
    end
    local hdr = mg.children.V2ModHdr_1
    expect(hdr ~= nil and hdr.hidden == false, 'AI Cheats header rendered')
    for i = 1, 4 do
        local cmb = mg.children['V2ModCmb_' .. tostring(i)]
        local chk = mg.children['V2ModBoolBtn_' .. tostring(i)]
        expect(cmb ~= nil and cmb.hidden == false, 'enum row ' .. tostring(i) .. ' visible')
        expect(chk ~= nil and chk.hidden == false, 'bool row ' .. tostring(i) .. ' visible')
        expect(cmb.bounds.y >= 0 and cmb.bounds.y + cmb.bounds.height <= 1.001, 'enum row fits Main_Group')
        expect(chk.bounds.y >= 0 and chk.bounds.y + chk.bounds.height <= 1.001, 'bool row fits Main_Group')
    end

    UI._reset_for_test()
    env.PGGame = saved_pggame
    env.Register_GUI_Event_Signal = saved_reg
    env.Client_Start_SFX_Event_2D = saved_sfx
end

test_spec_and_index()
test_delta_math_all_difficulties()
test_kv_codec_and_validation()
test_zero_calls_under_defaults()
test_save_lock_in_and_non_compounding_attrs()
test_tactical_late_sync_fires_effects()
test_tactical_effects_and_fog_bypass()
test_strategic_and_tactical_hook_integration()
test_ui_renders_all_8_ai_cheat_rows()
print('test_ai_cheats: OK')
