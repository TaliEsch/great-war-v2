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

local function count_grid_cells(grid)
    local n = 0
    for _ in pairs(grid.cells) do
        n = n + 1
    end
    return n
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

local function make_hook_recorder(mode)
    local calls = {
        begin = {},
        patches = {},
        craters = {},
        woods = {},
        ended = {},
    }
    local hooks = {}
    function hooks.Scars_Begin(battle_id, session_id, region, depth, meta)
        if mode == 'begin' then
            error('simulated begin error')
        end
        calls.begin[#calls.begin + 1] = {
            battle_id = battle_id,
            session_id = session_id,
            region = region,
            depth = depth,
            meta = meta,
        }
        if mode == 'decline' then
            return false
        end
        return true
    end
    function hooks.Scars_Apply_Patch(battle_id, x, y, size, angle, material)
        if mode == 'patch' then
            error('simulated patch error')
        end
        if mode == 'decline_patch_2' and #calls.patches >= 1 then
            return false
        end
        if mode == 'nil_patch_err' then
            return nil, 'ERR_LOG_ONLY'
        end
        calls.patches[#calls.patches + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            size = size,
            angle = angle,
            material = material,
        }
        return true
    end
    function hooks.Scars_Apply_Crater(battle_id, x, y, size, angle, material)
        if mode == 'decline_crater' then
            return false
        end
        calls.craters[#calls.craters + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            size = size,
            angle = angle,
            material = material,
        }
        return true
    end
    function hooks.Scars_Apply_Wood(battle_id, x, y, stage, scrub)
        if mode == 'decline_wood' then
            return false
        end
        calls.woods[#calls.woods + 1] = {
            battle_id = battle_id,
            x = x,
            y = y,
            stage = stage,
            scrub = scrub,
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

local function install_hooks(box, mode)
    local hooks, calls = make_hook_recorder(mode)
    for k, fn in pairs(hooks) do
        box.api[k] = fn
    end
    return calls
end

local function is_known_material(mtl)
    if type(mtl) ~= 'string' or #mtl == 0 then
        return false
    end
    for _, v in pairs(scarsData.materials) do
        if v == mtl then
            return true
        end
    end
    return false
end

local function assert_decal_call(call, kind)
    check(type(call.battle_id) == 'string' and #call.battle_id > 0, kind .. ' battle_id string')
    check(type(call.x) == 'number' and type(call.y) == 'number', kind .. ' coords numeric')
    check(type(call.size) == 'number' and call.size > 0, kind .. ' size positive')
    check(
        type(call.angle) == 'number'
            and call.angle >= 0
            and call.angle < 360
            and math.floor(call.angle) == call.angle,
        kind .. ' angle integer 0..359'
    )
    check(is_known_material(call.material), kind .. ' material non-nil valid string')
end

local function assert_wood_call(call)
    check(type(call.battle_id) == 'string' and #call.battle_id > 0, 'wood battle_id string')
    check(type(call.x) == 'number' and type(call.y) == 'number', 'wood coords numeric')
    check(
        type(call.stage) == 'number' and call.stage >= 1 and call.stage <= scarsData.max_wood,
        'wood stage 1..max_wood'
    )
    check(type(call.scrub) == 'number' and call.scrub >= 0 and call.scrub <= 3, 'wood scrub 0..3')
end

local function assert_recorded_hooks(calls, region, depth)
    check(
        #calls.begin == 2 and calls.begin[1].battle_id ~= calls.begin[2].battle_id,
        'fresh battle_id per battle'
    )
    check(
        #calls.patches >= 2 and #calls.craters >= 2 and #calls.woods >= 2,
        'recorded concrete patch, crater, and wood hook invocations'
    )
    for i = 1, #calls.patches do
        assert_decal_call(calls.patches[i], 'patch')
    end
    for i = 1, #calls.craters do
        assert_decal_call(calls.craters[i], 'crater')
    end
    for i = 1, #calls.woods do
        assert_wood_call(calls.woods[i])
    end
    check(
        #calls.ended == 2
            and calls.begin[1].region == region
            and calls.begin[1].depth == depth
            and calls.ended[1].cell_count > 0,
        'exact hook coords and closing cell_count'
    )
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
    check(#box.store['df.g.b1'] == 16384, 'full 16,384-byte packed df.g.b1 intact')
    check(type(box.store['df.hg.32.1']) == 'string', 'df.hg.32.1 intact')
    check(type(box.store['df.sc.b1']) == 'string', 'packed df.sc.b1 published alongside full works & HG')

    -- Battle 2 (battle_count = 0) and Battle 3 (battle_count = 99) never refuse returns over battle_count.
    local calls = install_hooks(box, nil)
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
        check(
            st.patches_sent > 0 and st.craters_sent > 0 and st.woods_sent > 0,
            'delivers Picture 1 ground patches, edge craters & wood stages'
        )
        local pl = drv_ret.plan()
        check(
            pl.remains == nil and pl.graves == nil and pl.wrecks == nil,
            'zero unapproved fallen/wrecks/crosses in tactical plan'
        )
        check(drv_ret.on_close() == true, 'closes cleanly')
    end
    assert_recorded_hooks(calls, 32, 1)

    -- Empty :replace closing record zeros stale 32:1 scars and clears df.sc.b1 on next publish.
    local empty_grid = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916 }))
    local empty_pkt = assert(scars.encode_grid(empty_grid, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state2.ticket, empty_pkt, scarsData, 'replace')))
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
    local nil_wire, nil_err = scars_rt.encode_kv(state.ticket, pkt19, scarsData, nil)
    local bad_wire, bad_err = scars_rt.encode_kv(state.ticket, pkt19, scarsData, 'bogus')
    check(nil_wire == nil and nil_err == 'bad_mode', 'encode_kv rejects missing mode')
    check(bad_wire == nil and bad_err == 'bad_mode', 'encode_kv rejects invalid mode')
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state.ticket, pkt19, scarsData, 'replace')))
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 0 }, 'return')
    state = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, state)
    check(type(box.store['df.sc.b1']) == 'string', '19:2 published into df.sc.b1')

    -- Wrong ticket, corrupt checksum, bare-ticket closing packet, and mismatched (region, depth) are ignored.
    local wrong_ticket = assert(scars_rt.encode_kv('OTHER_TICKET', pkt19, scarsData, 'replace'))
    box.api.KV_Set('df.sc.end', wrong_ticket)
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 1 }, 'return')
    state = standing.resume(env, box.api, state, true)
    check(box.store['df.sc.end'] == nil, 'wrong-ticket df.sc.end deleted')

    box.api.KV_Set('df.sc.end', state.ticket .. ':replace\nSCAR1:19:2:standard:tampered:00000000')
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 2 }, 'return')
    state = standing.resume(env, box.api, state, true)

    -- Bare-ticket closing packet (same wire shape as an outbound one-grid bucket) with correct field
    -- and valid empty grid MUST be rejected instead of upgrading to :replace and erasing 19:2.
    local empty19 = assert(scars.new_grid(19, 2, 'standard', scarsData, { era = 1916 }))
    local empty19_pkt = assert(scars.encode_grid(empty19, scarsData))
    local bare_wire = state.ticket .. '\n' .. empty19_pkt
    local bare_grid, bare_err = scars_rt.decode_kv(env, bare_wire, state.ticket)
    check(bare_grid == nil and bare_err == 'bad_mode', 'decode_kv rejects bare-ticket closing packet')
    box.api.KV_Set('df.sc.end', bare_wire)
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 3 }, 'return')
    state = standing.resume(env, box.api, state, true)

    local g32 = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916 }))
    local pkt32 = assert(scars.encode_grid(g32, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state.ticket, pkt32, scarsData, 'replace')))
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 4 }, 'return')
    state = standing.resume(env, box.api, state, true)

    local reopened = scars.open_book(state.scars, scarsData)
    local kept19 = assert(scars.resolve_field(reopened, 19, 2))
    check(
        next(kept19.cells) ~= nil,
        'valid 19:2 survives wrong-ticket, corrupt, bare-ticket, and mismatched closing packets'
    )

    -- Corrupt df.sc.b1 on tactical open falls back cleanly to a fresh delta-only grid, and an empty
    -- close never erases previously persisted scars for 19:2 on return.
    local field19 = { region = 19, depth = 2, frame = 'standard', era = 1916, month = 6 }
    local function open19(tk)
        return assert(scars_rt.open(env, { link = box.api, ticket = tk, field = field19 }))
    end
    local before19_cells = count_grid_cells(kept19)
    box.api.KV_Set('df.sc.b1', state.ticket .. '\nSCAR1:19:2:standard:corrupt:00000000')
    local drv_fb = open19(state.ticket)
    check(
        drv_fb.stats().load_mode == 'fresh' and drv_fb.stats().close_mode == 'delta',
        'corrupt KV falls back cleanly to fresh delta-only grid'
    )
    check(drv_fb.on_begin() and drv_fb.on_close() == true, 'corrupt fallback closes in delta mode')
    set_return({ region = 19, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 4 }, 'return')
    local after_corrupt = standing.resume(env, box.api, state, true)
    check(box.store['df.sc.end'] == nil, 'corrupt fallback df.sc.end consumed')
    local kept19_after = assert(scars.resolve_field(scars.open_book(after_corrupt.scars, scarsData), 19, 2))
    local after19_cells = count_grid_cells(kept19_after)
    check(
        after19_cells == before19_cells and after19_cells > 0,
        'empty delta close after corrupt KV preserves saved 19:2 scars'
    )
    state = after_corrupt

    -- Throwing injected Scars_* hooks fail open without blocking live shelling recording,
    -- df.sc.end close, or spuriously calling Scars_End (on a real non-empty published 19:2 grid).
    standing.arm(env, box.api, state)
    local bad_calls = install_hooks(box, 'begin')
    local drv_err = open19(state.ticket)
    check(
        drv_err.stats().hook_active == false and drv_err.stats().batch_status == 'declined',
        'throwing Scars_Begin fails open with declined status'
    )
    check(
        drv_err.on_begin() and drv_err.on_impact(0, 0, 10, false) and drv_err.on_close(),
        'still records & closes'
    )
    check(
        #bad_calls.patches == 0 and #bad_calls.craters == 0 and #bad_calls.ended == 0,
        'throwing Scars_Begin never calls apply hooks or Scars_End'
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

local function build_80_scarred_fields(env)
    env.depthData.routes = {}
    local book = scars.open_book(nil, scarsData)
    for r = 1, 40 do
        env.depthData.routes[r] =
            { attacker = 'ALLIED', defender = 'GERMAN', sites = { [1] = 's1', [2] = 's2' } }
        for d = 1, 2 do
            local g = assert(scars.new_grid(r, d, 'standard', scarsData, { era = 1916 }))
            local imps = {}
            for k = 1, 30 do
                imps[#imps + 1] = {
                    x = -12000 + ((k * 900) % 24000),
                    y = -10000 + math.floor(k / 6) * 3200 + d * 800,
                    weight = 8,
                }
            end
            g = scars.record_battle(g, imps, {}, scarsData, { month = r * 2 + d })
            assert(scars.apply_closing_record(book, r, d, g, 'p-' .. r .. '-' .. d, scarsData))
        end
    end
    local saved_scars = scars.save_book(book, scarsData)
    local orig_1_1 = assert(scars.resolve_field(scars.open_book(saved_scars, scarsData), 1, 1))
    local orig_1_1_cells = count_grid_cells(orig_1_1)
    check(orig_1_1_cells > 0, 'oldest field 1:1 starts with persisted scars')
    return saved_scars, orig_1_1, orig_1_1_cells
end

local function assert_prefix_intact(store, prefix, count)
    for i = 1, count do
        check(store[prefix .. tostring(i)] == 'v', 'zero works/HG slots touched under pressure')
    end
    for k in pairs(store) do
        check(not k:match('^df%.sc%._r'), 'zero probe keys left behind in KV')
    end
end

local function assert_cells_preserved(orig_grid, merged_grid)
    for k, old_c in pairs(orig_grid.cells) do
        check(
            merged_grid.cells[k] ~= nil and merged_grid.cells[k].shell >= old_c.shell,
            'every prior 1:1 cell preserved after delta merge'
        )
    end
end

local function test_shared_kv_paused_bucket_and_delta_merge()
    -- Simulate heavy shared KV pressure (248 works + 62 HG/other = 310/320 occupied) with 80
    -- scarred fields spanning multiple buckets in saved.scars. Scars MUST preserve >= 8 spare slots
    -- before df.in, leave zero probe keys behind, never touch works/HG keys, never fail standing.arm,
    -- and preserve/merge omitted fields via :delta without erasing prior saved scars.
    local env, _, set_return = make_standing_env({})
    local saved_scars, orig_1_1, orig_1_1_cells = build_80_scarred_fields(env)
    local box = make_kv_mailbox(320, 16384)
    for i = 1, 310 do
        assert(box.api.KV_Set('bg.k.' .. tostring(i), 'v'))
    end
    check(box.used() == 310, 'pre-filled 310/320 shared KV slots')

    local state = { version = 3, ticket = 'DF_PRESS_1', book = { visits = {} }, scars = saved_scars }
    standing.arm(env, box.api, state)
    check(box.store['df.in'] == 'DF_PRESS_1', 'df.in ALWAYS succeeds under 310/320 pressure')
    check(box.store['df.g'] ~= nil, 'df.g ALWAYS succeeds under pressure')
    check(box.used() <= 320 - scars_rt.MIN_SPARE_KV_SLOTS + 1, 'guaranteed spare headroom preserved')
    assert_prefix_intact(box.store, 'bg.k.', 310)
    check(
        type(box.store['df.sc.b1']) == 'string' and box.store['df.sc.b1']:sub(1, 11) == 'DF_PRESS_1\n',
        'paused multi-bucket publish writes plain ticket-signed df.sc.b1'
    )
    local drv = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_PRESS_1',
        field = { region = 40, depth = 2, frame = 'standard', era = 1916, month = 83 },
    }))
    check(
        drv.stats().load_mode == 'matched' and drv.stats().close_mode == 'replace',
        'hottest scarred front packed into df.sc.b1 matched in replace mode'
    )
    check(
        drv.on_begin() and drv.on_impact(0, 0, 8, false) and drv.on_close() == true,
        'df.sc.end write succeeds'
    )

    -- Omitted oldest field (1:1) after headroom pause opens in delta mode: empty close preserves
    -- prior scars, and new shelling merges additively onto prior scars without erasing anything.
    box.api.KV_Del('df.sc.end')
    local drv_omit_empty = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_PRESS_1',
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 84 },
    }))
    check(
        drv_omit_empty.stats().load_mode == 'fresh' and drv_omit_empty.stats().close_mode == 'delta',
        'omitted 1:1 after headroom pause opens in delta mode'
    )
    check(drv_omit_empty.on_begin() and drv_omit_empty.on_close() == true, 'omitted 1:1 empty delta closes')
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 1 }, 'return')
    local after_omit_empty = standing.resume(env, box.api, state, true)
    check(box.store['df.sc.end'] == nil, 'omitted 1:1 empty delta df.sc.end consumed')
    local kept_omit = assert(scars.resolve_field(scars.open_book(after_omit_empty.scars, scarsData), 1, 1))
    check(
        count_grid_cells(kept_omit) == orig_1_1_cells,
        'empty delta close for omitted 1:1 preserves all prior scars'
    )

    standing.arm(env, box.api, after_omit_empty)
    local drv_omit_add = assert(scars_rt.open(env, {
        link = box.api,
        ticket = after_omit_empty.ticket,
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 85 },
    }))
    check(
        drv_omit_add.stats().close_mode == 'delta'
            and drv_omit_add.on_begin()
            and drv_omit_add.on_impact(10000, 9600, 12, false)
            and drv_omit_add.on_close() == true,
        'omitted 1:1 new shelling closes in delta mode'
    )
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 2 }, 'return')
    local after_omit_add = standing.resume(env, box.api, after_omit_empty, true)
    check(box.store['df.sc.end'] == nil, 'omitted 1:1 delta merge df.sc.end consumed')
    local merged_omit = assert(scars.resolve_field(scars.open_book(after_omit_add.scars, scarsData), 1, 1))
    check(
        count_grid_cells(merged_omit) > orig_1_1_cells,
        'new shelling on omitted 1:1 merges additively onto prior scars'
    )
    assert_cells_preserved(orig_1_1, merged_omit)
