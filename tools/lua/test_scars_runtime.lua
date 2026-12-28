-- Offline end-to-end runtime tests for V2_Scars + V2_Front_Standing integration.
-- Covers separate ticket-signed df.sc.* KV alongside a full 16,384-byte df.g.* works packet,
-- old nil saves, battle shelling recording, battle_count-agnostic returns, empty-record clearing,
-- same-frame shifts, monthly ageing, year transitions, fault isolation, and fail-open Scars_* hooks.
local scars = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scars.lua'))
local scarsData = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scarsData.lua'))
local scars_rt = assert(dofile('mod/Data/luaversions/current/lua/V2/V2_Scars.lua'))
local standing = assert(dofile('mod/Data/luaversions/current/lua/V2/V2_Front_Standing.lua'))
local util = assert(dofile('mod/Data/luaversions/current/lua/V2/Util.lua'))
local carry = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/carry.lua'))

local function check(ok, msg)
    if not ok then
        error(msg or 'test_scars_runtime assertion failed', 2)
    end
end

local function make_kv_mailbox(max_entries, max_bytes)
    local store = {}
    local count = 0
    local api = {}
    function api.KV_Get(k)
        return store[k], nil
    end
    function api.KV_Set(k, v)
        if type(k) ~= 'string' or #k == 0 or type(v) ~= 'string' or #v > (max_bytes or 16384) then
            return nil, 'ERR_ARG_VALUE'
        end
        if store[k] == nil and count >= (max_entries or 320) then
            return nil, 'ERR_KV_FULL'
        end
        if store[k] == nil then
            count = count + 1
        end
        store[k] = v
        return true, nil
    end
    function api.KV_Del(k)
        if store[k] == nil then
            return false, nil
        end
        store[k] = nil
        count = count - 1
        return true, nil
    end
    function api.clear()
        return true
    end
    function api.rule()
        return true
    end
    local function used()
        return count
    end
    return { store = store, api = api, used = used }
end

