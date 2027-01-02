-- Offline Lua 5.1 verification for AI Cheat Settings:
--   1. Spec + ModSettings.Specs.Index registration & UI rendering (8 settings, 0 clipping)
--   2. Delta-on-stock math across all 5 difficulties (0..4) x all enum/bool settings
--   3. Default `'preset'` / OFF zero-action & zero-engine-call guarantee (Misc.GetDifficulty never called)
--   4. Campaign save lock-in via V2/Store + reload without clobbering ModStore JSON
--   5. Mid-campaign live override (non-compounding attributes + exact restore on `'preset'`)
--   6. CHEAT2/CHEAT1 KV wire round-trip (< 200B) + malformed packet rejection
--   7. Full V2_BestAI_Strategic + V2_BestAI_Tactical + V2_AI_Attack/Defense integration
--   8. Two-VM production KV handoff (Strategic -> Tactical -> mid-battle toggle -> Strategic return)
--      plus fresh-campaign isolation and unreadable/missing KV fail-closed guarantees

local lua_root = (type(arg) == 'table' and type(arg[1]) == 'string' and #arg[1] > 0) and arg[1]
    or 'mod/Data/luaversions/current/lua/'
if lua_root:sub(-1) ~= '/' then
    lua_root = lua_root .. '/'
end
local extracted_mode = type(arg) == 'table' and type(arg[1]) == 'string' and #arg[1] > 0
local front_mode = extracted_mode and arg[2] == 'front'
package.path = lua_root .. '?.lua;' .. package.path
if not extracted_mode then
    package.preload['ModSettings.AICheatsKV'] = assert(loadfile('tools/lua/V2_AICheatsKV.lua'))
end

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

local function noop_fn(...)
    return ...
end

---@param mods table[]?
---@return V2Runtime
local function make_runtime(mods)
    ---@type V2Runtime
    return {
        config = {
            schema = 3,
            log_prefix = 'V2 ',
            enabled = true,
            effects = false,
            receipt = false,
            max_round = 10000,
            max_active = 2,
            max_queue = 8,
            log_limit = 64,
        },
        core = Core,
        store = Store,
        util = Util,
        hooks = {
            attach = noop_fn,
            detach = noop_fn,
        },
        log = {
            result = noop_fn,
            candidate = noop_fn,
            ignored = noop_fn,
            event = noop_fn,
        },
        modules = mods or { { rule = CheatsRule, data = CheatsData } },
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
    -- Hard (stock gold=1.1, battle supply=1.1, strat supply convert=1.0, health=1.25, damage=1.0).
    local hard_off = CheatsRule.resolve(all_off, 3, CheatsData)
    expect(approx(hard_off.gold_delta, 1.0 / 1.10), 'Hard Off gold_delta = 1/1.10')
    expect(hard_off.strat_supply_delta == nil, 'Hard Off strat_supply_delta is nil (stock convert is 1.0)')
    expect(approx(hard_off.battle_supply_delta, 1.0 / 1.10), 'Hard Off battle_supply_delta = 1/1.10')
    expect(hard_off.health_gen == 'V2_AI_Cheat_Health_M20', 'Hard Off health_gen = M20')
    expect(hard_off.damage_gen == nil, 'Hard Off damage_gen is nil (stock is already 1.0)')

    -- VeryHard (stock gold/battle supply/health/damage=1.50, strat supply convert=1.0).
    local vh_off = CheatsRule.resolve(all_off, 4, CheatsData)
    expect(approx(vh_off.gold_delta, 1.0 / 1.50), 'VH Off gold_delta = 1/1.50')
    expect(vh_off.strat_supply_delta == nil, 'VH Off strat_supply_delta is nil (stock convert is 1.0)')
    expect(approx(vh_off.battle_supply_delta, 1.0 / 1.50), 'VH Off battle_supply_delta = 1/1.50')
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
    -- VeryHard +50 matches stock for gold/battle_supply/health/damage (no-op), while strat_supply_convert
    -- is 1.0 in stock GameConstants.xml on all difficulties -> strat_supply_delta = 1.50.
    local vh_50 = CheatsRule.resolve(plus50, 4, CheatsData)
    expect(
        vh_50.gold_delta == nil
            and vh_50.battle_supply_delta == nil
            and vh_50.health_gen == nil
            and vh_50.damage_gen == nil
            and approx(vh_50.strat_supply_delta, 1.50),
        'VH +50 matches stock except strat_supply_delta=1.50'
    )
end

local function assert_malformed_kv_rejected(pkt)
    expect(CheatsRule.decode_kv('', CheatsData) == nil, 'empty packet rejected')
    expect(CheatsRule.decode_kv('BAD|1|2', CheatsData) == nil, 'bad header rejected')
    expect(CheatsRule.decode_kv('CHEAT1|3|gold_bonus=50', CheatsData) == nil, 'truncated packet rejected')
    expect(CheatsRule.decode_kv(pkt .. '|extra=1', CheatsData) == nil, 'unknown key rejected')
    expect(CheatsRule.decode_kv(pkt:gsub('|0|S|', '|-1|S|', 1), CheatsData) == nil, 'negative seq rejected')
    expect(CheatsRule.decode_kv(pkt:gsub('|0|S|', '|1.5|S|', 1), CheatsData) == nil, 'float seq rejected')
    expect(CheatsRule.decode_kv(pkt:gsub('|0|S|', '|0|X|', 1), CheatsData) == nil, 'bad src tag rejected')
    expect(CheatsRule.decode_kv(pkt:gsub('|424242|', '|-5|', 1), CheatsData) == nil, 'bad nonce rejected')
    expect(
        CheatsRule.decode_kv(pkt:gsub('fast_reinforce=false', 'gold_bonus=50'), CheatsData) == nil,
        'dup key rejected'
    )
    expect(
        CheatsRule.decode_kv(pkt:gsub('gold_bonus=50', 'gold_bonus=999'), CheatsData) == nil,
        'bad enum rejected'
    )
end

local function test_kv_codec_and_validation()
    local st = {
        schema = 1,
        initialized = true,
        difficulty = 3,
        campaign_nonce = 424242,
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
    local pkt = CheatsRule.encode_kv(st, CheatsData, 'S')
    expect(type(pkt) == 'string' and #pkt < 200, 'compact CHEAT2 packet < 200B, got ' .. tostring(#pkt))
    expect(pkt:sub(1, 7) == 'CHEAT2|', 'CHEAT2 header emitted')
    local dec = assert(CheatsRule.decode_kv(pkt, CheatsData), 'decoded CHEAT2')
    expect(dec.difficulty == 3 and dec.kv_seq == 0 and dec.src == 'S', 'decoded CHEAT2 header')
    expect(dec.campaign_nonce == 424242, 'decoded CHEAT2 campaign_nonce')
    expect(dec.values.gold_bonus == '50' and dec.values.health_bonus == 'off', 'decoded enums')
    expect(dec.values.free_vision == true and dec.values.free_tech == false, 'decoded bools')
    expect(dec.values.relaxed_limits == true and dec.values.fast_reinforce == false, 'decoded bools 2')

    -- Tactical writeback tag + monotonic sequence + campaign_nonce round-trip.
    st.kv_seq = 7
    local tpkt = CheatsRule.encode_kv(st, CheatsData, 'T')
    local tdec = assert(CheatsRule.decode_kv(tpkt, CheatsData), 'decoded tactical CHEAT2')
    expect(tdec.kv_seq == 7 and tdec.src == 'T' and tdec.campaign_nonce == 424242, 'decoded tactical fields')

    -- Legacy CHEAT1 backward-compatible decode.
    local legacy = 'CHEAT1|3|gold_bonus=50|supply_bonus=preset|health_bonus=off|damage_bonus=25'
        .. '|free_vision=true|free_tech=false|relaxed_limits=true|fast_reinforce=false'
    local ldec = assert(CheatsRule.decode_kv(legacy, CheatsData), 'legacy CHEAT1 decode')
    expect(ldec.difficulty == 3 and ldec.kv_seq == 0 and ldec.src == 'S', 'legacy CHEAT1 header')
    expect(ldec.campaign_nonce == 0 and ldec.values.gold_bonus == '50', 'legacy CHEAT1 values')

    assert_malformed_kv_rejected(pkt)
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
    local attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.0 }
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
    expect(approx(attrs.ResourceToSupplyConversionRate, 1.5, 1e-3), 'supply conv scaled 1.0 -> 1.5')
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
    local send_set = assert(srv_handler, 'server handler bound')
    send_set('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', 'preset'))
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
    expect(approx(res2.strat_supply_delta, 1.50), 'reloaded campaign kept saved supply_bonus=50')
    expect(approx(res2.battle_supply_delta, 1.50 / 1.10), 'reloaded campaign kept battle supply delta')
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

    -- Post-reload live change ('50' -> 'off' on Hard) recovers stock 1.0 from 1.5/applied_delta -> exact 1.0!
    send_set('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'off'))
    expect(
        approx(attrs.ResourceToSupplyConversionRate, 1.0, 1e-4),
        'post-reload override recovered exact base 1.0 -> 1.0'
    )
    ---@type table
    local saved_slot = reloaded2.slots.ai_cheats.data
    expect(approx(saved_slot.applied_supply_delta, 1.0, 1e-4), 'persisted new applied delta')

    -- External economy tech upgrade while gold_bonus='25' is active: toggling back to 'preset' must preserve tech!
    send_set('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '25'))
    expect(attrs.StrategicResourcesPerTurn == 125, 'gold_bonus=25 on Hard set 110 * (1.25/1.10) = 125')
    -- Simulate +25 tech upgrade raising live gold from 125 -> 150 (new effective base = 150 / (1.25/1.10) = 132).
    attrs.StrategicResourcesPerTurn = 150
    send_set('MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', 'preset'))
    expect(
        attrs.StrategicResourcesPerTurn == 132,
        'returning to preset after economy tech preserved upgraded base 132 instead of stale 110'
    )
    -- Restore 110 for the remainder of the reload test.
    attrs.StrategicResourcesPerTurn = 110
    vstate.orig_gold = nil
    vstate.last_gold_target = nil

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    Server._reset_for_test()
end

local function make_effect_server_mock(activated, deactivated, supply_deltas, opts)
    local next_id = 100
    local use_userdata = type(opts) == 'table' and opts.use_userdata == true
    local fail_activation = type(opts) == 'table' and opts.fail_activation == true
    local app_records = {}
    local setter_names = {
        'Set_Source_Object',
        'Set_Target_Object',
        'Set_Original_Source_Object',
        'Set_Original_Target_Object',
        'Set_Original_Player',
    }
    return {
        Create_EffectApplicationStruct = function()
            local setters = {}
            local methods = {}
            for i = 1, #setter_names do
                local sname = setter_names[i]
                methods[sname] = function(_, obj)
                    setters[sname] = obj
                end
            end
            if use_userdata and type(newproxy) == 'function' then
                local ud = newproxy(true)
                local mt = getmetatable(ud)
                mt.__index = methods
                app_records[ud] = { _pg_type = 'CEffectApplicationStruct', setters = setters }
                return ud
            end
            local app = { _pg_type = 'CEffectApplicationStruct', setters = setters }
            for k, fn in pairs(methods) do
                app[k] = fn
            end
            app_records[app] = app
            return app
        end,
        Activate_Effect_Generator = function(name, app)
            expect(type(name) == 'string', 'Activate_Effect_Generator arg #1 must be string')
            local rec = app_records[app]
            expect(
                rec ~= nil and rec._pg_type == 'CEffectApplicationStruct',
                'Activate_Effect_Generator arg #2 must be CEffectApplicationStruct'
            )
            expect(rec.setters.Set_Original_Player ~= nil, 'app struct populated Original_Player')
            if fail_activation then
                return 0
            end
            next_id = next_id + 1
            activated[#activated + 1] = {
                id = next_id,
                name = name,
                player = rec.setters.Set_Original_Player,
                app_type = type(app),
            }
            return next_id
        end,
        Deactivate_Effect_Generator = function(gen_id)
            expect(type(gen_id) == 'number', 'Deactivate_Effect_Generator arg #1 must be numeric ID')
            deactivated[#deactivated + 1] = gen_id
            return true
        end,
        Modify_Player_Currency = function(_, delta)
            supply_deltas[#supply_deltas + 1] = delta
        end,
    }
end

local function verify_midbattle_supply_closed(vstate, kv_mem, supply_deltas)
    expect(#supply_deltas == 0, 'mid-battle supply_bonus change must not mutate live AI Supply')
    expect(vstate.applied_battle_supply ~= true, 'unmutated battle must leave applied_battle_supply false')
    local decoded_late = CheatsRule.decode_kv(kv_mem['v2.ai_cheats'], CheatsData)
    expect(
        decoded_late ~= nil and decoded_late.values.supply_bonus == '50',
        'mid-battle supply_bonus change persisted to KV for next battle/campaign return'
    )
    Bridge.apply_tactical_setting('AI_LATE', vstate, 'supply_bonus', 'off')
    local decoded_off = CheatsRule.decode_kv(kv_mem['v2.ai_cheats'], CheatsData)
    expect(
        #supply_deltas == 0 and decoded_off ~= nil and decoded_off.values.supply_bonus == 'off',
        'apply_tactical_setting supply_bonus toggle persists via KV without mutating live currency'
    )
    -- A second init_tactical call after a mid-battle supply_bonus toggle must also not mutate currency.
    Bridge.apply_tactical_setting('AI_LATE', vstate, 'supply_bonus', '50')
    Bridge.init_tactical('AI_LATE', vstate)
    expect(
        #supply_deltas == 0 and vstate.applied_battle_supply ~= true,
        'second init_tactical after mid-battle supply_bonus toggle respects closed window'
    )
end

local function setup_tactical_supply_env(env, activated, deactivated, supply_deltas, cur)
    local saved = { env.Misc, env.PGGame, env.PGServer }
    env.Misc = {
        GetDifficulty = function()
            return 2
        end,
    }
    env.PGGame = {
        Get_Player_Currency = function()
            return cur
        end,
    }
    env.PGServer = make_effect_server_mock(activated, deactivated, supply_deltas)
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    return saved
end

local function test_battle_supply_flag_separation_and_failure_safety()
    local env = getfenv(0)
    local activated, deactivated, supply_deltas = {}, {}, {}
    local saved = setup_tactical_supply_env(env, activated, deactivated, supply_deltas, 1000)

    -- 1. Early init_tactical(nil, vstate) must NOT lock out Supply before the real ai_player arrives.
    Server.register(Spec)
    Server.set('v2_ai_cheats', 'supply_bonus', '50')
    local nil_vstate = {}
    Bridge.init_tactical(nil, nil_vstate)
    expect(
        nil_vstate.applied_battle_supply ~= true and nil_vstate.battle_supply_window_closed ~= true,
        'ai_player=nil call leaves both Supply flags unset'
    )
    Bridge.init_tactical('AI_REAL', nil_vstate)
    expect(
        #supply_deltas == 1
            and supply_deltas[1] == 500
            and nil_vstate.applied_battle_supply == true
            and nil_vstate.battle_supply_window_closed == true,
        'subsequent real ai_player call applies +500 Supply once and sets both flags'
    )

    -- 2. Currency API failure (Modify_Player_Currency error) must NOT set applied_battle_supply.
    local fail_srv = make_effect_server_mock(activated, deactivated, supply_deltas)
    fail_srv.Modify_Player_Currency = function()
        error('currency API unavailable')
    end
    env.PGServer = fail_srv
    local err_vstate = {}
    Bridge.init_tactical('AI_ERR', err_vstate)
    expect(
        err_vstate.applied_battle_supply ~= true and err_vstate.battle_supply_window_closed == true,
        'failed Modify_Player_Currency closes window without falsely setting applied_battle_supply'
    )

    -- 3. Zero/negative currency or missing API must NOT set applied_battle_supply.
    env.PGGame = {
        Get_Player_Currency = function()
            return 0
        end,
    }
    env.PGServer = make_effect_server_mock(activated, deactivated, supply_deltas)
    local zero_vstate = {}
    Bridge.init_tactical('AI_ZERO', zero_vstate)
    expect(
        zero_vstate.applied_battle_supply ~= true and zero_vstate.battle_supply_window_closed == true,
        'zero starting currency closes window without falsely setting applied_battle_supply'
    )
    env.PGGame = {}
    local noapi_vstate = {}
    Bridge.init_tactical('AI_NOAPI', noapi_vstate)
    expect(
        noapi_vstate.applied_battle_supply ~= true and noapi_vstate.battle_supply_window_closed == true,
        'missing currency API closes window without falsely setting applied_battle_supply'
    )

    env.Misc, env.PGGame, env.PGServer = saved[1], saved[2], saved[3]
    Server._reset_for_test()
end

local function test_tactical_late_sync_fires_effects()
    local env = getfenv(0)
    local activated, deactivated, supply_deltas, upd_count = {}, {}, {}, 0
    local saved = setup_tactical_supply_env(env, activated, deactivated, supply_deltas, 1000)
    local saved_misc, saved_game, saved_srv = saved[1], saved[2], saved[3]

    local kv_mem = {}
    local kv_bridge = {
        get = function(k)
            return kv_mem[k]
        end,
        set = function(k, v)
            kv_mem[k] = v
            return true
        end,
    }
    local vstate = {}
    local res0 = Bridge.init_tactical('AI_LATE', vstate, function()
        upd_count = upd_count + 1
    end, kv_bridge)
    expect(next(res0) == nil and #activated == 0 and #supply_deltas == 0, 'default late-sync starts inert')
    expect(
        vstate.battle_supply_window_closed == true and vstate.applied_battle_supply ~= true,
        'init_tactical closes one-shot battle Supply window without marking currency scaled'
    )
    Server.set('v2_ai_cheats', 'health_bonus', '50')
    Server.set('v2_ai_cheats', 'supply_bonus', '50')
    expect(upd_count == 2, 'late Server.set fired tactical on_update')
    expect(
        #activated == 1 and activated[1].name == 'V2_AI_Cheat_Health_P50',
        'late sync activated health generator'
    )
    expect(activated[1].player == 'AI_LATE', 'app struct bound AI_LATE player')
    verify_midbattle_supply_closed(vstate, kv_mem, supply_deltas)

    -- Changing health_bonus mid-battle must deactivate previous generator ID before activating the new one.
    Server.set('v2_ai_cheats', 'health_bonus', '25')
    expect(#deactivated == 1 and deactivated[1] == activated[1].id, 'changing health deactivated previous ID')
    expect(
        #activated == 2 and activated[2].name == 'V2_AI_Cheat_Health_P25',
        'activated replacement P25 generator'
    )

    -- Resetting health_bonus back to 'preset' must deactivate the active generator ID (zero leftover buffs).
    Server.set('v2_ai_cheats', 'health_bonus', 'preset')
    expect(#deactivated == 2 and deactivated[2] == activated[2].id, 'reset to preset deactivated active ID')
    expect(#activated == 2, 'reset to preset activated zero new generators')

    -- Real build-17044257 CEffectApplicationStruct userdata (newproxy) + failed activation (gen_id=0) never latches.
    local ud_act, ud_deact, ud_sup = {}, {}, {}
    env.PGServer =
        make_effect_server_mock(ud_act, ud_deact, ud_sup, { use_userdata = true, fail_activation = true })
    local fail_vstate = {}
    Server.set('v2_ai_cheats', 'health_bonus', '50')
    Bridge.init_tactical('AI_UD', fail_vstate)
    expect(
        fail_vstate.applied_health_gen == nil and fail_vstate.applied_health_gen_id == nil,
        'failed activation (gen_id=0) must NOT latch applied_health_gen'
    )
    env.PGServer = make_effect_server_mock(ud_act, ud_deact, ud_sup, { use_userdata = true })
    Bridge.init_tactical('AI_UD', fail_vstate)
    expect(
        #ud_act == 1 and ud_act[1].name == 'V2_AI_Cheat_Health_P50' and ud_act[1].app_type == 'userdata',
        'CEffectApplicationStruct userdata accepted and activated cleanly'
    )
    Bridge.deactivate_tactical_effects(fail_vstate)
    expect(
        #ud_deact == 1
            and ud_deact[1] == ud_act[1].id
            and fail_vstate.applied_health_gen == nil
            and fail_vstate.applied_health_gen_id == nil,
        'deactivate_tactical_effects cleanly deactivated userdata generator ID'
    )

    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
    Server._reset_for_test()
end

local function test_tactical_effects_and_fog_bypass()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local activated = {}
    local deactivated = {}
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
    env.PGServer = make_effect_server_mock(activated, deactivated, supply_deltas)

    local vstate = {}
    local res = Bridge.init_tactical('AI_P', vstate)
    expect(res.health_gen == 'V2_AI_Cheat_Health_M33', 'VH Off activated M33 health')
    expect(res.damage_gen == 'V2_AI_Cheat_Damage_M17', 'VH +25 activated M17 damage')
    expect(
        #activated == 2
            and activated[1].name == 'V2_AI_Cheat_Health_M33'
            and activated[2].name == 'V2_AI_Cheat_Damage_M17',
        'generators fired once with real stock signature'
    )
    expect(#supply_deltas == 1 and supply_deltas[1] == -500, 'VH Off supply delta = -500 from 1500')

    -- Second call in same battle must be idempotent (zero duplicate activations/supply grants).
    Bridge.init_tactical('AI_P', vstate)
    expect(
        #activated == 2 and #deactivated == 0 and #supply_deltas == 1,
        'tactical one-shot effects never double-apply'
    )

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
            UpdateCurrency = noop_fn,
            BuildCorpsShoppingList = noop_fn,
            OnAIClearedToStart = noop_fn,
            EndTurn = noop_fn,
            ConvertCurrencyToSupply = noop_fn,
            Purchase = noop_fn,
            PurchaseUnits = noop_fn,
            PlanAttacks = noop_fn,
            ConductMovement = noop_fn,
            CanMoveCorps = function()
                return 1
            end,
            ConductEspionage = noop_fn,
            BuildStructures = noop_fn,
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
        env.InitializeAI = noop_fn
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

    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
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

    -- In-session PG_Load (root identity swap without reloading script) must re-sync Server & reset cached bases!
    local save_b_root = Util.copy(env.V2_BestAI_Strat_StoreRoot())
    save_b_root.slots.ai_cheats.data.values.free_tech = false
    save_b_root.slots.ai_cheats.data.values.relaxed_limits = false
    env.V2_BestAI_StratState.root = save_b_root
    env.TGWStrategicAI.OnAIClearedToStart(nil, { self = env.TGWStrategicAI })
    expect(
        Server.get('v2_ai_cheats', 'free_tech') == false and env.TGWStrategicAI.EnforcedTechProgression == false,
        'in-session PG_Load re-pushed loaded save values to ModSettings.Server'
    )

    -- Tactical hook ordering: PurchaseTrenches (pre-fortification battle supply), DefenseManager:Init
    -- (timer reschedule to 2.5s), self:SpawnDefenders 2-company burst + AllocateTrenches, and Rollback.
    local saved_tgwai = package.preload['AI.TGWAI']
    local saved_siting_pre = package.preload['AI.V2_Strategies.V2_AI_TrenchSiting']
    local saved_siting_ld = package.loaded['AI.V2_Strategies.V2_AI_TrenchSiting']
    local saved_aidata, saved_dm, saved_pm, saved_om, saved_am, saved_cb =
        env.AIData,
        env.DefenseManager,
        env.PreBattleManager,
        env.OffenseManager,
        env.AbilityManager,
        env.CompanyBehaviors
    local saved_load_gd = env.LoadGameplayData
    local saved_require = env.require
    local tac_currency = 1000
    local fort_currency_seen = nil
    local timer_stops, timer_starts = 0, {}
    local file_local_def_update = function() end
    local spawn_seq, added_def_companies, allocated_list_len = 0, {}, 0
    package.loaded['AI.V2_Strategies.V2_AI_TrenchSiting'] = nil
    package.preload['AI.V2_Strategies.V2_AI_TrenchSiting'] = function()
        return {
            run = function(_, _, ctx, player)
                fort_currency_seen = ctx.game.Get_Player_Currency(player)
                tac_currency = tac_currency - 500
                return nil, { spent = 500 }, {}
            end,
        }
    end
    local orig_def_init = function(self, player, gd, _)
        self.Player = player
        self.GameplayData = gd
        self.DefenseTick = 5.0
        self.UpdateTimer = {
            func = file_local_def_update,
            data = { self = self },
            Stop = function()
                timer_stops = timer_stops + 1
            end,
            Start = function(_, rec, sec, fn, d)
                timer_starts[#timer_starts + 1] = { rec = rec, sec = sec, fn = fn, data = d }
            end,
        }
        self.UpdateTimer:Start(true, self.DefenseTick, file_local_def_update, { self = self })
    end
    local orig_spawn_def = function(_, _)
        spawn_seq = spawn_seq + 1
        return { { co_id = spawn_seq } }
    end
    local orig_alloc_trenches = function(_, list)
        allocated_list_len = type(list) == 'table' and #list or 0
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
            ObjectsToTrack = {},
            Assets = {
                DefensiveCompanies = {
                    Add = function(_, ref, bh, gd)
                        local entry = { gameReference = ref, behaviors = bh, GameplayData = gd }
                        added_def_companies[#added_def_companies + 1] = entry
                        return entry
                    end,
                },
            },
        }
        env.PreBattleManager = {
            PurchaseTrenches = function(_, _, _, _)
                tac_currency = tac_currency - 500
                return 500
            end,
            Supplement = function()
                return 0
            end,
        }
        env.OffenseManager = {
            Init = function(_, _, _) end,
            Director = noop_fn,
            ScoutCheck = noop_fn,
            CoordinateAttackers = noop_fn,
        }
        env.DefenseManager = {
            GamePhaseStarted = true,
            DefenseTick = 5.0,
            GameplayData = env.AIData,
            Assets = env.AIData.Assets,
            Init = orig_def_init,
            SpawnDefenders = orig_spawn_def,
            AllocateDefenses = noop_fn,
            AllocateTrenches = orig_alloc_trenches,
        }
        env.CompanyBehaviors = {
            SetBehaviors = function(_, co)
                return { co = co }
            end,
        }
        env.AbilityManager = { LaunchAirMission = noop_fn, RequestArtillery = noop_fn }
        env.LoadGameplayData = noop_fn
        env.InitializeAI = noop_fn
        return true
    end
    env.PGGame.Get_Player_Currency = function()
        return tac_currency
    end
    env.PGGame.Is_Object_Valid = function(obj)
        return type(obj) == 'table' and obj.dead ~= true
    end
    local tac_act, tac_deact, tac_sup = {}, {}, {}
    local tac_srv = make_effect_server_mock(tac_act, tac_deact, tac_sup)
    local orig_mod_cur = tac_srv.Modify_Player_Currency
    tac_srv.Modify_Player_Currency = function(p, delta)
        orig_mod_cur(p, delta)
        tac_currency = tac_currency + delta
    end
    env.PGServer = tac_srv

    -- Simulate build-17044257 non-caching Sandbox:restricted_require for AICheatsBridge across VMs!
    local kv_shared = {}
    local shared_kv_bridge = {
        get = function(k)
            return kv_shared[k]
        end,
        set = function(k, v)
            kv_shared[k] = v
            return true
        end,
    }
    env.require = function(mod_name)
        if mod_name == 'ModSettings.AICheatsBridge' then
            return assert(loadfile(lua_root .. 'ModSettings/AICheatsBridge.lua'), 'load bridge')()
        end
        return saved_require(mod_name)
    end
    -- Strategic writes CHEAT1 into shared_kv_bridge via witness (no module-local kv_bridge needed!).
    env.V2_BestAI_StratState = nil
    Server._reset_for_test()
    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
    env.V2_BestAI_Strat_AttachWitness({ kv_bridge = shared_kv_bridge })
    env.Misc = {
        GetDifficulty = function()
            return 2
        end,
    }
    env.InitializeAI(1, 1)
    Server.set('v2_ai_cheats', 'health_bonus', '50')
    Server.set('v2_ai_cheats', 'supply_bonus', '50')
    Server.set('v2_ai_cheats', 'relaxed_limits', true)
    Server.set('v2_ai_cheats', 'fast_reinforce', true)
    expect(kv_shared[CheatsData.kv_key] ~= nil, 'Strategic wrote CHEAT1 across non-caching require')

    -- Tactical loads fresh non-cached AICheatsBridge, reads CHEAT1 via witness.kv_bridge.
    env.V2_BestAI_State = nil
    dofile(lua_root .. 'AI/V2_BestAI_Tactical.lua')
    env.V2_BestAI_AttachWitness({ kv_bridge = shared_kv_bridge })
    env.LoadGameplayData('AI.data.DEFEND')
    -- Step 1: PreBattleManager:PurchaseTrenches scales FULL starting Supply (1000 -> +500 = 1500) BEFORE spending!
    env.PreBattleManager:PurchaseTrenches('AI_TAC', 500, {})
    expect(
        #tac_sup == 1 and tac_sup[1] == 500,
        'battle_supply_delta scaled full starting 1000 Supply before forts'
    )
    expect(fort_currency_seen == 1500, 'TrenchSiting saw boosted 1500 starting Supply before spending')
    -- Step 2: DefenseManager:Init hardcodes tick=5, wrapper reschedules live UpdateTimer to 2.5s!
    env.DefenseManager:Init('AI_TAC', env.AIData, {})
    expect(env.DefenseManager.DefenseTick == 2.5, 'DefenseManager:Init wrapper set DefenseTick=2.5')
    expect(
        timer_stops == 1 and #timer_starts == 2 and timer_starts[2].sec == 2.5,
        'DefenseManager:Init wrapper stopped 5s timer and restarted live timer at 2.5s'
    )
    expect(
        timer_starts[2].fn == file_local_def_update,
        'restarted timer preserved stock DefenseUpdate callback'
    )
    -- Step 3: OffenseManager:Init + AllocateDefenses.
    env.OffenseManager:Init('AI_TAC', env.AIData)
    env.DefenseManager:AllocateDefenses({})
    expect(env.AIData.MaxActiveTanks == 8, 'relaxed_limits raised MaxActiveTanks to 8')
    expect(env.AIData.DefensePulse == 2.5, 'fast_reinforce set DefensePulse=2.5')
    -- Step 4: Live self:SpawnDefenders(1) spawns 2-company burst + AllocateTrenches allocates both!
    local first_sp = env.DefenseManager:SpawnDefenders(1)
    expect(spawn_seq == 2, 'self:SpawnDefenders(1) spawned 2-company burst')
    expect(#first_sp == 1 and #added_def_companies == 1, '2nd burst company registered in DefensiveCompanies')
    env.DefenseManager:AllocateTrenches({ { gameReference = first_sp[1] } })
    expect(allocated_list_len == 2, 'AllocateTrenches allocated trenches for BOTH burst companies')
    -- Step 4b: Burst company destroyed before AllocateToTrenches timer fires must be filtered out (zero dead handles!).
    local second_sp = env.DefenseManager:SpawnDefenders(1)
    expect(#added_def_companies == 2, 'queued second burst company')
    added_def_companies[2].gameReference.dead = true
    env.DefenseManager:AllocateTrenches({ { gameReference = second_sp[1] } })
    expect(allocated_list_len == 1, 'dead burst defender stripped before stock AllocateTrenches')
    env.V2_BestAI_Rollback()
    expect(
        env.DefenseManager.Init == orig_def_init and env.DefenseManager.SpawnDefenders == orig_spawn_def,
        'Rollback restored DefenseManager.Init and DefenseManager.SpawnDefenders'
    )
    expect(
        #tac_act == 1 and #tac_deact == 1 and tac_deact[1] == tac_act[1].id,
        'Rollback deactivated active tactical cheat EffectGenerator ID'
    )
    expect(
        env.DefenseManager.DefenseTick == 5.0
            and timer_stops == 2
            and #timer_starts == 3
            and timer_starts[3].sec == 5.0,
        'Rollback restored DefenseManager.DefenseTick=5.0 and restarted UpdateTimer at 5.0s'
    )
    expect(
        env.AIData.MaxActiveTanks == 4 and env.AIData.DefensePulse == 5.0,
        'Rollback restored stock AIData.MaxActiveTanks and DefensePulse'
    )
    env.require = saved_require
    env.CompanyBehaviors = saved_cb
    package.preload['AI.V2_Strategies.V2_AI_TrenchSiting'] = saved_siting_pre
    package.loaded['AI.V2_Strategies.V2_AI_TrenchSiting'] = saved_siting_ld

    -- Pre-cheats schema=3 save (missing slots.ai_cheats) must load with valid_load=true and preserve persona/habits!
    local StratRule = require('V2.Mechanics.enemy_commander_strategic')
    local StratData = require('V2.Mechanics.enemy_commander_strategicData')
    local PersRule = require('V2.Mechanics.general_personas')
    local PersData = require('V2.Mechanics.general_personasData')
    local legacy_rt = make_runtime({
        { rule = StratRule, data = StratData },
        { rule = PersRule, data = PersData },
    })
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
    ---@type table
    local legacy_pers = legacy_root.slots.general_personas.data
    local saved_persona_id = legacy_pers.persona_id
    expect(
        type(saved_persona_id) == 'string' and legacy_root.slots.ai_cheats == nil,
        'legacy save lacks ai_cheats'
    )
    local load_flag = nil
    env.V2_BestAI_StratState = nil
    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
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

local function click_button(signals, target)
    for i = 1, #signals do
        if signals[i].event == 'Button_Clicked' and signals[i].target == target then
            signals[i].fn('Button_Clicked', target, nil, signals[i])
        end
    end
end

local function verify_pager_buttons(env, mg, signals, mods_btn, game_btn)
    local extra_settings = {}
    for k = 1, 6 do
        extra_settings[k] =
            { key = 'k' .. tostring(k), label = 'K' .. tostring(k), type = 'bool', default = false }
    end
    env.ModSettings.Register({
        mod_id = 'pager_test_mod',
        title = 'Pager Mod',
        order = 99,
        settings = extra_settings,
    })
    click_button(signals, mods_btn)
    local prev_b = mg.children.V2ModPrev_Button
    local next_b = mg.children.V2ModNext_Button
    local prev_t = mg.children.V2ModPrev_Text
    local next_t = mg.children.V2ModNext_Text
    local page_t = mg.children.V2ModPage_Text
    expect(prev_b ~= nil and prev_b.cloned_from == 'Okay_Button', 'V2ModPrev_Button cloned from Okay_Button')
    expect(next_b ~= nil and next_b.cloned_from == 'Okay_Button', 'V2ModNext_Button cloned from Okay_Button')
    expect(
        prev_b.text ~= nil and next_b.text ~= nil and prev_t == nil and next_t == nil,
        'native Okay_Button pager renders single caption without duplicate text overlay'
    )
    expect(
        prev_b.hidden == false and page_t ~= nil and page_t.hidden == false and next_b.hidden == false,
        'native Okay_Button pager nodes visible while Mods tab is active'
    )
    click_button(signals, game_btn)
    expect(
        prev_b.hidden == true and page_t.hidden == true and next_b.hidden == true,
        'switching to stock Options tab hides all native pager widgets without sparse-array leak'
    )
    click_button(signals, mods_btn)
    expect(
        prev_b.hidden == false and page_t.hidden == false and next_b.hidden == false,
        'returning to Mods tab restores all native pager widgets'
    )
end

local function verify_subtitle_header_render(net_handlers, mg)
    local sub = 'Changes here do not carry over between the campaign map and battles. '
        .. 'Install the Great War V2 add-on for that.'
    local payload = Registry.encode_spec({
        mod_id = Spec.mod_id,
        title = Spec.title,
        subtitle = sub,
        version = Spec.version,
        order = Spec.order,
        settings = Spec.settings,
    })
    expect(type(payload) == 'string' and #net_handlers >= 1, 'subtitle spec encoded and UI handler bound')
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_REGISTER', payload)
    end
    local hdr1 = mg.children.V2ModHdr_1
    local hdr2 = mg.children.V2ModHdr_2
    local hdr3 = mg.children.V2ModHdr_3
    expect(
        hdr1 ~= nil and hdr1.hidden == false and hdr1.text == 'TEXT_V2_ADDON_MISSING_NOTICE',
        'missing add-on notice rendered at top when bridge absent'
    )
    expect(
        hdr2 ~= nil and hdr2.hidden == false and hdr2.text == 'TEXT_V2_MODS_RAW:AI Cheats',
        'AI Cheats title header rendered'
    )
    expect(
        hdr3 ~= nil and hdr3.hidden == false and hdr3.text == ('TEXT_V2_MODS_RAW:' .. sub),
        'no-add-on subtitle header rendered below title'
    )
end

local function test_ui_renders_all_8_ai_cheat_rows()
    local env = getfenv(0)
    local saved_pggame = env.PGGame
    local saved_reg = env.Register_GUI_Event_Signal
    local saved_sfx = env.Client_Start_SFX_Event_2D
    local signals = {}
    local net_handlers = {}
    env.Register_GUI_Event_Signal = function(ev, target, fn, ud)
        signals[#signals + 1] = { event = ev, target = target, fn = fn, ud = ud }
    end
    env.Client_Start_SFX_Event_2D = function() end
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            net_handlers[#net_handlers + 1] = fn
        end,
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
        local clone = new_w(cname, target_parent or self.parent, b.x, b.y, b.width, b.height)
        clone.cloned_from = self.name
        return clone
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
    local tab_defs = {
        { btn = 'Game_Settings_Button', pfx = 'Gameplay', grp = 'General_Group', x = 0.06 },
        { btn = 'Video_Settings_Button', pfx = 'Video', grp = 'Video_Group', x = 0.285 },
        { btn = 'Audio_Settings_Button', pfx = 'Audio', grp = 'Audio_Group', x = 0.51 },
        { btn = 'Key_Bindings_Button', pfx = 'Bindings', grp = 'Key_Bindings_Group', x = 0.735 },
    }
    for i = 1, #tab_defs do
        local d = tab_defs[i]
        reg(d.btn, menu, d.x, 0.075, 0.205, 0.041)
        reg(d.pfx .. 'Title_Text', titles, d.x, 0.075, 0.205, 0.041)
        reg(d.pfx .. 'Off_Frame', off_g, d.x, 0.075, 0.205, 0.041)
        reg(d.pfx .. 'OnFrames_Group', on_g, d.x, 0.075, 0.205, 0.041)
        reg(d.pfx .. 'AnimFrames_Group', off_g, d.x, 0.075, 0.205, 0.041)
        reg(d.grp, mg, 0.06, 0.14, 0.88, 0.60)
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
    reg('Okay_Button', mg, 0.60, 0.88, 0.16, 0.05)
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
    click_button(signals, mods_btn)
    local notice_hdr = mg.children.V2ModHdr_1
    local hdr = mg.children.V2ModHdr_2
    expect(
        notice_hdr ~= nil and notice_hdr.hidden == false and notice_hdr.text == 'TEXT_V2_ADDON_MISSING_NOTICE',
        'missing add-on notice rendered first when bridge absent'
    )
    expect(
        hdr ~= nil and hdr.hidden == false and hdr.text == 'TEXT_V2_MODS_RAW:AI Cheats',
        'AI Cheats header rendered'
    )
    for i = 1, 4 do
        local cmb = mg.children['V2ModCmb_' .. tostring(i)]
        local chk = mg.children['V2ModBoolBtn_' .. tostring(i)]
        expect(cmb ~= nil and cmb.hidden == false, 'enum row ' .. tostring(i) .. ' visible')
        expect(chk ~= nil and chk.hidden == false, 'bool row ' .. tostring(i) .. ' visible')
        expect(cmb.bounds.y >= 0 and cmb.bounds.y + cmb.bounds.height <= 1.001, 'enum row fits Main_Group')
        expect(chk.bounds.y >= 0 and chk.bounds.y + chk.bounds.height <= 1.001, 'bool row fits Main_Group')
    end
    verify_pager_buttons(env, mg, signals, mods_btn, comps.Game_Settings_Button)
    verify_subtitle_header_render(net_handlers, mg)

    UI._reset_for_test()
    env.PGGame = saved_pggame
    env.Register_GUI_Event_Signal = saved_reg
    env.Client_Start_SFX_Event_2D = saved_sfx
end

local function make_two_vm_server_env(env, net_handlers, synced_msgs, attrs, supply_box, gen_calls)
    env.PGGame = {
        Register_Network_Message_Handler = function(fn)
            net_handlers[#net_handlers + 1] = fn
        end,
        Client_Send_Network_Message = function(_, msg, param)
            synced_msgs[#synced_msgs + 1] = { msg = msg, param = param }
        end,
        Get_Object_Attribute_Value = function(_, attr)
            return attrs[attr]
        end,
        Get_Player_Currency = function()
            return supply_box.val
        end,
    }
    env.PGServer = {
        Set_Object_Attribute = function(_, attr, val)
            attrs[attr] = val
        end,
        Modify_Player_Currency = function(_, delta)
            supply_box.val = supply_box.val + delta
        end,
        Create_EffectApplicationStruct = function()
            return {}
        end,
        Activate_Effect_Generator = function(name)
            gen_calls[#gen_calls + 1] = name
            return #gen_calls
        end,
        Deactivate_Effect_Generator = function()
            return true
        end,
    }
end

local function broadcast_set(net_handlers, key, val)
    local payload = Registry.encode_set('v2_ai_cheats', key, val)
    for i = 1, #net_handlers do
        net_handlers[i]('MODSETTINGS_SET', payload)
    end
end

local function find_obs(events, kind)
    for i = #events, 1, -1 do
        if events[i].kind == kind then
            return events[i]
        end
    end
    return nil
end

local function assert_sync_value_broadcast(msgs)
    for i = 1, #msgs do
        if msgs[i].msg == 'MODSETTINGS_SYNC_VALUE' then
            return
        end
    end
    error('expected MODSETTINGS_SYNC_VALUE broadcast to Client UI')
end

local function verify_tactical_vm_phase(env, kv_store)
    local tac_handlers, tac_synced, tac_gens = {}, {}, {}
    local tac_supply = { val = 125 }
    make_two_vm_server_env(env, tac_handlers, tac_synced, {}, tac_supply, tac_gens)
    Server._reset_for_test()
    local tac_obs = {}
    local tac_vstate = {}
    Bridge.set_observer(function(ev)
        tac_obs[#tac_obs + 1] = ev
    end, tac_vstate)
    local tac_updates = {}
    local tac_res = Bridge.init_tactical({ id = 'ai_tac' }, tac_vstate, function(upd)
        tac_updates[#tac_updates + 1] = upd
    end)

    local want_add = math.floor(125 * ((1.50 / 1.10) - 1.0) + 0.5)
    expect(want_add == 45 and tac_supply.val == 170, 'odd S0=125 scaled by exact rounded delta 45 -> 170')
    local sup_ev = assert(find_obs(tac_obs, 'battle_supply'), 'battle_supply observer recorded')
    expect(sup_ev.from_kv == true, 'battle_supply observer recorded from_kv')
    expect(
        sup_ev.before == 125 and sup_ev.add == 45 and sup_ev.applied_after == 170,
        'read-back applied_after=170'
    )
    expect(tac_res.fast_reinforce == true and #tac_gens == 0, 'tactical got fast_reinforce and 0 unused gens')
    expect(Server.get('v2_ai_cheats', 'supply_bonus') == '50', 'tactical UI synced supply_bonus=50')
    expect(Server.get('v2_ai_cheats', 'fast_reinforce') == true, 'tactical UI synced fast_reinforce=true')
    assert_sync_value_broadcast(tac_synced)

    broadcast_set(tac_handlers, 'fast_reinforce', false)
    expect(
        #tac_updates == 1 and tac_updates[1].fast_reinforce == nil,
        'mid-battle toggle updated tactical live'
    )
    local mid_dec =
        assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData), 'tactical writeback decoded')
    expect(mid_dec.src == 'T' and mid_dec.kv_seq == 3, 'tactical writeback src=T seq=3')
    expect(mid_dec.values.fast_reinforce == false, 'tactical writeback recorded fast_reinforce=false')
end

local function verify_strategic_return_and_isolation(env, rt, ai, kv_store, tac_ret_box, saved_prebattle)
    local ret_handlers, ret_synced, ret_gens = {}, {}, {}
    local ret_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.50 }
    make_two_vm_server_env(env, ret_handlers, ret_synced, ret_attrs, { val = 0 }, ret_gens)
    Server._reset_for_test()
    local ret_root = Store.start(rt, 0, saved_prebattle, true)
    local ret_obs = {}
    local ret_vstate = {}
    Bridge.set_observer(function(ev)
        ret_obs[#ret_obs + 1] = ev
    end, ret_vstate)

    tac_ret_box.val = true
    local ret_res = Bridge.sync_strategic(rt, ret_root, ai, ret_vstate)
    expect(ret_res.fast_reinforce == nil, 'Strategic return adopted mid-battle fast_reinforce=false')
    expect(approx(ret_res.strat_supply_delta, 1.50), 'Strategic return kept supply_bonus=50')
    local ret_slot = ret_root.slots.ai_cheats.data
    ---@cast ret_slot table
    expect(ret_slot.kv_seq == 3, 'Strategic store adopted kv_seq=3')
    expect(
        Server.get('v2_ai_cheats', 'fast_reinforce') == false,
        'Strategic Server synced fast_reinforce=false'
    )
    expect(Server.get('v2_ai_cheats', 'supply_bonus') == '50', 'Strategic Server kept supply_bonus=50')
    local ret_ev = find_obs(ret_obs, 'strat_return')
    expect(ret_ev ~= nil and ret_ev.kv_applied == true, 'observer recorded strat_return adoption')
    local consumed = CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData)
    expect(consumed ~= nil and consumed.src == 'S' and consumed.kv_seq == 3, 'Strategic consumed src=T tag')

    broadcast_set(ret_handlers, 'supply_bonus', 'preset')
    expect(approx(ret_attrs.ResourceToSupplyConversionRate, 1.00, 1e-4), 'supply rate restored to exact 1.00')

    -- True manual reload of pre-battle save P234-SETTINGS after abandoned battle toggle MUST NOT adopt KV.
    local pre_slot = saved_prebattle.slots.ai_cheats.data
    ---@cast pre_slot table
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv({
        difficulty = 3,
        kv_seq = 9,
        campaign_nonce = pre_slot.campaign_nonce,
        values = {
            gold_bonus = 'preset',
            supply_bonus = 'preset',
            health_bonus = 'preset',
            damage_bonus = 'preset',
            free_vision = false,
            free_tech = false,
            relaxed_limits = false,
            fast_reinforce = false,
        },
    }, CheatsData, 'T')
    tac_ret_box.val = false
    Server._reset_for_test()
    local reload_root = Store.start(rt, 0, saved_prebattle, true)
    local reload_res = Bridge.sync_strategic(rt, reload_root, ai, {})
    expect(reload_res.fast_reinforce == true, 'manual reload of pre-battle save ignores abandoned battle KV')
    local reload_kv = CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData)
    expect(
        reload_kv ~= nil and reload_kv.src == 'S' and reload_kv.kv_seq == 2,
        'manual reload reset stale KV back to loaded save seq=2'
    )

    -- Saved Campaign B (initialized=true, different campaign_nonce) rejects mismatched nonce even if tac_ret=true.
    local camp_b_root = Store.start(rt, 0, nil, false)
    Server._reset_for_test()
    Bridge.sync_strategic(rt, camp_b_root, ai, {})
    local saved_b = Util.copy(camp_b_root)
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv({
        difficulty = 3,
        kv_seq = 99,
        campaign_nonce = pre_slot.campaign_nonce,
        values = {
            gold_bonus = '50',
            supply_bonus = '50',
            health_bonus = 'preset',
            damage_bonus = 'preset',
            free_vision = true,
            free_tech = true,
            relaxed_limits = true,
            fast_reinforce = true,
        },
    }, CheatsData, 'T')
    tac_ret_box.val = true
    Server._reset_for_test()
    local loaded_b = Store.start(rt, 0, saved_b, true)
    local res_b = Bridge.sync_strategic(rt, loaded_b, ai, {})
    expect(next(res_b) == nil, 'saved Campaign B rejects mismatched campaign_nonce tactical KV')

    -- Fresh Campaign C ignores stale tactical KV and resets KV cleanly.
    local fresh_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.10 }
    make_two_vm_server_env(env, {}, {}, fresh_attrs, { val = 0 }, {})
    Server._reset_for_test()
    local fresh_root = Store.start(rt, 0, nil, false)
    local fresh_res = Bridge.sync_strategic(rt, fresh_root, ai, {})
    expect(next(fresh_res) == nil, 'fresh Campaign C ignores stale prior-campaign tactical KV')
    expect(
        approx(fresh_attrs.ResourceToSupplyConversionRate, 1.10),
        'fresh Campaign C leaves stock attrs untouched'
    )
    local fresh_kv = CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData)
    expect(
        fresh_kv ~= nil and fresh_kv.src == 'S' and fresh_kv.kv_seq == 0,
        'fresh Campaign C reset KV cleanly'
    )
end

local function test_two_vm_production_kv_handoff_and_return()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv, saved_v2 = env.Misc, env.PGGame, env.PGServer, env.V2Engine
    local kv_store = {}
    local tac_ret_box = { val = false }
    env.V2Engine = {
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val
        end,
    }
    env.Misc = {
        GetDifficulty = function()
            return 3
        end,
    }

    local strat_handlers, strat_synced, strat_gens = {}, {}, {}
    local strat_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.00 }
    make_two_vm_server_env(env, strat_handlers, strat_synced, strat_attrs, { val = 0 }, strat_gens)
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    Bridge.set_observer(nil)

    local rt = make_runtime()
    local root = Store.start(rt, 0, nil, false)
    local ai = { AIPlayer = { id = 'ai_hard' }, StrategicSupplyBalance = 320 }
    local strat_obs = {}
    local strat_vstate = {}
    Bridge.set_observer(function(ev)
        strat_obs[#strat_obs + 1] = ev
    end, strat_vstate)

    local init_res = Bridge.sync_strategic(rt, root, ai, strat_vstate)
    expect(next(init_res) == nil, 'Hard campaign defaults start all 8 off')
    local init_ev = find_obs(strat_obs, 'strat_init')
    expect(
        init_ev ~= nil
            and approx(init_ev.base_supply_rate, 1.00)
            and init_ev.base_gold_rate == 110
            and init_ev.strat_supply == 320,
        'strat_init observer recorded baseline OFF supply/gold/rate before any toggle'
    )
    expect(approx(strat_attrs.ResourceToSupplyConversionRate, 1.00), 'stock supply rate untouched at defaults')
    expect(strat_attrs.StrategicResourcesPerTurn == 110, 'stock gold untouched at defaults')
    expect(kv_store['v2.ai_cheats'] ~= nil, 'production AICheatsKV wrote initial CHEAT2 packet automatically')

    broadcast_set(strat_handlers, 'supply_bonus', '50')
    broadcast_set(strat_handlers, 'fast_reinforce', true)
    expect(
        approx(strat_attrs.ResourceToSupplyConversionRate, 1.50, 1e-4),
        'strategic supply rate scaled to 1.50'
    )
    local attr_ev = find_obs(strat_obs, 'strat_attr')
    expect(attr_ev ~= nil and approx(attr_ev.applied, 1.50, 1e-4), 'observer recorded read-back applied attr')
    local strat_slot = root.slots.ai_cheats.data
    ---@cast strat_slot table
    expect(strat_slot.kv_seq == 2, 'strategic kv_seq advanced to 2')

    local saved_prebattle = Util.copy(root)
    verify_tactical_vm_phase(env, kv_store)
    verify_strategic_return_and_isolation(env, rt, ai, kv_store, tac_ret_box, saved_prebattle)

    Bridge.set_kv_bridge(nil)
    Bridge.set_observer(nil)
    Server._reset_for_test()
    env.Misc, env.PGGame, env.PGServer, env.V2Engine = saved_misc, saved_game, saved_srv, saved_v2
end

local function test_unreadable_kv_leaves_stock_ai_unchanged()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv, saved_v2 = env.Misc, env.PGGame, env.PGServer, env.V2Engine
    local AICheatsKV = require('ModSettings.AICheatsKV')
    local kv_cases = {
        { label = 'V2Engine absent', v2 = nil },
        {
            label = 'KV_Get returns ERR_LOG_ONLY',
            v2 = {
                KV_Get = function()
                    return nil, 'ERR_LOG_ONLY'
                end,
                KV_Set = function()
                    return nil, 'ERR_LOG_ONLY'
                end,
            },
        },
        {
            label = 'KV_Get throws',
            v2 = {
                KV_Get = function()
                    error('kv fault')
                end,
                KV_Set = function()
                    error('kv fault')
                end,
            },
        },
        {
            label = 'KV_Get returns corrupt garbage',
            v2 = {
                KV_Get = function()
                    return 'CORRUPT|99|bad'
                end,
                KV_Set = function()
                    return true
                end,
            },
        },
    }
    for i = 1, #kv_cases do
        local c = kv_cases[i]
        env.V2Engine = c.v2
        expect(AICheatsKV.get('df.in') == nil, c.label .. ': disallowed key get rejected')
        expect(AICheatsKV.set('df.in', 'x') == false, c.label .. ': disallowed key set rejected')
        local supply_box = { val = 200 }
        local gen_calls = {}
        make_two_vm_server_env(env, {}, {}, {}, supply_box, gen_calls)
        env.Misc = {
            GetDifficulty = function()
                error('GetDifficulty must not run when KV unreadable and defaults active')
            end,
        }
        Server._reset_for_test()
        Bridge.set_kv_bridge(nil)
        Bridge.set_observer(nil)
        local res = Bridge.init_tactical({ id = 'ai_failclosed' }, {})
        expect(next(res) == nil, c.label .. ': tactical fails closed to empty defaults')
        expect(supply_box.val == 200 and #gen_calls == 0, c.label .. ': stock AI untouched (0 mutations)')
    end
    Server._reset_for_test()
    env.Misc, env.PGGame, env.PGServer, env.V2Engine = saved_misc, saved_game, saved_srv, saved_v2
end

local function load_witness_module()
    if extracted_mode then
        return require('AI.V2_TESTAiCheats')
    end
    local orig_path = package.path
    package.path = 'tools/lua/?.lua;' .. package.path
    local mod = require('V2_TESTAiCheats')
    package.path = orig_path
    return mod
end

local function test_passive_witness_logs_applied_values()
    local env = getfenv(0)
    local saved_v2 = env.V2Engine
    local Witness = load_witness_module()
    local lines = {}
    local v2_lines = {}
    env.V2Engine = {
        Log = function(level, line)
            expect(level == 'INFO', 'default V2Engine.Log uses INFO level')
            v2_lines[#v2_lines + 1] = line
            return true
        end,
    }
    local w_custom = Witness.create(function(line)
        lines[#lines + 1] = line
    end)
    local w_default = Witness.create()
    expect(w_custom.kv_bridge == nil and w_default.kv_bridge == nil, 'passive witness never supplies kv_bridge')
    local events = {
        {
            kind = 'strat_init',
            difficulty = 2,
            base_supply_rate = 1.1,
            base_gold_rate = 110,
            strat_supply = 320,
            values = CheatsData.defaults,
        },
        {
            kind = 'strat_set',
            key = 'supply_bonus',
            value = '50',
            difficulty = 3,
            kv_seq = 1,
            cur_supply_rate = 1.5,
            cur_gold_rate = 110,
            values = { fast_reinforce = false, supply_bonus = '50' },
        },
        {
            kind = 'strat_attr',
            attr = 'ResourceToSupplyConversionRate',
            orig = 1.1,
            applied = 1.5,
            delta = 1.5 / 1.1,
        },
        {
            kind = 'battle_supply',
            from_kv = true,
            before = 125,
            add = 45,
            applied_after = 170,
            delta = 1.5 / 1.1,
        },
        { kind = 'gen_act', name = 'V2_AI_Cheat_Health_P20', id = 7 },
        {
            kind = 'tactical_sync',
            from_kv = true,
            difficulty = 3,
            kv_seq = 2,
            cur_supply = 170,
            values = { supply_bonus = '50', fast_reinforce = true },
        },
        {
            kind = 'strat_return',
            kv_applied = true,
            difficulty = 3,
            kv_seq = 3,
            cur_supply_rate = 1.5,
            values = { fast_reinforce = false, supply_bonus = '50' },
        },
    }
    for _, w in ipairs({ w_custom, w_default }) do
        for i = 1, #events do
            w.cheat_observer(events[i])
        end
        w.on_cheat_flags({ fast_reinforce = true }, { DefenseTick = 2.5 }, { DefensePulse = 2.5 })
        w.on_burst_spawn(1)
        w.on_cheat_flags({}, { DefenseTick = 5 }, { DefensePulse = 5 })
    end
    Witness.log_relay_alive('strategic', function(line)
        lines[#lines + 1] = line
    end)
    Witness.log_relay_alive('strategic')
    env.V2Engine = saved_v2

    expect(#lines == #v2_lines and #v2_lines == 11, 'default V2Engine.Log route captured all 11 witness lines')
    local joined = table.concat(v2_lines, '\n')
    expect(
        joined:find('%[V2_AICheats%] relay_alive mode=strategic', 1) ~= nil,
        'witness logged relay_alive via V2Engine.Log'
    )
    expect(
        joined:find(
            '%[V2_AICheats%] strat_init diff=2 base_supply_rate=1%.1 base_gold_rate=110 strat_supply=320',
            1
        ) ~= nil,
        'witness logged strat_init via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] strat_set key=supply_bonus val=50 diff=3 seq=1 cur_supply_rate=1%.5', 1)
            ~= nil,
        'witness logged strat_set with live read-back rate via V2Engine.Log'
    )
    expect(
        joined:find(
            '%[V2_AICheats%] strat_attr attr=ResourceToSupplyConversionRate orig=1%.1000 applied=1%.5000',
            1
        ) ~= nil,
        'witness logged applied strat_attr via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] battle_supply from_kv=true before=125 add=45 applied_after=170', 1) ~= nil,
        'witness logged applied battle_supply via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] gen_act name=V2_AI_Cheat_Health_P20 id=7', 1) ~= nil,
        'witness logged gen_act activation via V2Engine.Log'
    )
    expect(
        joined:find(
            '%[V2_AICheats%] tactical_sync from_kv=true diff=3 seq=2 cur_supply=170 supply=50 fast=true',
            1
        ) ~= nil,
        'witness logged tactical_sync with live supply via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] fast_reinforce active=true applied_tick=2%.5 applied_pulse=2%.5', 1) ~= nil,
        'witness logged applied fast_reinforce ON via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] burst_spawn extra=1', 1) ~= nil,
        'witness logged burst_spawn via V2Engine.Log'
    )
    expect(
        joined:find('%[V2_AICheats%] fast_reinforce active=false applied_tick=5 applied_pulse=5', 1) ~= nil,
        'witness logged applied fast_reinforce OFF via V2Engine.Log'
    )
    expect(
        joined:find(
            '%[V2_AICheats%] strat_return kv_applied=true diff=3 seq=3 cur_supply_rate=1%.5 fast=false supply=50',
            1
        ) ~= nil,
        'witness logged strat_return with live supply rate via V2Engine.Log'
    )
end

local function make_stub_pgai()
    return {
        AIUtilStrategic_Get_Buildable_Object_List_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Buildable_Object_List = function()
            return {}
        end,
        AIUtilStrategic_Get_Region_Corps_Type_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Buildable_Structure_List = function()
            return {}
        end,
        AIUtilStrategic_Get_Buildable_Structure_List_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Region_Structures = function()
            return {}
        end,
        AIUtilStrategic_Get_Region_Structures_Count = function()
            return 0
        end,
        AIUtilStrategic_Get_Espionage_Mission_Resource_Cost = function()
            return 0
        end,
        AIUtilStrategic_Convert_Resources_To_Supply = function()
            return false
        end,
        AIUtilStrategic_Build_Object = function()
            return false
        end,
    }
end

local function make_stub_strat_ai(ai_player)
    return {
        AIPlayer = ai_player,
        GameRound = 1,
        StrategicGoldBalance = 2000,
        StrategicSupplyBalance = 320,
        TotalOwnedRegions = 4,
        OwnedRegions = {},
        EnemyRegions = {},
        AssaultsPlanned = {},
        HeatMapSize = 0,
        EnforcedTechProgression = true,
        UpdateCurrency = noop_fn,
        UpdateSupply = noop_fn,
        BuildCorpsShoppingList = noop_fn,
        OnAIClearedToStart = noop_fn,
        StrategicAttackFinished = noop_fn,
        EndTurn = noop_fn,
        ConductMovement = noop_fn,
        CanMoveCorps = noop_fn,
        PlanAttacks = noop_fn,
        ConductEspionage = noop_fn,
        BuildStructures = noop_fn,
    }
end

local function make_bestai_return_env(env, net_handlers, synced_msgs, global_signals, attrs)
    make_two_vm_server_env(env, net_handlers, synced_msgs, attrs, { val = 0 }, {})
    env.PGGame.Register_Global_Signal = function(name, fn, params)
        global_signals[name] = { fn = fn, params = params }
    end
    env.PGGame.Char_Ptr_To_LuaString = function(s)
        return tostring(s)
    end
    env.PGAI = make_stub_pgai()
end

local function install_stock_strat_stub(env, preload_saved, loaded_saved)
    package.loaded['AI.TGWStrategicAI'] = nil
    package.preload['AI.TGWStrategicAI'] = function()
        env.TGWStrategicAI = make_stub_strat_ai({ id = 'ai_hard' })
        env.InitializeAI = noop_fn
        return true
    end
    return preload_saved, loaded_saved
end

local function copy_engine_save(v)
    if type(v) ~= 'table' then
        if type(v) == 'string' then
            expect(#v <= 253, 'engine SaveLoad single-string cap <= 253B')
        end
        return v
    end
    local out = {}
    for k, val in pairs(v) do
        out[copy_engine_save(k)] = copy_engine_save(val)
    end
    return out
end

local function has_sync_val(msgs, key, val)
    local want = Registry.encode_set('v2_ai_cheats', key, val)
    for i = #msgs, 1, -1 do
        if msgs[i].msg == 'MODSETTINGS_SYNC_VALUE' and msgs[i].param == want then
            return true
        end
    end
    return false
end

local function verify_manual_load_autoresolve_isolation(env, kv_store, res_pkt, saved_strat, saved_ms, attrs)
    res_pkt.kv_seq = 15
    res_pkt.values.fast_reinforce = false
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(res_pkt, CheatsData, 'T')
    local handlers4, synced4, signals4 = {}, {}, {}
    make_bestai_return_env(env, handlers4, synced4, signals4, attrs)
    Server._reset_for_test()
    env.V2_BestAI_StratState = nil
    package.loaded['AI.TGWStrategicAI'] = nil
    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
    env.V2_BestAI_StratState = Util.copy(saved_strat)
    env.ModSettingsServer = copy_engine_save(saved_ms)
    env.V2_BestAI_Strat_OnBattleReturn(nil, { self = env.TGWStrategicAI })
    env.TGWStrategicAI.StrategicAttackFinished(nil, { self = env.TGWStrategicAI })
    local slot = env.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(slot.values.fast_reinforce == true, 'manual PG_Load + auto-resolve kept saved fast_reinforce=true')
    expect(slot.kv_seq == 2, 'manual PG_Load + auto-resolve kept saved kv_seq=2')
    local ar_dec = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    expect(ar_dec.src == 'S' and ar_dec.kv_seq == 2, 'manual PG_Load + auto-resolve reset stale KV to seq=2')
end

local function test_tactical_monotonic_gen_act_and_difficulty(env, kv_store, write_fail_box, nonce)
    local tac_h, tac_s, tac_g = {}, {}, {}
    make_two_vm_server_env(env, tac_h, tac_s, {}, { val = 200 }, tac_g)
    Server._reset_for_test()
    local tac_obs, tac_vs = {}, {}
    Bridge.set_observer(function(ev)
        tac_obs[#tac_obs + 1] = ev
    end, tac_vs)
    -- Seed KV with default Hard battle (difficulty=2 under defaults, kv_seq=2).
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv({
        difficulty = 2,
        kv_seq = 2,
        campaign_nonce = nonce,
        values = CheatsData.defaults,
    }, CheatsData, 'S')
    Bridge.init_tactical({ id = 'ai_tac' }, tac_vs)
    expect(find_obs(tac_obs, 'gen_act') == nil, 'zero gen_act emitted at defaults')
    -- Pre-Battle toggle increments kv_seq to 3 while KV_Set fails; next init_tactical MUST NOT revert it!
    write_fail_box.val = true
    broadcast_set(tac_h, 'health_bonus', '50')
    expect(find_obs(tac_obs, 'gen_act') ~= nil, 'health_bonus override emitted gen_act observer event')
    Bridge.init_tactical({ id = 'ai_tac' }, tac_vs)
    expect(
        Server.get('v2_ai_cheats', 'health_bonus') == '50' and tac_vs.kv_seq == 3,
        'monotonic load_tactical_state preserved Pre-Battle toggle after failed kv_write'
    )
    -- Clearing override after resolving Hard difficulty=3 keeps vstate.difficulty=3 in subsequent packets!
    write_fail_box.val = false
    broadcast_set(tac_h, 'health_bonus', 'preset')
    local cleared_dec = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    expect(
        cleared_dec.difficulty == 3 and cleared_dec.kv_seq == 4,
        'bind_tactical_listeners persisted resolved difficulty=3 across subsequent clear'
    )
end

local function test_strategic_return_through_bestai_and_edge_cases()
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local saved_v2, saved_pgai, saved_ai = env.V2Engine, env.PGAI, env.TGWStrategicAI
    local saved_init, saved_state, saved_print = env.InitializeAI, env.V2_BestAI_StratState, env.print
    local saved_preload, saved_loaded =
        install_stock_strat_stub(env, package.preload['AI.TGWStrategicAI'], package.loaded['AI.TGWStrategicAI'])

    local kv_store, tac_ret = {}, false
    local write_fail_box = { val = false }
    local printed = {}
    env.V2Engine = {
        Log = function(level, line)
            expect(level == 'INFO', 'STRAT_HOOK witness logs at INFO')
            printed[#printed + 1] = tostring(line)
            return true
        end,
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            if write_fail_box.val then
                return false
            end
            kv_store[k] = v
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret
        end,
    }
    env.Misc = {
        GetDifficulty = function()
            return 3
        end,
    }

    -- Phase 1: Boot V2_BestAI_Strategic, toggle cheats pre-battle, snapshot PG_Save tables.
    local handlers1, synced1, signals1 = {}, {}, {}
    local attrs1 = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.00 }
    make_bestai_return_env(env, handlers1, synced1, signals1, attrs1)
    Server._reset_for_test()
    ModStore.set_bridge(nil)
    Bridge.set_kv_bridge(nil)
    Bridge.set_observer(nil)
    env.V2_BestAI_StratState = nil

    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
    if not extracted_mode then
        env.V2_BestAI_Strat_AttachWitness(load_witness_module().create())
    end
    env.InitializeAI(1, 1)
    if not front_mode then
        expect(
            table.concat(printed, '\n'):find('%[V2_AICheats%] strat_init', 1) ~= nil,
            'V2_BestAI_Strategic logged strat_init via V2Engine.Log witness'
        )
    end
    expect(signals1.ServerStrategicRegionCaptured ~= nil, 'registered ServerStrategicRegionCaptured')
    expect(signals1.ServerStrategicRegionDefended ~= nil, 'registered ServerStrategicRegionDefended')
    broadcast_set(handlers1, 'supply_bonus', '50')
    broadcast_set(handlers1, 'fast_reinforce', true)
    expect(approx(attrs1.ResourceToSupplyConversionRate, 1.50, 1e-4), 'pre-battle supply_bonus=50 applied')
    local saved_strat = Util.copy(env.V2_BestAI_StratState)
    local saved_ms = copy_engine_save(env.ModSettingsServer)
    saved_ms.handler_id = 99 -- simulate stale serialized handler_id from saved VM

    -- Tactical writes mid-battle toggle fast_reinforce=false (src=T, seq=3) with same campaign_nonce.
    local pre_dec = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData), 'pre-battle KV')
    expect(pre_dec.campaign_nonce > 0 and pre_dec.kv_seq == 2, 'pre-battle nonce and seq=2 recorded')
    pre_dec.kv_seq = 3
    pre_dec.values.fast_reinforce = false
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(pre_dec, CheatsData, 'T')

    -- Phase 2: PG_Load-reloaded Strategic VM on battle return (NEVER calls InitializeAI or OnAIClearedToStart!).
    local handlers2, synced2, signals2 = {}, {}, {}
    local attrs2 = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.50 }
    make_bestai_return_env(env, handlers2, synced2, signals2, attrs2)
    Server._reset_for_test()
    env.V2_BestAI_StratState = nil
    package.loaded['AI.TGWStrategicAI'] = nil
    tac_ret = true
    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
    if not extracted_mode then
        env.V2_BestAI_Strat_AttachWitness(load_witness_module().create())
    end
    -- Even if Deep Front consumes Is_Tactical_Return to false before Pause -> Options opens, latch persists!
    tac_ret = false
    env.V2_BestAI_StratState = Util.copy(saved_strat)
    env.ModSettingsServer = copy_engine_save(saved_ms)
    for i = 1, #handlers2 do
        handlers2[i]('MODSETTINGS_REQUEST_SYNC', '')
    end
    expect(
        has_sync_val(synced2, 'fast_reinforce', false) and has_sync_val(synced2, 'supply_bonus', '50'),
        'PG_Load return synced fast_reinforce=false and supply_bonus=50 without InitializeAI/OnAIClearedToStart'
    )
    if not front_mode then
        expect(
            table.concat(printed, '\n'):find('%[V2_AICheats%] strat_return kv_applied=true', 1) ~= nil,
            'PG_Load return logged strat_return via V2_BestAI_Strategic'
        )
    end
    broadcast_set(handlers2, 'supply_bonus', 'preset')
    expect(
        approx(attrs2.ResourceToSupplyConversionRate, 1.00, 1e-4),
        'PG_Load return MODSETTINGS_SET restored supply rate to exact 1.00'
    )
    expect(
        env.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data.kv_seq == 4,
        'PG_Load return advanced kv_seq to 4'
    )

    -- Phase 3: Resident VM returning from battle via StrategicAttackFinished and immediate MODSETTINGS_SET.
    local res_pkt = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    res_pkt.kv_seq = 5
    res_pkt.values.fast_reinforce = true
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(res_pkt, CheatsData, 'T')
    tac_ret = true
    env.TGWStrategicAI.StrategicAttackFinished(nil, { self = env.TGWStrategicAI })
    tac_ret = false
    expect(
        Server.get('v2_ai_cheats', 'fast_reinforce') == true
            and env.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data.kv_seq == 5,
        'StrategicAttackFinished adopted tactical toggle on resident VM'
    )
    res_pkt.kv_seq = 6
    res_pkt.values.fast_reinforce = false
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(res_pkt, CheatsData, 'T')
    tac_ret = true
    broadcast_set(handlers2, 'supply_bonus', '25')
    tac_ret = false
    local after_set = env.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        after_set.values.fast_reinforce == false
            and after_set.values.supply_bonus == '25'
            and after_set.kv_seq == 7,
        'resident MODSETTINGS_SET adopted src=T before cheat_set instead of clobbering it'
    )

    -- Phase 4: True manual PG_Load (tac_ret=false) of saved_strat ignores abandoned battle KV and resets KV.
    res_pkt.kv_seq = 12
    res_pkt.values.fast_reinforce = false
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(res_pkt, CheatsData, 'T')
    local handlers3, synced3, signals3 = {}, {}, {}
    make_bestai_return_env(env, handlers3, synced3, signals3, attrs2)
    Server._reset_for_test()
    env.V2_BestAI_StratState = nil
    package.loaded['AI.TGWStrategicAI'] = nil
    tac_ret = false
    dofile(lua_root .. 'AI/V2_BestAI_Strategic.lua')
    env.V2_BestAI_StratState = Util.copy(saved_strat)
    env.ModSettingsServer = copy_engine_save(saved_ms)
    for i = 1, #handlers3 do
        handlers3[i]('MODSETTINGS_REQUEST_SYNC', '')
    end
    expect(
        has_sync_val(synced3, 'fast_reinforce', true),
        'true manual PG_Load preserved saved fast_reinforce=true and rejected abandoned battle KV'
    )
    local reset_dec = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    expect(reset_dec.src == 'S' and reset_dec.kv_seq == 2, 'true manual PG_Load reset stale KV to seq=2')

    -- Phase 4b: Manual PG_Load (tac_ret=false) followed by auto-resolve BEFORE opening Options MUST NOT adopt KV.
    verify_manual_load_autoresolve_isolation(env, kv_store, res_pkt, saved_strat, saved_ms, attrs2)

    -- Phase 5: Tactical monotonic kv_seq on failed kv_write, gen_act emission, and difficulty persistence.
    test_tactical_monotonic_gen_act_and_difficulty(env, kv_store, write_fail_box, pre_dec.campaign_nonce)

    env.print = saved_print
    env.TGWStrategicAI = saved_ai
    env.InitializeAI = saved_init
    env.V2_BestAI_StratState = saved_state
    package.preload['AI.TGWStrategicAI'] = saved_preload
    package.loaded['AI.TGWStrategicAI'] = saved_loaded
    env.Misc, env.PGGame, env.PGServer, env.V2Engine, env.PGAI =
        saved_misc, saved_game, saved_srv, saved_v2, saved_pgai
    Bridge.set_kv_bridge(nil)
    Bridge.set_observer(nil)
    Server._reset_for_test()
end

local function parse_p234a_rpc_sandbox(log_line)
    local sandbox, fn = log_line:match('LUA_RPC %-%- Sandbox: ([^,]+), Function: (%S+)')
    expect(sandbox ~= nil and fn == 'Server_Send_Network_Message', 'valid P234a LUA_RPC line: ' .. log_line)
    return sandbox:match('([^\\]+)$')
end

local function make_isolated_sandbox(extra, stock_stubs, non_caching)
    local sb = {
        assert = assert,
        error = error,
        ipairs = ipairs,
        next = next,
        pairs = pairs,
        pcall = pcall,
        print = noop_fn,
        select = select,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        unpack = unpack,
        xpcall = xpcall,
        math = math,
        string = string,
        table = table,
    }
    for k, v in pairs(extra or {}) do
        sb[k] = v
    end
    local loaded = {}
    sb.require = function(mod_name)
        if type(stock_stubs) == 'table' and stock_stubs[mod_name] then
            return stock_stubs[mod_name](sb)
        end
        if not non_caching and loaded[mod_name] ~= nil then
            return loaded[mod_name]
        end
        local path
        if mod_name == 'ModSettings.AICheatsKV' and not extracted_mode then
            path = 'tools/lua/V2_AICheatsKV.lua'
        elseif mod_name == 'AI.V2_TESTAiCheats' and not extracted_mode then
            path = 'tools/lua/V2_TESTAiCheats.lua'
        else
            path = lua_root .. mod_name:gsub('%.', '/') .. '.lua'
        end
        local chunk = assert(loadfile(path))
        setfenv(chunk, sb)
        local res = chunk()
        local out = res == nil and true or res
        if not non_caching then
            loaded[mod_name] = out
        end
        return out
    end
    return sb
end

local function run_file_in_sandbox(sb, rel_path)
    local chunk = assert(loadfile(lua_root .. rel_path))
    setfenv(chunk, sb)
    return chunk()
end

local function make_strat_ai_sandbox(v2_engine, attrs, ai_player)
    local signals = {}
    local sb = make_isolated_sandbox({
        V2Engine = v2_engine,
        Misc = {
            GetDifficulty = function()
                return 3
            end,
        },
        PGGame = {
            Register_Network_Message_Handler = function()
                -- Engine NEVER delivers Server_Send_Network_Message to ServerAI VMs!
            end,
            Client_Send_Network_Message = noop_fn,
            Register_Global_Signal = function(name, fn, params)
                signals[name] = { fn = fn, params = params }
            end,
            Get_Object_Attribute_Value = function(_, attr)
                return attrs[attr]
            end,
            Char_Ptr_To_LuaString = tostring,
        },
        PGServer = {
            Set_Object_Attribute = function(_, attr, val)
                attrs[attr] = val
            end,
        },
        PGAI = make_stub_pgai(),
    }, {
        ['AI.TGWStrategicAI'] = function(s)
            s.TGWStrategicAI = make_stub_strat_ai(ai_player)
            s.InitializeAI = noop_fn
            return true
        end,
    })
    run_file_in_sandbox(sb, 'AI/V2_BestAI_Strategic.lua')
    if not extracted_mode then
        sb.V2_BestAI_Strat_AttachWitness(sb.require('AI.V2_TESTAiCheats').create())
    end
    return sb, signals
end

local function make_tac_ai_sandbox(v2_engine, supply_box, ai_player)
    local timer_starts = {}
    local sb = make_isolated_sandbox({
        V2Engine = v2_engine,
        Misc = {
            GetDifficulty = function()
                return 3
            end,
            GetObjectsInRadius = function()
                return {}
            end,
            IsObjectValid = function()
                return true
            end,
        },
        PGGame = {
            Register_Network_Message_Handler = function()
                -- Engine NEVER delivers Server_Send_Network_Message to ServerAI VMs!
            end,
            Client_Send_Network_Message = noop_fn,
            Get_Is_Campaign = function()
                return true
            end,
            Is_Object_Valid = function()
                return true
            end,
            Get_Player_Currency = function()
                return supply_box.val
            end,
            Create_Timer = function()
                return {}
            end,
            Start_Timer = noop_fn,
            Is_Timer_Active = function()
                return false
            end,
            Stop_Timer = noop_fn,
        },
        PGServer = {
            Get_Current_Front_Battle_Count = function()
                return 0
            end,
            Modify_Player_Currency = function(_, delta)
                supply_box.val = supply_box.val + delta
            end,
            Create_EffectApplicationStruct = function()
                return {
                    Set_Source_Object = noop_fn,
                    Set_Target_Object = noop_fn,
                    Set_Original_Source_Object = noop_fn,
                    Set_Original_Target_Object = noop_fn,
                    Set_Original_Player = noop_fn,
                }
            end,
            Activate_Effect_Generator = function()
                return 1
            end,
            Deactivate_Effect_Generator = function()
                return true
            end,
        },
    }, {
        ['AI.TGWAI'] = function(s)
            s.AIData = {
                AIPlayer = ai_player,
                HumanPlayer = { id = 'human_allies' },
                IsNotHistorical = true,
                TutorialActive = false,
                MaxActiveTanks = 4,
                DefensePulse = 5,
                OffensiveMode = false,
                GamePhase = 'GAME_PHASE_TACTICAL_PRE_BATTLE',
                ObjectsToTrack = {},
            }
            s.DefenseManager = {
                DefenseTick = 5,
                UpdateTimer = {
                    func = noop_fn,
                    data = {},
                    Stop = noop_fn,
                    Start = function(_, rep, secs, cb)
                        timer_starts[#timer_starts + 1] = { rep = rep, secs = secs, cb = cb }
                    end,
                },
                Init = function(self)
                    self.DefenseTick = 5
                    return true
                end,
                AllocateDefenses = noop_fn,
                AllocateTrenches = noop_fn,
            }
            s.PreBattleManager = { PurchaseTrenches = noop_fn, Supplement = noop_fn }
            s.OffenseManager = { Init = noop_fn, ScoutCheck = noop_fn }
            s.CompanyBehaviors = { SetBehaviors = noop_fn }
            s.AbilityManager = { LaunchAirMission = noop_fn }
            s.InitializeAI = noop_fn
            s.LoadGameplayData = noop_fn
            return true
        end,
    })
    run_file_in_sandbox(sb, 'AI/V2_BestAI_Tactical.lua')
    if not extracted_mode then
        sb.V2_BestAI_AttachWitness(sb.require('AI.V2_TESTAiCheats').create())
    end
    return sb, timer_starts
end

local function make_map_relay_sandbox(kind, v2_engine, ai_player, on_ai_rpc)
    local server_handlers, client_msgs, stock_common_calls = {}, {}, 0
    local stock_stubs = {}
    if kind == 'strategic' then
        stock_stubs['MapScripts.TGW_Strategic_Victory_Conditions'] = function(s)
            s.VictoryData = {
                AlliedPlayer = { id = 'human_allies' },
                GermanPlayer = ai_player,
                AlliedPlayerIsAI = false,
                GermanPlayerIsAI = true,
            }
            s.Main_Common = function()
                stock_common_calls = stock_common_calls + 1
                return 'stock_strat_ok'
            end
            return true
        end
    else
        stock_stubs['MapScripts.FAR_20x22_MAP_03'] = function(s)
            s.MapData =
                { SideAInfo = { PlayerRef = { id = 'human_allies' } }, SideBInfo = { PlayerRef = ai_player } }
            s.Main_Common = function()
                stock_common_calls = stock_common_calls + 1
                return 'stock_tac_ok'
            end
            return true
        end
    end
    local sb = make_isolated_sandbox({
        V2Engine = v2_engine,
        PGGame = {
            Register_Network_Message_Handler = function(fn)
                server_handlers[#server_handlers + 1] = fn
            end,
            Client_Send_Network_Message = function(_, msg, param)
                client_msgs[#client_msgs + 1] = { msg = msg, param = param }
            end,
        },
        PGServer = {
            Send_AI_Function_Call = function(target_player, fn_name, ...)
                on_ai_rpc(target_player, fn_name, ...)
            end,
        },
    }, stock_stubs)
    local rel = kind == 'strategic' and 'MapScripts/V2_ModSettingsStratRelay.lua'
        or 'MapScripts/V2_ModSettingsTacRelay.lua'
    run_file_in_sandbox(sb, rel)
    if not extracted_mode then
        sb.require('AI.V2_TESTAiCheats').log_relay_alive(kind)
    end
    return sb, server_handlers, client_msgs, function()
        return stock_common_calls
    end
end

local function dispatch_server_msg(handlers, msg, param)
    for i = 1, #handlers do
        handlers[i](msg, param)
    end
end

local function build_function_index_table(sb)
    -- Mirrors pglua/Utils/SaveLoad/Functions.lua: alphabetical key sort over sandbox globals.
    local keys = {}
    for k in pairs(sb) do
        if type(k) == 'string' then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    local by_idx, by_fn = {}, {}
    for i = 1, #keys do
        local v = sb[keys[i]]
        if type(v) == 'function' and by_fn[v] == nil then
            local idx = #by_idx + 1
            by_idx[idx] = v
            by_fn[v] = idx
        end
    end
    return by_idx, by_fn, keys
end

local SAVE_SKIP_GLOBALS = {
    PGGame = true,
    PGServer = true,
    PGAI = true,
    V2Engine = true,
    math = true,
    string = true,
    table = true,
    Misc = true,
}

local function serialize_saved_value(v, by_fn)
    local vt = type(v)
    if vt == 'function' then
        local idx = by_fn[v]
        return idx ~= nil and { __pg_fn_idx = idx } or nil
    end
    if vt == 'table' then
        return copy_engine_save(v)
    end
    if vt ~= 'userdata' then
        return v
    end
    return nil
end

local function simulate_pg_save_globals(sb, by_fn)
    local saved = {}
    for k, v in pairs(sb) do
        if type(k) == 'string' and not SAVE_SKIP_GLOBALS[k] then
            local enc = serialize_saved_value(v, by_fn)
            if enc ~= nil then
                saved[k] = enc
            end
        end
    end
    return saved
end

local function simulate_pg_load_set_new_env(sb, saved_globals, new_by_idx)
    -- Mirrors Sandbox:set_new_env(globals_table): wipes saved keys in localg and restores serialized entries.
    for k, v in pairs(saved_globals) do
        if type(v) == 'table' and type(v.__pg_fn_idx) == 'number' then
            sb[k] = assert(new_by_idx[v.__pg_fn_idx], 'missing FunctionIndex ' .. tostring(v.__pg_fn_idx))
        elseif type(v) == 'table' then
            sb[k] = copy_engine_save(v)
        else
            sb[k] = v
        end
    end
end

local function verify_p234a_return_and_cross_save(
    v2_engine,
    kv_store,
    tac_ret_box,
    strat_ai_player,
    saved_ai_globals,
    saved_relay_globals,
    bridge_logs
)
    local ret_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.50 }
    -- Top-level script load runs BEFORE PG_Load while Is_Tactical_Return() == true; then PG_Load runs
    -- set_new_env WITHOUT calling Main_Common() or InitializeAI(), and Is_Tactical_Return() is cleared.
    tac_ret_box.val = true
    local strat_ai2 = make_strat_ai_sandbox(v2_engine, ret_attrs, strat_ai_player)
    local ret_rpc_calls = 0
    local strat_relay2, strat_h2, strat_c2 = make_map_relay_sandbox(
        'strategic',
        v2_engine,
        strat_ai_player,
        function(p, fn, ...)
            ret_rpc_calls = ret_rpc_calls + 1
            expect(
                type(p) == 'table' and p.id == strat_ai_player.id and fn == 'V2_ModSetting_Strat',
                'return RPC targets Strat AI'
            )
            return strat_ai2[fn](...)
        end
    )
    local ai2_by_idx = build_function_index_table(strat_ai2)
    local relay2_by_idx = build_function_index_table(strat_relay2)
    simulate_pg_load_set_new_env(strat_ai2, saved_ai_globals, ai2_by_idx)
    simulate_pg_load_set_new_env(strat_relay2, saved_relay_globals, relay2_by_idx)
    tac_ret_box.val = false -- consumed before Pause -> Options opens; top-level latch must survive!

    -- Replay real P234a 06:54:18,078 return sync WITHOUT calling Main_Common() or InitializeAI().
    local ret_sandbox = parse_p234a_rpc_sandbox(
        '[0x0000030c]:12-27-2026 06:54:18,078|  LUA_RPC -- Sandbox: DATA\\SCRIPTS\\\\LUAVERSIONS\\CURRENT'
            .. '\\LUA\\MAPSCRIPTS\\TGW_STRATEGIC_VICTORY_CONDITIONS.LUA, Function: Server_Send_Network_Message'
    )
    expect(ret_sandbox == 'TGW_STRATEGIC_VICTORY_CONDITIONS.LUA', 'parsed P234a 06:54:18 sandbox')
    dispatch_server_msg(strat_h2, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(strat_c2, 'supply_bonus', '50') and has_sync_val(strat_c2, 'fast_reinforce', false),
        'same-kit PG_Load return synced fast_reinforce=false and supply_bonus=50 without Main_Common/InitializeAI'
    )
    expect(ret_rpc_calls == 0, 'return sync sent 0 AI RPCs')
    -- Reset Supply to preset on Strategic return -> single RPC restores exact 1.10 and adopts fast=false!
    dispatch_server_msg(
        strat_h2,
        'MODSETTINGS_SET',
        Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'preset')
    )
    expect(ret_rpc_calls == 1, 'return Supply reset fired exactly 1 AI RPC')
    expect(
        approx(ret_attrs.ResourceToSupplyConversionRate, 1.00, 1e-4),
        'return reset restored exact base 1.00'
    )
    local ret_slot = strat_ai2.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        ret_slot.values.fast_reinforce == false and ret_slot.values.supply_bonus == 'preset',
        'return reset preserved battle fast_reinforce=false while resetting supply_bonus=preset'
    )

    -- Cross-campaign / manual-load isolation in MapRelay: Save B (nonce=999999) rejects Save A KV and abandoned src=T.
    tac_ret_box.val = false
    local stale_t = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    stale_t.kv_seq = 99
    stale_t.values.supply_bonus = '50'
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(stale_t, CheatsData, 'T')
    local save_b_ms = copy_engine_save(saved_relay_globals.ModSettingsServer)
    save_b_ms.values.v2_ai_cheats.supply_bonus = 'preset'
    save_b_ms.values.v2_ai_cheats.fast_reinforce = false
    save_b_ms.meta = { relay_nonce = 999999, relay_kv_seq = 1 }
    local relay_b, h_b, c_b = make_map_relay_sandbox('strategic', v2_engine, strat_ai_player, function()
        error('sync must never forward RPCs')
    end)
    relay_b.ModSettingsServer = save_b_ms
    dispatch_server_msg(h_b, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_b, 'supply_bonus', 'preset') and has_sync_val(c_b, 'fast_reinforce', false),
        'MapRelay manual load of Save B rejected stale Campaign A / abandoned src=T KV'
    )
    if not front_mode then
        local joined = table.concat(bridge_logs, '\n')
        expect(
            joined:find('%[V2_AICheats%] strat_return kv_applied=true', 1) ~= nil,
            'loader log captured strat_return on same-kit PG_Load return'
        )
        expect(
            joined:find(
                '%[V2_AICheats%] strat_attr attr=ResourceToSupplyConversionRate orig=1%.0000 applied=1%.0000',
                1
            ) ~= nil,
            'loader log captured exact 1.0000 restoration'
        )
    end
end

local function assert_p234a_loader_lines(bridge_logs)
    if front_mode then
        return
    end
    local joined = table.concat(bridge_logs, '\n')
    expect(
        joined:find('%[V2_AICheats%] relay_alive mode=strategic', 1) ~= nil,
        'loader log has strategic relay_alive'
    )
    expect(
        joined:find('%[V2_AICheats%] relay_alive mode=tactical', 1) ~= nil,
        'loader log has tactical relay_alive'
    )
    expect(joined:find('%[V2_AICheats%] strat_init', 1) ~= nil, 'loader log has strat_init')
    expect(
        joined:find('%[V2_AICheats%] strat_set key=supply_bonus val=50', 1) ~= nil,
        'loader log has strat_set'
    )
    expect(
        joined:find(
            '%[V2_AICheats%] strat_attr attr=ResourceToSupplyConversionRate orig=1%.0000 applied=1%.5000',
            1
        ) ~= nil,
        'loader log has strat_attr 1.5'
    )
    expect(
        joined:find('%[V2_AICheats%] battle_supply from_kv=true before=1100 add=400 applied_after=1500', 1)
            ~= nil,
        'loader log has battle_supply 1500'
    )
    expect(
        joined:find('%[V2_AICheats%] fast_reinforce active=true applied_tick=2%.5 applied_pulse=2%.5', 1) ~= nil,
        'loader log has fast_reinforce ON'
    )
    expect(
        joined:find('%[V2_AICheats%] fast_reinforce active=false applied_tick=5 applied_pulse=5', 1) ~= nil,
        'loader log has fast_reinforce OFF'
    )
end

local function test_p234a_log_replay_and_three_sandbox_routing()
    -- Replay the exact real P234a InstanceLog_16000.txt Server_Send_Network_Message lines across
    -- 3 distinct VMs: Client UI -> "Server" MapScript Relay -> "ServerAI" AI VM (AI NEVER gets net msgs).
    local kv_store, bridge_logs = {}, {}
    local tac_ret_box = { val = false }
    local v2_engine = {
        Log = function(level, line)
            expect(level == 'INFO', 'loader log level must be INFO')
            bridge_logs[#bridge_logs + 1] = line
            return true
        end,
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val
        end,
    }
    local strat_ai_player = { id = 'german_strat_ai' }
    local strat_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.00 }
    local strat_ai = make_strat_ai_sandbox(v2_engine, strat_attrs, strat_ai_player)
    local _, ai1_by_fn, ai1_keys = build_function_index_table(strat_ai)
    -- Verify V2_ModSetting_Strat sorts strictly after all existing V2_BestAI_Strat_* globals (0 index shift).
    local mod_setting_idx = assert(ai1_by_fn[strat_ai.V2_ModSetting_Strat], 'V2_ModSetting_Strat indexed')
    for i = 1, #ai1_keys do
        local k = ai1_keys[i]
        if k:sub(1, 16) == 'V2_BestAI_Strat_' and type(strat_ai[k]) == 'function' then
            expect(
                ai1_by_fn[strat_ai[k]] < mod_setting_idx,
                'V2_ModSetting_Strat must sort after ' .. k .. ' to avoid FunctionIndex shifts'
            )
        end
    end
    strat_ai.InitializeAI(1, 1)

    local strat_rpc_calls = {}
    local strat_relay, strat_h, strat_c, strat_stock_calls = make_map_relay_sandbox(
        'strategic',
        v2_engine,
        strat_ai_player,
        function(player, fn_name, ...)
            strat_rpc_calls[#strat_rpc_calls + 1] = { player = player, fn = fn_name, args = { ... } }
            expect(player == strat_ai_player, 'Strategic RPC targeted German AI player')
            expect(type(strat_ai[fn_name]) == 'function', 'Strategic AI exposes global ' .. tostring(fn_name))
            return strat_ai[fn_name](...)
        end
    )
    local _, relay1_by_fn = build_function_index_table(strat_relay)
    expect(
        strat_relay.Main_Common() == 'stock_strat_ok' and strat_stock_calls() == 1,
        'stock Strat Main_Common ran'
    )

    -- 1. P234a 06:39:00,481: Pause -> Options -> MODS (sync only, 0 AI RPCs).
    local s_open = parse_p234a_rpc_sandbox(
        '[0x0000030c]:12-27-2026 06:39:00,481|  LUA_RPC -- Sandbox: DATA\\SCRIPTS\\\\LUAVERSIONS\\CURRENT'
            .. '\\LUA\\MAPSCRIPTS\\TGW_STRATEGIC_VICTORY_CONDITIONS.LUA, Function: Server_Send_Network_Message'
    )
    expect(s_open == 'TGW_STRATEGIC_VICTORY_CONDITIONS.LUA', 'parsed P234a 06:39:00 sandbox')
    dispatch_server_msg(strat_h, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(strat_c, 'supply_bonus', 'preset') and has_sync_val(strat_c, 'fast_reinforce', false),
        '06:39:00 sync showed defaults'
    )
    expect(#strat_rpc_calls == 0, '06:39:00 sync sent 0 AI RPCs')

    -- 2. P234a 06:40:10,200: Click 1 (supply_bonus = 50) + duplicate retry + reopen sync -> EXACTLY 1 RPC!
    local s_click1 = parse_p234a_rpc_sandbox(
        '[0x0000030c]:12-27-2026 06:40:10,200|  LUA_RPC -- Sandbox: DATA\\SCRIPTS\\\\LUAVERSIONS\\CURRENT'
            .. '\\LUA\\MAPSCRIPTS\\TGW_STRATEGIC_VICTORY_CONDITIONS.LUA, Function: Server_Send_Network_Message'
    )
    expect(s_click1 == 'TGW_STRATEGIC_VICTORY_CONDITIONS.LUA', 'parsed P234a 06:40:10 sandbox')
    local set_supply = Registry.encode_set('v2_ai_cheats', 'supply_bonus', '50')
    dispatch_server_msg(strat_h, 'MODSETTINGS_SET', set_supply)
    dispatch_server_msg(strat_h, 'MODSETTINGS_SET', set_supply) -- duplicate retry must NOT re-fire!
    dispatch_server_msg(strat_h, 'MODSETTINGS_REQUEST_SYNC', '') -- sync must NOT re-fire!
    expect(#strat_rpc_calls == 1, 'Click 1 + duplicate retry + sync fired EXACTLY 1 AI RPC')
    expect(
        approx(strat_attrs.ResourceToSupplyConversionRate, 1.50, 1e-4),
        'Click 1 scaled supply rate 1.0 -> 1.5'
    )

    -- 3. P234a 06:40:11,203: Click 2 (fast_reinforce = true) -> EXACTLY 1 more RPC!
    local s_click2 = parse_p234a_rpc_sandbox(
        '[0x0000030c]:12-27-2026 06:40:11,203|  LUA_RPC -- Sandbox: DATA\\SCRIPTS\\\\LUAVERSIONS\\CURRENT'
            .. '\\LUA\\MAPSCRIPTS\\TGW_STRATEGIC_VICTORY_CONDITIONS.LUA, Function: Server_Send_Network_Message'
    )
    expect(s_click2 == 'TGW_STRATEGIC_VICTORY_CONDITIONS.LUA', 'parsed P234a 06:40:11 sandbox')
    dispatch_server_msg(strat_h, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'fast_reinforce', true))
    expect(#strat_rpc_calls == 2, 'Click 2 fired exactly 1 more AI RPC (total 2)')
    local saved_ai_globals = simulate_pg_save_globals(strat_ai, ai1_by_fn)
    local saved_relay_globals = simulate_pg_save_globals(strat_relay, relay1_by_fn)

    -- 4. Tactical Battle: V2_BestAI_Tactical boots from KV, then P234a 06:50:27,224 Battle Options opens.
    local tac_ai_player = { id = 'german_tac_ai' }
    local supply_box = { val = 1100 }
    local tac_ai = make_tac_ai_sandbox(v2_engine, supply_box, tac_ai_player)
    tac_ai.LoadGameplayData('DEFEND')
    tac_ai.DefenseManager:Init(tac_ai_player, {}, {})
    expect(supply_box.val == 1500, 'Tactical AI received +400 battle supply delta (1100 -> 1500) from KV')
    expect(
        tac_ai.DefenseManager.DefenseTick == 2.5 and tac_ai.AIData.DefensePulse == 2.5,
        'Tactical AI applied 2.5s fast_reinforce'
    )

    local tac_rpc_calls = 0
    local tac_relay, tac_h, tac_c, tac_stock_calls = make_map_relay_sandbox(
        'tactical',
        v2_engine,
        tac_ai_player,
        function(player, fn_name, ...)
            tac_rpc_calls = tac_rpc_calls + 1
            expect(player == tac_ai_player and fn_name == 'V2_ModSetting_Tac', 'Tactical RPC targets Tac AI')
            return tac_ai[fn_name](...)
        end
    )
    expect(tac_relay.Main_Common() == 'stock_tac_ok' and tac_stock_calls() == 1, 'stock Tac Main_Common ran')
    local t_open = parse_p234a_rpc_sandbox(
        '[0x0000030c]:12-27-2026 06:50:27,224|  LUA_RPC -- Sandbox: DATA\\SCRIPTS\\\\LUAVERSIONS\\CURRENT'
            .. '\\LUA\\MAPSCRIPTS\\FAR_20X22_MAP_03.LUA, Function: Server_Send_Network_Message'
    )
    expect(t_open == 'FAR_20X22_MAP_03.LUA', 'parsed P234a 06:50:27 sandbox')
    dispatch_server_msg(tac_h, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(tac_c, 'supply_bonus', '50') and has_sync_val(tac_c, 'fast_reinforce', true),
        '06:50:27 Battle MODS tab displayed campaign supply_bonus=50 and fast_reinforce=true'
    )
    expect(tac_rpc_calls == 0, 'Battle sync sent 0 AI RPCs')

    -- 5. Mid-battle click: turn fast_reinforce OFF -> single RPC restores 5s tick/pulse & writes KV!
    dispatch_server_msg(tac_h, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'fast_reinforce', false))
    expect(tac_rpc_calls == 1, 'Battle fast_reinforce OFF fired exactly 1 AI RPC')
    expect(
        tac_ai.DefenseManager.DefenseTick == 5 and tac_ai.AIData.DefensePulse == 5,
        'Battle toggle restored 5s'
    )

    -- 6. Strategic Return (P234a 06:54:18,078) via real PG_Load set_new_env + cross-save isolation.
    verify_p234a_return_and_cross_save(
        v2_engine,
        kv_store,
        tac_ret_box,
        strat_ai_player,
        saved_ai_globals,
        saved_relay_globals,
        bridge_logs
    )
    assert_p234a_loader_lines(bridge_logs)
end

local function test_map_relay_wrapper_composition()
    -- Prove relay composition: V2_ModSettingsTacRelay composes cleanly when stock FAR_20x22_MAP_03
    -- is ALREADY wrapped by V2_FirstField, V2_MarchOrders, V2_ApproachOrders, and V2_Ground_Frost,
    -- AND even when required twice under non-caching require (single RPC per click, 0 clobbered hooks).
    local stock_loads, stock_common_runs, rpc_calls = 0, 0, 0
    local handlers = {}
    local ai_player = { id = 'tac_ai_composed' }
    local sb = make_isolated_sandbox({
        PGGame = {
            Register_Network_Message_Handler = function(fn)
                handlers[#handlers + 1] = fn
            end,
            Client_Send_Network_Message = noop_fn,
        },
        PGServer = {
            Send_AI_Function_Call = function(p, fn, k, v)
                rpc_calls = rpc_calls + 1
                expect(
                    p == ai_player and fn == 'V2_ModSetting_Tac' and k == 'fast_reinforce' and v == true,
                    'composed TacRelay RPC matched AI player and args'
                )
            end,
        },
    }, {
        ['MapScripts.FAR_20x22_MAP_03'] = function(s)
            stock_loads = stock_loads + 1
            s.MapData = { SideAInfo = { PlayerRef = { id = 'human' } }, SideBInfo = { PlayerRef = ai_player } }
            s.Main_Common = function()
                stock_common_runs = stock_common_runs + 1
                return 'stock_common'
            end
            return true
        end,
    }, true)

    -- Simulate FirstField + MarchOrders + ApproachOrders + Ground_Frost already wrapping FAR_20x22_MAP_03.
    sb.require('MapScripts.FAR_20x22_MAP_03')
    sb.GamePhaseStarted_Handler = function()
        return 'firstfield_phase'
    end
    sb.SetObjectiveText = function()
        return 'firstfield_obj'
    end
    sb.CTrenchPauseTimer = function()
        return 'firstfield_pause'
    end
    sb.FillTrenchDataByInstance = function()
        return 'firstfield_fill'
    end
    sb.ServerTacticalStrategicScriptEvent_Handler = function()
        return 'march_event'
    end
    sb.MainObjectiveTimerComplete = function()
        return 'march_timer'
    end
    sb.InstanceInfo = {
        GetBaseInstance = function()
            return 'approach_base'
        end,
    }
    sb.Check_Weather = function()
        return 'frost_weather'
    end

    -- Load V2_ModSettingsTacRelay TWICE (simulating non-caching require composition).
    local orig_common = sb.Main_Common
    run_file_in_sandbox(sb, 'MapScripts/V2_ModSettingsTacRelay.lua')
    run_file_in_sandbox(sb, 'MapScripts/V2_ModSettingsTacRelay.lua')
    expect(stock_loads == 1, 'FAR_20x22_MAP_03 was imported ONLY ONCE (never clobbered prior wrappers)')
    expect(sb.Main_Common == orig_common, 'TacRelay left stock Main_Common 100% untouched (no closure wrapper)')
    expect(sb.GamePhaseStarted_Handler() == 'firstfield_phase', 'FirstField phase hook intact')
    expect(sb.SetObjectiveText() == 'firstfield_obj', 'FirstField objective hook intact')
    expect(sb.CTrenchPauseTimer() == 'firstfield_pause', 'FirstField pause hook intact')
    expect(sb.FillTrenchDataByInstance() == 'firstfield_fill', 'FirstField fill hook intact')
    expect(sb.ServerTacticalStrategicScriptEvent_Handler() == 'march_event', 'MarchOrders event hook intact')
    expect(sb.MainObjectiveTimerComplete() == 'march_timer', 'MarchOrders timer hook intact')
    expect(sb.InstanceInfo.GetBaseInstance() == 'approach_base', 'ApproachOrders InstanceInfo intact')
    expect(sb.Check_Weather() == 'frost_weather', 'Ground_Frost weather hook intact')

    expect(sb.Main_Common() == 'stock_common', 'Main_Common called stock unchanged and returned its result')
    expect(stock_common_runs == 1, 'stock Main_Common ran exactly once')
    dispatch_server_msg(
        handlers,
        'MODSETTINGS_SET',
        Registry.encode_set('v2_ai_cheats', 'fast_reinforce', true)
    )
    expect(rpc_calls == 1, 'double-loaded TacRelay fired EXACTLY 1 AI RPC on single click')

    -- Also verify Strategic Relay resolves Allied AI seat cleanly in Central Powers campaign.
    local cp_ai = { id = 'allied_strat_ai' }
    local cp_rpcs = 0
    local cp_h = {}
    local cp_sb = make_isolated_sandbox({
        PGGame = {
            Register_Network_Message_Handler = function(fn)
                cp_h[#cp_h + 1] = fn
            end,
            Client_Send_Network_Message = noop_fn,
        },
        PGServer = {
            Send_AI_Function_Call = function(p, fn)
                cp_rpcs = cp_rpcs + 1
                expect(p == cp_ai and fn == 'V2_ModSetting_Strat', 'CP campaign targeted Allied AI player')
            end,
        },
    }, {
        ['MapScripts.TGW_Strategic_Victory_Conditions'] = function(s)
            s.VictoryData = {
                AlliedPlayer = cp_ai,
                GermanPlayer = { id = 'human_cp' },
                AlliedPlayerIsAI = true,
                GermanPlayerIsAI = false,
            }
            s.Main_Common = function()
                return 'cp_stock_ok'
            end
            return true
        end,
    })
    run_file_in_sandbox(cp_sb, 'MapScripts/V2_ModSettingsStratRelay.lua')
    local cp_stock_common = cp_sb.Main_Common
    expect(
        type(cp_stock_common) == 'function' and cp_stock_common() == 'cp_stock_ok',
        'CP StratRelay kept stock Main_Common'
    )
    dispatch_server_msg(cp_h, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '25'))
    expect(cp_rpcs == 1, 'CP StratRelay dispatched exactly 1 RPC to Allied AI player')
end

local function make_relay_test_engine(kv_store, tac_ret_box, counts)
    return {
        KV_Get = function(k)
            counts.kv_get = counts.kv_get + 1
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val == true
        end,
        Log = noop_fn,
    }
end

local function seed_saved_ms(relay_sb, vals, nonce, seq)
    relay_sb.require('ModSettings.Server').register(Spec)
    local ms = relay_sb.ModSettingsServer
    for k, v in pairs(vals) do
        ms.values.v2_ai_cheats[k] = v
    end
    ms.meta = nonce ~= nil and { relay_nonce = nonce, relay_kv_seq = seq } or {}
end

local function test_map_relay_manual_load_and_inflight_isolation()
    local kv_store = {}
    local tac_ret_box = { val = false }
    local counts = { kv_get = 0 }
    local eng = make_relay_test_engine(kv_store, tac_ret_box, counts)
    local ai_p = { id = 'german_ai' }

    -- 1. Same-campaign manual load (nonce=777, Is_Tactical_Return()==false) must reject later-timeline src=S KV.
    local later_pkt = {
        difficulty = 2,
        kv_seq = 5,
        campaign_nonce = 777,
        values = { supply_bonus = '25', fast_reinforce = true, gold_bonus = 'preset' },
    }
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(later_pkt, CheatsData, 'S')
    local relay_m, h_m, c_m = make_map_relay_sandbox('strategic', eng, ai_p, noop_fn)
    seed_saved_ms(relay_m, { supply_bonus = '50', fast_reinforce = true, gold_bonus = 'preset' }, 777, 0)
    dispatch_server_msg(h_m, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_m, 'supply_bonus', '50'),
        'same-campaign manual load rejected later-timeline src=S KV'
    )
    -- Rapid in-flight Strategic click + reopen sync must NOT clobber the unapplied click.
    dispatch_server_msg(h_m, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '25'))
    dispatch_server_msg(h_m, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_m, 'gold_bonus', '25') and has_sync_val(c_m, 'supply_bonus', '50'),
        'rapid Strategic click + reopen sync kept in-flight gold_bonus=25'
    )

    -- 2. Post-return rapid 3-click sequence: Click 1 updates KV, Click 2 queued (not yet in KV), Click 3 arrives.
    -- Even if Is_Tactical_Return() stays true after return sync, Click 2 must NOT be clobbered by pre-Click-2 KV!
    tac_ret_box.val = true
    local battle_pkt = {
        difficulty = 2,
        kv_seq = 3,
        campaign_nonce = 777,
        values = { supply_bonus = '50', fast_reinforce = false, gold_bonus = 'preset', health_bonus = 'preset' },
    }
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(battle_pkt, CheatsData, 'T')
    local ret_rpcs = {}
    local relay_r, h_r, c_r = make_map_relay_sandbox('strategic', eng, ai_p, function(_, _, k, v)
        ret_rpcs[#ret_rpcs + 1] = { k = k, v = v }
        if k == 'supply_bonus' then
            -- Simulate Click 1 finishing and writing KV (kv_seq=4) BEFORE Click 2 applies.
            local after_c1 = {
                difficulty = 2,
                kv_seq = 4,
                campaign_nonce = 777,
                values = {
                    supply_bonus = 'preset',
                    fast_reinforce = false,
                    gold_bonus = 'preset',
                    health_bonus = 'preset',
                },
            }
            kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(after_c1, CheatsData, 'S')
        end
    end)
    seed_saved_ms(
        relay_r,
        { supply_bonus = '50', fast_reinforce = true, gold_bonus = 'preset', health_bonus = 'preset' },
        777,
        0
    )
    dispatch_server_msg(h_r, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(has_sync_val(c_r, 'fast_reinforce', false), 'return sync adopted battle fast_reinforce=false')
    dispatch_server_msg(h_r, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'preset'))
    dispatch_server_msg(h_r, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '25'))
    dispatch_server_msg(h_r, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'health_bonus', '50'))
    local rv = relay_r.ModSettingsServer.values.v2_ai_cheats
    expect(
        rv.supply_bonus == 'preset' and rv.gold_bonus == '25' and rv.health_bonus == '50',
        'post-return 3-click sequence kept queued Click 2 (gold_bonus=25) intact'
    )
    expect(#ret_rpcs == 3, 'post-return 3-click sequence forwarded all 3 distinct RPCs')

    -- 2b. AI-first after PG_Load on authenticated tactical return: V2_BestAI_Strategic adopts src=T
    -- and re-publishes same-nonce newer src=S at AICheatsBridge.sync_strategic before first Options sync.
    tac_ret_box.val = true
    local ai_first_attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 1.50 }
    local ai_first_sb = make_strat_ai_sandbox(eng, ai_first_attrs, ai_p)
    local relay_af, h_af, c_af = make_map_relay_sandbox('strategic', eng, ai_p, noop_fn)
    local ai_slot = ai_first_sb.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    ai_slot.initialized = true
    ai_slot.campaign_nonce = 777
    ai_slot.kv_seq = 2
    ai_slot.values = { supply_bonus = '50', fast_reinforce = true }
    seed_saved_ms(relay_af, { supply_bonus = '50', fast_reinforce = true, gold_bonus = 'preset' }, 777, 0)
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(battle_pkt, CheatsData, 'T')
    -- AI return signal fires BEFORE Options opens, re-publishing KV with src='S' and kv_seq=3!
    ai_first_sb.V2_BestAI_Strat_OnBattleReturn(nil, { self = ai_first_sb.TGWStrategicAI })
    local republished = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    expect(
        republished.src == 'S' and republished.kv_seq == 3 and republished.values.fast_reinforce == false,
        'AI-first return re-published battle fast_reinforce=false as src=S'
    )
    tac_ret_box.val = false -- engine flag already consumed; relay top-level latch still authenticates return!
    dispatch_server_msg(h_af, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_af, 'fast_reinforce', false) and has_sync_val(c_af, 'supply_bonus', '50'),
        'MapRelay accepted AI-first re-published same-nonce newer src=S on authenticated tactical return'
    )

    -- 3. Tactical battle & Skirmish (campaign_nonce=0): single KV import per battle; rapid clicks/reopen never clobber.
    tac_ret_box.val = false
    counts.kv_get = 0
    local camp_pkt = {
        difficulty = 2,
        kv_seq = 2,
        campaign_nonce = 0, -- Skirmish / zero-nonce case
        values = { supply_bonus = '50', fast_reinforce = true, gold_bonus = 'preset', health_bonus = 'preset' },
    }
    kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(camp_pkt, CheatsData, 'S')
    local relay_t, h_t, c_t = make_map_relay_sandbox('tactical', eng, ai_p, function(_, _, k)
        if k == 'fast_reinforce' then
            local after_t1 = {
                difficulty = 2,
                kv_seq = 3,
                campaign_nonce = 0,
                values = {
                    supply_bonus = '50',
                    fast_reinforce = false,
                    gold_bonus = 'preset',
                    health_bonus = 'preset',
                },
            }
            kv_store['v2.ai_cheats'] = CheatsRule.encode_kv(after_t1, CheatsData, 'T')
        end
    end)
    dispatch_server_msg(h_t, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(has_sync_val(c_t, 'supply_bonus', '50') and counts.kv_get == 1, 'tactical initial sync read KV once')
    dispatch_server_msg(h_t, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'fast_reinforce', false))
    dispatch_server_msg(h_t, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '25'))
    dispatch_server_msg(h_t, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'health_bonus', '50'))
    dispatch_server_msg(h_t, 'MODSETTINGS_REQUEST_SYNC', '')
    local tv = relay_t.ModSettingsServer.values.v2_ai_cheats
    expect(
        tv.fast_reinforce == false and tv.gold_bonus == '25' and tv.health_bonus == '50' and counts.kv_get == 1,
        'tactical rapid clicks and reopen never re-read KV or clobbered queued Click 2'
    )
end

local function make_p234b_return_fixture(kv_store, tac_ret_box, strat_ai_player)
    local kv_writes = {}
    local bridge_logs = {}
    local eng = {
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            kv_writes[#kv_writes + 1] = { key = k, val = v }
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val == true
        end,
        Log = function(_, msg)
            bridge_logs[#bridge_logs + 1] = tostring(msg)
        end,
    }
    -- Build real pre-battle saved globals from Turn 1 Veteran (base_supply_rate=0.3, diff=3 -> 0.45).
    local t1_attrs = { StrategicResourcesPerTurn = 1320, ResourceToSupplyConversionRate = 0.30 }
    local strat_ai1 = make_strat_ai_sandbox(eng, t1_attrs, strat_ai_player)
    local _, ai1_by_fn = build_function_index_table(strat_ai1)
    strat_ai1.InitializeAI(1, 1)
    local strat_relay1, h1 = make_map_relay_sandbox('strategic', eng, strat_ai_player, function(_, fn, ...)
        return strat_ai1[fn](...)
    end)
    local _, relay1_by_fn = build_function_index_table(strat_relay1)
    dispatch_server_msg(h1, 'MODSETTINGS_REQUEST_SYNC', '')
    dispatch_server_msg(h1, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', '50'))
    dispatch_server_msg(h1, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'fast_reinforce', true))
    expect(approx(t1_attrs.ResourceToSupplyConversionRate, 0.30 * 1.50, 1e-4), 'P234b T1 scaled 0.30->0.45')
    local saved_ai = simulate_pg_save_globals(strat_ai1, ai1_by_fn)
    local saved_relay = simulate_pg_save_globals(strat_relay1, relay1_by_fn)
    -- Step4 L31 (09:53:21Z): Battle OFF writes src='T', same campaign_nonce, seq=3, supply=50, fast=false.
    local pre_pkt = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    local battle_off_pkt = {
        difficulty = 3,
        kv_seq = 3,
        campaign_nonce = pre_pkt.campaign_nonce,
        values = { supply_bonus = '50', fast_reinforce = false, gold_bonus = 'preset' },
    }
    local battle_kv = CheatsRule.encode_kv(battle_off_pkt, CheatsData, 'T')
    return eng, kv_writes, bridge_logs, saved_ai, saved_relay, battle_kv, pre_pkt.campaign_nonce
end

local function boot_p234b_return_pair(
    eng,
    kv_store,
    kv_writes,
    bridge_logs,
    ai_player,
    saved_ai,
    saved_relay,
    battle_kv
)
    -- Exact P234b step4-704.log order:
    -- L37 (09:55:20Z) tactical_return kv_cleared=0 -> L38 attach vm=6 -> L39-40 provisional InitializeAI() BEFORE
    -- L41 PG_Load vm=6 -> L45-46 relay_alive + PG_Load vm=8.
    kv_store['v2.ai_cheats'] = battle_kv
    local writes_before = #kv_writes
    local logs_before = #bridge_logs
    local ret_attrs = { StrategicResourcesPerTurn = 1320, ResourceToSupplyConversionRate = 0.30 * 1.50 }
    local strat_ai2 = make_strat_ai_sandbox(eng, ret_attrs, ai_player)
    local ai2_by_idx = build_function_index_table(strat_ai2)
    -- L39-40 (09:55:21Z): engine invokes provisional InitializeAI() on throwaway root BEFORE PG_Load!
    strat_ai2.InitializeAI(1, 1)
    expect(#kv_writes == writes_before, 'provisional pre-PG_Load InitializeAI must NOT overwrite Battle T KV')
    expect(
        kv_store['v2.ai_cheats'] == battle_kv,
        'Battle seq=3 fast=false KV stayed byte-identical through provisional init'
    )
    expect(
        #bridge_logs == logs_before,
        'provisional pre-PG_Load InitializeAI emitted zero throwaway strat_init logs'
    )
    -- L41 (09:55:21Z): PG_Load restores saved pre-battle V2_BestAI_StratState onto vm=6.
    simulate_pg_load_set_new_env(strat_ai2, saved_ai, ai2_by_idx)
    -- L45-46 (09:55:22Z): vm=8 MapRelay loads top-level (relay_alive) and PG_Load restores ModSettingsServer.
    local relay2, h2, c2 = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, ...)
        return strat_ai2[fn](...)
    end)
    local relay2_by_idx = build_function_index_table(relay2)
    simulate_pg_load_set_new_env(relay2, saved_relay, relay2_by_idx)
    return strat_ai2, relay2, h2, c2, ret_attrs
end

local function test_p234b_provisional_init_return_trace()
    local kv_store = {}
    local tac_ret_box = { val = false }
    local ai_player = { id = 'german_strat_ai' }
    local eng, kv_writes, bridge_logs, saved_ai, saved_relay, battle_kv, orig_nonce =
        make_p234b_return_fixture(kv_store, tac_ret_box, ai_player)

    -- Case A: Exact P234b order (native Is_Tactical_Return stays true until 09:58:03Z L54):
    -- MapRelay Options sync -> AI OnBattleReturn (09:56:45Z L47) -> Supply reset (09:57:18Z L48-50).
    tac_ret_box.val = true
    local ai_a, _, h_a, c_a, attrs_a = boot_p234b_return_pair(
        eng,
        kv_store,
        kv_writes,
        bridge_logs,
        ai_player,
        saved_ai,
        saved_relay,
        battle_kv
    )
    dispatch_server_msg(h_a, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_a, 'supply_bonus', '50') and has_sync_val(c_a, 'fast_reinforce', false),
        'P234b Case A: MapRelay saw Battle fast_reinforce=false and supply_bonus=50 after provisional AI init'
    )
    ai_a.V2_BestAI_Strat_OnBattleReturn(nil, { self = ai_a.TGWStrategicAI })
    dispatch_server_msg(h_a, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'preset'))
    local slot_a = ai_a.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        approx(attrs_a.ResourceToSupplyConversionRate, 0.30, 1e-4),
        'P234b Case A: reset restored exact 0.3000'
    )
    expect(
        slot_a.values.supply_bonus == 'preset' and slot_a.values.fast_reinforce == false,
        'P234b Case A: reset preserved fast_reinforce=false'
    )
    if not front_mode then
        local joined_a = table.concat(bridge_logs, '\n')
        expect(
            joined_a:find('%[V2_AICheats%] strat_return kv_applied=true', 1) ~= nil,
            'P234b Case A logged strat_return'
        )
    end

    -- Case B: AI-first after PG_Load (OnBattleReturn runs BEFORE MapRelay first Options sync).
    local ai_b, _, h_b, c_b, attrs_b = boot_p234b_return_pair(
        eng,
        kv_store,
        kv_writes,
        bridge_logs,
        ai_player,
        saved_ai,
        saved_relay,
        battle_kv
    )
    ai_b.V2_BestAI_Strat_OnBattleReturn(nil, { self = ai_b.TGWStrategicAI })
    local after_ai_b = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData))
    expect(
        after_ai_b.src == 'S' and after_ai_b.values.fast_reinforce == false and after_ai_b.kv_seq == 3,
        'P234b Case B: AI-first adopted T before publishing S'
    )
    dispatch_server_msg(h_b, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(
        has_sync_val(c_b, 'supply_bonus', '50') and has_sync_val(c_b, 'fast_reinforce', false),
        'P234b Case B: MapRelay accepted AI-first S with fast_reinforce=false'
    )
    dispatch_server_msg(h_b, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'preset'))
    expect(
        approx(attrs_b.ResourceToSupplyConversionRate, 0.30, 1e-4),
        'P234b Case B: reset restored exact 0.3000'
    )

    -- Case C: Immediate Supply reset BEFORE OnBattleReturn fires (V2_ModSetting_Strat adopts T first).
    local ai_c, _, h_c, c_c, attrs_c = boot_p234b_return_pair(
        eng,
        kv_store,
        kv_writes,
        bridge_logs,
        ai_player,
        saved_ai,
        saved_relay,
        battle_kv
    )
    dispatch_server_msg(h_c, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(has_sync_val(c_c, 'fast_reinforce', false), 'P234b Case C: UI synced fast_reinforce=false')
    dispatch_server_msg(h_c, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'supply_bonus', 'preset'))
    local slot_c = ai_c.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        approx(attrs_c.ResourceToSupplyConversionRate, 0.30, 1e-4) and slot_c.values.fast_reinforce == false,
        'P234b Case C: immediate Supply reset adopted T first and kept fast_reinforce=false'
    )

    -- Case D: Manual-load veto preserved after df_vm_empty cleared_tactical_return=1 (Is_Tactical_Return==false).
    tac_ret_box.val = false
    kv_store['v2.ai_cheats'] = battle_kv -- abandoned Battle T packet from same campaign nonce
    local attrs_d = { StrategicResourcesPerTurn = 1320, ResourceToSupplyConversionRate = 0.30 * 1.50 }
    local ai_d = make_strat_ai_sandbox(eng, attrs_d, ai_player)
    local ai_d_idx = build_function_index_table(ai_d)
    ai_d.InitializeAI(1, 1) -- manual load (not tactical_return)
    simulate_pg_load_set_new_env(ai_d, saved_ai, ai_d_idx)
    local relay_d, h_d, c_d = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, ...)
        return ai_d[fn](...)
    end)
    simulate_pg_load_set_new_env(relay_d, saved_relay, build_function_index_table(relay_d))
    kv_store['v2.ai_cheats'] = battle_kv -- even if abandoned T is still present on manual load
    dispatch_server_msg(h_d, 'MODSETTINGS_REQUEST_SYNC', '')
    ai_d.V2_BestAI_Strat_OnAIClearedToStart(nil, { self = ai_d.TGWStrategicAI })
    local slot_d = ai_d.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        has_sync_val(c_d, 'fast_reinforce', true)
            and slot_d.values.fast_reinforce == true
            and slot_d.campaign_nonce == orig_nonce,
        'P234b Case D: manual-load veto still rejects abandoned T packet when Is_Tactical_Return==false'
    )
end

local function find_registered_spec(client_msgs)
    local found = nil
    for i = 1, #client_msgs do
        local m = client_msgs[i]
        if m.msg == 'MODSETTINGS_REGISTER' and type(m.param) == 'string' then
            local dec = Registry.decode_spec(m.param)
            if type(dec) == 'table' and dec.mod_id == 'v2_ai_cheats' then
                found = dec
            end
        end
    end
    return found
end

local function test_backfilled_slot_recovery_and_no_dll_honest_title()
    -- 1. Legacy schema=3 save without slots.ai_cheats (backfilled with initialized==nil) returning from
    -- battle with Is_Tactical_Return()==true: provisional InitializeAI defers, then post-PG_Load
    -- OnBattleReturn / OnAIClearedToStart recovers the blank slot cleanly instead of wedging at {}.
    local kv_store = {}
    local kv_writes = 0
    local tac_ret_box = { val = true }
    local eng = {
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            kv_writes = kv_writes + 1
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val == true
        end,
        Log = noop_fn,
    }
    local ai_p = { id = 'german_strat_ai' }
    local attrs = { StrategicResourcesPerTurn = 110, ResourceToSupplyConversionRate = 0.30 }
    local ai_sb = make_strat_ai_sandbox(eng, attrs, ai_p)
    -- Provisional pre-PG_Load InitializeAI still defers (0 KV writes).
    ai_sb.InitializeAI(1, 1)
    expect(kv_writes == 0, 'backfilled test: provisional InitializeAI deferred with 0 KV writes')
    -- Simulate PG_Load restoring a legacy schema=3 save that lacks slots.ai_cheats (backfilled with initialized==nil).
    local legacy_root = copy_engine_save(ai_sb.V2_BestAI_Strat_StoreRoot())
    legacy_root.slots.ai_cheats = nil
    ai_sb.V2_BestAI_StratState = { disabled = false, root = legacy_root }
    -- Post-PG_Load OnBattleReturn (from_init ~= true) must initialize the blank backfilled slot cleanly!
    ai_sb.V2_BestAI_Strat_OnBattleReturn(nil, { self = ai_sb.TGWStrategicAI })
    local recovered = ai_sb.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        recovered.initialized == true and (recovered.campaign_nonce or 0) > 0 and kv_writes == 1,
        'post-PG_Load OnBattleReturn recovered blank backfilled schema=3 slot instead of wedging'
    )

    -- 2. Honest no-add-on fallback: without a live engine bridge, MapRelay keeps heading 'AI Cheats'
    -- and adds the player-facing notice line under it; with the add-on live, subtitle is omitted.
    local expected_sub = 'Changes here do not carry over between the campaign map and battles. '
        .. 'Install the Great War V2 add-on for that.'
    local _, h_nodll, c_nodll = make_map_relay_sandbox('strategic', nil, ai_p, noop_fn)
    dispatch_server_msg(h_nodll, 'MODSETTINGS_REQUEST_SYNC', '')
    local nodll_spec = find_registered_spec(c_nodll)
    expect(
        type(nodll_spec) == 'table' and nodll_spec.title == 'AI Cheats' and nodll_spec.subtitle == expected_sub,
        'no-add-on MapRelay registered heading AI Cheats + player-facing carry-over subtitle'
    )
    local _, h_dll, c_dll = make_map_relay_sandbox('strategic', eng, ai_p, noop_fn)
    dispatch_server_msg(h_dll, 'MODSETTINGS_REQUEST_SYNC', '')
    local dll_spec = find_registered_spec(c_dll)
    expect(
        type(dll_spec) == 'table' and dll_spec.title == 'AI Cheats' and dll_spec.subtitle == nil,
        'add-on-present MapRelay registered heading AI Cheats with no carry-over warning subtitle'
    )
end

local function test_supply_conversion_stock_baseline_by_difficulty()
    -- Stock GameConstants.xml keeps AIStrategicSupplyConvertMultiplier = 1.0 on all difficulties (0..4),
    -- while battle supply multipliers are 1.0 / 1.0 / 1.0 / 1.10 / 1.50.
    local vet_off = CheatsRule.resolve({ values = { supply_bonus = 'off' } }, 3, CheatsData)
    expect(vet_off.strat_supply_delta == nil, 'Veteran Off strat_supply_delta is nil (stock convert is 1.0)')
    expect(approx(vet_off.battle_supply_delta, 1.0 / 1.10), 'Veteran Off battle_supply_delta = 1/1.10')

    local elite_off = CheatsRule.resolve({ values = { supply_bonus = 'off' } }, 4, CheatsData)
    expect(elite_off.strat_supply_delta == nil, 'Elite Off strat_supply_delta is nil (stock convert is 1.0)')
    expect(approx(elite_off.battle_supply_delta, 1.0 / 1.50), 'Elite Off battle_supply_delta = 1/1.50')

    local elite_50 = CheatsRule.resolve({ values = { supply_bonus = '50' } }, 4, CheatsData)
    expect(approx(elite_50.strat_supply_delta, 1.50), 'Elite +50 strat_supply_delta = 1.50')
    expect(elite_50.battle_supply_delta == nil, 'Elite +50 battle_supply_delta is nil (stock battle is 1.50)')

    local vet_50 = CheatsRule.resolve({ values = { supply_bonus = '50' } }, 3, CheatsData)
    expect(approx(vet_50.strat_supply_delta, 1.50), 'Veteran +50 strat_supply_delta = 1.50')
    expect(approx(vet_50.battle_supply_delta, 1.50 / 1.10), 'Veteran +50 battle_supply_delta = 1.50/1.10')

    -- Old-save self-healing: a Veteran save with legacy applied_supply_delta = 1.50/1.10 and
    -- saved ResourceToSupplyConversionRate = 0.30 * (1.50/1.10) recovers exact 0.30 and scales to 0.45.
    local env = getfenv(0)
    local saved_misc, saved_game, saved_srv = env.Misc, env.PGGame, env.PGServer
    local legacy_attrs =
        { StrategicResourcesPerTurn = 1320, ResourceToSupplyConversionRate = 0.30 * (1.50 / 1.10) }
    env.Misc = {
        GetDifficulty = function()
            return 3
        end,
    }
    env.PGGame = {
        Get_Object_Attribute_Value = function(_, a)
            return legacy_attrs[a]
        end,
        Register_Network_Message_Handler = noop_fn,
        Client_Send_Network_Message = noop_fn,
    }
    env.PGServer = {
        Set_Object_Attribute = function(_, a, v)
            legacy_attrs[a] = v
        end,
        Create_EffectApplicationStruct = function()
            return {}
        end,
        Activate_Effect_Generator = noop_fn,
        Deactivate_Effect_Generator = noop_fn,
        Modify_Player_Currency = noop_fn,
    }
    Server._reset_for_test()
    local rt = make_runtime()
    local legacy_root = Store.start(rt, 0, nil, false)
    local legacy_slot = legacy_root.slots.ai_cheats.data
    ---@cast legacy_slot table
    legacy_slot.initialized = true
    legacy_slot.difficulty = 3
    legacy_slot.campaign_nonce = 555
    legacy_slot.kv_seq = 2
    legacy_slot.applied_supply_delta = 1.50 / 1.10
    legacy_slot.values = {
        gold_bonus = 'preset',
        supply_bonus = '50',
        health_bonus = 'preset',
        damage_bonus = 'preset',
        free_vision = false,
        free_tech = false,
        relaxed_limits = false,
        fast_reinforce = false,
    }
    local healed = Bridge.sync_strategic(rt, legacy_root, { AIPlayer = 'AI_P' }, {})
    expect(approx(healed.strat_supply_delta, 1.50), 'legacy save resolved to 1.50 strat_supply_delta')
    expect(
        approx(legacy_attrs.ResourceToSupplyConversionRate, 0.45, 1e-4),
        'legacy save self-healed ResourceToSupplyConversionRate from 0.4091 to exact 0.45'
    )
    Server._reset_for_test()
    env.Misc, env.PGGame, env.PGServer = saved_misc, saved_game, saved_srv
end

local function test_manual_load_republishes_kv_before_immediate_battle()
    local kv_store = {}
    local tac_ret_box = { val = false }
    local ai_player = { id = 'german_strat_ai' }
    local eng = {
        KV_Get = function(k)
            return kv_store[k]
        end,
        KV_Set = function(k, v)
            kv_store[k] = v
            return true
        end,
        Is_Tactical_Return = function()
            return tac_ret_box.val == true
        end,
        Log = noop_fn,
    }
    -- 1. Save a Turn 1 campaign with gold_bonus='50'.
    local attrs1 = { StrategicResourcesPerTurn = 1000, ResourceToSupplyConversionRate = 0.30 }
    local ai1 = make_strat_ai_sandbox(eng, attrs1, ai_player)
    local _, ai1_by_fn = build_function_index_table(ai1)
    ai1.InitializeAI(1, 1)
    local relay1, h1 = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, ...)
        return ai1[fn](...)
    end)
    local _, relay1_by_fn = build_function_index_table(relay1)
    dispatch_server_msg(h1, 'MODSETTINGS_REQUEST_SYNC', '')
    dispatch_server_msg(h1, 'MODSETTINGS_SET', Registry.encode_set('v2_ai_cheats', 'gold_bonus', '50'))
    local saved_pkt = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData), 'saved KV')
    local orig_nonce = saved_pkt.campaign_nonce
    expect(orig_nonce > 0 and saved_pkt.values.gold_bonus == '50', 'pre-save nonce and gold_bonus=50')
    local saved_ai = simulate_pg_save_globals(ai1, ai1_by_fn)
    local saved_relay = simulate_pg_save_globals(relay1, relay1_by_fn)

    -- 2. Manual campaign load: KV is empty, Is_Tactical_Return() is false, PG.IsLoad is true.
    --    Engine restores globals via PG_Load and runs Main_Common() (never EndTurn/OnAIClearedToStart).
    kv_store['v2.ai_cheats'] = nil
    tac_ret_box.val = false
    local attrs2 = { StrategicResourcesPerTurn = 1500, ResourceToSupplyConversionRate = 0.30 }
    local ai2 = make_strat_ai_sandbox(eng, attrs2, ai_player)
    local ai2_idx = build_function_index_table(ai2)
    local relay2 = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, ...)
        return ai2[fn](...)
    end)
    local relay2_idx = build_function_index_table(relay2)
    simulate_pg_load_set_new_env(ai2, saved_ai, ai2_idx)
    simulate_pg_load_set_new_env(relay2, saved_relay, relay2_idx)
    relay2.PG = { IsLoad = true }
    expect(relay2.Main_Common() == 'stock_strat_ok', 'manual load Main_Common preserved stock return')

    -- 3. Player immediately enters a tactical battle before End Turn -> Tactical must see gold='50' and orig_nonce!
    local kv_bridge = {
        get = function(k)
            return kv_store[k]
        end,
        set = function(k, v)
            kv_store[k] = v
            return true
        end,
        is_tactical_return = function()
            return tac_ret_box.val == true
        end,
    }
    Server._reset_for_test()
    local tac_vstate = { kv_bridge = kv_bridge }
    Bridge.init_tactical(ai_player, tac_vstate, nil, kv_bridge)
    expect(
        Server.get(CheatsData.mod_id, 'gold_bonus') == '50',
        'immediate battle after manual load received saved gold_bonus=50'
    )
    expect(
        tac_vstate.campaign_nonce == orig_nonce,
        'immediate battle after manual load kept exact campaign_nonce'
    )

    -- 4. Player enables health_bonus='50' mid-battle -> Strategic return must adopt it!
    Bridge.apply_tactical_setting(ai_player, tac_vstate, 'health_bonus', '50', nil)
    tac_ret_box.val = true
    ai2.V2_BestAI_Strat_OnBattleReturn(nil, { self = ai2.TGWStrategicAI })
    local after_ret = ai2.V2_BestAI_Strat_StoreRoot().slots.ai_cheats.data
    expect(
        after_ret.values.health_bonus == '50' and after_ret.values.gold_bonus == '50',
        'Strategic return adopted mid-battle health_bonus=50 after manual load'
    )

    -- 5. Active tactical return suppresses Main_Common() __sync__ so stale strategic state cannot overwrite KV.
    tac_ret_box.val = true
    local sync_calls_on_ret = 0
    local relay_ret = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, key)
        if fn == 'V2_ModSetting_Strat' and key == '__sync__' then
            sync_calls_on_ret = sync_calls_on_ret + 1
        end
    end)
    simulate_pg_load_set_new_env(relay_ret, saved_relay, build_function_index_table(relay_ret))
    relay_ret.PG = { IsLoad = true }
    expect(relay_ret.Main_Common() == 'stock_strat_ok', 'tactical return Main_Common preserved stock return')
    expect(sync_calls_on_ret == 0, 'Main_Common suppressed __sync__ during active tactical return')

    -- 6. Legacy save fallback (old save whose Main_Common was saved as stock bytecode):
    --    MODSETTINGS_REQUEST_SYNC with empty KV and saved relay_nonce forwards __sync__ to refill KV,
    --    and stays silent when no DLL KV bridge is loaded.
    kv_store['v2.ai_cheats'] = nil
    tac_ret_box.val = false
    local sync_calls_nodll = 0
    local relay_nodll, h_nodll = make_map_relay_sandbox('strategic', nil, ai_player, function(_, fn, key)
        if fn == 'V2_ModSetting_Strat' and key == '__sync__' then
            sync_calls_nodll = sync_calls_nodll + 1
        end
    end)
    simulate_pg_load_set_new_env(relay_nodll, saved_relay, build_function_index_table(relay_nodll))
    dispatch_server_msg(h_nodll, 'MODSETTINGS_REQUEST_SYNC', '')
    expect(sync_calls_nodll == 0, 'no-DLL fallback sends zero redundant __sync__ RPCs')

    local relay3, h3 = make_map_relay_sandbox('strategic', eng, ai_player, function(_, fn, ...)
        return ai2[fn](...)
    end)
    simulate_pg_load_set_new_env(relay3, saved_relay, build_function_index_table(relay3))
    dispatch_server_msg(h3, 'MODSETTINGS_REQUEST_SYNC', '')
    local refilled = assert(CheatsRule.decode_kv(kv_store['v2.ai_cheats'], CheatsData), 'fallback refilled KV')
    expect(
        refilled.campaign_nonce == orig_nonce and refilled.values.gold_bonus == '50',
        'MODSETTINGS_REQUEST_SYNC empty-KV fallback re-published saved cheats and nonce'
    )