end

local function test_shared_kv_trailing_bucket_damaged_tag_and_replace()
    local env, logs, set_return = make_standing_env({})
    local saved_scars, _, orig_1_1_cells = build_80_scarred_fields(env)

    local roomy = make_kv_mailbox(320, 16384)
    local nb = scars_rt.standing_publish(env, roomy.api, 'DF_ROOMY_1', saved_scars)
    check(nb >= 2 and nb <= scars_rt.MAX_KV_BUCKETS and roomy.used() == nb, '80 fields pack into 2..16 buckets')
    check(roomy.store['df.sc.b1']:sub(1, 11) == 'DF_ROOMY_1\n', 'bucket header is plain ticket-signed')
    local drv_old = assert(scars_rt.open(env, {
        link = roomy.api,
        ticket = 'DF_ROOMY_1',
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 5 },
    }))
    check(
        drv_old.stats().load_mode == 'matched' and drv_old.stats().close_mode == 'replace' and #logs >= 1,
        'earliest front matched in replace mode in roomy KV'
    )
    -- Missing trailing bucket (df.sc.b2 dropped after valid df.sc.b1): 1:1 opens fresh/delta,
    -- so empty close preserves 1:1 untouched without erasing prior cells.
    roomy.api.KV_Del('df.sc.b2')
    local drv_drop_b2 = assert(scars_rt.open(env, {
        link = roomy.api,
        ticket = 'DF_ROOMY_1',
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 88 },
    }))
    check(
        drv_drop_b2.stats().load_mode == 'fresh'
            and drv_drop_b2.stats().close_mode == 'delta'
            and drv_drop_b2.on_begin()
            and drv_drop_b2.on_close() == true,
        'missing trailing df.sc.b2 after valid df.sc.b1 closes 1:1 in delta mode'
    )
    local b2_state = { version = 3, ticket = 'DF_ROOMY_1', book = { visits = {} }, scars = saved_scars }
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 2 }, 'return')
    local after_drop_b2 = standing.resume(env, roomy.api, b2_state, true)
    local kept_b2 = assert(scars.resolve_field(scars.open_book(after_drop_b2.scars, scarsData), 1, 1))
    check(
        count_grid_cells(kept_b2) == orig_1_1_cells,
        'empty delta close after missing trailing df.sc.b2 preserves all prior 1:1 scars'
    )

    -- Damaged field tag inside an otherwise valid bucket: 40:2 opens fresh/delta and preserves saved scars.
    local orig_40_2 = assert(scars.resolve_field(scars.open_book(saved_scars, scarsData), 40, 2))
    local orig_40_2_cells = count_grid_cells(orig_40_2)
    roomy.api.KV_Set('df.sc.b1', (roomy.store['df.sc.b1']:gsub('SCAR1:40:2:', 'SCARX:40:2:', 1)))
    local drv_bad_tag = assert(scars_rt.open(env, {
        link = roomy.api,
        ticket = 'DF_ROOMY_1',
        field = { region = 40, depth = 2, frame = 'standard', era = 1916, month = 89 },
    }))
    check(
        drv_bad_tag.stats().load_mode == 'fresh'
            and drv_bad_tag.stats().close_mode == 'delta'
            and drv_bad_tag.on_begin()
            and drv_bad_tag.on_close() == true,
        'damaged field tag inside valid df.sc.b1 falls back to delta mode'
    )
    set_return({ region = 40, depth = 2, instance = 'V2_TEST_D2', age = 17, previous = 2 }, 'return')
    local after_bad_tag = standing.resume(env, roomy.api, b2_state, true)
    local kept_40_2 = assert(scars.resolve_field(scars.open_book(after_bad_tag.scars, scarsData), 40, 2))
    check(
        count_grid_cells(kept_40_2) == orig_40_2_cells,
        'empty delta close after damaged field tag preserves all prior 40:2 scars'
    )

    -- Legitimate empty :replace close on a positively matched field still clears stale scars cleanly.
    local empty_1_1 = assert(scars.new_grid(1, 1, 'standard', scarsData, { era = 1916 }))
    local empty_wire = assert(
        scars_rt.encode_kv('DF_ROOMY_1', assert(scars.encode_grid(empty_1_1, scarsData)), scarsData, 'replace')
    )
    roomy.api.KV_Set('df.sc.end', empty_wire)
    local roomy_state = { version = 3, ticket = 'DF_ROOMY_1', book = { visits = {} }, scars = saved_scars }
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 3 }, 'return')
    local after_replace = standing.resume(env, roomy.api, roomy_state, true)
    local cleared_1_1 = scars.resolve_field(scars.open_book(after_replace.scars, scarsData), 1, 1)
    check(cleared_1_1 == nil, 'legitimate empty :replace close still clears 1:1 cleanly')
end

local function test_shared_kv_313_zero_bucket_pause()
    local env, _, set_return = make_standing_env({})
    local saved_scars, orig_1_1, orig_1_1_cells = build_80_scarred_fields(env)

    -- Extreme 313/320 pressure: scars yields 0 buckets (reclaiming any prior df.sc.b1) so df.in never fails,
    -- works/HG stay 100% untouched, and omitted 1:1 preserves/merges scars via :delta on return.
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
    assert_prefix_intact(tight.store, 'bg.t.', 312)
    local drv_t0 = assert(scars_rt.open(env, {
        link = tight.api,
        ticket = 'DF_TIGHT_1',
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 86 },
    }))
    check(
        drv_t0.stats().load_mode == 'fresh'
            and drv_t0.stats().close_mode == 'delta'
            and drv_t0.on_begin()
            and drv_t0.on_close() == true,
        '313/320 zero-bucket pause closes omitted 1:1 in delta mode'
    )
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 4 }, 'return')
    local t_after0 = standing.resume(env, tight.api, t_state, true)
    check(tight.store['df.sc.end'] == nil, '313/320 empty delta df.sc.end consumed')
    local t_kept = assert(scars.resolve_field(scars.open_book(t_after0.scars, scarsData), 1, 1))
    check(
        count_grid_cells(t_kept) == orig_1_1_cells,
        '313/320 zero-bucket empty close preserves all prior 1:1 scars'
    )
    standing.arm(env, tight.api, t_after0)
    local drv_t1 = assert(scars_rt.open(env, {
        link = tight.api,
        ticket = t_after0.ticket,
        field = { region = 1, depth = 1, frame = 'standard', era = 1916, month = 87 },
    }))
    check(
        drv_t1.on_begin() and drv_t1.on_impact(-10000, 9600, 12, false) and drv_t1.on_close() == true,
        '313/320 zero-bucket new shelling closes in delta mode'
    )
    set_return({ region = 1, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 5 }, 'return')
    local t_after1 = standing.resume(env, tight.api, t_after0, true)
    check(tight.store['df.sc.end'] == nil, '313/320 delta merge df.sc.end consumed')
    local t_merged = assert(scars.resolve_field(scars.open_book(t_after1.scars, scarsData), 1, 1))
    check(
        count_grid_cells(t_merged) > orig_1_1_cells,
        '313/320 zero-bucket new shelling merges additively onto prior 1:1 scars'
    )
    assert_cells_preserved(orig_1_1, t_merged)
end

local function seed_saturated_aged_field(env, box, set_return)
    local state = standing.resume(env, box.api, nil, false)
    local g = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916, last_month = 20 }))
    g = scars.record_battle(g, {
        { x = 200, y = 200, weight = 12, in_wood = false },
        { x = 1800, y = 200, weight = 3, in_wood = true },
    }, {}, scarsData, { month = 20 })
    g = scars.age_grid(g, 12, 'Spring', scarsData)
    g.battles = 255
    local open_k, wood_k
    for k, cell in pairs(g.cells) do
        if cell.wood > 0 then
            wood_k = k
        else
            open_k = k
        end
    end
    check(open_k ~= nil and wood_k ~= nil, 'seeded distinct open-ground and wooded cells')
    check(g.cells[open_k].fresh == 0 and g.cells[wood_k].wood == 1, 'aged open fresh=0 and wood=1')
    local seed_pkt = assert(scars.encode_grid(g, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv(state.ticket, seed_pkt, scarsData, 'replace')))
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 255 }, 'return')
    state = standing.resume(env, box.api, state, true)
    local seeded = assert(scars.resolve_field(scars.open_book(state.scars, scarsData), 32, 1))
    check(seeded.battles == 255, 'saturated battles=255 stored cleanly')
    return state, open_k, wood_k
end

local function has_patch_material(plan, mtl)
    for i = 1, #plan.patches do
        if plan.patches[i].material == mtl then
            return true
        end
    end
    return false
end

local function test_merge_delta_saturation_fresh_and_wood()
    local env, _, set_return = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local state, open_k, wood_k = seed_saturated_aged_field(env, box, set_return)

    -- Omitted transport -> delta battle re-shells both cells on a battles == 255 field.
    local drv_d = assert(scars_rt.open(env, {
        link = box.api,
        ticket = state.ticket,
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 35 },
    }))
    check(drv_d.stats().close_mode == 'delta', 'omitted bucket uses delta close mode')
    check(
        drv_d.on_begin()
            and drv_d.on_impact(200, 200, 6, false)
            and drv_d.on_impact(1800, 200, 3, true)
            and drv_d.on_close() == true,
        'delta battle records re-shelling and closes'
    )
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 255 }, 'return')
    state = standing.resume(env, box.api, state, true)
    check(box.store['df.sc.end'] == nil, 'delta closing packet consumed')
    local merged = assert(scars.resolve_field(scars.open_book(state.scars, scarsData), 32, 1))
    check(merged.battles == 255 and merged.last_month == 35, 'delta clamps battles=255 and advances month')
    check(
        merged.cells[open_k].fresh == 3 and merged.cells[open_k].quiet == 0 and merged.cells[open_k].scrub == 0,
        're-shelled open cell resets to fresh=3, quiet=0, scrub=0'
    )
    check(
        merged.cells[wood_k].wood == 2 and merged.cells[wood_k].fresh == 3 and merged.cells[wood_k].scrub == 0,
        're-shelled wooded cell accumulates wood wear (1+1=2) and fresh=3'
    )
    local summer_plan = scars.plan_placements(merged, scarsData, { season = 'Summer', campaign_seed = 7 })
    check(has_patch_material(summer_plan, scarsData.materials.belt), 're-shelled open cell selects fresh belt')

    -- Matched (:replace) revisit on battles == 255 field also stays clamped and persists cleanly.
    standing.arm(env, box.api, state)
    local drv_m = assert(scars_rt.open(env, {
        link = box.api,
        ticket = state.ticket,
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 36 },
    }))
    check(
        drv_m.stats().load_mode == 'matched'
            and drv_m.stats().close_mode == 'replace'
            and drv_m.on_begin()
            and drv_m.on_impact(1800, 200, 3, true)
            and drv_m.on_close() == true,
        'matched saturated revisit closes cleanly'
    )
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 255 }, 'return')
    state = standing.resume(env, box.api, state, true)
    local sat_after = assert(scars.resolve_field(scars.open_book(state.scars, scarsData), 32, 1))
    check(sat_after.battles == 255 and sat_after.cells[wood_k].wood == 3, 'matched saturated visit persists')
end

local function test_stale_buckets_reclaimed_before_headroom_probe()
    -- Pre-fill 308 works/HG keys + 8 stale df.sc.b1..b8 buckets (316/320 used, only 4 free).
    -- Clearing stale df.sc.b* before probing frees 12 slots so publishing 3 buckets succeeds
    -- with 9 >= 8 spare slots remaining.
    local env = make_standing_env({})
    local saved_scars = build_80_scarred_fields(env)
    local probe_box = make_kv_mailbox(320, 16384)
    local expected_buckets = scars_rt.standing_publish(env, probe_box.api, 'DF_STALE_1', saved_scars)
    check(expected_buckets >= 2 and expected_buckets <= 3, '80 scarred fields pack into 2..3 buckets')

    local box = make_kv_mailbox(320, 16384)
    for i = 1, 308 do
        assert(box.api.KV_Set('bg.s.' .. tostring(i), 'v'))
    end
    for i = 1, 8 do
        assert(box.api.KV_Set('df.sc.b' .. tostring(i), 'OLD_TICKET\nstale'))
    end
    check(box.used() == 316, '308 background + 8 stale buckets = 316/320 occupied')

    local written = scars_rt.standing_publish(env, box.api, 'DF_STALE_1', saved_scars)
    check(
        written == expected_buckets,
        'reclaiming stale df.sc.b1..b8 first lets all new buckets publish cleanly'
    )
    for i = expected_buckets + 1, 8 do
        check(box.store['df.sc.b' .. tostring(i)] == nil, 'stale trailing bucket deleted')
    end
    check(
        box.used() == 308 + expected_buckets and 320 - box.used() >= scars_rt.MIN_SPARE_KV_SLOTS,
        'spare >= 8'
    )
    assert_prefix_intact(box.store, 'bg.s.', 308)
end

