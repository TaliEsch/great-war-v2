-- Offline Lua 5.1 test suite for V2 Held Ground pure rules (PR 1).
-- Verifies V2/Core + V2/Store reducer & reload, battle-end eligibility (both sides),
-- ticket-bound KV packets, (region, depth, instance, previous+1) identity matching,
-- signed-32-bit region bitmask decoding, 4-infantry-per-flag / 0-tanks relocation
-- (symmetric for human and AI), 180 s forward spawn lockout + early recapture +
-- 0-magnet central CPs, MapData CP reconciliation, plain-data AI context, and log lines.

local load_fixture, check = dofile('tools/lua/harness.lua')
local load_mod, make_env = load_fixture(type(arg[1]) == 'string' and arg[1]:match('.+') or nil)

local function load_v2(rel)
    return load_mod('mod/Data/luaversions/current/lua/' .. rel, make_env())
end

local Core = load_v2('V2/Core.lua')
local Store = load_v2('V2/Store.lua')
local Util = load_v2('V2/Util.lua')
local Config = load_v2('V2/Config.lua')
local HGData = load_v2('V2/Mechanics/held_groundData.lua')
local HG = load_v2('V2/Mechanics/held_ground.lua')

local VERDUN_D1 = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916'
local VERDUN_D0 = 'V2_VERDUN_D0_VILLE_DEVANT_CHAUMONT_1916'

local function default_hqs()
    return {
        PLAYER_COMMAND_TRENCH = 'F1',
        GERMAN_COMMAND_TRNCH = 'F2',
    }
end

local function make_runtime()
    local cfg = Util.copy(Config)
    cfg.enabled = true
    return {
        config = cfg,
        core = Core,
        store = Store,
        util = Util,
        log = {
            result = function() end,
        },
        modules = { { rule = HG, data = HGData } },
    }
end

local function test_defaults_and_config_validation()
    check(HGData.forward_cap_per_flag == 4, 'owner ruling: 4 infantry per carried flag')
    check(HGData.max_forward_tanks == 0, 'owner ruling: 0 tanks forward')
    check(HGData.spawn_lock_seconds == 180, 'spawn lockout is 180 s')
    check(HGData.cp_score_value == 800, 'stock CP score value is 800')
    check(HGData.hq_objects.GERMAN_COMMAND_TRNCH == 'F2', 'stock German HQ spelling')
    check(HGData.hq_objects.PLAYER_COMMAND_TRENCH == 'F1', 'stock Allied HQ spelling')

    check(HG.valid({}, HGData, 0, Util), 'empty state valid')
    check(HG.valid({ version = 1, serial = 0, fields = {} }, HGData, 0, Util), 'initialized book valid')

    local bad_cfg = Util.copy(HGData)
    bad_cfg.forward_cap_per_flag = 0
    check(not HG.valid({}, bad_cfg, 0, Util), 'reject zero cap config')

    check(not HG.valid({ version = 2, serial = 0, fields = {} }, HGData, 0, Util), 'reject wrong version')
    check(not HG.valid({
        version = 1,
        serial = 1,
        fields = {
            ['19:2'] = {
                region = 19,
                depth = 2,
                instance = VERDUN_D1,
                previous = 0,
                serial = 1,
                flags = { CAPTURE_POINT_GERMAN_01_000 = 'F2' },
            },
        },
    }, HGData, 0, Util), 'reject non-flipped default owner in saved flags')
    check(not HG.valid({
        version = 1,
        serial = 1,
        fields = {
            ['19:2'] = {
                region = 19,
                depth = 2,
                instance = VERDUN_D1,
                previous = 0,
                serial = 2,
                flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
            },
        },
    }, HGData, 0, Util), 'reject record serial > book serial')
end

local function test_evaluate_end_symmetric_and_hq_rules()
    -- F1 (Allies) takes German flank flag; both HQs intact -> eligible
    local e1 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = {
            CAPTURE_POINT_ALLIED_01_000 = 'F1',
            CAPTURE_POINT_ALLIED_02_000 = 'F1',
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
            CAPTURE_POINT_GERMAN_02_000 = 'F2',
            PLAYER_COMMAND_TRENCH = 'F2', -- HQ inside cp_owners must be ignored
        },
    }, HGData)
    check(e1.eligible and not e1.hq_fell and e1.count == 1, 'F1 capture eligible')
    check(e1.carried.CAPTURE_POINT_GERMAN_01_000 == 'F1', 'F1 owns GERMAN_01')
    check(e1.carried.PLAYER_COMMAND_TRENCH == nil, 'HQ excluded from carried map')

    -- Symmetric: F2 (German / AI) takes Allied flank flag; both HQs intact -> eligible
    local e2 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_ALLIED_02_000 = 'F1',
            CAPTURE_POINT_GERMAN_01_000 = 'F2',
            CAPTURE_POINT_GERMAN_02_000 = 'F2',
        },
    }, HGData)
    check(e2.eligible and not e2.hq_fell and e2.count == 1, 'F2 capture eligible')
    check(e2.carried.CAPTURE_POINT_ALLIED_01_000 == 'F2', 'F2 owns ALLIED_01')

    -- Mixed battle: each side took one flag from the other, both HQs intact
    local e3 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_GERMAN_02_000 = 'F1',
        },
    }, HGData)
    check(e3.eligible and not e3.hq_fell and e3.count == 2, 'mixed symmetric carry')
    check(e3.carried.CAPTURE_POINT_ALLIED_01_000 == 'F2', 'mixed F2 flag')
    check(e3.carried.CAPTURE_POINT_GERMAN_02_000 == 'F1', 'mixed F1 flag')
end

local function test_evaluate_end_hq_and_sweep_rules()
    -- HQ fell (German HQ captured) -> ineligible
    local e4 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = { PLAYER_COMMAND_TRENCH = 'F1', GERMAN_COMMAND_TRNCH = 'F1' },
        cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    check(not e4.eligible and e4.hq_fell and e4.reason == 'hq_fell', 'German HQ fall blocks carry')

    -- Allied HQ fell -> ineligible
    local e5 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = { PLAYER_COMMAND_TRENCH = 'F2', GERMAN_COMMAND_TRNCH = 'F2' },
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    check(not e5.eligible and e5.hq_fell and e5.reason == 'hq_fell', 'Allied HQ fall blocks carry')

    -- Surrender / sweep -> ineligible
    local e6 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        surrender = true,
    }, HGData)
    check(not e6.eligible and e6.hq_fell and e6.reason == 'surrender', 'surrender blocks carry')

    local e7 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        swept = true,
    }, HGData)
    check(not e7.eligible and e7.hq_fell and e7.reason == 'swept', 'sweep blocks carry')

    -- No flipped flags -> ineligible, hq_fell = false
    local e8 = HG.evaluate_end({
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F1', CAPTURE_POINT_GERMAN_01_000 = 'F2' },
    }, HGData)
    check(not e8.eligible and not e8.hq_fell and e8.reason == 'none', 'no flipped flags')
end