end

test_spec_and_index()
test_delta_math_all_difficulties()
test_supply_conversion_stock_baseline_by_difficulty()
test_kv_codec_and_validation()
test_zero_calls_under_defaults()
test_save_lock_in_and_non_compounding_attrs()
test_tactical_late_sync_fires_effects()
test_battle_supply_flag_separation_and_failure_safety()
test_tactical_effects_and_fog_bypass()
test_strategic_and_tactical_hook_integration()
test_ui_renders_all_8_ai_cheat_rows()
test_two_vm_production_kv_handoff_and_return()
test_unreadable_kv_leaves_stock_ai_unchanged()
if front_mode then
    local ok_witness = pcall(require, 'AI.V2_TESTAiCheats')
    expect(not ok_witness, 'player front extraction must omit TEST witness V2_TESTAiCheats')
else
    test_passive_witness_logs_applied_values()
end
test_strategic_return_through_bestai_and_edge_cases()
test_p234a_log_replay_and_three_sandbox_routing()
test_map_relay_wrapper_composition()
test_map_relay_manual_load_and_inflight_isolation()
test_p234b_provisional_init_return_trace()
test_backfilled_slot_recovery_and_no_dll_honest_title()
test_manual_load_republishes_kv_before_immediate_battle()
print('test_ai_cheats: OK')