local function make_standing_env(opts)
    opts = opts or {}
    local logs = {}
    local ticket_seq = 0
    local next_return = nil
    local works_payload = opts.works_payload
    local env = {
        scars = scars,
        scarsData = scarsData,
        scars_rt = opts.scars_rt ~= nil and opts.scars_rt or scars_rt,
        carry = {
            checksum = carry.checksum,
            encode = function()
                return works_payload or 'C2:DF_1_1:V2_TEST:32:1:17:0:2:0:0\n1|H|F1|001|1|0|0|0|2000|2000#'
            end,
        },
        depthData = {
            routes = {
                [32] = {
                    attacker = 'ALLIED',
                    defender = 'GERMAN',
                    sites = { [1] = 's1', [2] = 's2' },
                },
                [19] = {
                    attacker = 'GERMAN',
                    defender = 'ALLIED',
                    sites = { [1] = 's1', [2] = 's2' },
                },
            },
            sites = {
                s1 = { instance = 'V2_TEST_D1' },
                s2 = { instance = 'V2_TEST_D2' },
            },
        },
        rt = { config = { enabled = true }, util = util },
        log = function(msg)
            logs[#logs + 1] = msg
        end,
        ground = {
            open = function(_, saved_book)
                local b = saved_book or { visits = {} }
                local s = {}
                function s.record(field)
                    b.visits[field.region .. ':' .. field.depth] = { field = field, serial = 1, report = {} }
                end
                function s.visit(r, d)
                    return b.visits[r .. ':' .. d]
                end
                function s.latest()
                    return nil
                end
                function s.save()
                    return b
                end
                return s
            end,
        },
        settlement = {
            collect = function(_, _, prior, loading)
                ticket_seq = ticket_seq + 1
                local t = 'DF_1_' .. tostring(ticket_seq)
                if next_return then
                    local r = next_return
                    next_return = nil
                    return t, r.field, r.pair, r.phase or 'return'
                end
                return t, nil, nil, (loading and prior) and 'load' or 'fresh'
            end,
        },
        held_ground_rt = opts.hg_rt,
    }
    return env,
        logs,
        function(field, phase)
            next_return = { field = field, pair = {}, phase = phase }
        end
end

local function make_hook_recorder(throw_on)
    local calls = {
        begin = {},
        patches = {},
        craters = {},
        woods = {},
        ended = {},
    }
    local hooks = {}
    function hooks.Scars_Begin(battle_id, session_id, region, depth, meta)
        if throw_on == 'begin' then
            error('simulated begin error')
        end
        calls.begin[#calls.begin + 1] = {
            battle_id = battle_id,
            session_id = session_id,
            region = region,
            depth = depth,
            meta = meta,
        }
        return true
    end
    function hooks.Scars_Apply_Patch(battle_id, x, y, size, intensity, kind)
        if throw_on == 'patch' then
            error('simulated patch error')
        end
        calls.patches[#calls.patches + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            size = size,
            intensity = intensity,
            kind = kind,
        }
        return true
    end
    function hooks.Scars_Apply_Crater(battle_id, x, y, size, intensity)
        calls.craters[#calls.craters + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            size = size,
            intensity = intensity,
        }
        return true
    end
    function hooks.Scars_Apply_Wood(battle_id, x, y, stage)
        calls.woods[#calls.woods + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            stage = stage,
        }
        return true
    end
    function hooks.Scars_End(battle_id, region, depth, cell_count)
        calls.ended[#calls.ended + 1] = {
            battle_id = battle_id,
            region = region,
            depth = depth,
            cell_count = cell_count,
        }
        return true
    end
    return hooks, calls
end

local function test_coexistence_with_full_16384b_works_and_hg()
    -- Build an exact 16,384-byte df.g.32.1 works packet to prove df.sc.* coexists cleanly.
    local header = 'C2:DF_1_1:V2_TEST:32:1:17:0:2:0:0\n'
    local full_works = header .. string.rep('W', 16384 - #header)
    check(#full_works == 16384, 'full works packet is exactly 16,384 bytes')

    local hg_stub = {
        standing_resume = function()
            return { fields = { ['32:1'] = { count = 1 } } }
        end,
        standing_publish = function(_, link, ticket)
            link.KV_Set('df.hg.32.1', ticket .. '\nHG1:32:1:A1=F2')
        end,
    }
    local env, _, set_return = make_standing_env({ works_payload = full_works, hg_rt = hg_stub })
    local box = make_kv_mailbox(320, 16384)

    -- Fresh campaign boot (old nil save compatible).
    local state, phase = standing.resume(env, box.api, nil, false)
    check(phase == 'fresh' and type(state.scars) == 'table', 'fresh start initializes scars book')
    standing.arm(env, box.api, state)
    check(
        box.store['df.sc.b1'] == nil and box.store['df.sc.end'] == nil,
        'clean start publishes no scar buckets'
    )

    -- Battle 1 on 32:1: fresh field, live shelling including woods, close writes df.sc.end.
    local drv1 = assert(scars_rt.open(env, {
        link = box.api,
        ticket = state.ticket,
        session_id = 'camp-1',
        battle_id = 'b-32-1-first',
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 5, battle_count = 0 },
        wood_at = function(x)
            return x > 1000
        end,
    }))
    check(
        drv1.stats().load_mode == 'fresh' and drv1.stats().hook_active == false,
        'fail-open when hooks absent'
    )
    check(not drv1.on_impact(0, 0, 8), 'rejects impacts before on_begin')
    check(drv1.on_begin(), 'transitions to BATTLE')
    check(not drv1.on_impact(0 / 0, 0, 8), 'rejects NaN coords')
    check(not drv1.on_impact(0, 0, 0), 'rejects non-positive weight')
    for i = 1, 6 do
        check(drv1.on_impact(200 + i * 20, 200, 6, false), 'records open-ground shelling')
        check(drv1.on_impact(1800, 200, 6, nil), 'records wood shelling via wood_at callback')
    end
    check(drv1.on_close() == true, 'battle 1 close writes ticket-signed df.sc.end')
    check(drv1.on_close() == true, 'duplicate on_close is idempotent')
    check(type(box.store['df.sc.end']) == 'string', 'df.sc.end populated')

    -- Strategic return consumes df.sc.end, stores 32:1, and publishes df.sc.32.1 with 16,384 B works & HG.
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 0 }, 'return')
    local state2, phase2 = standing.resume(env, box.api, state, true)
    check(
        phase2 == 'return' and box.store['df.sc.end'] == nil,
        'strategic return consumes and deletes df.sc.end'
    )
    standing.arm(env, box.api, state2)
    check(#box.store['df.g.32.1'] == 16384, 'full 16,384-byte df.g.32.1 intact')
    check(type(box.store['df.hg.32.1']) == 'string', 'df.hg.32.1 intact')
    check(type(box.store['df.sc.b1']) == 'string', 'packed df.sc.b1 published alongside full works & HG')

    -- Battle 2 (battle_count = 0) and Battle 3 (battle_count = 99) never refuse returns over battle_count.
    local hooks, calls = make_hook_recorder(nil)
    for k, fn in pairs(hooks) do
        box.api[k] = fn
    end
    for _, bc in ipairs({ 0, 99 }) do
        local bid = 'b-32-1-ret-' .. tostring(bc)
        local drv_ret = assert(scars_rt.open(env, {
            link = box.api,
            ticket = state2.ticket,
            session_id = 'camp-1',
            battle_id = bid,
            field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6, battle_count = bc },
            campaign_seed = 42,
        }))
        local st = drv_ret.stats()
        check(st.load_mode == 'matched' and st.hook_active == true, 'restores scars regardless of battle_count')
        check(st.patches_sent > 0 and st.woods_sent > 0, 'delivers Picture 1 ground patches & wood stages')
        local pl = drv_ret.plan()
        check(
            pl.remains == nil and pl.graves == nil and pl.wrecks == nil,
            'zero unapproved fallen/wrecks/crosses in tactical plan'
        )
        check(drv_ret.on_close() == true, 'closes cleanly')
    end
    check(
        #calls.begin == 2 and calls.begin[1].battle_id ~= calls.begin[2].battle_id,
        'fresh battle_id per battle'
    )
    check(#calls.ended == 2 and calls.begin[1].region == 32 and calls.begin[1].depth == 1, 'exact hook coords')

    -- Empty closing record zeros stale 32:1 scars and clears df.sc.32.1 on next publish.
    local empty_grid = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916 }))
    local empty_pkt = assert(scars.encode_grid(empty_grid, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state2.ticket, empty_pkt, scarsData)))
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 1 }, 'return')
    local state3 = standing.resume(env, box.api, state2, true)
    standing.arm(env, box.api, state3)
    check(box.store['df.sc.b1'] == nil, 'empty closing record clears df.sc.b1 on next publish')