local function test_core_store_roundtrip_and_clear()
    local rt = make_runtime()
    local root = Store.start(rt, 0)
    Core.dispatch(rt, root, {
        kind = 'hg_record',
        round = 0,
        snapshot = {
            region = 19,
            depth = 2,
            instance = VERDUN_D1:lower(),
            previous = 0,
            hq_owners = default_hqs(),
            cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        },
    })
    local slot = root.slots.held_ground
    check(not slot.disabled and slot.data.serial == 1, 'Core recorded held flag')
    check(slot.data.fields['19:2'].instance == VERDUN_D1, 'instance uppercased')
    check(slot.data.fields['19:2'].flags.CAPTURE_POINT_GERMAN_01_000 == 'F1', 'flag stored')

    -- Save/load round-trip via Store.start(..., saved, true)
    local saved = Util.copy(root)
    local reloaded = Store.start(rt, 0, saved, true)
    check(not reloaded.slots.held_ground.disabled, 'reloaded held_ground valid')
    check(
        reloaded.slots.held_ground.data.fields['19:2'].flags.CAPTURE_POINT_GERMAN_01_000 == 'F1',
        'reload preserved'
    )

    -- Subsequent HQ fall clears the field record
    Core.dispatch(rt, reloaded, {
        kind = 'hg_record',
        round = 0,
        snapshot = {
            region = 19,
            depth = 2,
            instance = VERDUN_D1,
            previous = 1,
            hq_owners = { PLAYER_COMMAND_TRENCH = 'F1', GERMAN_COMMAND_TRNCH = 'F1' },
            cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
        },
    })
    check(reloaded.slots.held_ground.data.fields['19:2'] == nil, 'HQ fall cleared field record')

    -- Direct apply_snapshot + clear_field
    local book, ev = HG.apply_snapshot(nil, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData, Util)
    check(ev.eligible and book.fields['19:2'].flags.CAPTURE_POINT_ALLIED_01_000 == 'F2', 'apply_snapshot F2')
    local cleared = HG.clear_field(book, 19, 2, Util)
    check(cleared.fields['19:2'] == nil, 'clear_field removed 19:2')
end

