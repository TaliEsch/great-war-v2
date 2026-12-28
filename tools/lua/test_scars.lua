-- Offline Lua 5.1 verification for V2/Mechanics/scars.lua and scarsData.lua (including V2/Core + V2/Store).
local _, check = dofile('tools/lua/harness.lua')
local data = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scarsData.lua'))
local scars = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scars.lua'))
local util = assert(dofile('mod/Data/luaversions/current/lua/V2/Util.lua'))
local core = assert(dofile('mod/Data/luaversions/current/lua/V2/Core.lua'))
local store = assert(dofile('mod/Data/luaversions/current/lua/V2/Store.lua'))
local config = assert(dofile('mod/Data/luaversions/current/lua/V2/Config.lua'))
local log_mod = assert(dofile('mod/Data/luaversions/current/lua/V2/Log.lua'))

local function test_pack_unpack_and_keys()
    check(scars.address(32, 2) == '32:2', 'canonical field address')
    check(scars.kv_key(32, 2, data) == 'df.sc.32.2', 'kv mailbox key')
    local samples = {
        { shell = 0, wood = 0, dead = 0, fresh = 0, bias = 0, quiet = 0, scrub = 0 },
        { shell = 7, wood = 3, dead = 3, fresh = 3, bias = 3, quiet = 15, scrub = 1 },
        { shell = 4, wood = 2, dead = 1, fresh = 2, bias = 2, quiet = 9, scrub = 0 },
        { shell = 1, wood = 3, dead = 0, fresh = 1, bias = 1, quiet = 14, scrub = 1 },
    }
    for i = 1, #samples do
        local s = samples[i]
        local w = scars.pack_cell(s)
        check(w >= 0 and w <= 65535, 'fits uint16')
        local u = scars.unpack_cell(w)
        check(
            u.shell == s.shell
                and u.wood == s.wood
                and u.dead == s.dead
                and u.fresh == s.fresh
                and u.bias == s.bias
                and u.quiet == s.quiet
                and u.scrub == s.scrub,
            'exact 16-bit cell roundtrip'
        )
    end
end