local function wrap_kv_probe_spy(box, fault)
    local counts = { probe_sets = 0, probe_dels = 0 }
    local api = {
        KV_Get = box.api.KV_Get,
        clear = box.api.clear,
        rule = box.api.rule,
    }
    function api.KV_Set(k, v)
        if type(k) == 'string' and k:match('^df%.sc%._r') then
            counts.probe_sets = counts.probe_sets + 1
        end
        if fault and fault.fail_set == k then
            return nil, 'ERR_IO'
        end
        return box.api.KV_Set(k, v)
    end
    function api.KV_Del(k)
        if type(k) == 'string' and k:match('^df%.sc%._r') then
            counts.probe_dels = counts.probe_dels + 1
        end
        if fault and fault.fail_del == k then
            return false, 'ERR_DEL'
        end
        return box.api.KV_Del(k)
    end
    return api, counts
end

local function test_single_pass_headroom_and_inplace_replace()
    local env = make_standing_env({})
    local saved_scars = build_80_scarred_fields(env)
    local box = make_kv_mailbox(320, 16384)
    local api, counts = wrap_kv_probe_spy(box, nil)
    for i = 1, 309 do
        assert(box.api.KV_Set('bg.o.' .. tostring(i), 'v'))
    end

    -- 1) Fresh multi-bucket publish probes KV headroom ONCE (8 + net_new), never per-bucket.
    local nb = scars_rt.standing_publish(env, api, 'DF_ONCE_1', saved_scars)
    check(nb >= 2 and nb <= 3, 'fresh publish packs into 2..3 buckets')
    check(counts.probe_sets == scars_rt.MIN_SPARE_KV_SLOTS + nb, 'single-pass probe on fresh publish')
    check(counts.probe_dels == counts.probe_sets, 'every fresh probe key deleted')
    check(box.used() == 309 + nb and 320 - box.used() >= scars_rt.MIN_SPARE_KV_SLOTS, 'fresh headroom ok')

    -- 2) Exact 312/320 boundary: replacing existing buckets in place consumes ZERO free slots.
    local extra = 312 - box.used()
    for i = 1, extra do
        assert(box.api.KV_Set('bg.top.' .. tostring(i), 'v'))
    end
    check(box.used() == 312, 'exact 312/320 occupied with 8 free slots')
    counts.probe_sets, counts.probe_dels = 0, 0
    local rep = scars_rt.standing_publish(env, api, 'DF_ONCE_2', saved_scars)
    check(rep == nb and box.used() == 312, 'in-place replace keeps all buckets and all 8 free slots')
    check(box.store['df.sc.b1']:sub(1, 10) == 'DF_ONCE_2\n', 'in-place replace updated ticket')
    check(counts.probe_sets == scars_rt.MIN_SPARE_KV_SLOTS, 'zero net-new probes exactly MIN_SPARE_KV_SLOTS')
    check(counts.probe_dels == scars_rt.MIN_SPARE_KV_SLOTS, 'all in-place probe keys deleted')

    -- 3) Growth at exact 312/320: existing prefix replaces in place while net-new tail pauses.
    assert(box.api.KV_Del('df.sc.b' .. tostring(nb)))
    assert(box.api.KV_Set('bg.grow.1', 'v'))
    check(box.used() == 312, 'exact 312/320 with nb-1 existing buckets')
    counts.probe_sets, counts.probe_dels = 0, 0
    local grown = scars_rt.standing_publish(env, api, 'DF_ONCE_3', saved_scars)
    check(grown == nb - 1 and box.used() == 312, 'prefix replaced in place; net-new bucket paused at 312/320')
    check(box.store['df.sc.b' .. tostring(nb)] == nil, 'net-new tail bucket not written')
    check(counts.probe_sets == scars_rt.MIN_SPARE_KV_SLOTS + 1, 'single probe attempted 8+1 once')
    check(counts.probe_dels == scars_rt.MIN_SPARE_KV_SLOTS, '8 created probe keys cleaned up')

    -- 4) Empty publish clears existing buckets with ZERO probe calls.
    counts.probe_sets, counts.probe_dels = 0, 0
    check(scars_rt.standing_publish(env, api, 'DF_ONCE_4', nil) == 0, 'empty publish writes 0 buckets')
    check(counts.probe_sets == 0 and counts.probe_dels == 0, 'empty publish skips headroom probing')
    check(box.store['df.sc.b1'] == nil, 'empty publish cleared old buckets')
    assert_prefix_intact(box.store, 'bg.o.', 309)
end

local function seed_kv_with_buckets(bg_prefix, bg_count, bucket_count)
    local box = make_kv_mailbox(320, 16384)
    for i = 1, bg_count do
        assert(box.api.KV_Set(bg_prefix .. tostring(i), 'v'))
    end
    for i = 1, bucket_count do
        assert(box.api.KV_Set('df.sc.b' .. tostring(i), 'OLD_T\nstale' .. tostring(i)))
    end
    return box
end

local function test_headroom_preserved_through_partial_failures()
    local env = make_standing_env({})
    local saved_scars = build_80_scarred_fields(env)

    -- A) Mid-publish KV_Set failure on b2 deletes stale b2.. and keeps >= 8 spare slots.
    local box_a = seed_kv_with_buckets('bg.a.', 308, 3)
    local api_a = wrap_kv_probe_spy(box_a, { fail_set = 'df.sc.b2' })
    local wa = scars_rt.standing_publish(env, api_a, 'DF_FAIL_A', saved_scars)
    check(wa == 1 and box_a.store['df.sc.b1']:sub(1, 10) == 'DF_FAIL_A\n', 'b1 kept after b2 write fail')
    check(box_a.store['df.sc.b2'] == nil and box_a.store['df.sc.b3'] == nil, 'stale b2..b3 cleared on fail')
    check(320 - box_a.used() >= scars_rt.MIN_SPARE_KV_SLOTS, 'mid-publish fail preserves >= 8 free slots')
    assert_prefix_intact(box_a.store, 'bg.a.', 308)

    -- B) Stuck probe key (KV_Del failure on _r1) reclaims existing tail bucket to keep 8 free slots.
    local box_b = seed_kv_with_buckets('bg.b.', 310, 2)
    local api_b = wrap_kv_probe_spy(box_b, { fail_del = 'df.sc._r1' })
    local wb = scars_rt.standing_publish(env, api_b, 'DF_FAIL_B', saved_scars)
    check(wb == 1 and box_b.store['df.sc.b1']:sub(1, 10) == 'DF_FAIL_B\n', 'b1 replaced after stuck probe')
    check(box_b.store['df.sc.b2'] == nil, 'b2 reclaimed to offset stuck probe key')
    check(320 - box_b.used() == scars_rt.MIN_SPARE_KV_SLOTS, 'stuck probe still leaves exact 8 free slots')
    check(box_b.store['bg.b.1'] == 'v' and box_b.store['bg.b.310'] == 'v', 'bg keys untouched on stuck probe')

    -- C) Headroom deficit (313/320) with KV_Del failure on b2 reclaims b1 to restore 8 free slots.
    local box_c = seed_kv_with_buckets('bg.c.', 311, 2)
    local api_c = wrap_kv_probe_spy(box_c, { fail_del = 'df.sc.b2' })
    local wc = scars_rt.standing_publish(env, api_c, 'DF_FAIL_C', saved_scars)
    check(wc == 0 and box_c.store['df.sc.b1'] == nil, 'reclaimed b1 when b2 failed to delete under deficit')
    check(320 - box_c.used() == scars_rt.MIN_SPARE_KV_SLOTS, 'deficit + failed delete restores 8 free slots')
end

local function publish_two_open_cells(env, box, ticket)
    local g = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916, last_month = 5 }))
    g = scars.record_battle(g, {
        { x = 200, y = 200, weight = 12, in_wood = false },
        { x = -6000, y = -6000, weight = 12, in_wood = false },
    }, {}, scarsData, { month = 5 })
    local book = scars.open_book(nil, scarsData)
    assert(scars.apply_closing_record(book, 32, 1, g, 'sf-32-1', scarsData))
    check(
        scars_rt.standing_publish(env, box.api, ticket, scars.save_book(book, scarsData)) == 1,
        'published 32:1'
    )
end

local function test_season_and_forbidden_forwarding()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    publish_two_open_cells(env, box, 'DF_SF_1')

    local rain_calls = install_hooks(box, nil)
    local drv_rain = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_SF_1',
        season = 'Rain',
        campaign_seed = 11,
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
    }))
    check(#rain_calls.patches >= 2 and #rain_calls.craters >= 2, 'rain delivers patches and craters')
    for i = 1, #rain_calls.patches do
        assert_decal_call(rain_calls.patches[i], 'rain_patch')
        check(rain_calls.patches[i].material == scarsData.materials.mud, 'Rain season selects mud patches')
    end
    for i = 1, #rain_calls.craters do
        assert_decal_call(rain_calls.craters[i], 'rain_crater')
        check(rain_calls.craters[i].material == scarsData.materials.mud, 'Rain season selects mud craters')
    end
    check(drv_rain.on_close() == true and #rain_calls.ended == 1, 'active hook closes with Scars_End')

    local forb_calls = install_hooks(box, nil)
    local drv_forb = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_SF_1',
        campaign_seed = 11,
        forbidden = { { x = 200, y = 200, r = 2000 } },
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6, season = 'Winter' },
    }))
    check(#forb_calls.patches == 1 and #forb_calls.craters == 1, 'forbidden circle excludes covered cell only')
    for _, list in ipairs({ forb_calls.patches, forb_calls.craters }) do
        local item = list[1]
        assert_decal_call(item, 'forb')
        check(item.material == scarsData.materials.mud, 'field.season Winter fallback selects mud')
        local dx, dy = item.x - 200, item.y - 200
        check(dx * dx + dy * dy > 2000 * 2000, 'all surviving placements lie outside forbidden circle')
    end
    check(drv_forb.on_close() == true, 'forbidden driver closes cleanly')
end

local function test_declined_hooks_and_invalid_field()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    publish_two_open_cells(env, box, 'DF_SF_2')

    local dec_calls = install_hooks(box, 'decline')
    local drv_dec = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_SF_2',
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
    }))
    check(drv_dec.stats().hook_active == false, 'declined Scars_Begin marks hook_active=false')
    check(drv_dec.on_begin() and drv_dec.on_close() == true, 'declined driver closes record-only')
    check(
        #dec_calls.begin == 1
            and #dec_calls.patches == 0
            and #dec_calls.craters == 0
            and #dec_calls.woods == 0
            and #dec_calls.ended == 0,
        'declined Scars_Begin never calls apply hooks or Scars_End'
    )

    local bad_cases = {
        { field = { region = 0, depth = 1, frame = 'standard' }, err = 'bad_region' },
        { field = { region = 1000, depth = 1, frame = 'standard' }, err = 'bad_region' },
        { field = { region = 'bad', depth = 1, frame = 'standard' }, err = 'bad_region' },
        { field = { region = 32, depth = -1, frame = 'standard' }, err = 'bad_depth' },
        { field = { region = 32, depth = 10, frame = 'standard' }, err = 'bad_depth' },
    }
    for i = 1, #bad_cases do
        local c = bad_cases[i]
        local drv_bad, err_bad = scars_rt.open(env, { link = box.api, ticket = 'DF_SF_2', field = c.field })
        check(drv_bad == nil and err_bad == c.err, 'invalid region/depth returns nil, ' .. c.err)
    end
end

local function make_spell_game(live_objects, opts)
    local cfg = type(opts) == 'table' and opts or { throw_collect = opts == true }
    local game = {}
    function game.Create_ObjectSet()
        return { items = {} }
    end
    function game.Collect_Objects_By_Classification(obj_set, cls)
        if cfg.throw_collect then
            error('simulated collect failure')
        end
        if cls == 'SpellObject' then
            obj_set.items = live_objects()
        end
        return cfg.collect_return
    end
    function game.ObjectSet_Values(obj_set)
        if cfg.return_table then
            return obj_set.items
        end
        local items = obj_set.items
        if cfg.stateful then
            local state = { items = items, map = {} }
            for i = 1, #items do
                state.map[items[i]] = i
            end
            local function step(st, ctrl)
                if cfg.on_step then
                    cfg.on_step()
                end
                local next_idx = ctrl == nil and 1 or (st.map[ctrl] + 1)
                if cfg.throw_at and next_idx == cfg.throw_at then
                    error('simulated iterator step failure')
                end
                return st.items[next_idx]
            end
            return step, state, nil
        end
        local idx = 0
        return function()
            if cfg.on_step then
                cfg.on_step()
            end
            idx = idx + 1
            if cfg.throw_at and idx == cfg.throw_at then
                error('simulated iterator step failure')
            end
            return items[idx]
        end
    end
    function game.Is_Object_Valid(obj)
        return type(obj) == 'table' and obj.valid ~= false
    end
    function game.Get_Object_ID(obj)
        return obj.id
    end
    function game.Get_Object_Type_Name(obj)
        return obj.kind
    end
    function game.Get_Object_X(obj)
        if obj.throw_x then
            error('simulated Get_Object_X failure')
        end
        return obj.x
    end
    function game.Get_Object_Y(obj)
        return obj.y
    end
    return game
end

local function make_ground_shell(id, x, y, throw_x)
    return {
        id = id,
        kind = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT',
        x = x,
        y = y,
        throw_x = throw_x,
    }
end