end

local function test_fault_isolation_and_refusals()
    local env, logs, set_return = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)

    -- Seed a valid 19:2 scar record first.
    local state = standing.resume(env, box.api, nil, false)
    local g19 = assert(scars.new_grid(19, 2, 'standard', scarsData, { era = 1916 }))
    g19 = scars.record_battle(g19, { { x = 0, y = 0, weight = 12 } }, {}, scarsData, { month = 5 })
    local pkt19 = assert(scars.encode_grid(g19, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state.ticket, pkt19, scarsData)))
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 0 }, 'return')
    state = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, state)
    check(type(box.store['df.sc.b1']) == 'string', '19:2 published into df.sc.b1')

    -- Wrong ticket, corrupt checksum, and mismatched (region, depth) closing records are ignored cleanly.
    local wrong_ticket = assert(scars_rt.encode_kv('OTHER_TICKET', pkt19, scarsData))
    box.api.KV_Set('df.sc.end', wrong_ticket)
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 1 }, 'return')
    state = standing.resume(env, box.api, state, true)
    check(box.store['df.sc.end'] == nil, 'wrong-ticket df.sc.end deleted')

    box.api.KV_Set('df.sc.end', state.ticket .. '\nSCAR1:19:2:standard:tampered:00000000')
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 2 }, 'return')
    state = standing.resume(env, box.api, state, true)

    local g32 = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916 }))
    local pkt32 = assert(scars.encode_grid(g32, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state.ticket, pkt32, scarsData)))
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 3 }, 'return')
    state = standing.resume(env, box.api, state, true)

    local reopened = scars.open_book(state.scars, scarsData)
    local kept19 = assert(scars.resolve_field(reopened, 19, 2))
    check(
        next(kept19.cells) ~= nil,
        'valid 19:2 survives wrong-ticket, corrupt, and mismatched closing packets'
    )

    -- Corrupt df.sc.b1 on tactical open falls back cleanly to a fresh empty grid (never throws or switches off).
    box.api.KV_Set('df.sc.b1', state.ticket .. '\nSCAR1:19:2:standard:corrupt:00000000')
    local drv_fb = assert(scars_rt.open(env, {
        link = box.api,
        ticket = state.ticket,
        field = { region = 19, depth = 2, frame = 'standard', era = 1916, month = 6 },
    }))
    check(drv_fb.stats().load_mode == 'fresh', 'corrupt KV falls back cleanly to fresh grid')

    -- Throwing V2Engine.Scars_* hooks fail open without blocking live shelling recording or df.sc.end close.
    local bad_hooks = make_hook_recorder('begin')
    for k, fn in pairs(bad_hooks) do
        box.api[k] = fn
    end
    local drv_err = assert(scars_rt.open(env, {
        link = box.api,
        ticket = state.ticket,
        field = { region = 19, depth = 2, frame = 'standard', era = 1916, month = 6 },
    }))
    check(drv_err.stats().hook_active == false, 'throwing Scars_Begin fails open')
    check(
        drv_err.on_begin() and drv_err.on_impact(0, 0, 10, false) and drv_err.on_close(),
        'still records & closes'
    )

    -- Throwing scars_rt inside V2_Front_Standing.resume and arm never breaks Deep Front book/standing.
    local broken_rt = {
        standing_resume = function()
            error('simulated scars resume crash')
        end,
        standing_publish = function()
            error('simulated scars publish crash')
        end,
    }
    local env_bad, bad_logs = make_standing_env({ scars_rt = broken_rt })
    local kept_state = standing.resume(env_bad, box.api, state, true)
    check(
        kept_state.version == 3 and kept_state.scars == state.scars,
        'V2_Front_Standing preserves book & scars'
    )
    standing.arm(env_bad, box.api, kept_state)
    check(#bad_logs >= 2 and #logs >= 3, 'fault-isolated warnings logged cleanly')
end

local function test_shift_age_and_year_transitions()
    local env = make_standing_env({})
    local g1 = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916 }))
    g1 = scars.record_battle(
        g1,
        { { x = 0, y = 11200, weight = 12, in_wood = true } },
        {},
        scarsData,
        { month = 1 }
    )
    local book = scars.open_book(nil, scarsData)
    assert(scars.apply_closing_record(book, 32, 1, g1, 'init-32-1', scarsData))
    local saved = scars.save_book(book, scarsData)

    -- Verified same-frame +22,400 u advance shifts overlap from 32:1 to 32:2.
    local shifted_saved, ok_sh, err_sh = scars_rt.standing_shift(env, saved, 32, 1, 32, 2, 'standard', 22400)
    check(ok_sh and err_sh == nil, 'same-frame +22,400 shift succeeds')
    local b_sh = scars.open_book(shifted_saved, scarsData)
    local g2 = assert(scars.resolve_field(b_sh, 32, 2))
    check(next(g2.cells) ~= nil and g2.front_passed == true, 'overlap cells carried onto 32:2')

    -- Cross-frame or cross-region shift refused cleanly without mutating book.
    local _, ok_bad_f, why_f = scars_rt.standing_shift(env, shifted_saved, 32, 1, 32, 2, 'wide', 22400)
    local _, ok_bad_r, why_r = scars_rt.standing_shift(env, shifted_saved, 32, 1, 19, 2, 'standard', 22400)
    check(not ok_bad_f and why_f == 'geo_mismatch_frame', 'refuses cross-frame shift')
    check(not ok_bad_r and why_r == 'geo_mismatch_region', 'refuses cross-region shift')

    -- Monthly ageing + war-year transition preserve destroyed woods and update era/baseline.
    local aged_saved = scars_rt.standing_age(env, shifted_saved, 12, 'Spring')
    local yr_saved, ok_yr = scars_rt.standing_transition_year(env, aged_saved, 32, 2, 1918, 2)
    check(ok_yr, 'year transition succeeds')
    local b_yr = scars.open_book(yr_saved, scarsData)
    local g2_yr = assert(scars.resolve_field(b_yr, 32, 2))
    check(g2_yr.era == 1918 and g2_yr.baked_baseline == 2, 'updated era & baked_baseline persisted')