local function test_record_age_monthly_equivalence_and_years()
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1914 }))
    -- NaN/non-finite/non-positive inputs and sub-threshold weights must not poison or leave empty cells.
    local nan = 0 / 0
    check(scars.world_to_cell(g, nan, 0, data) == nil, 'rejects NaN world coordinates')
    local g_noop = scars.record_battle(g, {
        { x = nan, y = 0, weight = 5 },
        { x = 0, y = 0, weight = -4 },
        { x = 0, y = 0, weight = 0 },
        { x = 0, y = 0, weight = 0.5 },
    }, { { x = 0, y = 0, count = -3, side = 'F1' }, { x = 0, y = 0, count = nan, side = 'F2' } }, data)
    check(next(g_noop.cells) == nil, 'ignores invalid inputs and prunes empty cells')

    -- Battle 1 (F1 deaths) + Battle 2 (F2 deaths) merge bias 1 + 2 -> 3 (mixed).
    local impacts = {}
    for i = 1, 12 do
        impacts[i] = { x = 1000, y = 2000, weight = 1, in_wood = true }
    end
    g = scars.record_battle(g, impacts, { { x = 1000, y = 2000, count = 4, side = 'F1' } }, data, { month = 4 })
    local c1, r1 = scars.world_to_cell(g, 1000, 2000, data)
    local key1 = c1 .. ',' .. r1
    check(g.cells[key1].bias == 1 and g.cells[key1].shell == 3, 'battle 1 F1 bias and shell=3')
    local g_mix = scars.record_battle(
        g,
        { { x = -3000, y = 0, weight = 1 } },
        { { x = 1000, y = 2000, count = 3, side = 'F2' } },
        data,
        { month = 5 }
    )
    local c_light, r_light = scars.world_to_cell(g_mix, -3000, 0, data)
    local key_light = c_light .. ',' .. r_light
    check(g_mix.cells[key1].bias == 3, 'cross-battle F1+F2 deaths merge into mixed bias=3')
    check(g_mix.cells[key_light].shell == 1, 'light shelling cell=1')

    -- Monthly step equivalence: 15x1 monthly ticks == single 15-month tick; heavy shelling stays >= 2!
    local stepped = g_mix
    for _ = 1, 15 do
        stepped = scars.age_grid(stepped, 1, 'Summer', data)
    end
    local jumped = scars.age_grid(g_mix, 15, 'Summer', data)
    local sc, jc = stepped.cells[key1], jumped.cells[key1]
    check(
        sc.shell == 2 and jc.shell == 2 and sc.wood == 3 and sc.scrub == 1 and sc.fresh == 0,
        'repeated monthly ageing preserves heavy shell floor=2 and matches multi-month jump'
    )
    check(stepped.cells[key_light] == nil and jumped.cells[key_light] == nil, 'light craters fade at month 12')

    -- Crossing 1914 -> 1918 preserves destroyed woods and applies baked_baseline anti-doubling.
    local y18 = scars.transition_year(stepped, 1918, 2)
    check(y18.era == 1918 and y18.baked_baseline == 2 and y18.cells[key1].wood == 3, 'year transition')
    local plan_baked = scars.plan_placements(y18, data, { campaign_seed = 42, profile = 'normal' })
    check(#plan_baked.patches == 0 and #plan_baked.woods == 1, 'baked_baseline prevents crater doubling')

    -- Late-start 1916 historical seed applies only to empty Depth-1 fronts.
    local d1 = assert(scars.new_grid(32, 1, 'standard', data, { era = 1916 }))
    check(next(scars.apply_historical_seed(d1, 1916, data).cells) ~= nil, '1916 depth-1 receives seed')
    local d2 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    check(next(scars.apply_historical_seed(d2, 1916, data).cells) == nil, 'depth-2 stays clean')
end

local function test_signed_shifts_non_doubling_and_guards()
    -- Standard frame (+22400 = 14 rows) advance Bezonvaux (depth 2) -> Ornes (depth 3) -> return (depth 2).
    local b = assert(scars.new_grid(32, 2, 'standard', data, { world_row_offset = 0 }))
    b = scars.record_battle(b, {
        { x = 2000, y = 10000, weight = 12, in_wood = true },
        { x = -2000, y = -8000, weight = 6, in_wood = false },
        { x = 4000, y = 10000, weight = 1, in_wood = false }, -- light overlap cell that will fade on Ornes
    }, { { x = 2000, y = 10000, count = 4, side = 'F1' } }, data, { month = 10 })
    local c_ov, r_ov = scars.world_to_cell(b, 2000, 10000, data)
    local c_fade, r_fade = scars.world_to_cell(b, 4000, 10000, data)
    check(r_ov >= 14, 'overlap point sits in northern rows >= 14')

    local ornes = assert(scars.shift_grid(b, 32, 3, 'standard', 22400, data))
    check(ornes.world_row_offset == 14 and ornes.front_passed == true, '14-row offset & front_passed')
    local ocell = ornes.cells[c_ov .. ',' .. (r_ov - 14)]
    check(ocell and ocell.shell == 3 and ocell.wood == 3 and ocell.dead == 2, 'overlap shifted losslessly')

    -- Age Ornes 12 months so the light overlap cell fades, then return to Bezonvaux (-22400).
    local ornes_aged = scars.age_grid(ornes, 12, 'Summer', data)
    local back = assert(scars.shift_grid(ornes_aged, 32, 2, 'standard', -22400, data, b))
    local c_re, r_re = scars.world_to_cell(back, -2000, -8000, data)
    check(back.cells[c_re .. ',' .. r_re].shell == 2, 'non-overlapped rear preserved on return')
    check(back.cells[c_ov .. ',' .. r_ov].dead == 2, 'casualties not doubled across advance-and-return')
    check(back.cells[c_fade .. ',' .. r_fade] == nil, 'stale faded cell cleared from overlap strip on return')

    -- Compact frame (+19200 / -19200 = +-12 rows) forward and reverse roundtrip.
    local comp = assert(scars.new_grid(50, 1, 'compact', data, { world_row_offset = 0 }))
    comp = scars.record_battle(comp, { { x = 0, y = 10000, weight = 5 } }, {}, data)
    local cc, cr = scars.world_to_cell(comp, 0, 10000, data)
    local comp_next = assert(scars.shift_grid(comp, 50, 2, 'compact', 19200, data))
    check(
        comp_next.world_row_offset == 12 and comp_next.cells[cc .. ',' .. (cr - 12)].shell == 2,
        'compact +12'
    )
    local comp_back = assert(scars.shift_grid(comp_next, 50, 1, 'compact', -19200, data, comp))
    check(
        comp_back.world_row_offset == 0 and comp_back.cells[cc .. ',' .. cr].shell == 2,
        'compact -12 reverse'
    )

    -- Fresh south-advancing compact shift (-19200 u = -12 rows, e.g. Calais/Provins) and north return.
    local south = assert(scars.new_grid(41, 1, 'compact', data, { world_row_offset = 0 }))
    south = scars.record_battle(south, { { x = 0, y = -10000, weight = 5 } }, {}, data)
    local sc_c, sc_r = scars.world_to_cell(south, 0, -10000, data)
    check(sc_r <= 5, 'south-advance point sits in southern rows <= 5')
    local south_next = assert(scars.shift_grid(south, 41, 2, 'compact', -19200, data))
    check(
        south_next.world_row_offset == -12 and south_next.cells[sc_c .. ',' .. (sc_r + 12)].shell == 2,
        'fresh south-advancing -19200 compact shift preserves southern strip'
    )
    local south_back = assert(scars.shift_grid(south_next, 41, 1, 'compact', 19200, data, south))
    check(
        south_back.world_row_offset == 0 and south_back.cells[sc_c .. ',' .. sc_r].shell == 2,
        'north return +19200 restores original row cleanly'
    )

    -- Strict geographic, depth, frame, shift, and existing_target mismatch refusals.
    local bad_r, why_r = scars.shift_grid(b, 19, 3, 'standard', 22400, data)
    check(bad_r == nil and why_r == 'geo_mismatch_region', 'refuses cross-region transfer')
    local bad_d, why_d = scars.shift_grid(b, 32, 4, 'standard', 22400, data)
    check(bad_d == nil and why_d == 'geo_mismatch_depth', 'refuses non-adjacent depth transfer')
    local bad_f, why_f = scars.shift_grid(b, 32, 3, 'compact', 22400, data)
    check(bad_f == nil and why_f == 'geo_mismatch_frame', 'refuses cross-frame transfer')
    local bad_s, why_s = scars.shift_grid(b, 32, 3, 'standard', 19200, data)
    check(bad_s == nil and why_s == 'geo_mismatch_shift', 'refuses wrong shift magnitude')
    local bad_off = assert(scars.new_grid(32, 2, 'standard', data, { world_row_offset = 7 }))
    local bad_e, why_e = scars.shift_grid(ornes, 32, 2, 'standard', -22400, data, bad_off)
    check(bad_e == nil and why_e == 'geo_mismatch_existing', 'refuses existing_target offset mismatch')
end

local function test_chunked_save_strict_decode_and_fault_isolation()
    -- Multi-cell grid (>250 B flat packet) must split into <=120 B chunks that pass V2/Util.copy!
    local big = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local impacts = {}
    for x = -8000, 8000, 1600 do
        for y = -8000, 8000, 3200 do
            impacts[#impacts + 1] = { x = x, y = y, weight = 12, in_wood = true }
        end
    end
    big = scars.record_battle(big, impacts, { { x = 800, y = 1200, count = 5, side = 'F2' } }, data)
    local flat = assert(scars.encode_grid(big, data))
    check(#flat > 253, 'flat packet exceeds build-17044257 single-string autosave limit')

    local g2 = assert(scars.new_grid(19, 1, 'wide', data, { era = 1916 }))
    g2 = scars.record_battle(g2, { { x = -1200, y = 400, weight = 6 } }, {}, data)
    local saved = scars.save_book({ version = 1, fields = { ['32:2'] = big, ['19:1'] = g2 } }, data)

    -- Every saved string chunk is <= 120 B and V2/Util.copy accepts the entire saved table cleanly.
    check(#saved.fields['32:2'] >= 3, 'multi-cell field stored as multiple short chunks')
    for i = 1, #saved.fields['32:2'] do
        check(#saved.fields['32:2'][i] <= data.save_chunk_bytes, 'each saved chunk <= 120 B')
    end
    local copied = util.copy(saved)
    check(copied.version == 1 and #copied.fields['32:2'] == #saved.fields['32:2'], 'passes V2/Util.copy')

    -- Old save (nil) opens cleanly.
    local old = scars.open_book(nil, data)
    check(old.version == 1 and next(old.fields) == nil, 'old save loads cleanly')

    -- Per-field fault isolation: corrupting 19:1 drops only 19:1; healthy 32:2 survives.
    local dropped = {}
    copied.fields['19:1'] = { 'SCAR1:bad:checksum:00000000' }
    local book = scars.open_book(copied, data, function(addr, reason)
        dropped[addr] = reason
    end)
    check(book.fields['32:2'] ~= nil and book.fields['19:1'] == nil, 'drops only damaged field')
    check(dropped['19:1'] == 'bad_checksum', 'reports bad_checksum on dropped field')
    check(assert(scars.encode_grid(book.fields['32:2'], data)) == flat, 'chunk roundtrip byte-exact')

    -- Battle-count-agnostic last-closing-record lookup by actual (region, depth), with clean nil fallback.
    check(
        scars.resolve_field(book, 32, 2) == book.fields['32:2'],
        'resolves last closing record by region/depth'
    )
    check(scars.resolve_field(book, 19, 1) == nil, 'dropped field falls back cleanly to nil')
    check(scars.resolve_field(nil, 32, 2) == nil, 'nil book falls back cleanly to nil')
    local high_count = scars.copy_grid(book.fields['32:2'])
    high_count.battles = 99
    local high_book = { version = 1, fields = { ['32:2'] = high_count } }
    check(scars.resolve_field(high_book, 32, 2) == high_count, 'never refuses return over battle_count')

    -- Strict decode rejects signed hex and out-of-range headers even with valid checksums,
    -- and open_book enforces max_fields deterministically in sorted order with on_drop notification.
    local bad_hex = flat:sub(1, -17) .. '-1000001' .. flat:sub(-9)
    local g_bad, why_bad = scars.decode_grid(bad_hex, data)
    check(g_bad == nil and (why_bad == 'bad_checksum' or why_bad == 'bad_cells'), 'rejects signed hex')
    local cap_drops = {}
    local cap_data = util.copy(data)
    cap_data.max_fields = 1
    local cap_book = scars.open_book(saved, cap_data, function(addr, reason)
        cap_drops[addr] = reason
    end)
    check(cap_book.fields['19:1'] ~= nil and cap_book.fields['32:2'] == nil, 'sorted deterministic cap')
    check(cap_drops['32:2'] == 'cap_exceeded', 'notifies on_drop on cap overflow')
end

local function test_picture1_ground_and_woods_default()
    -- Picture 1 distribution rule: 3x3 fought core gets churned patches in all 9 cells, while
    -- single shell holes appear ONLY on the 8 outer edge cells (never the interior center cell)
    -- plus any eff_shell == 1 fringe cell. Default plan_placements emits ground + woods ONLY.
    local p1 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local p1_impacts, p1_deaths = {}, {}
    for x = -1600, 1600, 1600 do
        for y = -1600, 1600, 1600 do
            p1_impacts[#p1_impacts + 1] = { x = x, y = y, weight = 14, in_wood = true }
            p1_deaths[#p1_deaths + 1] = { x = x, y = y, count = 6, side = 'F1' }
        end
    end
    p1_impacts[#p1_impacts + 1] = { x = 6400, y = 0, weight = 1, in_wood = false }
    p1 = scars.record_battle(p1, p1_impacts, p1_deaths, data, { month = 6 })
    local center_c, center_r = scars.world_to_cell(p1, 0, 0, data)
    local fringe_c, fringe_r = scars.world_to_cell(p1, 6400, 0, data)
    local p1_default = scars.plan_placements(p1, data, { campaign_seed = 19, profile = 'normal' })
    check(#p1_default.patches == 9, 'churned patches cover all 9 core fought cells only')
    check(#p1_default.craters == 9, 'single shell holes on 8 outer edge cells + 1 fringe cell only')
    check(#p1_default.woods == 9, 'woods planned for all 9 shelled wood cells')
    check(
        #p1_default.remains == 0
            and #p1_default.graves == 0
            and #p1_default.debris == 0
            and #p1_default.wrecks == 0,
        'unapproved fallen/wrecks/crosses gated off by default'
    )
    local saw_fringe_crater = false
    for i = 1, #p1_default.craters do
        local cr = p1_default.craters[i]
        check(not (cr.c == center_c and cr.r == center_r), 'no single crater in interior core cell')
        if cr.c == fringe_c and cr.r == fringe_r then
            saw_fringe_crater = true
        end
    end
    check(saw_fringe_crater, 'light fringe cell receives single shell hole only')
    for i = 1, #p1_default.patches do
        local pt = p1_default.patches[i]
        check(not (pt.c == fringe_c and pt.r == fringe_r), 'light fringe cell gets no churned patch')
    end
end

local function test_interior_light_wear_not_edge()
    -- Low intensity alone is NOT an edge: an interior eff_shell == 1 cell surrounded on all 4 sides
    -- by shelled cells must receive 0 edge craters and 0 brown churned patches, while an isolated
    -- eff_shell == 1 cell bordering clean ground gets 1 single shell hole and 0 churned patches.
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local impacts = {}
    for x = -1600, 1600, 1600 do
        for y = -1600, 1600, 1600 do
            local w = (x == 0 and y == 0) and 1 or 14
            impacts[#impacts + 1] = { x = x, y = y, weight = w, in_wood = false }
        end
    end
    impacts[#impacts + 1] = { x = 6400, y = 0, weight = 1, in_wood = false }
    g = scars.record_battle(g, impacts, {}, data, { month = 6 })
    local mid_c, mid_r = scars.world_to_cell(g, 0, 0, data)
    local iso_c, iso_r = scars.world_to_cell(g, 6400, 0, data)
    check(g.cells[mid_c .. ',' .. mid_r].shell == 1, 'surrounded interior cell has shell=1')
    local plan = scars.plan_placements(g, data, { campaign_seed = 23, profile = 'normal' })
    check(#plan.patches == 8, 'only the 8 heavy ring cells get brown churned patches')
    check(#plan.craters == 9, '8 outer heavy edge cells + 1 isolated light cell get single holes')
    for i = 1, #plan.craters do
        local cr = plan.craters[i]
        check(not (cr.c == mid_c and cr.r == mid_r), 'surrounded light cell gets zero edge craters')
    end
    local iso_hit = false
    for i = 1, #plan.craters do
        if plan.craters[i].c == iso_c and plan.craters[i].r == iso_r then
            iso_hit = true
        end
    end
    check(iso_hit, 'isolated light skirmish cell bordering clean ground gets single shell hole')
end

local function test_repeated_returns_zeroing_and_duplicate_delivery()
    -- Start from an old nil save, apply closing records across repeated returns, reject mismatched/corrupt,
    -- ignore duplicate delivery IDs, never refuse on battle_count, and let an empty closing record zero stale damage.
    local book = scars.open_book(nil, data)
    check(scars.resolve_field(book, 32, 2) == nil, 'old nil save starts clean')

    local b1 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    b1 = scars.record_battle(b1, { { x = 0, y = 0, weight = 12 } }, {}, data, { month = 1 })
    local pkt1 = assert(scars.encode_grid(b1, data))
    local ok1, st1 = scars.apply_closing_record(book, 32, 2, pkt1, 'deliv-1', data)
    check(ok1 and st1 == 'applied' and scars.resolve_field(book, 32, 2) ~= nil, 'first closing record applied')

    -- Duplicate delivery ID is ignored cleanly.
    local ok_dup, st_dup = scars.apply_closing_record(book, 32, 2, pkt1, 'deliv-1', data)
    check(not ok_dup and st_dup == 'duplicate', 'duplicate closing delivery ignored')

    -- Mismatched (region, depth) and corrupt packets are refused without clobbering existing 32:2.
    local wrong = assert(scars.new_grid(19, 2, 'standard', data, { era = 1916 }))
    local ok_mm, st_mm =
        scars.apply_closing_record(book, 32, 2, assert(scars.encode_grid(wrong, data)), 'deliv-mm', data)
    check(not ok_mm and st_mm == 'addr_mismatch', 'mismatched region/depth closing record refused')
    local ok_cor, st_cor = scars.apply_closing_record(book, 32, 2, 'SCAR1:corrupt:00000000', 'deliv-cor', data)
    check(not ok_cor and st_cor == 'bad_checksum', 'corrupt closing record refused')
    check(scars.resolve_field(book, 32, 2) ~= nil, 'healthy 32:2 preserved after refused records')

    -- Repeated return with lower battle_count (0 < 1) still replaces 32:2 cleanly (never refuses on battle_count).
    local b2 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916, battles = 0 }))
    b2 = scars.record_battle(b2, { { x = 3200, y = 0, weight = 6 } }, {}, data, { month = 2 })
    b2.battles = 0
    local ok2, st2 =
        scars.apply_closing_record(book, 32, 2, assert(scars.encode_grid(b2, data)), 'deliv-2', data)
    check(
        ok2 and st2 == 'applied' and scars.resolve_field(book, 32, 2).battles == 0,
        'accepts return regardless of battle_count'
    )

    -- Valid empty closing record for 32:2 zeros stale damage and stays idempotent on duplicate delivery.
    local empty = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local pkt_empty = assert(scars.encode_grid(empty, data))
    local ok3, st3 = scars.apply_closing_record(book, 32, 2, pkt_empty, 'deliv-3', data)
    check(
        ok3 and st3 == 'cleared' and scars.resolve_field(book, 32, 2) == nil,
        'empty closing record zeros stale damage'
    )
    local ok3_dup, st3_dup = scars.apply_closing_record(book, 32, 2, pkt_empty, 'deliv-3', data)
    check(not ok3_dup and st3_dup == 'duplicate', 'duplicate zeroing delivery ignored')
end

local function test_placement_rear_graves_and_fifo_ring()
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local impacts, deaths = {}, {}
    for x = -10000, 10000, 1600 do
        for y = -12000, 12000, 1600 do
            impacts[#impacts + 1] = { x = x, y = y, weight = 14, in_wood = false }
            deaths[#deaths + 1] = { x = x, y = y, count = 10, side = 'F1' }
        end
    end
    g = scars.record_battle(g, impacts, deaths, data, { month = 6 })

    -- Quiet month 3 on a standing front (front_passed == false) with include_props opt-in:
    -- rear/own-trench cells get graves while no man's land cells still show remains.
    local g_q3 = scars.age_grid(g, 3, 'Winter', data)
    local p_q3 = scars.plan_placements(g_q3, data, {
        campaign_seed = 77,
        profile = 'normal',
        season = 'Winter',
        include_props = true,
        is_rear_cell = function(_, r)
            return r <= 2
        end,
    })
    check(#p_q3.graves > 0, 'rear/own-trench graves appear during quiet months 2-4 on standing front')
    check(#p_q3.remains > 0, 'standing no man land still shows remains before month 5')
    for i = 1, #p_q3.graves do
        check(p_q3.graves[i].r <= 2, 'standing-front graves restricted strictly to rear cells')
    end

    -- Quiet month 6 on standing front with no rear cells: zero graves, zero remains.
    local g_aged = scars.age_grid(g, 6, 'Winter', data)
    local p_stand = scars.plan_placements(g_aged, data, {
        campaign_seed = 77,
        profile = 'normal',
        season = 'Winter',
        include_props = true,
        forbidden = { { x = 0, y = 0, r = 2000 } },
    })
    check(#p_stand.graves == 0 and #p_stand.remains == 0, 'zero graves or remains in quiet standing NML')
    check(#p_stand.patches <= data.budgets.normal.max_patches, 'respects normal patch cap')
    check(#p_stand.wrecks <= data.budgets.normal.max_wrecks, 'respects normal wreck cap')
    for i = 1, #p_stand.patches do
        local pt = p_stand.patches[i]
        check(scars.in_render_bounds(g_aged, pt.x, pt.y), 'patch inside render bounds')
        check(pt.x * pt.x + pt.y * pt.y > 2000 * 2000, 'patch outside forbidden zone')
        check(pt.material == data.materials.mud, 'winter selects stock mud crater material')
    end

    -- Once front_passed == true (include_props opt-in), quiet graves appear up to weak budget.
    g_aged.front_passed = true
    local p_passed = scars.plan_placements(g_aged, data, {
        campaign_seed = 77,
        profile = 'weak',
        include_props = true,
    })
    local p_repeat = scars.plan_placements(g_aged, data, {
        campaign_seed = 77,
        profile = 'weak',
        include_props = true,
    })
    check(#p_passed.graves > 0 and #p_passed.graves <= data.budgets.weak.max_graves, 'front_passed graves')
    check(#p_passed.patches <= data.budgets.weak.max_patches, 'weak budget enforced')
    check(
        #p_passed.patches == #p_repeat.patches and p_passed.patches[1].x == p_repeat.patches[1].x,
        'deterministic'
    )

    -- Bounded FIFO decal ring: oldest vanishes first, never stops drawing new ones.
    local ring = scars.new_decal_ring(3)
    check(scars.fifo_push_decal(ring, { id = 1 }) == nil)
    check(scars.fifo_push_decal(ring, { id = 2 }) == nil)
    check(scars.fifo_push_decal(ring, { id = 3 }) == nil)
    local ev1 = scars.fifo_push_decal(ring, { id = 4 })
    local ev2 = scars.fifo_push_decal(ring, { id = 5 })
    check(ev1 and ev1.id == 1 and ev2 and ev2.id == 2, 'FIFO evicts oldest marks first')
    check(ring.count == 3 and ring.evicted == 2, 'ring stays capped while admitting new marks')
end

local function test_v2_core_and_store_lifecycle()
    local runtime = {
        config = util.copy(config),
        core = core,
        log = log_mod,
        store = store,
        util = util,
        modules = { { rule = scars, data = data } },
    }
    runtime.config.enabled = true
    runtime.config.effects = false
    runtime.config.receipt = false

    local root = store.start(runtime, 0, nil, false)
    check(root.slots.scars and not root.slots.scars.disabled, 'V2/Store boots scars slot cleanly')

    -- Drive battle (with duplicate delivery_id check), close (zeroing), shift, age, year, and seed events.
    core.dispatch(runtime, root, {
        kind = 'scars_battle',
        round = 0,
        payload = {
            region = 32,
            depth = 2,
            frame = 'standard',
            delivery_id = 'b-32-2-1',
            impacts = { { x = 2000, y = 10000, weight = 12, in_wood = true } },
            deaths = { { x = 2000, y = 10000, count = 4, side = 'F1' } },
            opts = { month = 1 },
        },
    })
    core.dispatch(runtime, root, {
        kind = 'scars_battle',
        round = 0,
        payload = {
            region = 32,
            depth = 2,
            frame = 'standard',
            delivery_id = 'b-32-2-1',
            impacts = { { x = 2000, y = 10000, weight = 12, in_wood = true } },
            deaths = { { x = 2000, y = 10000, count = 4, side = 'F1' } },
            opts = { month = 1 },
        },
    })
    local after_dup = scars.open_book(root.slots.scars.data.book, data)
    check(after_dup.fields['32:2'].battles == 1, 'duplicate scars_battle delivery_id does not double-count')
    core.dispatch(runtime, root, {
        kind = 'scars_shift',
        round = 0,
        payload = {
            src_region = 32,
            src_depth = 2,
            target_region = 32,
            target_depth = 3,
            target_frame = 'standard',
            signed_shift_u = 22400,
        },
    })
    core.dispatch(runtime, root, {
        kind = 'scars_age',
        round = 0,
        payload = { months = 12, season = 'Summer' },
    })
    core.dispatch(runtime, root, {
        kind = 'scars_year',
        round = 0,
        payload = { region = 32, depth = 3, new_era = 1918, baked_baseline = 2 },
    })
    core.dispatch(runtime, root, {
        kind = 'scars_seed',
        round = 0,
        payload = { region = 32, depth = 1, frame = 'standard', start_year = 1916 },
    })
    check(not root.slots.scars.disabled, 'V2/Core kept scars slot healthy across all 5 events')

    -- Reload persisted V2/Store root via util.copy and verify V2/Store.start validates cleanly.
    local reloaded = store.start(runtime, 0, util.copy(root), true)
    check(reloaded.slots.scars and not reloaded.slots.scars.disabled, 'V2/Store reload validation PASS')
    local book = scars.open_book(reloaded.slots.scars.data.book, data)
    check(
        book.fields['32:2'] ~= nil and book.fields['32:3'] ~= nil and book.fields['32:1'] ~= nil,
        'all 3 fields'
    )
    check(
        book.fields['32:3'].era == 1918 and book.fields['32:3'].baked_baseline == 2,
        'reloaded year transition'
    )

    -- Corrupting persisted slot state fails scars.valid on V2/Store load cleanly.
    local corrupt = util.copy(root)
    corrupt.slots.scars.data.book.fields['32:2'] = { 'SCAR1:tampered:00000000' }
    local ok_bad = pcall(store.start, runtime, 0, corrupt, true)
    check(not ok_bad, 'V2/Store rejects corrupt scars slot via scars.valid')

    -- scars_close with an empty closing record zeros 32:2 cleanly and survives V2/Store reload.
    local zero_pkt = assert(scars.encode_grid(assert(scars.new_grid(32, 2, 'standard', data)), data))
    core.dispatch(runtime, reloaded, {
        kind = 'scars_close',
        round = 0,
        payload = { region = 32, depth = 2, record = zero_pkt, delivery_id = 'close-zero-1' },
    })
    local after_zero = store.start(runtime, 0, util.copy(reloaded), true)
    local book_zero = scars.open_book(after_zero.slots.scars.data.book, data)
    check(
        scars.resolve_field(book_zero, 32, 2) == nil and book_zero.fields['32:3'] ~= nil,
        'scars_close zeroed only 32:2'
    )
end

test_pack_unpack_and_keys()
test_record_age_monthly_equivalence_and_years()
test_signed_shifts_non_doubling_and_guards()
test_chunked_save_strict_decode_and_fault_isolation()
test_picture1_ground_and_woods_default()
test_interior_light_wear_not_edge()
test_repeated_returns_zeroing_and_duplicate_delivery()
test_placement_rear_graves_and_fifo_ring()
test_v2_core_and_store_lifecycle()
print('test_scars: PASS')