local function test_spell_scanner_filters_reuse_and_bounds()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local drv = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_SCAN_1',
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
    }))
    local tracker = scars_rt.new_impact_tracker()
    local objects = {
        { id = 101, kind = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = 200, y = 200 },
        { id = 102, kind = 'AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT', x = 1800, y = 200 },
        { id = 103, kind = 'ARTILLERY_AREA_BARRAGE_TARGET_LOCATION_SPELL_OBJECT', x = 3400, y = 200 },
        { id = 104, kind = 'ARTILLERY_EXPLOSION_RADAR_BLIP_OBJECT', x = 3400, y = 200 },
        { id = 105, kind = 'SMOKE_SHOT_ARTILLERY_EXPLOSION_SPELL_OBJECT', x = 3400, y = 200 },
        { id = 106, kind = 'CHLORINE_GAS_ARTILLERY_EXPLOSION_SPELL_OBJECT', x = 3400, y = 200 },
        { id = 107, kind = 'PREBATTLE_UNDERMINE_MOAB_EXPLOSION_SPELL_OBJECT', x = 3400, y = 200 },
        {
            id = 109,
            kind = 'MORTAR_GERMAN_EXPLOSION_SPELL_OBJECT',
            x = -200,
            y = -200,
            valid = false,
        },
    }
    local game = make_spell_game(function()
        return objects
    end, false)

    -- Pre-Battle phase records zero impacts even when objects exist.
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'Pre-Battle never records SpellObject impacts')
    check(tracker.scans == 0 and drv.stats().impacts == 0, 'Pre-Battle skips scan completely')

    -- Battle tick 1: records only valid ground shell 101; ignores airburst/target/blip/smoke/gas/invalid.
    check(drv.on_begin(), 'driver enters BATTLE phase')
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'records only valid ground explosive shell')
    check(tracker.airburst_ignored == 1 and tracker.recorded == 1, 'classifies airburst separately')

    -- Battle tick 2 with same live IDs: deduplicates ongoing 3s shell and airburst cleanly.
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'ongoing live shell not double-counted')
    check(tracker.airburst_ignored == 1 and tracker.recorded == 1, 'ongoing airburst not double-counted')

    -- Expiry tick (empty set) prunes live IDs; subsequent reused ObjectID 101 at new coords is recorded.
    objects = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'empty tick prunes expired IDs')
    objects = {
        { id = 101, kind = 'SUPPRESSION_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = -3200, y = 1800 },
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'reused ObjectID after expiry records new impact')
    check(drv.stats().impacts == 2, 'two distinct ground impacts recorded')

    -- Throwing PGGame collect, explicit false collect, or non-iterator ObjectSet_Values fail open.
    local bad_game = make_spell_game(function()
        return {}
    end, { throw_collect = true })
    check(scars_rt.scan_impacts(bad_game, tracker, drv) == 0, 'throwing collect fails open')
    local false_game = make_spell_game(function()
        return { make_ground_shell(108, 1200, 1200) }
    end, { collect_return = false })
    check(scars_rt.scan_impacts(false_game, tracker, drv) == 0, 'false collect return fails open')
    local tbl_game = make_spell_game(function()
        return { make_ground_shell(108, 1200, 1200) }
    end, { return_table = true })
    check(scars_rt.scan_impacts(tbl_game, tracker, drv) == 0, 'table ObjectSet_Values rejected cleanly')
    check(tracker.failed_reads == 3 and tracker.live[101] ~= nil, 'failed reads preserve tracker.live')
    check(drv.on_close() == true, 'driver closes cleanly after bounded scan')
    local snap = drv.snapshot()
    for _, cell in pairs(snap.cells) do
        check(cell.wood == 0, 'unknown wood defaults to false without inferring Region_Cover_00')
    end
end

local function make_shell_list(ids)
    local out = {}
    for i = 1, #ids do
        local id = ids[i]
        out[i] = {
            id = id,
            kind = 'MORTAR_BRITISH_EXPLOSION_SPELL_OBJECT',
            x = -8000 + (id % 16) * 800,
            y = -6000 + math.floor(id / 16) * 800,
        }
    end
    return out
end

local function test_spell_scanner_truncation_rotation_and_transient_read_fail()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local drv = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_SCAN_2',
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
    }))
    check(drv.on_begin(), 'driver enters BATTLE phase')
    local tracker = scars_rt.new_impact_tracker()

    -- Three-tick rotation across 129 persistent explosions must not double-count ID 1,
    -- and iteration must halt immediately on the 129th yield without draining further items.
    local ids_128 = {}
    for i = 1, 128 do
        ids_128[i] = i
    end
    local rot_129 = {}
    for i = 2, 129 do
        rot_129[#rot_129 + 1] = i
    end
    rot_129[#rot_129 + 1] = 1
    local cur_objs = make_shell_list(ids_128)
    local step_calls = 0
    local step_opts = {
        stateful = true,
        on_step = function()
            step_calls = step_calls + 1
        end,
    }
    local game = make_spell_game(function()
        return cur_objs
    end, step_opts)

    check(scars_rt.scan_impacts(game, tracker, drv) == 128, '128 live shells recorded via stateful iterator')
    local ids_140 = {}
    for i = 1, 140 do
        ids_140[i] = i
    end
    cur_objs = make_shell_list(ids_140)
    step_calls = 0
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, '140-object tick truncates without mutation')
    check(step_calls == 129, 'iterator stops immediately on the 129th yield without draining item 130..140')
    cur_objs = make_shell_list(rot_129)
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'truncated 129-object tick skips without mutation')
    check(tracker.truncated_ticks == 2, 'truncated_ticks incremented')
    cur_objs = make_shell_list(ids_128)
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'ID 1 not double-counted after truncated rotation')

    -- Pure 3-tick rotation of 129 objects [1..129], [2..129, 1], [1..129] never double-counts.
    local seq_129 = {}
    for i = 1, 129 do
        seq_129[i] = i
    end
    cur_objs = make_shell_list(seq_129)
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, '129 tick 1 skipped safely')
    cur_objs = make_shell_list(rot_129)
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, '129 tick 2 skipped safely')
    cur_objs = make_shell_list(seq_129)
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, '129 tick 3 skipped safely')
    check(tracker.truncated_ticks == 5 and tracker.recorded == 128, 'no duplicates across 3-tick 129 rotation')

    -- Transient property read failure (throw or NaN) or mid-iteration throw after yielding a new ID
    -- must abort the tick atomically and never duplicate prior or new IDs on recovery.
    cur_objs = { make_ground_shell(201, 200, 200), make_ground_shell(202, 1800, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 2, 'records 201 and 202 cleanly')
    cur_objs = {
        make_ground_shell(201, 200, 200),
        make_ground_shell(203, -1800, 200),
        make_ground_shell(202, 1800, 200, true),
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'transient throw aborts tick before recording 203')
    check(tracker.failed_reads == 1 and tracker.live[202] ~= nil, 'failed read preserves prior snapshot')
    cur_objs = { make_ground_shell(201, 200, 200), make_ground_shell(202, 0 / 0, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'transient NaN coord aborts tick cleanly')
    check(tracker.failed_reads == 2 and tracker.live[202] ~= nil, 'NaN read preserves prior snapshot')
    local iter_throw_game = make_spell_game(function()
        return {
            make_ground_shell(203, -1800, 200),
            make_ground_shell(201, 200, 200),
            make_ground_shell(202, 1800, 200),
        }
    end, { stateful = true, throw_at = 2 })
    check(scars_rt.scan_impacts(iter_throw_game, tracker, drv) == 0, 'mid-iteration throw after new ID aborts')
    check(tracker.failed_reads == 3 and tracker.live[203] == nil, 'mid-iteration throw leaves live untouched')
    cur_objs = {
        make_ground_shell(201, 200, 200),
        make_ground_shell(202, 1800, 200),
        make_ground_shell(203, -1800, 200),
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'recovery records only new ID 203, zero duplicates')
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'subsequent tick duplicates none of 201/202/203')
    check(tracker.recorded == 131, 'exact total recorded across rotation + transient failure recovery')
end

local function make_attach_spec(env, box, game, field_ref, is_load_ref, extra)
    local cached_cb = nil
    local reg_calls = 0
    local cfg = type(extra) == 'table' and extra or {}
    local locate = cfg.locate
    if locate == nil then
        locate = function()
            return function()
                return field_ref()
            end
        end
    end
    local register_cache = cfg.register_cache
    if not cfg.has_register_cache then
        register_cache = function(cb)
            reg_calls = reg_calls + 1
            cached_cb = cb
            return true
        end
    end
    local spec = {
        bridge = function()
            return box.api, game
        end,
        env = function()
            return env
        end,
        locate = locate,
        register_cache = register_cache,
        is_load = function()
            return is_load_ref()
        end,
        ticket = cfg.ticket,
        open = cfg.open,
        campaign_seed = 99,
    }
    local function fire_cache()
        if cached_cb then
            cached_cb()
        end
    end
    local function get_reg_calls()
        return reg_calls
    end
    return spec, fire_cache, get_reg_calls
end

local function make_simple_attach_spec(env, box, game, field, extra)
    return make_attach_spec(env, box, game, function()
        return field
    end, function()
        return false
    end, extra)
end

local function assert_same_cells(grid_a, grid_b, msg)
    check(count_grid_cells(grid_a) == count_grid_cells(grid_b) and count_grid_cells(grid_a) > 0, msg)
    for k, ca in pairs(grid_a.cells) do
        local cb = grid_b.cells[k]
        check(cb ~= nil and cb.shell == ca.shell and cb.wood == ca.wood, msg .. ' cell ' .. k)
    end
end

local function assert_attach_hooks_typed(calls)
    check(#calls.patches > 0 and #calls.craters > 0, 'attach dispatches remembered patches and craters')
    for i = 1, #calls.patches do
        assert_decal_call(calls.patches[i], 'attach_patch')
    end
    for i = 1, #calls.craters do
        assert_decal_call(calls.craters[i], 'attach_crater')
    end
end

local function run_attach_battle1(env, box, set_return)
    local spells = {
        { id = 1, kind = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = 200, y = 200 },
        { id = 2, kind = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = 240, y = 220 },
        { id = 3, kind = 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = -3000, y = 1600 },
    }
    local game = make_spell_game(function()
        return spells
    end, false)
    local field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 5 }
    local state = standing.resume(env, box.api, nil, false)
    standing.arm(env, box.api, state)
    local spec1, fire_cache1 = make_attach_spec(env, box, game, function()
        return field
    end, function()
        return false
    end)
    local ctrl1 = scars_rt.attach(spec1)
    ctrl1.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    local st1_pre = ctrl1.stats()
    check(st1_pre.opened and st1_pre.driver.load_mode == 'fresh', 'missing KV starts clean fresh')
    check(st1_pre.driver.hook_active == false and ctrl1.on_tick() == 0, 'absent hooks record-only')
    ctrl1.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(ctrl1.on_tick() == 3 and ctrl1.on_tick() == 0, 'Battle 1 records 3 impacts once')
    fire_cache1()
    check(ctrl1.stats().closed and type(box.store['df.sc.end']) == 'string', 'cache callback writes df.sc.end')
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 0 }, 'return')
    local state2 = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, state2)
    return state2, game
end