end

local function test_old_save_without_scars_field()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local old_save = { version = 3, ticket = 'DF_OLD_1', book = { visits = {} } }
    local state = standing.resume(env, box.api, old_save, true)
    check(
        type(state.scars) == 'table' and next(state.scars.fields) == nil,
        'old save without .scars loads clean'
    )
    standing.arm(env, box.api, state)
    check(box.store['df.in'] == state.ticket, 'old save arms cleanly')
end

local function test_shared_kv_320_pressure_and_headroom()
    -- Simulate heavy shared KV pressure (248 works + 59 HG/other = 307/320 occupied) with 80
    -- scarred fields in saved.scars. Scars MUST preserve >= 8 spare slots before df.in, leave
    -- zero probe keys behind, never fail standing.arm, and still allow df.sc.end writes.
    local env, logs = make_standing_env({})
    env.depthData.routes = {}
    local book = scars.open_book(nil, scarsData)
    for r = 1, 40 do
        env.depthData.routes[r] =
            { attacker = 'ALLIED', defender = 'GERMAN', sites = { [1] = 's1', [2] = 's2' } }
        for d = 1, 2 do
            local g = assert(scars.new_grid(r, d, 'standard', scarsData, { era = 1916 }))
            local imps = {}
            for k = 1, 20 do
                imps[#imps + 1] = { x = -6000 + k * 600, y = -6000 + d * 1600, weight = 8 }
            end
            g = scars.record_battle(g, imps, {}, scarsData, { month = r * 2 + d })
            assert(scars.apply_closing_record(book, r, d, g, 'p-' .. r .. '-' .. d, scarsData))
        end
    end
    local saved_scars = scars.save_book(book, scarsData)
    local box = make_kv_mailbox(320, 16384)
    for i = 1, 307 do
        assert(box.api.KV_Set('bg.k.' .. tostring(i), 'v'))
    end
    check(box.used() == 307, 'pre-filled 307/320 shared KV slots')

    local state = { version = 3, ticket = 'DF_PRESS_1', book = { visits = {} }, scars = saved_scars }
    standing.arm(env, box.api, state)
    check(box.store['df.in'] == 'DF_PRESS_1', 'df.in ALWAYS succeeds under 307/320 pressure')
    check(box.store['df.g'] ~= nil, 'df.g ALWAYS succeeds under pressure')
    check(box.used() <= 320 - scars_rt.MIN_SPARE_KV_SLOTS + 1, 'guaranteed spare headroom preserved')
    for k in pairs(box.store) do
        check(not k:match('^df%.sc%._r'), 'zero probe keys left behind in KV')
    end
    local drv = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_PRESS_1',
        field = { region = 40, depth = 2, frame = 'standard', era = 1916, month = 83 },
    }))
    check(drv.stats().load_mode == 'matched', 'hottest scarred front packed into df.sc.b1 and matched')
    check(
        drv.on_begin() and drv.on_impact(0, 0, 8, false) and drv.on_close() == true,
        'df.sc.end write succeeds'
    )

    local roomy = make_kv_mailbox(320, 16384)
    local nb = scars_rt.standing_publish(env, roomy.api, 'DF_ROOMY_1', saved_scars)
    check(nb >= 1 and nb <= scars_rt.MAX_KV_BUCKETS and roomy.used() == nb, '80 fields pack into <=16 buckets')
    local drv_old = assert(scars_rt.open(env, {
        link = roomy.api,
        ticket = 'DF_ROOMY_1',
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 5 },
    }))
    check(drv_old.stats().load_mode == 'matched' and #logs >= 1, 'earliest front also matched in roomy KV')

    -- Extreme 313/320 pressure: scars yields 0 buckets (reclaiming any prior df.sc.b1) so df.in never fails.
    local tight = make_kv_mailbox(320, 16384)
    for i = 1, 312 do
        assert(tight.api.KV_Set('bg.t.' .. tostring(i), 'v'))
    end
    assert(tight.api.KV_Set('df.sc.b1', 'stale'))
    local t_state = { version = 3, ticket = 'DF_TIGHT_1', book = { visits = {} }, scars = saved_scars }
    standing.arm(env, tight.api, t_state)
    check(
        tight.store['df.in'] == 'DF_TIGHT_1' and tight.store['df.sc.b1'] == nil,
        'reclaims old bucket at 313/320'
    )
end

test_coexistence_with_full_16384b_works_and_hg()
test_fault_isolation_and_refusals()
test_shift_age_and_year_transitions()
test_old_save_without_scars_field()
test_shared_kv_320_pressure_and_headroom()
print('test_scars_runtime: PASS')