local function test_wire_packets_and_identity_matching()
    local ticket = 'DF_7_2'
    local pkt = HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_fell = false,
        flags = {
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
            CAPTURE_POINT_ALLIED_02_000 = 'F2',
        },
    }, HGData)
    check(#pkt <= 128, 'packet compact (<=128 bytes): ' .. tostring(#pkt))
    check(HG.kv_key(19, 2, HGData) == 'df.hg.19.2', 'kv key matches Deep Front convention')

    local dec, err = HG.decode_packet(pkt, ticket, HGData)
    check(dec ~= nil and err == nil, 'valid packet decodes')
    check(
        dec.region == 19 and dec.depth == 2 and dec.instance == VERDUN_D1 and dec.previous == 0,
        'decoded field'
    )
    check(not dec.hq_fell and dec.count == 2, 'decoded count')
    check(
        dec.flags.CAPTURE_POINT_GERMAN_01_000 == 'F1' and dec.flags.CAPTURE_POINT_ALLIED_02_000 == 'F2',
        'flags match'
    )

    -- Wrong ticket (save switch / stale RAM) fails closed
    local d_bad_t, err_t = HG.decode_packet(pkt, 'DF_7_3', HGData)
    check(d_bad_t == nil and err_t == 'ticket_mismatch', 'wrong ticket rejected')

    -- Tampered checksum fails closed
    local d_bad_s, err_s = HG.decode_packet(pkt .. '0', ticket, HGData)
    check(d_bad_s == nil and err_s == 'bad_checksum', 'tampered checksum rejected')

    -- HQ-fell clear packet
    local clr = HG.encode_packet(ticket, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 1,
        hq_fell = true,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData)
    local d_clr = HG.decode_packet(clr, ticket, HGData)
    check(d_clr ~= nil and d_clr.hq_fell and d_clr.count == 0, 'hq_fell packet strips flags')
end

local function test_identity_matching()
    -- Exact identity matching: (region, depth, instance) with logged battle counts (OWNER-DECISIONS 24 Dec 13:35)
    local rec = {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        serial = 1,
        flags = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }
    local m_ok =
        HG.match_for_battle(rec, { region = 19, depth = 2, instance = VERDUN_D1, previous = 1 }, HGData)
    check(
        m_ok.matched
            and m_ok.count == 1
            and m_ok.previous == 1
            and m_ok.saved_previous == 0
            and m_ok.carried.CAPTURE_POINT_GERMAN_01_000 == 'F1',
        'exact same-border match ok'
    )
    check(
        HG.log_match(19, 2, m_ok.previous, m_ok.saved_previous, m_ok.count)
            == 'HG match 19:2 prev=1 saved_prev=0 count=1',
        'log_match formatter exact'
    )

    -- Differing attack approach (e.g. Thionville rida=32 -> Metz rida=20) or swapped roles:
    -- native border battle_count is 0 even after Battle 1 closed on 19:2; never refuse on count alone.
    local m_approach =
        HG.match_for_battle(rec, { region = 19, depth = 2, instance = VERDUN_D1, previous = 0 }, HGData)
    check(
        m_approach.matched
            and m_approach.count == 1
            and m_approach.previous == 0
            and m_approach.saved_previous == 0,
        'differing approach / swapped role (prev=0, saved_prev=0) restores validated 19:2 closing'
    )

    local m_jump =
        HG.match_for_battle(rec, { region = 19, depth = 2, instance = VERDUN_D1, previous = 3 }, HGData)
    check(
        m_jump.matched and m_jump.previous == 3 and m_jump.saved_previous == 0,
        'non-consecutive border count logs and restores validated closing'
    )

    -- Field identity and malformed counts still fail closed
    local m_depth =
        HG.match_for_battle(rec, { region = 19, depth = 3, instance = VERDUN_D1, previous = 1 }, HGData)
    check(not m_depth.matched and m_depth.reason == 'field_mismatch', 'different depth fails closed')

    local m_inst =
        HG.match_for_battle(rec, { region = 19, depth = 2, instance = VERDUN_D0, previous = 1 }, HGData)
    check(not m_inst.matched and m_inst.reason == 'field_mismatch', 'different instance fails closed')

    local m_bad_prev =
        HG.match_for_battle(rec, { region = 19, depth = 2, instance = VERDUN_D1, previous = -1 }, HGData)
    check(not m_bad_prev.matched and m_bad_prev.reason == 'bad_previous', 'negative count fails closed')
    check(HG.log_skip(19, 2, 'bad_packet') == 'HG skip 19:2 reason=bad_packet', 'log_skip formatter exact')
end

local function test_stars_shift_and_reconcile_regions()
    -- Stars change (19:2 -> 19:3 -> 19:2): moving to another depth permanently clears 19:2,
    -- while unrelated region 20:2 stays intact.
    local b1 = HG.apply_snapshot(nil, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData, Util)
    local b2 = HG.apply_snapshot(b1, {
        region = 20,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
    }, HGData, Util)
    local b3 = HG.clear_region_other_depths(b2, 19, 3, Util)
    check(b3.fields['19:2'] == nil and b3.fields['20:2'] ~= nil, 'depth shift wipes old 19:2, keeps 20:2')
    local b4 = HG.apply_snapshot(b2, {
        region = 19,
        depth = 3,
        instance = VERDUN_D0,
        previous = 0,
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData, Util)
    check(
        b4.fields['19:2'] == nil and b4.fields['19:3'] ~= nil and b4.fields['20:2'] ~= nil,
        'closing on 19:3 permanently drops stale 19:2'
    )

    -- Holder round-trip + holder_mismatch + reconcile_regions (auto win/loss, quiet star, holder, auto tie, error)
    local pkt_h = HG.encode_packet('DF_7_2', {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = 'Faction1_Strategic',
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData)
    local dec_h = assert(HG.decode_packet(pkt_h, 'DF_7_2', HGData), 'holder packet decodes')
    check(dec_h.holder == 'F1', 'holder decoded as F1')
    local m_hm = HG.match_for_battle(
        dec_h,
        { region = 19, depth = 2, instance = VERDUN_D1, previous = 0, defender = 'Faction2_Strategic' },
        HGData
    )
    check(not m_hm.matched and m_hm.reason == 'holder_mismatch', 'holder change fails closed')

    local b_both = HG.apply_snapshot(b2, {
        region = 19,
        depth = 2,
        instance = VERDUN_D1,
        previous = 0,
        holder = 'F1',
        hq_owners = HGData.hq_objects,
        cp_owners = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
    }, HGData, Util)
    -- Auto tie (depth=2, holder=F1 unchanged) keeps both; probe_error on 19 drops only 19, keeps 20
    local r_tie, d_tie = HG.reconcile_regions(b_both, function(reg)
        return { region = reg, depth = 2, holder = 'F1' }
    end, Util)
    check(#d_tie == 0 and r_tie.fields['19:2'] ~= nil and r_tie.fields['20:2'] ~= nil, 'auto tie keeps flags')
    local r_err, d_err = HG.reconcile_regions(b_both, function(reg)
        if reg == 19 then
            error('unreadable region')
        end
        return { region = reg, depth = 2, holder = 'F1' }
    end, Util)
    check(
        #d_err == 1
            and d_err[1].region == 19
            and d_err[1].reason == 'probe_error'
            and r_err.fields['19:2'] == nil
            and r_err.fields['20:2'] ~= nil,
        'probe error drops only affected region without disabling Held Ground'
    )
    check(HG.log_drop(19, 2, 'depth_changed') == 'HG drop 19:2 reason=depth_changed', 'log_drop exact')
end

local function test_signed_32bit_region_bitmask()
    check(HG.has_region_bit(1, 0) and not HG.has_region_bit(1, 1), 'bit 0')
    check(HG.has_region_bit(-2147483648, 31) and not HG.has_region_bit(-2147483648, 30), 'signed bit 31 set')
    check(HG.has_region_bit(-1, 31) and HG.has_region_bit(-1, 0), 'all bits set (-1)')
    check(not HG.has_region_bit(0, 31) and not HG.has_region_bit(-2147483648, 32), 'out of range bit')

    local names = {
        [0] = 'Capturable_Region_Allied_Home',
        [5] = 'Capturable_Region_German_01',
        [31] = 'Capturable_Region_Allied_01',
    }
    local mask = -2147483648 + 32 -- bits 31 and 5
    local decoded = HG.decode_regions(mask, function(i)
        return names[i]
    end)
    check(decoded.Capturable_Region_Allied_01 == true, 'bit 31 decoded')
    check(decoded.Capturable_Region_German_01 == true, 'bit 5 decoded')
    check(decoded.Capturable_Region_Allied_Home == nil, 'bit 0 unset')
end

local function test_forward_cap_per_flag_and_symmetry()
    check(HG.is_tank_type('COMPANY_BRITISH_TANK_MARK_IV', HGData), 'Mk IV is tank')
    check(HG.is_tank_type('COMPANY_GERMAN_A7V', HGData), 'A7V is tank')
    check(HG.is_tank_type('COMPANY_FRENCH_FT17', HGData), 'FT17 is tank')
    check(not HG.is_tank_type('COMPANY_BRITISH_INFANTRY_REGULAR', HGData), 'infantry not tank')
    check(not HG.is_tank_type('COMPANY_GERMAN_STORMTROOPERS', HGData), 'stormtrooper not tank')

    -- 2 carried flags for F1 + 1 carried flag for F2 (AI) simultaneously!
    -- Per-flag cap: each carried flag allows up to 4 infantry and 0 tanks.
    local carried = {
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
        CAPTURE_POINT_GERMAN_02_000 = 'F1',
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
    }
    local g1 = { Capturable_Region_German_01 = true }
    local g2 = { Capturable_Region_German_02 = true }
    local a1 = { Capturable_Region_Allied_01 = true }
    local home_f1 = { Capturable_Region_Allied_Home = true, Capturable_Region_German_01 = true }
    local companies = {
        -- F1 puts 5 infantry + 1 tank at GERMAN_01 -> 4 kept, 5th inf + tank relocated
        { id = 101, side = 'F1', unit_type = 'INF', regions = g1, order_seq = 1 },
        { id = 102, side = 'F1', unit_type = 'INF', regions = g1, order_seq = 2 },
        { id = 103, side = 'F1', unit_type = 'INF', regions = g1, order_seq = 3 },
        { id = 104, side = 'F1', unit_type = 'INF', regions = g1, order_seq = 4 },
        { id = 105, side = 'F1', unit_type = 'INF', regions = g1, order_seq = 5 },
        { id = 106, side = 'F1', unit_type = 'COMPANY_BRITISH_TANK_MARK_IV', regions = g1, order_seq = 6 },
        -- F1 puts 4 infantry at GERMAN_02 -> all 4 kept (per-flag cap!)
        { id = 201, side = 'F1', unit_type = 'INF', regions = g2, order_seq = 1 },
        { id = 202, side = 'F1', unit_type = 'INF', regions = g2, order_seq = 2 },
        { id = 203, side = 'F1', unit_type = 'INF', regions = g2, order_seq = 3 },
        { id = 204, side = 'F1', unit_type = 'INF', regions = g2, order_seq = 4 },
        -- F1 tank in Allied Home (even with overlapping region bit) -> strictly exempt
        { id = 301, side = 'F1', unit_type = 'COMPANY_BRITISH_TANK_MARK_IV', regions = home_f1, order_seq = 1 },
        -- Symmetric AI (F2) puts 5 infantry + 1 A7V at carried ALLIED_01 -> 4 kept, 5th + A7V relocated
        { id = 401, side = 'F2', unit_type = 'INF', regions = a1, order_seq = 1 },
        { id = 402, side = 'F2', unit_type = 'INF', regions = a1, order_seq = 2 },
        { id = 403, side = 'F2', unit_type = 'INF', regions = a1, order_seq = 3 },
        { id = 404, side = 'F2', unit_type = 'INF', regions = a1, order_seq = 4 },
        { id = 405, side = 'F2', unit_type = 'INF', regions = a1, order_seq = 5 },
        { id = 406, side = 'F2', unit_type = 'COMPANY_GERMAN_A7V', regions = a1, order_seq = 6 },
    }
    local plan = HG.plan_forward_relocations(companies, carried, HGData)
    check(plan.by_flag.CAPTURE_POINT_GERMAN_01_000.text == '4/4', 'G1 HUD 4/4')
    check(plan.by_flag.CAPTURE_POINT_GERMAN_02_000.text == '4/4', 'G2 HUD 4/4 (independent per flag)')
    check(plan.by_flag.CAPTURE_POINT_ALLIED_01_000.text == '4/4', 'A1 AI HUD 4/4')
    check(#plan.relocate == 4, 'exactly 4 relocations (2 F1 + 2 F2)')

    local by_id = {}
    for _, r in ipairs(plan.relocate) do
        by_id[r.id] = r
    end
    check(
        by_id[105] and by_id[105].reason == 'cap' and by_id[105].kept == 4 and by_id[105].cap == 4,
        'F1 5th inf cap'
    )
    check(by_id[106] and by_id[106].reason == 'tank', 'F1 tank relocated')
    check(by_id[301] == nil, 'Home region tank exempt')
    check(by_id[405] and by_id[405].reason == 'cap' and by_id[405].side == 'F2', 'F2 AI 5th inf cap')
    check(by_id[406] and by_id[406].reason == 'tank' and by_id[406].side == 'F2', 'F2 AI tank relocated')
end

local function test_spawn_lockout_early_recapture_and_zero_magnet_center()
    -- 3-flag map scenario: G1 (has magnet), G2 (central, 0 magnets), A1 (AI-held, has magnet)
    local carried = {
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
        CAPTURE_POINT_GERMAN_02_000 = 'F1',
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
    }
    local lock = HG.init_lockout(carried, HGData)
    check(lock.remaining_s == 180 and not lock.unlocked_all, 'lockout initialized to 180 s')
    check(HG.format_mmss(lock.remaining_s) == '03:00', 'HUD 03:00')

    -- Magnet region checks: outer magnets locked, Home strictly exempt, 0-magnet central CP never errors
    local locked_g1, cp_g1 = HG.is_magnet_locked({ Capturable_Region_German_01 = true }, lock, HGData)
    check(locked_g1 and cp_g1 == 'CAPTURE_POINT_GERMAN_01_000', 'G1 magnet locked')

    local locked_a1, cp_a1 = HG.is_magnet_locked({ Capturable_Region_Allied_01 = true }, lock, HGData)
    check(locked_a1 and cp_a1 == 'CAPTURE_POINT_ALLIED_01_000', 'AI A1 magnet locked symmetrically')

    local locked_home = HG.is_magnet_locked(
        { Capturable_Region_German_Home = true, Capturable_Region_German_01 = true },
        lock,
        HGData
    )
    check(not locked_home, 'Home magnet strictly exempt')

    -- Central CP (02 on 3-flag maps) has 0 magnets; stays cleanly tracked at magnets=0
    check(lock.slots.CAPTURE_POINT_GERMAN_02_000.magnets == 0, 'central 02 has 0 magnets cleanly')
    return lock
end

local function test_spawn_lockout_timer_and_recapture()
    local lock = test_spawn_lockout_early_recapture_and_zero_magnet_center()

    -- Tick 45 s + early recapture of G1
    local ev1, all1 = HG.step_lockout(lock, 45, 'CAPTURE_POINT_GERMAN_01_000', HGData)
    check(#ev1 == 1 and not all1, 'only recaptured G1 unlocked at 45 s')
    check(
        ev1[1].cp_name == 'CAPTURE_POINT_GERMAN_01_000'
            and ev1[1].reason == 'recapture'
            and ev1[1].elapsed == 45
    )
    check(
        not HG.is_magnet_locked({ Capturable_Region_German_01 = true }, lock, HGData),
        'G1 magnet unlocked early'
    )
    check(HG.is_magnet_locked({ Capturable_Region_Allied_01 = true }, lock, HGData), 'A1 still locked')
    check(HG.format_mmss(lock.remaining_s) == '02:15', 'HUD 02:15')

    -- Tick to 179 s -> still locked
    local ev2, all2 = HG.step_lockout(lock, 134, nil, HGData)
    check(#ev2 == 0 and not all2 and lock.remaining_s == 1, 'still locked at 179 s')

    -- Tick final 1 s -> remaining locked CPs unlock by timer
    local ev3, all3 = HG.step_lockout(lock, 1, nil, HGData)
    check(#ev3 == 2 and all3 and lock.unlocked_all and lock.remaining_s == 0, 'all unlocked at 180 s')
    check(
        ev3[1].cp_name == 'CAPTURE_POINT_ALLIED_01_000' and ev3[1].reason == 'timer' and ev3[1].elapsed == 180
    )
    check(
        ev3[2].cp_name == 'CAPTURE_POINT_GERMAN_02_000' and ev3[2].reason == 'timer' and ev3[2].elapsed == 180
    )
    check(HG.format_mmss(lock.remaining_s) == '00:00', 'HUD 00:00')
end

local function test_reconcile_ai_context_and_log_lines()
    local rec = HG.reconcile_cp_counts({
        { name = 'CAPTURE_POINT_ALLIED_01_000', default_team = 1, live_team = 1 },
        { name = 'CAPTURE_POINT_ALLIED_02_000', default_team = 1, live_team = 1 },
        { name = 'CAPTURE_POINT_GERMAN_01_000', default_team = 2, live_team = 1 },
        { name = 'CAPTURE_POINT_GERMAN_02_000', default_team = 2, live_team = 2 },
    }, 1, 2)
    check(rec.side_a_owned == 3 and rec.side_b_owned == 1, 'reconciled counts 3 vs 1')
    check(rec.lost_by_name.CAPTURE_POINT_GERMAN_01_000 == true, 'flipped CP marked lost')
    check(rec.lost_by_name.CAPTURE_POINT_ALLIED_01_000 == false, 'unchanged CP not lost')

    -- AI context: nil when inactive; plain-data shape when active
    check(HG.ai_context(nil, nil, nil, 'F2', HGData) == nil, 'inactive AI context is nil')
    check(HG.ai_context({}, nil, nil, 'F2', HGData) == nil, 'empty carried AI context is nil')

    local carried = { CAPTURE_POINT_ALLIED_01_000 = 'F2' }
    local lock = HG.init_lockout(carried, HGData)
    local cap = HG.plan_forward_relocations({
        {
            id = 1,
            side = 'F2',
            unit_type = 'INF',
            regions = { Capturable_Region_Allied_01 = true },
            order_seq = 1,
        },
    }, carried, HGData)
    local ctx = HG.ai_context(carried, lock, cap.by_flag, 'F2', HGData)
    check(ctx ~= nil and ctx.active == true, 'AI context active')
    check(ctx.locked_cps.CAPTURE_POINT_ALLIED_01_000 == true, 'AI locked_cps populated')
    check(ctx.forward_cap_left == 3, 'AI has 3 forward slots left (1/4 used)')
    check(ctx.unlock_in_s == 180, 'AI unlock_in_s == 180')

    -- Canonical 6 proving log lines agreed with Claude
    check(
        HG.log_record(19, 2, 'CAPTURE_POINT_GERMAN_01_000', 'F1', false)
            == 'HG record 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 hq_fell=false',
        'log_record format'
    )
    check(HG.log_store(19, 2, 1, 'DF_7_2') == 'HG store 19:2 count=1 ticket=DF_7_2', 'log_store format')
    check(
        HG.log_restore(19, 2, 'CAPTURE_POINT_GERMAN_01_000', 'F1', true)
            == 'HG restore 19:2 cp=CAPTURE_POINT_GERMAN_01_000 owner=F1 score_zeroed=true',
        'log_restore format'
    )
    check(
        HG.log_cap_relocate(105, 'INF', 'cap', 4, 4) == 'HG cap relocate unit=105 type=INF reason=cap count=4/4',
        'log_cap_relocate format'
    )
    check(
        HG.log_cap_relocate(105, 'INF', 'cap', 4, 4, 'requested')
            == 'HG cap relocate unit=105 type=INF reason=cap count=4/4 order=requested',
        'log_cap_relocate requested format'
    )
    check(
        HG.log_cap_relocate(105, 'INF', 'cap', 4, 4, 'no_target')
            == 'HG cap relocate unit=105 type=INF reason=cap count=4/4 order=no_target',
        'log_cap_relocate no_target format'
    )
    check(
        HG.log_cap_relocate(105, 'INF', 'cap', 4, 4, 'rejected')
            == 'HG cap relocate unit=105 type=INF reason=cap count=4/4 order=rejected',
        'log_cap_relocate rejected format'
    )
    check(
        HG.log_cap_relocate(105, 'INF', 'cap', 4, 4, 'errored')
            == 'HG cap relocate unit=105 type=INF reason=cap count=4/4 order=errored',
        'log_cap_relocate errored format'
    )
    check(
        not pcall(HG.log_cap_relocate, 105, 'INF', 'cap', 4, 4, 'delivered'),
        'invalid relocate status rejected'
    )
    check(
        HG.log_spawn_lock('CAPTURE_POINT_GERMAN_01_000', 1, 180)
            == 'HG spawn lock cp=CAPTURE_POINT_GERMAN_01_000 magnets=1 dur=180',
        'log_spawn_lock format'
    )
    check(
        HG.log_spawn_unlock('CAPTURE_POINT_GERMAN_01_000', 'timer', 180)
            == 'HG spawn unlock cp=CAPTURE_POINT_GERMAN_01_000 reason=timer elapsed=180',
        'log_spawn_unlock format'
    )
end

local function test_core_hg_clear_and_malformed_preservation()
    local rt = make_runtime()
    local root = Store.start(rt, 0)
    local function rec(region, depth)
        Core.dispatch(rt, root, {
            kind = 'hg_record',
            round = 0,
            snapshot = {
                region = region,
                depth = depth,
                instance = VERDUN_D1,
                previous = 0,
                hq_owners = default_hqs(),
                cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
            },
        })
    end
    rec(19, 2)
    rec(20, 2)
    local fields = root.slots.held_ground.data.fields
    check(fields['19:2'] ~= nil and fields['20:2'] ~= nil, 'both 19:2 and 20:2 recorded')
    -- Moving region 19 to depth 3 permanently invalidates stale 19:2 while preserving region 20
    rec(19, 3)
    fields = root.slots.held_ground.data.fields
    check(
        fields['19:2'] == nil and fields['19:3'] ~= nil and fields['20:2'] ~= nil,
        'depth shift to 19:3 cleared stale 19:2 and preserved 20:2'
    )

    -- Malformed snapshots must preserve existing records unchanged
    Core.dispatch(rt, root, {
        kind = 'hg_record',
        round = 0,
        snapshot = {
            region = 19,
            depth = 3,
            instance = VERDUN_D1,
            previous = -1,
            hq_owners = default_hqs(),
            cp_owners = {},
        },
    })
    check(root.slots.held_ground.data.fields['19:3'] ~= nil, 'invalid previous preserved 19:3')
    local kept, ev_bad = HG.apply_snapshot(root.slots.held_ground.data, {
        region = 19,
        depth = 3,
        instance = 'bad!',
        previous = 0,
        hq_owners = default_hqs(),
        cp_owners = {},
    }, HGData, Util)
    check(ev_bad.reason == 'invalid_snapshot' and kept.fields['19:3'] ~= nil, 'apply_snapshot preserved 19:3')
    local kept2, ev_missing = HG.apply_snapshot(root.slots.held_ground.data, {
        region = 19,
        depth = 3,
        instance = VERDUN_D1,
        previous = 1,
    }, HGData, Util)
    check(
        ev_missing.reason == 'invalid_snapshot' and kept2.fields['19:3'] ~= nil,
        'missing hq_owners/cp_owners preserved 19:3'
    )

    -- hg_clear with invalid non-nil depth must NOT wipe the whole region
    for _, bad_depth in ipairs({ 0, 99, 1.5 }) do
        Core.dispatch(rt, root, { kind = 'hg_clear', round = 0, region = '19', depth = bad_depth })
        check(
            root.slots.held_ground.data.fields['19:3'] ~= nil
                and root.slots.held_ground.data.fields['20:2'] ~= nil,
            'invalid depth no-op'
        )
    end
    -- Valid depth clears only that depth; nil depth clears remaining region entries
    Core.dispatch(rt, root, { kind = 'hg_clear', round = 0, region = '19', depth = 3 })
    check(
        root.slots.held_ground.data.fields['19:3'] == nil and root.slots.held_ground.data.fields['20:2'] ~= nil,
        'valid depth cleared 19:3 only'
    )
    Core.dispatch(rt, root, { kind = 'hg_clear', round = 0, region = '20' })
    check(root.slots.held_ground.data.fields['20:2'] == nil, 'nil depth cleared remaining 20:*')
end

local function test_max_fields_eviction_and_config_guards()
    local small_cfg = Util.copy(HGData)
    small_cfg.max_fields = 2
    local rt = make_runtime()
    rt.modules = { { rule = HG, data = small_cfg } }
    local root = Store.start(rt, 0)
    for _, entry in ipairs({ { 19, 1 }, { 19, 2 }, { 32, 1 } }) do
        Core.dispatch(rt, root, {
            kind = 'hg_record',
            round = 0,
            snapshot = {
                region = entry[1],
                depth = entry[2],
                instance = VERDUN_D1,
                previous = 0,
                hq_owners = default_hqs(),
                cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
            },
        })
    end
    local slot = root.slots.held_ground
    check(not slot.disabled, 'max_fields eviction prevents Core slot disable')
    check(slot.data.fields['19:1'] == nil, 'oldest serial 19:1 evicted')
    check(slot.data.fields['19:2'] ~= nil and slot.data.fields['32:1'] ~= nil, 'newest two fields retained')

    for _, field_key in ipairs({ 'code_to_cp', 'tank_needles', 'tank_exclude_needles', 'kv_prefix' }) do
        local broken = Util.copy(HGData)
        broken[field_key] = nil
        check(not HG.valid({}, broken, 0, Util), 'reject missing ' .. field_key)
    end

    local bad_body = 'HG1:DF_7_2:19:2:' .. VERDUN_D1 .. ':0:0:,G1=F1,'
    local bad_pkt = bad_body .. ':' .. tostring(HG.checksum(bad_body))
    local dec, err = HG.decode_packet(bad_pkt, 'DF_7_2', HGData)
    check(dec == nil and err == 'bad_flags', 'empty comma segments rejected')
end

local function test_antitank_enemy_home_and_infinite_dt()
    for _, at_type in ipairs({
        'COMPANY_GERMAN_ANTITANK',
        'COMPANY_BRITISH_ANTI_TANK_RIFLE',
        'INFANTRY_ANTI-TANK',
        'COMPANY_FRENCH_AT_GUN',
    }) do
        check(not HG.is_tank_type(at_type, HGData), 'anti-tank not classified as tank: ' .. at_type)
    end

    local carried = { CAPTURE_POINT_GERMAN_01_000 = 'F1' }
    local g1 = { Capturable_Region_German_01 = true }
    local enemy_home_overlap = { Capturable_Region_German_01 = true, Capturable_Region_German_Home = true }
    local own_home_overlap = { Capturable_Region_German_01 = true, Capturable_Region_Allied_Home = true }
    local plan = HG.plan_forward_relocations({
        { id = 501, side = 'F1', unit_type = 'COMPANY_BRITISH_ANTI_TANK_RIFLE', regions = g1, order_seq = 1 },
        {
            id = 502,
            side = 'F1',
            unit_type = 'COMPANY_BRITISH_TANK_MARK_IV',
            regions = enemy_home_overlap,
            order_seq = 2,
        },
        {
            id = 503,
            side = 'F1',
            unit_type = 'COMPANY_BRITISH_TANK_MARK_IV',
            regions = own_home_overlap,
            order_seq = 3,
        },
    }, carried, HGData)
    check(plan.by_flag.CAPTURE_POINT_GERMAN_01_000.kept == 1, 'anti-tank infantry counted as infantry (1/4)')
    check(
        #plan.relocate == 1 and plan.relocate[1].id == 502 and plan.relocate[1].reason == 'tank',
        'enemy-home overlap NOT exempt'
    )

    local lock = HG.init_lockout(carried, HGData)
    local ev_inf, all_inf = HG.step_lockout(lock, math.huge, nil, HGData)
    check(
        #ev_inf == 0 and not all_inf and lock.remaining_s == 180 and lock.elapsed_s == 0,
        'math.huge dt ignored'
    )
end

local function test_area_radius_enemy_relocation_and_work_edit_rules()
    local carried = {
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
    }
    local cp_pos = {
        CAPTURE_POINT_GERMAN_01_000 = { x = 2000, y = 4000 },
        CAPTURE_POINT_ALLIED_01_000 = { x = -2000, y = -4000 },
    }
    -- Boundary checks on shared R = 2200u radius (outside painted region) + *_Home exemption
    local cp_in, owner_in = HG.in_held_area(4200, 4000, {}, cp_pos, carried, HGData)
    check(cp_in == 'CAPTURE_POINT_GERMAN_01_000' and owner_in == 'F1', 'exact 2200u boundary inside')
    local cp_out = HG.in_held_area(4201, 4000, {}, cp_pos, carried, HGData)
    check(cp_out == nil, '2201u outside radius')
    local cp_home =
        HG.in_held_area(2000, 4000, { Capturable_Region_German_Home = true }, cp_pos, carried, HGData)
    check(cp_home == nil, '*_Home strictly exempt from held area')

    -- can_edit_work read-only query
    local ok_in, bad_cp = HG.can_edit_work(2500, 4000, {}, cp_pos, carried, HGData)
    check(ok_in == false and bad_cp == 'CAPTURE_POINT_GERMAN_01_000', 'work inside 2200u blocked')
    local ok_out = HG.can_edit_work(0, 0, {}, cp_pos, carried, HGData)
    check(ok_out == true, 'work outside 2200u allowed')

    -- Allowlist-only work removal: only known field works are removable; unknown/legacy types stay protected
    check(HG.is_protected_work_type('V2_HeldGround_NoBuild_Zone', HGData), 'legacy nobuild marker protected')
    check(HG.is_protected_work_type('V2_HeldGround_SpawnNotice', HGData), 'legacy notice marker protected')
    check(HG.is_protected_work_type('CAPTURE_POINT_GERMAN_01_000', HGData), 'CP protected')
    check(HG.is_protected_work_type('PLAYER_COMMAND_TRENCH', HGData), 'HQ protected')
    check(HG.is_protected_work_type('Trench_HQ_Triangle', HGData), 'HQ triangle protected')
    check(HG.is_protected_work_type('HOUSE_FARM_01', HGData), 'non-trench building protected')
    check(HG.is_protected_work_type('Turret_Fort_Machine_Gun_Allies', HGData), 'fort turret protected')
    check(not HG.is_removable_work_type('UNKNOWN_BUILDING', HGData), 'unknown building not removable')
    check(HG.is_removable_work_type('FIRING_TRENCH_BASIC', HGData), 'new trench removable')
    check(HG.is_removable_work_type('COMMUNICATION_TRENCH_TRIANGLE_TEST', HGData), 'comm trench removable')
    check(HG.is_removable_work_type('Trench_Spur_MG_German', HGData), 'MG spur removable')
    check(HG.is_removable_work_type('GRID_PLACE_BARBWIRE_00', HGData), 'new wire removable')
    check(HG.is_removable_work_type('Undermine_MOAB_00', HGData), 'undermine removable')

    -- Rule (1): non-owner infantry & tank inside 2200u (even outside painted region) relocated symmetrically
    local plan = HG.plan_forward_relocations({
        {
            id = 701,
            side = 'F2',
            unit_type = 'GERMAN_INFANTRY',
            x = 3500,
            y = 4000,
            regions = {},
            order_seq = 1,
        },
        {
            id = 702,
            side = 'F2',
            unit_type = 'COMPANY_GERMAN_A7V',
            x = 2100,
            y = 4000,
            regions = {},
            order_seq = 2,
        },
        {
            id = 703,
            side = 'F1',
            unit_type = 'FRENCH_INFANTRY',
            x = -3500,
            y = -4000,
            regions = {},
            order_seq = 3,
        },
        {
            id = 704,
            side = 'F2',
            unit_type = 'GERMAN_INFANTRY',
            x = 2100,
            y = 4000,
            regions = { Capturable_Region_German_Home = true },
            order_seq = 4,
        },
    }, carried, HGData, cp_pos)
    check(#plan.relocate == 3, 'all 3 non-owner units relocated; own-home unit exempt')
    check(plan.relocate[1].id == 703 and plan.relocate[1].reason == 'enemy_area', 'F1 in F2 held A1')
    check(
        plan.relocate[2].id == 701
            and plan.relocate[2].reason == 'enemy_area'
            and plan.relocate[2].is_tank == false,
        'F2 inf in F1 held G1'
    )
    check(
        plan.relocate[3].id == 702
            and plan.relocate[3].reason == 'enemy_area'
            and plan.relocate[3].is_tank == true,
        'F2 tank in F1 held G1'
    )

    -- AI context zones include exact cp, owner, x, y, radius=2200
    local lock = HG.init_lockout(carried, HGData)
    local ctx = assert(HG.ai_context(carried, lock, plan.by_flag, 'F2', HGData, cp_pos))
    check(#ctx.zones == 2 and ctx.zones[1].cp == 'CAPTURE_POINT_ALLIED_01_000' and ctx.zones[1].radius == 2200)
    check(ctx.zones[2].cp == 'CAPTURE_POINT_GERMAN_01_000' and ctx.zones[2].owner == 'F1')

    -- New log formatters
    check(
        HG.log_nobuild_remove(99, 'FIRING_TRENCH_BASIC', 'CAPTURE_POINT_GERMAN_01_000')
            == 'HG nobuild remove id=99 type=FIRING_TRENCH_BASIC cp=CAPTURE_POINT_GERMAN_01_000'
    )
    -- Safe Pre-Battle HUD notice formatting (plain English, <= 38 chars)
    check(HG.notice_text({}, HGData) == nil, 'empty carried -> nil notice')
    local t1 = assert(HG.notice_text({ CAPTURE_POINT_GERMAN_01_000 = 'F1' }, HGData))
    check(t1 == 'Held: no works, 4 infantry, no tanks' and #t1 <= 38, '1-flag notice')
    local t2 = assert(HG.notice_text(carried, HGData))
    check(t2 == 'Held: no works, 4 infantry, no tanks' and #t2 <= 38, '2-flag notice')
    check(HG.log_notice(t1) == 'HG notice shown text=Held: no works, 4 infantry, no tanks')
    check(HG.log_notice(t2) == 'HG notice shown text=Held: no works, 4 infantry, no tanks')
    check(
        HG.log_capture(19, 2, 'CAPTURE_POINT_ALLIED_01_000', 'F2', 41.2, 3.8, false)
            == 'HG capture 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F2 t=41 rem=4 frozen=false'
    )
    check(
        HG.log_capture(19, 2, 'CAPTURE_POINT_ALLIED_01_000', 'F1', 45, nil, true)
            == 'HG capture 19:2 cp=CAPTURE_POINT_ALLIED_01_000 owner=F1 t=45 rem=na frozen=true'
    )
    check(
        HG.log_freeze(19, 2, 'timer_complete', 2, 45, 0)
            == 'HG freeze 19:2 reason=timer_complete count=2 t=45 rem=0'
    )
    check(
        HG.log_freeze_skip(19, 2, 'early', 'PRE_BATTLE') == 'HG freeze skip 19:2 reason=early phase=PRE_BATTLE'
    )
    check(HG.log_close(19, 2, true, false, 2) == 'HG close 19:2 frozen=true fallback=false count=2')
    check(HG.log_close(19, 2, false, true, 1) == 'HG close 19:2 frozen=false fallback=true count=1')
end

local function test_chateau_thierry_seam_and_ai_blocked_regions()
    local carried = {
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
    }
    local cp_pos = {
        CAPTURE_POINT_GERMAN_01_000 = { x = 2000, y = 4000 },
        CAPTURE_POINT_ALLIED_01_000 = { x = -2000, y = -4000 },
    }
    local lock = HG.init_lockout(carried, HGData)
    local ctx = assert(HG.ai_context(carried, lock, {}, 'F2', HGData, cp_pos))
    check(
        ctx.blocked_regions.Capturable_Region_Allied_01 == true
            and ctx.blocked_regions.Capturable_Region_German_01 == true
            and ctx.blocked_regions.Capturable_Region_German_Home == nil,
        'ai_context carries blocked_regions without Home'
    )
    check(HG.region_bit_mask(23) == 8388608 and HG.region_bit_mask(0) == 1, 'region_bit_mask exact')
    check(HG.region_bit_mask(-1) == nil and HG.region_bit_mask(32) == nil, 'region_bit_mask bounds')

    -- Chateau-Thierry d2 (lead 12:28) 4-point seam: G1 at (-1800, -5320) bit 23.
    local ct_pos = { CAPTURE_POINT_GERMAN_01_000 = { x = -1800, y = -5320 } }
    local ct_car = { CAPTURE_POINT_GERMAN_01_000 = 'F1' }
    check(
        not HG.can_edit_work(-4280, -5320, { Capturable_Region_German_01 = true }, ct_pos, ct_car, HGData),
        'Chateau-Thierry G1 sector-only (-4280,-5320) blocked'
    )
    check(
        not HG.can_edit_work(360, -5320, { Capturable_Region_German_02 = true }, ct_pos, ct_car, HGData),
        'Chateau-Thierry G2 circle-only (+360,-5320) blocked'
    )
    check(
        HG.can_edit_work(520, -5320, { Capturable_Region_German_02 = true }, ct_pos, ct_car, HGData),
        'Chateau-Thierry G2 outside both (+520,-5320) legal'
    )
    check(
        not HG.can_edit_work(-1800, -5920, { Capturable_Region_German_Home = true }, ct_pos, ct_car, HGData),
        'Chateau-Thierry German_Home inside 2200u circle (-1800,-5920) work-vetoed'
    )
    check(
        HG.can_edit_work(-1800, -9000, { Capturable_Region_German_Home = true }, ct_pos, ct_car, HGData),
        'Chateau-Thierry German_Home outside 2200u circle legal (Home not sector-vetoed)'
    )
    local hq_plan = HG.plan_forward_relocations({
        {
            id = 501,
            side = 'F2',
            unit_type = 'COMPANY_INFANTRY_GERMAN',
            is_tank = false,
            x = -1800,
            y = -5920,
            regions = { Capturable_Region_German_Home = true },
        },
    }, ct_car, HGData, ct_pos)
    check(#hq_plan.relocate == 0, 'German_Home HQ unit deployment remains exempt from relocation')
end

local function make_valid_setup_live_ctx()
    return {
        campaign = true,
        phase = 'PRE_BATTLE',
        active_battle = true,
        region = 19,
        depth = 2,
        instance = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916',
        side_a = 'F2',
        side_b = 'F1',
        cp_owners = {
            CAPTURE_POINT_ALLIED_01_000 = 'F2',
            CAPTURE_POINT_GERMAN_01_000 = 'F1',
        },
    }
end

local function test_setup_state_pack_and_validation()
    check(HGData.nobuild_state == 'V2_HeldGroundNoBuild', 'single replicated state name')
    check(HGData.setup_state_max_str == 128, '128-byte plain string cap')
    local field = { region = 19, depth = 2, instance = 'v2_verdun_d1_bois_des_caures_1916' }
    local carried = {
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
    }
    local pos = {
        CAPTURE_POINT_ALLIED_01_000 = { x = -6600, y = -8080 },
        CAPTURE_POINT_GERMAN_01_000 = { x = 2000, y = 4000 },
    }
    local packed = assert(
        HG.pack_setup_state(field, carried, pos, { side_a = 'F2', side_b = 'F1' }, HGData),
        'pack_setup_state builds valid plain table'
    )
    check(packed.cps[1].bit == nil and packed.cps[2].bit == nil, 'setup snapshot omits bit field')
    local live = make_valid_setup_live_ctx()
    local entries, err = HG.validate_setup_state(packed, live, HGData)
    check(
        entries ~= nil
            and err == nil
            and #entries == 2
            and entries[1].cp == 'CAPTURE_POINT_ALLIED_01_000'
            and entries[1].bit == nil
            and entries[2].cp == 'CAPTURE_POINT_GERMAN_01_000'
            and entries[2].bit == nil,
        'valid setup snapshot passes strict validation'
    )

    -- Negative checks: phase, active battle, field, instance, sides, actual ownership,
    -- unknown keys, nested tables, non-finite numbers, >128B strings, duplicate CPs
    local function expect_fail(mod_saved, mod_live, expected_why)
        local s = {
            version = packed.version,
            active = packed.active,
            phase = packed.phase,
            region = packed.region,
            depth = packed.depth,
            instance = packed.instance,
            side_a = packed.side_a,
            side_b = packed.side_b,
            cps = {
                { cp = 'CAPTURE_POINT_ALLIED_01_000', owner = 'F2', x = -6600, y = -8080 },
            },
        }
        local l = make_valid_setup_live_ctx()
        if mod_saved then
            mod_saved(s)
        end
        if mod_live then
            mod_live(l)
        end
        local ok_e, why = HG.validate_setup_state(s, l, HGData)
        check(ok_e == nil and why == expected_why, 'expected ' .. expected_why .. ', got ' .. tostring(why))
    end

    expect_fail(nil, function(l)
        l.phase = 'BATTLE'
    end, 'not_pre_battle')
    expect_fail(nil, function(l)
        l.active_battle = false
    end, 'inactive_battle')
    expect_fail(nil, function(l)
        l.region = 20
    end, 'field_mismatch')
    expect_fail(nil, function(l)
        l.depth = 3
    end, 'field_mismatch')
    expect_fail(nil, function(l)
        l.instance = 'V2_VERDUN_D2_BEAUMONT_1916'
    end, 'instance_mismatch')
    expect_fail(nil, function(l)
        l.side_a = 'F1'
    end, 'sides_mismatch')
    expect_fail(nil, function(l)
        l.cp_owners.CAPTURE_POINT_ALLIED_01_000 = 'F1'
    end, 'owner_mismatch')
    expect_fail(function(s)
        s.extra = 1
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.nested = { a = 1 }
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.instance = string.rep('X', 129)
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.region = 0 / 0
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.depth = math.huge
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.depth = nil
    end, function(l)
        l.depth = nil
    end, 'bad_state')
    expect_fail(function(s)
        s.region = nil
    end, function(l)
        l.region = nil
    end, 'bad_state')
    expect_fail(function(s)
        s.side_a = nil
    end, function(l)
        l.side_a = nil
    end, 'bad_state')
    expect_fail(function(s)
        s.fn = function() end
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.cps[1].bit = 20
    end, nil, 'bad_cp_row')
    expect_fail(function(s)
        s.cps[1].extra = 'nope'
    end, nil, 'bad_cp_row')
    expect_fail(function(s)
        s.cps[1].nested = {}
    end, nil, 'bad_cp_row')
    expect_fail(function(s)
        s.cps[1].x = 0 / 0
    end, nil, 'bad_cp_row')
    expect_fail(function(s)
        s.cps[1].y = -math.huge
    end, nil, 'bad_cp_row')
    expect_fail(function(s)
        s.cps[2] = { cp = 'CAPTURE_POINT_ALLIED_01_000', owner = 'F2', x = -6600, y = -8080 }
    end, nil, 'invalid_cp')
    check(HG.log_nobuild_state(2) == 'HG nobuild state count=2', 'log_nobuild_state')
    check(HG.log_reload_restore(19, 2, 2, 2) == 'HG reload restore 19:2 count=2 states=2', 'log_reload_restore')
    check(HG.log_reload_skip('not_pre_battle') == 'HG reload skip reason=not_pre_battle', 'log_reload_skip')

    -- New saves persist optional ticket, previous, and holder while legacy v1 saves stay valid.
    local field_full = {
        region = 19,
        depth = 2,
        instance = 'v2_verdun_d1_bois_des_caures_1916',
        previous = 4,
        defender = 'Faction1_Strategic',
    }
    local packed_full = assert(
        HG.pack_setup_state(field_full, carried, pos, { side_a = 'F2', side_b = 'F1' }, HGData, 'DF_9_2'),
        'pack_setup_state stores optional battle metadata'
    )
    check(
        packed_full.ticket == 'DF_9_2' and packed_full.previous == 4 and packed_full.holder == 'F1',
        'packed setup state carries ticket, previous, and holder'
    )
    local entries_full, err_full = HG.validate_setup_state(packed_full, live, HGData)
    check(entries_full ~= nil and err_full == nil and #entries_full == 2, 'full setup snapshot validates')
    expect_fail(function(s)
        s.ticket = 'bad:ticket'
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.previous = -1
    end, nil, 'bad_state')
    expect_fail(function(s)
        s.holder = 'F3'
    end, nil, 'bad_state')
end

local function test_battle_snapshot_and_reload_packet()
    local field_full = {
        region = 19,
        depth = 2,
        instance = 'v2_verdun_d1_bois_des_caures_1916',
        previous = 4,
        defender = 'Faction1_Strategic',
    }
    local carried = {
        CAPTURE_POINT_ALLIED_01_000 = 'F2',
        CAPTURE_POINT_GERMAN_01_000 = 'F1',
    }
    local pos = {
        CAPTURE_POINT_ALLIED_01_000 = { x = -6600, y = -8080 },
        CAPTURE_POINT_GERMAN_01_000 = { x = 2000, y = 4000 },
    }
    local b_snap = assert(
        HG.pack_setup_state(
            field_full,
            carried,
            pos,
            { side_a = 'F2', side_b = 'F1' },
            HGData,
            'DF_9_2',
            { phase = 'BATTLE', elapsed = 45 }
        ),
        'pack_setup_state builds BATTLE snapshot'
    )
    check(b_snap.phase == 'BATTLE' and b_snap.elapsed == 45 and #b_snap.cps == 2, 'BATTLE snapshot fields')
    local b_live = make_valid_setup_live_ctx()
    b_live.phase = 'BATTLE'
    local b_entries, b_err = HG.validate_setup_state(b_snap, b_live, HGData)
    check(b_entries ~= nil and b_err == nil and #b_entries == 2, 'BATTLE snapshot validates in BATTLE phase')
    b_live.phase = 'PRE_BATTLE'
    local bad_b, bad_b_why = HG.validate_setup_state(b_snap, b_live, HGData)
    check(bad_b == nil and bad_b_why == 'not_battle', 'BATTLE snapshot rejected in PRE_BATTLE')
    local r_pkt = HG.encode_packet('DF_9_2', {
        region = 19,
        depth = 2,
        instance = 'V2_VERDUN_D1_BOIS_DES_CAURES_1916',
        previous = 4,
        holder = 'F1',
        hq_fell = false,
        flags = { CAPTURE_POINT_ALLIED_01_000 = 'F2' },
        reloaded = true,
    }, HGData)
    local r_dec = assert(HG.decode_packet(r_pkt, 'DF_9_2', HGData), 'decode reload-tagged packet')
    check(r_dec.reloaded == true and r_dec.holder == 'F1' and r_dec.count == 1, 'reload flag decoded')
end

test_defaults_and_config_validation()
test_evaluate_end_symmetric_and_hq_rules()
test_evaluate_end_hq_and_sweep_rules()
test_core_store_roundtrip_and_clear()
test_core_hg_clear_and_malformed_preservation()
test_max_fields_eviction_and_config_guards()
test_wire_packets_and_identity_matching()
test_identity_matching()
test_stars_shift_and_reconcile_regions()
test_signed_32bit_region_bitmask()
test_forward_cap_per_flag_and_symmetry()
test_antitank_enemy_home_and_infinite_dt()
test_spawn_lockout_timer_and_recapture()
test_reconcile_ai_context_and_log_lines()
test_area_radius_enemy_relocation_and_work_edit_rules()
test_chateau_thierry_seam_and_ai_blocked_regions()
test_setup_state_pack_and_validation()
test_battle_snapshot_and_reload_packet()
print('test_held_ground: PASS')