local function test_attach_battle1_to_battle2_matched_return()
    local hg_stub = {
        standing_resume = function()
            return { fields = { ['32:1'] = { count = 2 } } }
        end,
        standing_publish = function(_, link, ticket)
            link.KV_Set('df.hg.32.1', ticket .. '\nHG1:32:1:A1=F2')
        end,
    }
    local env, _, set_return = make_standing_env({ hg_rt = hg_stub })
    local box = make_kv_mailbox(320, 16384)
    local state2 = run_attach_battle1(env, box, set_return)
    local saved_b1 = assert(scars.resolve_field(scars.open_book(state2.scars, scarsData), 32, 1))
    check(type(box.store['df.hg.32.1']) == 'string', 'Held Ground intact after Battle 1 scars return')
    check(type(box.store['df.g.b1']) == 'string', 'Deep Front works intact after Battle 1 scars return')

    local calls = install_hooks(box, nil)
    local empty_game = make_spell_game(function()
        return {}
    end, false)
    local spec2, fire_cache2 = make_attach_spec(env, box, empty_game, function()
        return { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    end, function()
        return false
    end)
    local ctrl2 = scars_rt.attach(spec2)
    ctrl2.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    local st2 = ctrl2.stats()
    check(st2.opened and st2.driver.load_mode == 'matched', 'Battle 2 matched return loads saved 32:1')
    check(
        st2.driver.hook_active == true
            and st2.driver.batch_committed == true
            and st2.driver.batch_status == 'committed',
        'Battle 2 commits opening visual batch during Pre-Battle'
    )
    check(
        #calls.begin == 1
            and calls.begin[1].meta.patches == #calls.patches
            and calls.begin[1].meta.craters == #calls.craters
            and #calls.ended == 0,
        'opening batch completes against Begin counts before display, not at Scars_End'
    )
    assert_attach_hooks_typed(calls)
    ctrl2.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    fire_cache2()
    set_return({ region = 32, depth = 1, instance = 'V2_TEST_D1', age = 17, previous = 1 }, 'return')
    local state3 = standing.resume(env, box.api, state2, true)
    local saved_b2 = assert(scars.resolve_field(scars.open_book(state3.scars, scarsData), 32, 1))
    assert_same_cells(saved_b1, saved_b2, 'exact same affected cells survive matched Battle 2 return')
end

local function test_attach_stale_ticket_advance_and_reload()
    local env, _, set_return = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local state2, game = run_attach_battle1(env, box, set_return)

    -- Stale df.in ticket cannot apply df.sc.b1 scars.
    box.api.KV_Set('df.in', 'STALE_TICKET_99')
    local stale_calls = install_hooks(box, nil)
    local spec_stale = make_attach_spec(env, box, game, function()
        return { region = 32, depth = 1, frame = 'standard', era = 1916, month = 7 }
    end, function()
        return false
    end)
    local ctrl_stale = scars_rt.attach(spec_stale)
    ctrl_stale.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    check(ctrl_stale.stats().driver.load_mode == 'fresh', 'stale df.in ticket refuses df.sc.b1')
    check(
        ctrl_stale.stats().driver.batch_status == 'empty_cleared' and #stale_calls.begin == 1,
        'zero plan calls Scars_Begin with 0/0/0 to clear previous visuals'
    )
    check(
        stale_calls.begin[1].meta.patches == 0
            and stale_calls.begin[1].meta.craters == 0
            and stale_calls.begin[1].meta.woods == 0,
        'zero plan Begin declares exact 0/0/0 counts'
    )
    check(#stale_calls.patches == 0 and #stale_calls.craters == 0, 'stale ticket draws zero scars')
    ctrl_stale.close()
    check(#stale_calls.ended == 1, 'active cleared zero plan calls Scars_End only at closure')

    -- Unshifted advance to depth 2 stays isolated from depth 1 scars.
    box.api.KV_Set('df.in', state2.ticket)
    local adv_calls = install_hooks(box, nil)
    local spec_adv = make_attach_spec(env, box, game, function()
        return { region = 32, depth = 2, frame = 'standard', era = 1916, month = 7 }
    end, function()
        return false
    end)
    local ctrl_adv = scars_rt.attach(spec_adv)
    ctrl_adv.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    check(ctrl_adv.stats().driver.load_mode == 'fresh', 'unshifted depth 2 opens clean fresh')
    check(#adv_calls.patches == 0, 'unshifted depth 2 does not inherit depth 1 scars')
    ctrl_adv.close()

    -- PG.IsLoad reload skips attach open cleanly, and wrap_cache chains callbacks idempotently.
    local spec_reload = make_attach_spec(env, box, game, function()
        return { region = 32, depth = 1, frame = 'standard', era = 1916, month = 7 }
    end, function()
        return true
    end)
    local ctrl_reload = scars_rt.attach(spec_reload)
    ctrl_reload.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    check(ctrl_reload.stats().opened == false, 'reload skips attach open cleanly')
    local chained = false
    local wrapped = ctrl_reload.wrap_cache(function(cb)
        cb()
        return true
    end)
    local w_ok = wrapped(function()
        chained = true
    end)
    check(w_ok == true and chained and ctrl_reload.stats().closed, 'wrap_cache closes and chains callback')
    check(ctrl_reload.stats().cache_armed == true, 'successful wrap_cache marks cache_armed')
end

local function setup_attach_return_fixture(spells)
    local env, _, set_return = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local state2 = run_attach_battle1(env, box, set_return)
    local field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    local game = make_spell_game(function()
        return spells
    end)
    return env, box, state2, field, game
end

local function test_attach_peek_ticket_and_phase_guards()
    local env, box, state2, field, game = setup_attach_return_fixture({ make_ground_shell(501, 200, 200) })

    -- Early ctrl.peek() preserves df.in ticket even when Survey.open deletes df.in before PRE_BATTLE.
    local spec_p, _, reg_count_p = make_simple_attach_spec(env, box, game, field)
    local ctrl_p = scars_rt.attach(spec_p)
    check(ctrl_p.peek() == state2.ticket, 'ctrl.peek captures live df.in ticket early')
    box.api.KV_Del('df.in')
    ctrl_p.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    local st_p = ctrl_p.stats()
    check(st_p.opened and st_p.driver.load_mode == 'matched', 'peeked ticket loads matched after df.in delete')
    check(reg_count_p() == 0 and st_p.cache_armed == false, 'PRE_BATTLE does not eagerly register cache slot')

    -- BATTLE with armed=true respects existing single-slot holder; non-BATTLE clears in_battle.
    ctrl_p.on_phase('GAME_PHASE_TACTICAL_BATTLE', true)
    check(reg_count_p() == 0 and ctrl_p.stats().cache_armed == false, 'armed=true skips register_cache')
    check(ctrl_p.stats().in_battle == true and ctrl_p.on_tick() == 1, 'BATTLE scans once while in_battle')
    ctrl_p.on_phase('GAME_PHASE_TACTICAL_POST_BATTLE')
    check(ctrl_p.stats().in_battle == false, 'non-BATTLE phase clears in_battle')
    local scans_before = ctrl_p.stats().scanner.scans
    check(ctrl_p.on_tick() == 0 and ctrl_p.stats().scanner.scans == scans_before, 'post-battle skips scanning')
    ctrl_p.on_close()
    check(type(box.store['df.sc.end']) == 'string', 'peeked ticket still writes df.sc.end on close')

    -- spec.ticket works directly even when df.in is absent before attach.
    local spec_t = make_simple_attach_spec(env, box, game, field, { ticket = state2.ticket })
    local ctrl_t = scars_rt.attach(spec_t)
    ctrl_t.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    check(ctrl_t.stats().driver.load_mode == 'matched', 'spec.ticket loads matched without df.in')
    ctrl_t.close()
end

local function test_attach_cache_slot_and_failure_guards()
    local env, box, state2, field, game = setup_attach_return_fixture({})

    -- Failed register_cache (nil, false, nil+ERR, throw) in wrap_cache and BATTLE arm_cache never marks armed.
    local fail_fns = {
        { name = 'non_func', fn = nil },
        {
            name = 'false_ret',
            fn = function()
                return false
            end,
        },
        {
            name = 'err_ret',
            fn = function()
                return nil, 'ERR_LOG_ONLY'
            end,
        },
        {
            name = 'throw',
            fn = function()
                error('register boom')
            end,
        },
    }
    for i = 1, #fail_fns do
        local f = fail_fns[i]
        local sp_f = make_simple_attach_spec(env, box, game, field, {
            ticket = state2.ticket,
            has_register_cache = true,
            register_cache = f.fn,
        })
        local ct_f = scars_rt.attach(sp_f)
        local wrapped_f = ct_f.wrap_cache(f.fn)
        local w_res = wrapped_f(function() end)
        check(w_res ~= true and ct_f.stats().cache_armed == false, 'wrap_cache ' .. f.name .. ' stays unarmed')
        ct_f.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
        check(ct_f.stats().cache_armed == false, 'arm_cache ' .. f.name .. ' stays unarmed')
        local armed_later = ct_f.wrap_cache(function()
            return true
        end)
        local ok_later = armed_later(function() end) == true
        check(ok_later and ct_f.stats().cache_armed == true, 'later register succeeds')
        ct_f.close()
    end

    -- Successful wrap_cache prevents BATTLE from overwriting the single cache slot even when armed=false.
    local sp_w, _, reg_w = make_simple_attach_spec(env, box, game, field, { ticket = state2.ticket })
    local ct_w = scars_rt.attach(sp_w)
    local chained_w = ct_w.wrap_cache(function()
        return true
    end)
    check(chained_w(function() end) == true and ct_w.stats().cache_armed == true, 'wrap_cache arms slot')
    ct_w.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    check(reg_w() == 0, 'already-chained wrap_cache skips spec.register_cache at BATTLE')
    ct_w.close()

    -- Throwing spec.locate fails open inside on_phase; failed/throwing on_begin leaves in_battle false.
    local spec_loc = make_simple_attach_spec(env, box, game, field, {
        locate = function()
            error('locate boom')
        end,
    })
    local ctrl_loc = scars_rt.attach(spec_loc)
    ctrl_loc.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    local st_loc = ctrl_loc.stats()
    check(st_loc.opened == false and st_loc.in_battle == false, 'throwing locate fails open')

    local bad_begins = {
        function()
            return false
        end,
        function()
            error('begin boom')
        end,
    }
    for i = 1, #bad_begins do
        local begin_fn = bad_begins[i]
        local sp_b, _, reg_b = make_simple_attach_spec(env, box, game, field, {
            open = function()
                return {
                    on_begin = begin_fn,
                    on_close = function()
                        return false
                    end,
                    stats = function()
                        return { closed = false, phase = 'PRE_BATTLE', impacts = 0 }
                    end,
                }
            end,
        })
        local ct_b = scars_rt.attach(sp_b)
        ct_b.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
        check(ct_b.stats().in_battle == false and reg_b() == 0, 'failed on_begin keeps in_battle false')
        ct_b.close()
    end
end

local function make_timer_double()
    local state = { starts = 0, stops = 0, active = false, cb = nil }
    local timers = {
        start_battle_tick = function(fn)
            state.starts = state.starts + 1
            state.active = true
            state.cb = fn
            return { id = state.starts }
        end,
        stop = function()
            state.stops = state.stops + 1
            state.active = false
            state.cb = nil
        end,
    }
    return timers, state
end

local function test_attach_enabled_gate_and_battle_timers()
    local env, box, state2, field, game = setup_attach_return_fixture({ make_ground_shell(601, 200, 200) })
    local timers, tstate = make_timer_double()

    -- Gated off (enabled=false): peek, PRE_BATTLE, BATTLE, timers, and cache registration all stay inert.
    local sp_off, _, reg_off = make_simple_attach_spec(env, box, game, field, {
        ticket = state2.ticket,
    })
    sp_off.enabled = function()
        return false
    end
    sp_off.timers = timers
    local ct_off = scars_rt.attach(sp_off)
    check(ct_off.peek() == nil, 'disabled attach skips peek')
    ct_off.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    ct_off.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    local st_off = ct_off.stats()
    check(not st_off.opened and not st_off.in_battle and not st_off.cache_armed, 'disabled stays inert')
    check(not st_off.timer_active and tstate.starts == 0 and reg_off() == 0, 'disabled starts no timer/cache')

    -- Enabled with timers: starts on BATTLE, timer ticks scan impacts, POST_BATTLE/close stop timer.
    local sp_on, fire_on = make_simple_attach_spec(env, box, game, field, { ticket = state2.ticket })
    sp_on.enabled = function()
        return true
    end
    sp_on.timers = timers
    local ct_on = scars_rt.attach(sp_on)
    ct_on.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    check(ct_on.stats().timer_active == false and tstate.starts == 0, 'PRE_BATTLE does not start battle timer')
    ct_on.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    check(ct_on.stats().timer_active == true and tstate.starts == 1 and tstate.cb ~= nil, 'BATTLE starts timer')
    tstate.cb()
    check(ct_on.stats().scanner.recorded == 1, 'battle timer tick scans SpellObject impact')
    ct_on.on_phase('GAME_PHASE_TACTICAL_POST_BATTLE')
    check(ct_on.stats().timer_active == false and tstate.stops == 1, 'non-BATTLE phase stops battle timer')
    ct_on.on_phase('GAME_PHASE_TACTICAL_BATTLE', false)
    check(ct_on.stats().timer_active == true and tstate.starts == 2, 're-entering BATTLE restarts timer')
    fire_on()
    check(ct_on.stats().closed and not ct_on.stats().timer_active and tstate.stops == 2, 'close stops timer')
end

local function load_first_field_sandbox(box, game, env, opts)
    local cfg = type(opts) == 'table' and opts or {}
    local cache_slot = { count = 0, cb = nil }
    local link = {}
    for k, v in pairs(box.api) do
        link[k] = v
    end
    link.Log = function()
        return true
    end
    link.On_Before_Cache_Tactical = function(cb)
        cache_slot.count = cache_slot.count + 1
        cache_slot.cb = cb
        return true
    end
    local survey_stub = {
        locate = function()
            return {
                region = 32,
                depth = 1,
                frame = 'standard',
                era = 1916,
                month = 6,
                instance = 'V2_TEST_D1',
            }
        end,
        open = function(_, host)
            local tok = host.link.KV_Get('df.in')
            host.link.KV_Del('df.in')
            if cfg.no_survey_arm then
                return nil, nil
            end
            return function()
                return host.link.On_Before_Cache_Tactical(function()
                    box.store['df.end'] = tostring(tok) .. ':SURVEY_OK'
                end) == true
            end,
                nil
        end,
    }
    local sb = {
        assert = assert,
        error = error,
        ipairs = ipairs,
        pairs = pairs,
        pcall = pcall,
        print = print,
        select = select,
        tostring = tostring,
        type = type,
        unpack = unpack,
        math = math,
        string = string,
        table = table,
    }
    sb.PG = { IsLoad = cfg.is_load == true }
    sb.MapData = { SideAInfo = { PlayerRef = 'A' }, SideBInfo = { PlayerRef = 'B' } }
    sb.PGGame = game
    sb.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Get_Current_Front_Age = function()
            return 17
        end,
        Get_Current_Front_Battle_Count = function()
            return 1
        end,
    }
    sb.V2Engine = link
    sb.Get_Is_Campaign = function()
        return true
    end
    sb.Get_Is_Human_Attacker = function()
        return true
    end
    sb.Get_Instance_Name = function()
        return 'V2_TEST_D1'
    end
    sb.Is_Player_Human = function(p)
        return p == 'A'
    end
    sb.SpawnPlayerAssetsCount = function() end
    sb.FillTrenchDataByInstance = function() end
    sb.GamePhaseStarted_Handler = function(_) end
    sb.SetObjectiveText = function() end
    sb.CTrenchPauseTimer = function() end
    local mods = {
        ['V2.Config'] = { enabled = true },
        ['V2.Mechanics.depthData'] = {
            routes = env.depthData.routes,
            sites = {
                s1 = { instance = 'V2_TEST_D1', stock = true },
                s2 = { instance = 'V2_TEST_D2' },
            },
        },
        ['V2.Mechanics.depth'] = env.depth,
        ['V2.Survey'] = survey_stub,
        ['V2.Roster'] = { read = function() end, trim = function() end },
    }
    sb.require = function(name)
        if name == 'MapScripts.FAR_20x22_MAP_03' then
            return true
        end
        return mods[name] or error('unexpected require ' .. tostring(name))
    end
    local chunk = assert(loadfile('tools/lua/return/V2_FirstField.lua'))
    setfenv(chunk, sb)
    local bind = assert(chunk())
    return sb, cache_slot, survey_stub, bind
end

local function make_hg_stub(opts)
    local st = { peeks = 0, closed = false, arms = 0 }
    local function factory(spec)
        return {
            peek = function()
                st.peeks = st.peeks + 1
            end,
            wrap_cache = function(raw_cache)
                return function(cb)
                    return raw_cache(function()
                        cb()
                        st.closed = true
                    end)
                end
            end,
            on_objective = function() end,
            on_tick = function() end,
            on_phase = function(name, armed)
                if name == 'GAME_PHASE_TACTICAL_BATTLE' and not armed and opts.arm_hg then
                    st.arms = st.arms + 1
                    spec.register_cache(function()
                        st.closed = true
                    end)
                end
            end,
        }
    end
    return factory, st
end

local function run_first_field_case(opts)
    local env, box, state2, _, game = setup_attach_return_fixture({ make_ground_shell(701, 200, 200) })
    local sb, cache_slot, survey_stub, bind = load_first_field_sandbox(box, game, env, opts)
    local rules = function()
        return {
            scars = env.scars,
            scarsData = env.scarsData,
            depthData = env.depthData,
            depth = env.depth,
            survey = survey_stub,
            log = env.log,
        }
    end
    local hg_factory, hg_st = make_hg_stub(opts)
    local sc_ctrl = nil
    local timers, tstate = make_timer_double()
    local hg_arg = nil
    if not opts.no_hg then
        hg_arg = hg_factory
    end
    local sc_arg = nil
    if not opts.no_scars then
        sc_arg = function(spec)
            spec.enabled = function()
                return opts.scars_enabled ~= false
            end
            spec.timers = timers
            sc_ctrl = scars_rt.attach(spec)
            return sc_ctrl
        end
    end
    bind(function() end, rules, function()
        return true
    end, nil, hg_arg, sc_arg)
    sb.FillTrenchDataByInstance()
    sb.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    sb.SetObjectiveText()
    sb.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' })
    sb.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    return box, state2, cache_slot, hg_st, assert(sc_ctrl, 'scars controller bound'), tstate, sb
end

local function test_first_field_three_way_cache_and_timer()
    -- 3-way Survey + HG + Scars: early df.in peek survives Survey.open deletion, ONE cache slot closes all 3.
    local box3, _, slot3, hg3, sc3, ts3, sb3 = run_first_field_case({})
    check(slot3.count == 1 and sc3.stats().cache_armed, '3-way shares single On_Before_Cache_Tactical slot')
    check(sc3.stats().driver.load_mode == 'matched', 'early peek preserves df.in for matched Battle 2 load')
    check(sc3.stats().in_battle and sc3.stats().timer_active, 'BATTLE starts scars timer')
    assert(ts3.cb, 'battle timer callback')()
    check(sc3.stats().scanner.recorded == 1, 'BATTLE timer records SpellObject impact')
    sb3.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    check(sc3.stats().in_battle, 'duplicate BATTLE phase keeps in_battle active')
    sb3.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_POST_BATTLE' })
    check(not sc3.stats().in_battle and not sc3.stats().timer_active, 'post-battle clears in_battle and timer')
    assert(slot3.cb, 'shared 3-way cache callback')()
    check(hg3.closed and sc3.stats().closed, 'single callback closes HG and Scars')
    check(type(box3.store['df.end']) == 'string', 'single callback runs Survey closing observer')
    check(type(box3.store['df.sc.end']) == 'string', 'Scars writes df.sc.end on shared close')
end

local function test_first_field_fallbacks_and_gates()
    -- 2-way HG + Scars when Survey does not arm: HG chains through Scars on ONE cache slot.
    local box2, _, slot2, hg2, sc2 = run_first_field_case({ no_survey_arm = true, arm_hg = true })
    check(slot2.count == 1 and hg2.arms == 1, '2-way HG+Scars uses one cache slot')
    check(sc2.stats().cache_armed, '2-way HG+Scars marks scars cache_armed')
    assert(slot2.cb, '2-way cache callback')()
    check(hg2.closed and sc2.stats().closed, '2-way closes both HG and Scars')
    check(type(box2.store['df.sc.end']) == 'string', '2-way Scars writes df.sc.end')

    -- 1-way Scars fallback when neither Survey nor HG arms.
    local box1, _, slot1, _, sc1 = run_first_field_case({ no_survey_arm = true, no_hg = true })
    check(slot1.count == 1 and sc1.stats().cache_armed, 'Scars alone arms fallback cache slot at BATTLE')
    assert(slot1.cb, '1-way fallback cache callback')()
    check(sc1.stats().closed and type(box1.store['df.sc.end']) == 'string', 'Scars fallback writes df.sc.end')

    -- Disabled gate & reload (save tests): scars stays completely inert while Survey/HG still run cleanly.
    local box_off, _, slot_off, hg_off, sc_off = run_first_field_case({ scars_enabled = false })
    check(slot_off.count == 1 and not sc_off.stats().opened, 'enabled=false keeps scars inert')
    assert(slot_off.cb, 'disabled cache callback')()
    check(hg_off.closed and box_off.store['df.sc.end'] == nil, 'disabled scars writes no df.sc.end')
    local box_ld, _, _, _, sc_ld = run_first_field_case({ is_load = true, no_survey_arm = true })
    check(not sc_ld.stats().opened and box_ld.store['df.sc.end'] == nil, 'PG.IsLoad=true skips scars')
end

local function test_host_boundary_id_cap_wrap_order_and_drain_impacts()
    -- 1) 64-byte ID cap aligned with bridge scars::kMaxIdBytes=64U (even on a 64-byte ticket).
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    local id64 = string.rep('a', 64)
    local id65 = string.rep('b', 65)
    local drv64 = assert(scars_rt.open(env, {
        link = box.api,
        ticket = id64,
        battle_id = id64,
        session_id = id64,
        field = field,
    }))
    check(drv64.stats().battle_id == id64 and drv64.stats().session_id == id64, '64-byte IDs accepted')
    local drv_over = assert(scars_rt.open(env, {
        link = box.api,
        ticket = id64,
        battle_id = id65,
        session_id = id65,
        field = field,
    }))
    check(
        #drv_over.stats().battle_id <= 64 and drv_over.stats().battle_id:sub(-5) == ':32:1',
        '65-byte battle_id falls back to bounded <= 64-byte auto ID'
    )
    check(drv_over.stats().session_id == id64, '65-byte session_id falls back to 64-byte ticket')

    -- 2) wrap_cache runs chained Survey/HG callback BEFORE closing scars, preserving returns & errors.
    local order = {}
    local slot_fn = nil
    local env2, box2, _, field2, game2 = setup_attach_return_fixture({})
    local orig_kv_set = box2.api.KV_Set
    box2.api.KV_Set = function(k, v)
        if k == 'df.sc.end' then
            order[#order + 1] = 'scars_end'
        end
        return orig_kv_set(k, v)
    end
    ---@param target_box table
    ---@param extra table?
    ---@param init_spec function?
    local function open_battle_ctrl(target_box, extra, init_spec)
        local sp = make_attach_spec(env2, target_box, game2, function()
            return field2
        end, function()
            return false
        end, extra)
        if init_spec then
            init_spec(sp)
        end
        local ct = scars_rt.attach(sp)
        ct.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
        ct.on_phase('GAME_PHASE_TACTICAL_BATTLE', true)
        return ct
    end

    local ctrl2 = open_battle_ctrl(box2, nil, nil)
    local wrapped = ctrl2.wrap_cache(function(fn)
        slot_fn = fn
        return true
    end)
    check(wrapped(function(tag)
        order[#order + 1] = 'cb:' .. tostring(tag)
        return 11, nil, 33
    end) == true, 'wrap_cache registered callback')
    local r1, r2, r3 = assert(slot_fn, 'wrapped cache callback')('first')
    check(r1 == 11 and r2 == nil and r3 == 33, 'wrap_cache preserves nil-containing return list')
    check(order[1] == 'cb:first' and order[2] == 'scars_end', 'cb runs before scars close')

    -- Error inside cb still closes scars and re-raises cb error cleanly.
    local slot_err = nil
    local ctrl_err = open_battle_ctrl(box2, nil, nil)
    ctrl_err.wrap_cache(function(fn)
        slot_err = fn
        return true
    end)(function()
        error('cb_boom', 0)
    end)
    local ok_e, msg_e = pcall(assert(slot_err, 'error cache callback'))
    check(not ok_e and msg_e == 'cb_boom' and ctrl_err.stats().closed, 'cb error propagates after scars close')

    -- Tight KV (319/320 full): Survey/HG closing callback takes the last free slot ahead of df.sc.end.
    local box_t = seed_kv_with_buckets('bg.w.', 319, 0)
    local ctrl_t = open_battle_ctrl(box_t, { ticket = 'DF_TIGHT_WRAP' }, nil)
    local slot_t = nil
    ctrl_t.wrap_cache(function(fn)
        slot_t = fn
        return true
    end)(function()
        assert(box_t.api.KV_Set('df.end', 'TRENCH_PRIORITY'), 'Survey/HG takes final KV slot')
    end)
    assert(slot_t, 'tight KV cache callback')()
    check(
        box_t.store['df.end'] == 'TRENCH_PRIORITY' and box_t.store['df.sc.end'] == nil and ctrl_t.stats().closed,
        'tight KV: Survey/HG takes final slot ahead of df.sc.end'
    )

    -- 3) Optional spec.drain_impacts: preserve explicit false/true in_wood, fall back to wood_at ONLY
    -- on nil in_wood, default ONLY omitted weight to 1, and reject malformed weights / in_wood.
    local queue = {}
    local wood_calls = 0
    local box_dr = make_kv_mailbox(320, 16384)
    local ctrl_dr = open_battle_ctrl(box_dr, { ticket = 'DF_DRAIN_1' }, function(sp)
        sp.wood_at = function()
            wood_calls = wood_calls + 1
            return true
        end
        sp.drain_impacts = function()
            local out = queue
            queue = {}
            return out
        end
    end)
    check(ctrl_dr.on_tick() == 0, 'empty drain_impacts records 0 speculative hits')
    queue = {
        { x = 400, y = -800, weight = 4, in_wood = false },
        { x = 2000, y = 2000, weight = 3, in_wood = true },
        { x = 5200, y = 2000 },
        { x = 5200, y = 2000 },
        { x = 0 / 0, y = 100, weight = 4, in_wood = false },
        { x = 3600, y = -800, weight = 0 / 0 },
        { x = 3600, y = -800, weight = math.huge },
        { x = 3600, y = -800, weight = '4' },
        { x = 3600, y = -800, weight = false },
        { x = 3600, y = -800, weight = 0 },
        { x = 3600, y = -800, weight = -2 },
        { x = 3600, y = -800, weight = 2, in_wood = 'yes' },
        { x = 3600, y = -800, weight = 2, in_wood = 1 },
        'bad_entry',
    }
    check(ctrl_dr.on_tick() == 4, 'drain_impacts accepts only valid false/true/omitted entries')
    check(wood_calls == 2, 'wood_at called ONLY for omitted in_wood, never for explicit false/true/invalid')
    check(ctrl_dr.stats().scanner.scans == 0, 'drain_impacts bypasses SpellObject scanner')
    ctrl_dr.on_close()
    local dec_dr = assert(scars_rt.decode_kv(env2, box_dr.store['df.sc.end'], 'DF_DRAIN_1'), 'decode grid')
    local function cell_at(x, y)
        local c, r = scars.world_to_cell(dec_dr, x, y, scarsData)
        return dec_dr.cells[tostring(c) .. ',' .. tostring(r)]
    end
    local cell_false = cell_at(400, -800)
    local cell_true = cell_at(2000, 2000)
    local cell_nil = cell_at(5200, 2000)
    check(count_grid_cells(dec_dr) == 3, 'exactly 3 valid cells recorded, zero malformed entries')
    check(cell_false ~= nil and cell_false.wood == 0 and cell_false.shell > 0, 'explicit false skips wood_at')
    check(cell_true ~= nil and cell_true.wood == 1, 'explicit true records wood without calling wood_at')
    check(cell_nil ~= nil and cell_nil.wood == 1 and cell_nil.shell == 1, 'nil in_wood+weight uses wood_at/1')
end

local function assert_wood_refusal_voids(env, box, field)
    local gw = assert(scars.new_grid(32, 1, 'standard', scarsData, { era = 1916, last_month = 5 }))
    gw = scars.record_battle(gw, {
        { x = 200, y = 200, weight = 12, in_wood = true },
    }, {}, scarsData, { month = 5 })
    local wb = scars.open_book(nil, scarsData)
    assert(scars.apply_closing_record(wb, 32, 1, gw, 'wood-refuse', scarsData))
    check(scars_rt.standing_publish(env, box.api, 'DF_BAT_W', scars.save_book(wb, scarsData)) == 1, 'pub wood')
    local w_calls = install_hooks(box, 'decline_wood')
    local drv_w = assert(scars_rt.open(env, { link = box.api, ticket = 'DF_BAT_W', field = field }))
    local st_w = drv_w.stats()
    check(
        st_w.hook_active == false and st_w.batch_committed == false and st_w.batch_status == 'voided',
        'declined Apply_Wood voids batch'
    )
    check(#w_calls.woods == 0 and #w_calls.ended == 0, 'declined Apply_Wood stops with zero Scars_End calls')
    check(drv_w.on_close() == true and #w_calls.ended == 0, 'voided wood batch never calls Scars_End on close')
end

local function test_opening_batch_void_on_refusal()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    publish_two_open_cells(env, box, 'DF_BAT_1')
    local field_bat1 = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    local function open_bat1()
        return assert(scars_rt.open(env, { link = box.api, ticket = 'DF_BAT_1', field = field_bat1 }))
    end

    -- Mid-batch Apply_Patch refusal stops immediately and voids the batch with ZERO Scars_End calls.
    local dec_p_calls = install_hooks(box, 'decline_patch_2')
    local drv_dp = open_bat1()
    local st_dp = drv_dp.stats()
    check(
        st_dp.hook_active == false and st_dp.batch_committed == false and st_dp.batch_status == 'voided',
        'mid-batch Apply_Patch refusal voids batch'
    )
    check(
        #dec_p_calls.patches == 1 and #dec_p_calls.craters == 0 and #dec_p_calls.ended == 0,
        'voided patch stops remaining Apply calls without calling Scars_End'
    )
    check(drv_dp.on_begin() and drv_dp.on_impact(200, 200, 6, false) and drv_dp.on_close() == true, 'closes OK')
    check(#dec_p_calls.ended == 0, 'battle close never calls Scars_End for a voided batch')

    -- Throwing Apply_Patch, declined Apply_Crater, and (nil, 'ERR_*') all void with zero Scars_End calls.
    for _, mode in ipairs({ 'patch', 'decline_crater', 'nil_patch_err' }) do
        local m_calls = install_hooks(box, mode)
        local drv_m = open_bat1()
        check(drv_m.stats().batch_status == 'voided' and #m_calls.ended == 0, mode .. ' voids')
        check(drv_m.on_close() == true and #m_calls.ended == 0, mode .. ' never calls Scars_End')
    end

    assert_wood_refusal_voids(env, box, field_bat1)
end

local function test_opening_batch_nonempty_to_empty_clear()
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    publish_two_open_cells(env, box, 'DF_BAT_2')
    local calls = install_hooks(box, nil)

    -- Battle A (non-empty scarred field): Begin declares positive counts, all Apply succeed before End.
    local drv_a = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_BAT_2',
        battle_id = 'b-nonempty',
        field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
    }))
    local st_a = drv_a.stats()
    check(st_a.batch_status == 'committed' and st_a.batch_committed == true, 'non-empty commits before display')
    check(
        #calls.begin == 1 and calls.begin[1].meta.patches > 0 and #calls.ended == 0,
        'End does not gate display'
    )
    check(drv_a.on_close() == true and #calls.ended == 1, 'End fires strictly at Battle A closure')

    -- Battle B (clean empty field): Begin still fires with exact 0/0/0 counts to clear Battle A visuals
    -- without issuing any Apply calls; End fires strictly at Battle B closure.
    local drv_b = assert(scars_rt.open(env, {
        link = box.api,
        ticket = 'DF_BAT_2',
        battle_id = 'b-empty-clear',
        field = { region = 19, depth = 1, frame = 'standard', era = 1916, month = 7 },
    }))
    local st_b = drv_b.stats()
    check(st_b.batch_status == 'empty_cleared' and st_b.batch_committed == true, 'empty clears visuals')
    local b_meta = calls.begin[2].meta
    check(
        #calls.begin == 2 and b_meta.patches == 0 and b_meta.craters == 0 and b_meta.woods == 0,
        'empty Battle B sends Scars_Begin with 0/0/0 counts'
    )
    check(
        st_b.patches_sent == 0 and st_b.craters_sent == 0 and #calls.ended == 1,
        'zero Apply, End not yet called'
    )
    check(drv_b.on_close() == true and #calls.ended == 2, 'End fires strictly at Battle B closure')
end

local function count_map(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

local function make_open_scan_driver(ticket)
    local env = make_standing_env({})
    local box = make_kv_mailbox(320, 16384)
    local drv = assert(
        scars_rt.open(env, {
            link = box.api,
            ticket = ticket,
            field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 },
        }),
        'scan test driver opens'
    )
    check(drv.on_begin(), 'scan test driver enters BATTLE')
    return drv, env, box
end

local function make_id_range(first_id, last_id)
    local ids = {}
    for id = first_id, last_id do
        ids[#ids + 1] = id
    end
    return ids
end

-- Synthetic timing fixture modeling 5 single-tick dips
-- (t=285/288/291/294/297, +2/+1/+1/+2/+2 = 8 re-entries across 32 odd oids 3495..3557,
-- strictly within t=281..299 with zero ground objects at t>=300) using synthetic coordinates
-- only (offline deduplication check; proves no live game behaviour).
local function build_p265h_shells()
    local schedule = {
        { 5, 281, 283, false },
        { 2, 284, 286, 285 },
        { 4, 287, 289, false },
        { 1, 287, 289, 288 },
        { 4, 290, 292, false },
        { 1, 290, 292, 291 },
        { 2, 291, 293, false },
        { 1, 293, 295, false },
        { 2, 293, 295, 294 },
        { 3, 295, 296, false },
        { 2, 296, 298, 297 },
        { 5, 298, 299, false },
    }
    local shells = {}
    local idx = 0
    for g = 1, #schedule do
        local count, t0, t1, dip = schedule[g][1], schedule[g][2], schedule[g][3], schedule[g][4]
        for _ = 1, count do
            idx = idx + 1
            shells[idx] = {
                idx = idx,
                id = 3493 + idx * 2,
                x = -1000 + ((idx * 73) % 640) - 320,
                y = -8000 + ((idx * 137) % 640) - 320,
                t0 = t0,
                t1 = t1,
                dip = dip,
            }
        end
    end
    return shells
end

local function p265h_tick_objects(tick, shells)
    local env_obj = { id = 744, kind = 'ENVIRONMENTSPELLOBJECT', throw_x = true }
    local reticle = {
        id = 3494,
        kind = 'ARTILLERY_AREA_BARRAGE_TARGET_LOCATION_SPELL_OBJECT',
        x = -1000,
        y = -8000,
    }
    local recon = {
        id = 900,
        kind = 'RECON_MISSION_FOW_REVEAL_SPELL_OBJECT',
        x = -4000 + tick * 20,
        y = 2000,
    }
    if tick == 297 then
        return {}
    end
    if tick == 285 then
        return { env_obj }
    end
    local objs = { env_obj, recon }
    if tick <= 299 and tick ~= 294 then
        objs[#objs + 1] = reticle
    end
    for i = 1, #shells do
        local s = shells[i]
        if s.t0 <= tick and tick <= s.t1 and tick ~= s.dip then
            objs[#objs + 1] = make_ground_shell(s.id, s.x, s.y)
            if s.idx <= 20 and tick ~= 294 then
                objs[#objs + 1] = {
                    id = 4000 + s.idx,
                    kind = 'ARTILLERY_EXPLOSION_RADAR_BLIP_OBJECT',
                    x = s.x,
                    y = s.y,
                }
            end
        end
    end
    return objs
end

local function count_one_gen_ground_firsts(prev_ids, objs)
    local cur_ids = {}
    local added = 0
    for i = 1, #objs do
        local o = objs[i]
        if o.kind == 'ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT' then
            cur_ids[o.id] = true
            if not prev_ids[o.id] then
                added = added + 1
            end
        end
    end
    return cur_ids, added
end

local function check_p265h_return(env, box)
    -- Synthetic centres straddle the seam between two cells, not 32 separate fields of craters.
    local field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    local ticket = 'DF_AFTER_SALVO'
    local saved = scars_rt.standing_resume(env, box.api, nil, 'DF_P265H', ticket, field, 'return')
    check(box.store['df.sc.end'] == nil, 'consume the synthetic salvo on strategic return')
    local grid = assert(scars.resolve_field(scars.open_book(saved, scarsData), 32, 1))
    check(
        count_grid_cells(grid) == 2 and grid.cells['6,4'].shell == 3 and grid.cells['7,4'].shell == 3,
        'both sides of the cell seam took concentrated fire'
    )
    check(scars_rt.standing_publish(env, box.api, ticket, saved) == 1, 'publish the returned barrage')
    local calls = install_hooks(box, nil)
    local visit = assert(scars_rt.open(env, { link = box.api, ticket = ticket, field = field }))
    check(
        visit.stats().load_mode == 'matched' and visit.stats().batch_committed,
        'second visit uses saved cells'
    )
    check(#calls.patches == 2 and #calls.craters == 2 and #calls.woods == 0, 'two patches with two edge holes')
    local sides = {}
    for _, hole in ipairs(calls.craters) do
        local col, row = scars.world_to_cell(grid, hole.x, hole.y, scarsData)
        local x, y = scars.cell_center(grid, col, row, scarsData)
        local toward = (col == 6 and 1 or -1) * (hole.x - x)
        check(row == 4 and toward < math.abs(hole.y - y), 'no hole faces the internal seam')
        sides[col] = true
    end
    check(sides[6] and sides[7] and visit.on_close(), 'one hole per shelled cell on return')
end

local function test_spell_scanner_p265h_dips_and_ignored_objects()
    local drv, env, box = make_open_scan_driver('DF_P265H')
    local tracker = scars_rt.new_impact_tracker()
    local shells = build_p265h_shells()
    local cur_objs = {}
    local game = make_spell_game(function()
        return cur_objs
    end, false)
    local one_gen_live = {}
    local raw_one_gen = 0
    for tick = 280, 303 do
        cur_objs = p265h_tick_objects(tick, shells)
        local delta
        one_gen_live, delta = count_one_gen_ground_firsts(one_gen_live, cur_objs)
        raw_one_gen = raw_one_gen + delta
        local got = scars_rt.scan_impacts(game, tracker, drv)
        if tick == 280 or tick >= 300 then
            check(got == 0 and next(one_gen_live) == nil, 'no ground objects on aim-only or t>=300')
        end
    end
    check(raw_one_gen == 40, 'naive single-generation scan reproduces 40 raw firsts across 5 dips')
    check(tracker.recorded == 32 and drv.stats().impacts == 32, 'two-gen dedupes 40->32')
    check(
        tracker.failed_reads == 0 and tracker.truncated_ticks == 0 and tracker.airburst_ignored == 0,
        'positionless ENVIRONMENTSPELLOBJECT, reticle, radar, and recon stay ignored cleanly'
    )
    check(drv.on_close() == true, 'P265h synthetic fixture driver closes cleanly')
    check(count_grid_cells(drv.snapshot()) > 0, '32 synthetic Heavy centres accumulate ScarGrid cells')
    check_p265h_return(env, box)
end

local function test_spell_scanner_two_gen_same_id_and_failures()
    local drv = make_open_scan_driver('DF_TWOGEN_1')
    local tracker = scars_rt.new_impact_tracker()
    local cur_objs = {}
    local game = make_spell_game(function()
        return cur_objs
    end, false)

    -- Uninterrupted ID and non-consecutive single-tick dips never count twice.
    cur_objs = { make_ground_shell(401, 100, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'initial 401 records once')
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'uninterrupted 401 dedupes')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'single dip moves 401 to previous')
    cur_objs = { make_ground_shell(401, 100, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'return after 1 dip does not recount')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'second non-consecutive dip')
    cur_objs = { make_ground_shell(401, 100, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'return after 2nd single dip dedupes')

    -- Two complete absences allow same-ID reuse at the identical kind and position.
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'absence 1 puts 401 in previous')
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'absence 2 clears 401 from previous')
    cur_objs = { make_ground_shell(401, 100, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'reuse after 2 absences counts new')

    -- Changed position or kind counts immediately; immediate revert is not masked by stale previous.
    cur_objs = { make_ground_shell(401, 500, 600) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'changed position counts immediately')
    cur_objs = { make_ground_shell(401, 100, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'immediate revert counts immediately')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'one absence before changed position')
    cur_objs = { make_ground_shell(401, 900, 200) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'changed position after dip counts')
    cur_objs = {
        { id = 401, kind = 'SUPPRESSION_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT', x = 900, y = 200 },
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'changed kind at same XY counts')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'one absence before airburst kind')
    cur_objs = {
        { id = 401, kind = 'AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT', x = 900, y = 200 },
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'airburst never records ground')
    check(tracker.airburst_ignored == 1, 'airburst counted once')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'dip during airburst')
    cur_objs = {
        { id = 401, kind = 'AIR_BURST_ARTILLERY_EXPLOSION_SPELL_OBJECT', x = 900, y = 200 },
    }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'airburst return stays non-ground')
    check(tracker.airburst_ignored == 1, 'airburst after 1 dip not double-counted')

    -- Duplicate OID yielded twice in one snapshot counts once.
    cur_objs = { make_ground_shell(404, 100, 100), make_ground_shell(404, 100, 100) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'duplicate OID in same tick counts once')

    -- Failed and >128 truncated ticks never age previous or count.
    cur_objs = { make_ground_shell(405, -200, 400) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'records 405')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'absence 1 moves 405 to previous')
    local fail_game = make_spell_game(function()
        return {}
    end, { throw_collect = true })
    check(scars_rt.scan_impacts(fail_game, tracker, drv) == 0, 'failed collect skips')
    cur_objs = { make_ground_shell(406, 0, 0, true) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'failed property read skips')
    cur_objs = make_shell_list(make_id_range(1, 129))
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'truncated 129 tick skips')
    check(tracker.previous[405] ~= nil, 'failed and truncated ticks never age previous')
    cur_objs = { make_ground_shell(405, -200, 400) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, '405 still deduped after failures')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'complete absence 1 for 405')
    cur_objs = make_shell_list(make_id_range(1, 129))
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'interleaved truncation does not age')
    cur_objs = {}
    check(scars_rt.scan_impacts(game, tracker, drv) == 0, 'complete absence 2 clears 405')
    cur_objs = { make_ground_shell(405, -200, 400) }
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, '405 counts after 2 real absences')
end

local function test_spell_scanner_two_gen_bounds()
    local drv, env, box = make_open_scan_driver('DF_TWOGEN_B')
    local tracker = scars_rt.new_impact_tracker()
    local cur_objs = {}
    local game = make_spell_game(function()
        return cur_objs
    end, false)

    cur_objs = make_shell_list(make_id_range(1, 128))
    check(scars_rt.scan_impacts(game, tracker, drv) == 128, 'wave 1 records 128')
    check(count_map(tracker.live) == 128 and count_map(tracker.previous) == 0, 'wave 1 <= 128')

    cur_objs = make_shell_list(make_id_range(129, 256))
    check(scars_rt.scan_impacts(game, tracker, drv) == 128, 'wave 2 records 128')
    check(count_map(tracker.live) == 128 and count_map(tracker.previous) == 128, 'wave 2 == 2*128')

    cur_objs = make_shell_list(make_id_range(257, 384))
    check(scars_rt.scan_impacts(game, tracker, drv) == 128, 'wave 3 records 128')
    check(
        count_map(tracker.live) == 128 and count_map(tracker.previous) == 128,
        'total tracked strictly bounded <= 2*128'
    )
    check(tracker.previous[1] == nil and tracker.previous[129] ~= nil, 'wave 1 aged, wave 2 kept')

    cur_objs = make_shell_list({ 1, 129 })
    check(scars_rt.scan_impacts(game, tracker, drv) == 1, 'id 1 recounts, id 129 dedupes')

    -- Verify attach close_driver clears both live and previous generations.
    local field = { region = 32, depth = 1, frame = 'standard', era = 1916, month = 6 }
    local attach_objs = { make_ground_shell(701, 200, 200) }
    local attach_game = make_spell_game(function()
        return attach_objs
    end, false)
    local spec = make_simple_attach_spec(env, box, attach_game, field, { ticket = 'DF_TWOGEN_B' })
    local ctrl = scars_rt.attach(spec)
    ctrl.on_phase('GAME_PHASE_TACTICAL_PRE_BATTLE')
    ctrl.on_phase('GAME_PHASE_TACTICAL_BATTLE')
    check(ctrl.on_tick() == 1, 'attach records 701')
    attach_objs = {}
    check(ctrl.on_tick() == 0 and ctrl.stats().scanner.previous_count == 1, 'attach tracks previous')
    ctrl.close()
    local st = ctrl.stats().scanner
    check(st.live_count == 0 and st.previous_count == 0, 'attach close clears both generations')
end

-- Use the same survey and banks as the campaign, not the legacy trial's routes.
local function campaign_strip(region)
    local root = 'mod/Data/luaversions/current/lua/V2/'
    local env = make_standing_env({})
    local fields = dofile(root .. 'Mechanics/V2_CampaignFields.lua')
    env.depthData = fields(dofile(root .. 'Mechanics/depthData.lua'))
    env.depth = dofile(root .. 'Mechanics/depth.lua')
    env.frontier = dofile(root .. 'Frontier.lua')
    env.carry = carry
    env.carryData = dofile(root .. 'Mechanics/carryData.lua')
    local function field(level)
        local map = assert(env.depth.field(env.depthData, region, level, 16, 0))
        return carry.battle(env.carryData, map, 16, 0, util)
    end
    return env, field
end

local function fight_strip(env, field, saved, ticket, points, missed)
    local box = make_kv_mailbox(320, 16384)
    if saved and not missed then
        scars_rt.standing_publish(env, box.api, ticket, saved)
    end
    local battle = assert(scars_rt.open(env, { link = box.api, ticket = ticket, field = field }))
    check(battle.on_begin(), 'shared field opened')
    for _, p in ipairs(points) do
        check(battle.on_impact(p[1], p[2], 4, p[3] ~= false), 'ground burst on shared field')
    end
    check(battle.on_close(), 'shared field sent')
    local packet = assert(box.store['df.sc.end'], 'missing shared strip closing packet')
    local function resume(prior)
        local state = prior and { scars = util.copy(prior) } or nil
        return scars_rt.standing_resume(env, box.api, state, ticket, 'DF_AFTER', field, 'return')
    end
    local first = resume(saved)
    box.api.KV_Set('df.sc.end', packet)
    return resume(first), battle.stats().load_mode, battle.stats().close_mode
end

local function strip_cell(grid, x, y)
    local col, row = scars.world_to_cell(grid, x, y, scarsData)
    return grid.cells[tostring(col) .. ',' .. tostring(row)]
end

local function test_strip_both_ways()
    local env, field = campaign_strip(40)
    local hits = { { 0, -11200 }, { 0, 0 }, { 0, 11200 } }
    local saved = fight_strip(env, field(2), nil, 'DF_CENTRE', hits)
    local book = scars.open_book(saved, scarsData)
    for level = 1, 3 do
        local grid = assert(scars.resolve_field(book, 40, level))
        check(grid.world_row_offset == (level - 1) * 14, 'one absolute row per piece of ground')
        local middle = level == 2
        check(grid.battles == (middle and 1 or 0), 'no invented adjacent battles')
        check(count_grid_cells(grid) == (middle and 3 or 1), 'only the common strip travels')
        local cell = strip_cell(grid, 0, (2 - level) * 11200)
        check(cell.shell == 1 and cell.wood > 0, 'duplicate delivery adds nothing')
    end
    check(not scars.resolve_field(book, 40, 4), 'no jump across a field')
    local again, mode = fight_strip(env, field(3), saved, 'DF_MAUREPAS', { { 0, -11200 } })
    check(mode == 'matched', 'published neighbour survives a fresh tactical session')
    local middle = assert(scars.resolve_field(scars.open_book(again, scarsData), 40, 2))
    check(middle.battles == 1 and count_grid_cells(middle) == 3, 'keep centre and other bank')
    check(strip_cell(middle, 0, 11200).shell == 2, 'return fire updates the same soil')
end

local function test_strip_directions()
    for _, route in ipairs({ { 19, -14 }, { 62, 12 } }) do
        local region, rows = route[1], route[2]
        local env, field = campaign_strip(region)
        local y = rows * 800
        local saved = fight_strip(env, field(1), nil, 'DF_DEPTH', { { 0, y } })
        local next_grid = assert(scars.resolve_field(scars.open_book(saved, scarsData), region, 2))
        check(next_grid.world_row_offset == rows and strip_cell(next_grid, 0, -y), 'signed advance')
        local back = fight_strip(env, field(2), saved, 'DF_BACK', { { 0, -y } })
        local first = assert(scars.resolve_field(scars.open_book(back, scarsData), region, 1))
        check(strip_cell(first, 0, y).shell == 2, 'withdrawal on the same strip')
    end
end

local function test_strip_transport_miss()
    local env, field = campaign_strip(40)
    local hits = { { 0, 11200 }, { 3200, 11200 }, { 0, 0 } }
    local saved = fight_strip(env, field(2), nil, 'DF_BEFORE', hits)
    local back = fight_strip(env, field(3), saved, 'DF_MISS', { { 0, -11200 } }, true)
    local book = scars.open_book(back, scarsData)
    local middle = assert(scars.resolve_field(book, 40, 2))
    check(count_grid_cells(middle) == 3 and middle.battles == 1, 'transport miss keeps old ground')
    check(strip_cell(middle, 0, 11200).shell == 2, 'only one return hit')
    check(strip_cell(middle, 3200, 11200).shell == 1, 'unseen hits not duplicated')
    local empty = fight_strip(env, field(3), back, 'DF_NONE', {}, true)
    local kept = assert(scars.resolve_field(scars.open_book(empty, scarsData), 40, 2))
    check(strip_cell(kept, 0, 11200).shell == 2, 'empty delta keeps old strip')
end

local function test_strip_placement_and_clearing()
    local env, field = campaign_strip(62)
    local saved = fight_strip(env, field(1), nil, 'DF_ONE', { { 0, 9600 }, { 0, 9600 } })
    local book = scars.open_book(saved, scarsData)
    local near = assert(scars.resolve_field(book, 62, 1))
    local far = assert(scars.resolve_field(book, 62, 2))
    local left = scars.plan_placements(near, scarsData)
    local right = scars.plan_placements(far, scarsData)
    for _, k in ipairs({ 'patches', 'craters', 'woods' }) do
        local a = assert(left[k][1], 'missing near ' .. k)
        local b = assert(right[k][1], 'missing far ' .. k)
        check(a.x == b.x and a.y == b.y + 19200 and a.angle == b.angle, 'same mark on both banks')
    end
    local more = fight_strip(env, field(1), saved, 'DF_TWO', { { 0, 0 } })
    local box = make_kv_mailbox(320, 16384)
    far.cells = {}
    local packet = assert(scars.encode_grid(far, scarsData))
    box.api.KV_Set('df.sc.end', assert(scars_rt.encode_kv('DF_CLEAR', packet, scarsData, 'replace')))
    local state = { scars = more }
    local fresh = scars_rt.standing_resume(env, box.api, state, 'DF_CLEAR', 'DF_NEXT', field(2), 'return')
    local loaded = scars.open_book(fresh, scarsData)
    check(not scars.resolve_field(loaded, 62, 2), 'matched empty closing cleared')
    local kept = assert(scars.resolve_field(loaded, 62, 1))
    check(count_grid_cells(kept) == 1 and strip_cell(kept, 0, 0), 'matched empty clears only shared ground')
end

local function test_strip_isolation()
    local env, field = campaign_strip(40)
    local source = field(2)
    source.awayX = source.awayX + 160
    local saved = fight_strip(env, source, nil, 'DF_GAP', { { 0, 11200 }, { 0, -11200 } })
    local book = scars.open_book(saved, scarsData)
    check(scars.resolve_field(book, 40, 2), 'keep local closing even when a bank is wrong')
    check(not scars.resolve_field(book, 40, 3), 'no propagation across an unproven bank')
    check(scars.resolve_field(book, 40, 1), 'a bad neighbour cannot suppress a good one')
    env.depthData.fixedBanks = false
    local old = fight_strip(env, field(2), nil, 'DF_OLD', { { 0, 11200 } })
    env.depthData.fixedBanks = true
    for _, missed in ipairs({ false, true }) do
        local reload = fight_strip(env, field(2), old, 'DF_LEGACY', { { 0, 11200 } }, missed)
        local loaded = scars.open_book(reload, scarsData)
        local local_grid = assert(scars.resolve_field(loaded, 40, 2))
        check(strip_cell(local_grid, 0, 11200).shell == 2, 'local legacy marks still accrue')
        check(not scars.resolve_field(loaded, 40, 3), 'do not move a legacy grid onto a new lattice')
    end
end

local function test_quiet_calendar()
    local env, field = campaign_strip(40)
    local box = make_kv_mailbox(320, 16384)
    local saved = fight_strip(env, field(2), nil, 'DF_LAST', { { 0, 11200, false } })
    check(not saved.date, 'no campaign clock by default')
    saved.date = { round = 41, year = 1916, month = 5 }
    local state = { scars = saved, ticket = 'DF_TURN' }
    local function quiet()
        return scars_rt.standing_quiet(env, box.api, state, false, false)
    end
    env.scar_date = { round = 18, year = 1916, month = 5 }
    box.api.KV_Set('df.in', state.ticket)
    box.api.KV_Set('df.hg.b1', 'flags')
    box.api.KV_Set('df.g.1', 'works')
    local ok, sent = quiet()
    check(ok and sent == 1 and state.scars.date.round == 18, 'bad anchor reset without losing fields')
    local same = state.scars
    local wire = box.store['df.sc.b1']
    check(wire:match('^DF_TURN:clock\n'), 'calendar carried on the ticket header')
    check(not quiet() and same == state.scars, 'duplicate month ignored')
    env.scar_date.month = 6
    check(not quiet() and same.date.month == 5, 'torn date ignored, detached anchor')
    env.scar_date = { round = 17, year = 1916, month = 4 }
    check(not quiet(), 'backwards signal ignored')
    env.scar_date = { round = 25, year = 1916, month = 12 }
    check(quiet() and box.store['df.sc.b1'] ~= wire, 'seven quiet months change the opening')
    local book = scars.open_book(state.scars, scarsData)
    local aged = assert(scars.resolve_field(book, 40, 3))
    check(strip_cell(aged, 0, -11200).quiet == 7, 'adjacent strip aged once')
    local battle = assert(scars_rt.open(env, { link = box.api, ticket = state.ticket, field = field(2) }))
    check(strip_cell(battle.snapshot(), 0, 11200).fresh == 1, 'new opening reads faded marks')
    env.scar_date = { round = 30, year = 1917, month = 5 }
    check(quiet() and not box.store['df.sc.b1'], 'light shelling gone after twelve months')
    check(not next(state.scars.fields) and state.scars.deliveries, 'empty fields keep delivery history')
    check(box.store['df.in'] == state.ticket and box.store['df.hg.b1'] == 'flags', 'ticket and flags intact')
    check(box.store['df.g.1'] == 'works', 'works intact')
end

local function test_pending_calendar()
    local env, field = campaign_strip(40)
    local box = make_kv_mailbox(320, 16384)
    env.scar_date = { round = 25, year = 1916, month = 12 }
    local saved = fight_strip(env, field(2), nil, 'DF_DEC', { { 0, 0 } })
    local state = { scars = saved, ticket = 'DF_JAN' }
    local function blocked(pending, returning)
        check(not scars_rt.standing_quiet(env, box.api, state, pending, returning), 'quiet refresh refused')
        check(state.scars == saved and not box.store['df.sc.b1'], 'no change to book or transport')
    end
    env.scar_date = { round = 26, year = 1917, month = 1 }
    blocked(false, false)
    box.api.KV_Set('df.in', 'DF_OTHER')
    blocked(false, false)
    box.api.KV_Set('df.in', state.ticket)
    blocked(true, false)
    blocked(false, true)
    blocked(false, nil)
    blocked(nil, false)
    for _, key in ipairs({
        'df.begin',
        'df.begin.2',
        'df.end',
        'df.end.2',
        'df.field',
        'df.skipped',
        'df.hg.end',
        'df.sc.end',
    }) do
        box.api.KV_Set(key, 'unconsumed')
        blocked(false, false)
        check(box.store[key] == 'unconsumed', 'never delete a pending return')
        box.api.KV_Del(key)
    end
    local read = box.api.KV_Get
    box.api.KV_Get = function(name)
        if name == 'df.sc.end' then
            return nil, 'unavailable'
        end
        return read(name)
    end
    blocked(false, false)
    for _, missed in ipairs({ false, true }) do
        local fresh = fight_strip(env, field(3), saved, 'DF_JAN', { { 0, -11200 } }, missed)
        local book = scars.open_book(fresh, scarsData)
        local near = assert(scars.resolve_field(book, 40, 2))
        local far = assert(scars.resolve_field(book, 40, 3))
        check(book.date.round == 26 and strip_cell(near, 0, 0).quiet == 1, 'deferred turn ages old ground')
        check(strip_cell(near, 0, 11200).quiet == 0, 'new mirrored damage not aged')
        check(strip_cell(far, 0, -11200).quiet == 0, 'same-ticket replay leaves battle damage fresh')
    end
end

local function test_dated_opening()
    local env, field = campaign_strip(40)
    env.scar_date = { round = 25, year = 1916, month = 12 }
    local hits = { { 0, 11200 }, { 0, 11200 }, { 0, 11200 } }
    local saved = fight_strip(env, field(2), nil, 'DF_DEC1', hits)
    saved = fight_strip(env, field(2), saved, 'DF_DEC2', hits)
    saved = fight_strip(env, field(2), saved, 'DF_DEC3', { { 0, 11200 }, { 3200, 11200 } })
    env.scar_date = { round = 26, year = 1917, month = 1 }
    for _, points in ipairs({ {}, { { 0, -11200 } } }) do
        local result, opened, closed = fight_strip(env, field(3), saved, 'DF_JAN', points)
        check(opened == 'matched' and closed == 'delta', 'dated display, new impacts only')
        local book = scars.open_book(result, scarsData)
        for level = 2, 3 do
            local grid = assert(scars.resolve_field(book, 40, level))
            local y = level == 2 and 11200 or -11200
            local untouched = strip_cell(grid, 3200, y)
            local churned = strip_cell(grid, 0, y)
            check(untouched.shell == 1 and untouched.quiet == 1, 'no replay or rollback on either bank')
            check(churned.shell == 7 and churned.quiet == 1 - #points, 'even saturated hits reset quiet')
        end
    end
end

local function test_gap_over_summer()
    local grid = assert(scars.new_grid(32, 1, 'standard', scarsData))
    grid = scars.record_battle(grid, { { x = 0, y = 0, weight = 12, in_wood = true } }, {}, scarsData)
    local book = scars.open_book(nil, scarsData)
    assert(scars.apply_closing_record(book, 32, 1, grid, 'DF_WOOD', scarsData))
    local bare = assert(scars.new_grid(32, 2, 'standard', scarsData))
    local light = scars.record_battle(bare, { { x = 0, y = 0, weight = 1 } }, {}, scarsData)
    assert(scars.apply_closing_record(book, 32, 2, light, 'DF_LIGHT', scarsData))
    check(scars.advance_book(book, { round = 18, year = 1916, month = 5 }, scarsData), 'date old save')
    check(scars.advance_book(book, { round = 37, year = 1917, month = 12 }, scarsData), 'skip summer')
    check(scars.resolve_field(book, 32, 2) == nil, 'faded field releases its old offset before saving')
    local _, why = scars.apply_closing_record(book, 32, 2, light, 'DF_LIGHT', scarsData)
    check(why == 'duplicate', 'an old delivery cannot restore the faded marks')
    local cell = strip_cell(assert(scars.resolve_field(book, 32, 1)), 0, 0)
    check(cell.scrub == 1 and cell.wood == 3 and cell.shell == 2, 'scrub but no regrown canopy')
end

test_quiet_calendar()
test_pending_calendar()
test_dated_opening()
test_gap_over_summer()
test_strip_both_ways()
test_strip_directions()
test_strip_transport_miss()
test_strip_isolation()
test_strip_placement_and_clearing()
test_coexistence_with_full_16384b_works_and_hg()
test_fault_isolation_and_refusals()
test_shift_age_and_year_transitions()
test_old_save_without_scars_field()
test_shared_kv_paused_bucket_and_delta_merge()
test_shared_kv_trailing_bucket_damaged_tag_and_replace()
test_shared_kv_313_zero_bucket_pause()
test_merge_delta_saturation_fresh_and_wood()
test_stale_buckets_reclaimed_before_headroom_probe()
test_single_pass_headroom_and_inplace_replace()
test_headroom_preserved_through_partial_failures()
test_season_and_forbidden_forwarding()
test_declined_hooks_and_invalid_field()
test_spell_scanner_filters_reuse_and_bounds()
test_spell_scanner_truncation_rotation_and_transient_read_fail()
test_spell_scanner_p265h_dips_and_ignored_objects()
test_spell_scanner_two_gen_same_id_and_failures()
test_spell_scanner_two_gen_bounds()
test_attach_battle1_to_battle2_matched_return()
test_attach_stale_ticket_advance_and_reload()
test_attach_peek_ticket_and_phase_guards()
test_attach_cache_slot_and_failure_guards()
test_attach_enabled_gate_and_battle_timers()
test_first_field_three_way_cache_and_timer()
test_first_field_fallbacks_and_gates()
test_host_boundary_id_cap_wrap_order_and_drain_impacts()
test_opening_batch_void_on_refusal()
test_opening_batch_nonempty_to_empty_clear()
print('test_scars_runtime: PASS')
