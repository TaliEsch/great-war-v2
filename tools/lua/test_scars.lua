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

    -- New visits without fighting start clean (no seeded late-start scars in shipped mechanics).
    local d1 = assert(scars.new_grid(32, 1, 'standard', data, { era = 1916 }))
    check(next(d1.cells) == nil and scars.apply_historical_seed == nil, 'no shipped historical seeding')
    check(scars.events.scars_seed == nil and data.historical_seeds == nil, 'no seed event or data table')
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

local function signed_packet(body)
    return body .. ':' .. assert(scars.checksum(body))
end

local function test_recomputed_checksum_negatives()
    -- Tampered headers and signed/malformed hex WITH recomputed valid checksums must hit
    -- exact 'bad_counts' and 'bad_cells' rejections (never masked by 'bad_checksum').
    local bad_headers = {
        'SCAR1:0:2:standard:0:1:1:1916:0:0:0:',
        'SCAR1:32:10:standard:0:1:1:1916:0:0:0:',
        'SCAR1:32:2:standard:0:1:1:1999:0:0:0:',
        'SCAR1:32:2:standard:0:1:1:1916:0:2:0:',
    }
    for i = 1, #bad_headers do
        local g_bad, why = scars.decode_grid(signed_packet(bad_headers[i]), data)
        check(
            g_bad == nil and why == 'bad_counts',
            'recomputed checksum rejects invalid header: ' .. bad_headers[i]
        )
    end
    local bad_cells = {
        'SCAR1:32:2:standard:0:1:1:1916:0:0:1:-1000001',
        'SCAR1:32:2:standard:0:1:1:1916:0:0:1:0000000',
        'SCAR1:32:2:standard:0:1:1:1916:0:0:1:ff000001',
    }
    for i = 1, #bad_cells do
        local g_bad, why = scars.decode_grid(signed_packet(bad_cells[i]), data)
        check(
            g_bad == nil and why == 'bad_cells',
            'recomputed checksum rejects invalid cell hex: ' .. bad_cells[i]
        )
    end
end

local function test_external_archive_many_fronts_and_late_return()
    -- External per-field archive (like GroundBook): 80 distinct fought fronts (far beyond
    -- single-root V2/Util.copy limits), zero lexical/oldest truncation, per-field util.copy safe,
    -- and late return to early front 32:2 without battle_count refusal.
    local book = scars.open_book(nil, data)
    local early = assert(scars.new_grid(32, 2, 'wide', data, { era = 1916 }))
    local early_impacts = {}
    for x = -12800, 12800, 1600 do
        for y = -14400, 14400, 1600 do
            early_impacts[#early_impacts + 1] = { x = x, y = y, weight = 12, in_wood = true }
        end
    end
    early = scars.record_battle(early, early_impacts, {}, data, { month = 2 })
    local early_chunks = assert(scars.encode_chunks(early, data))
    check(scars.validate_chunks(early_chunks, data) ~= nil, 'pre-validates 360-cell wide closing chunks')
    local ok_e, st_e = scars.apply_closing_record(book, 32, 2, early_chunks, 'early-32-2', data)
    check(ok_e and st_e == 'applied', 'records early 32:2 in external archive')

    for i = 1, 80 do
        local reg = 100 + math.floor((i - 1) / 4)
        local dep = (i - 1) % 4
        local fg = assert(scars.new_grid(reg, dep, 'standard', data, { era = 1916 }))
        fg = scars.record_battle(fg, { { x = 0, y = 0, weight = 6 } }, {}, data, { month = i })
        local ok_f =
            scars.apply_closing_record(book, reg, dep, assert(scars.encode_chunks(fg, data)), 'f-' .. i, data)
        check(ok_f, 'records front ' .. reg .. ':' .. dep)
    end

    local saved = scars.save_book(book, data)
    local total = 0
    for _, chunks in pairs(saved.fields) do
        total = total + 1
        local one_copy = util.copy(chunks)
        check(#one_copy == #chunks, 'every per-field record passes V2/Util.copy individually')
    end
    check(total == 81, 'zero oldest/lexical truncation across 81 external campaign fronts')

    local reopened = scars.open_book(saved, data)
    local late = assert(scars.resolve_field(reopened, 32, 2))
    check(
        late.region == 32 and late.depth == 2 and next(late.cells) ~= nil,
        'early front 32:2 intact on late return'
    )
    local late_rev = assert(scars.new_grid(32, 2, 'wide', data, { era = 1917, battles = 0 }))
    late_rev = scars.record_battle(late_rev, { { x = 1600, y = 1600, weight = 12 } }, {}, data, { month = 90 })
    late_rev.battles = 0
    local ok_lr, st_lr = scars.apply_closing_record(
        reopened,
        32,
        2,
        assert(scars.encode_chunks(late_rev, data)),
        'late-32-2',
        data
    )
    check(ok_lr and st_lr == 'applied', 'late return updates 32:2 after 80 other fronts with battles=0')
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

    -- Every saved string chunk is <= 120 B and V2/Util.copy accepts each field cleanly.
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
    check(
        scars.resolve_field(book, 0, 2) == nil and scars.resolve_field(book, 32, 10) == nil,
        'rejects OOB coords'
    )
    local high_count = scars.copy_grid(book.fields['32:2'])
    high_count.battles = 99
    local high_book = { version = 1, fields = { ['32:2'] = high_count } }
    check(scars.resolve_field(high_book, 32, 2) == high_count, 'never refuses return over battle_count')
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
        p1_default.remains == nil
            and p1_default.graves == nil
            and p1_default.debris == nil
            and p1_default.wrecks == nil,
        'unapproved fallen/wrecks/crosses are not emitted by shipped planner'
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

local function mark_in(list, col, row)
    for _, point in ipairs(list) do
        if point.c == col and point.r == row then
            return point
        end
    end
    return nil
end

local function check_water_sheet(level, digest)
    local f = assert(io.open('maps/noyon/noyon-d' .. (level - 1) .. '.json', 'rb'))
    local sheet = f:read('*a')
    f:close()
    local water = assert(sheet:gsub('%s', ''):match('"streams":%[.-"water_sources":%[%]'))
    check(scars.checksum(water) == digest, 'resurvey wet cells when the waterways change')
end

local function bank_marks(region, depth, frame, x, y, dry, survey)
    local grid = assert(scars.new_grid(region, depth, frame, data, { world_row_offset = (depth - 1) * 14 }))
    local fought = scars.record_battle(grid, { { x = x, y = y, weight = 12, in_wood = true } }, {}, data)
    local wire = assert(scars.encode_grid(fought, data))
    local saved = assert(scars.decode_grid(wire, data))
    local c, r = scars.world_to_cell(saved, x, y, data)
    check(saved.cells[c .. ',' .. r].shell >= 2, 'even a hit over a crossing is remembered')
    for _, profile in ipairs({ 'normal', 'weak' }) do
        local plan = scars.plan_placements(saved, survey or data, { profile = profile })
        for _, marks in ipairs({ plan.patches, plan.craters, plan.woods }) do
            check(#marks == (dry and 1 or 0), 'draw isolated hits on dry ground only')
        end
    end
    check(scars.encode_grid(saved, data) == wire, 'the river is not a repair')
end

local function test_banks()
    check_water_sheet(1, '288b2f2c')
    check_water_sheet(2, 'e320c6aa')
    bank_marks(38, 1, 'wide', -9320, -9900, false) -- canal pontoon
    bank_marks(38, 1, 'wide', -7840, -9900, false) -- Oise pontoon
    bank_marks(38, 1, 'wide', -8600, -9900, false) -- R04 turn in the same cell
    bank_marks(38, 1, 'wide', -6560, 4820, false) -- northern crossing
    bank_marks(38, 1, 'wide', 10440, -5620, false) -- shallow Ru du Moulin
    bank_marks(38, 1, 'wide', -6260, -4410, true) -- open meadow at A
    bank_marks(38, 2, 'wide', -6960, 700, false) -- Dordonne, local rows
    bank_marks(38, 2, 'wide', -7840, -9900, true) -- no second Oise
    bank_marks(38, 1, 'standard', -7840, -9900, true)
    bank_marks(40, 1, 'wide', -7840, -9900, true)
    local survey = util.copy(data)
    survey.wet_cells = nil
    bank_marks(38, 1, 'wide', -7840, -9900, true, survey)
    survey.wet_cells = { ['38:1'] = { frame = 'standard', rows = { [3] = 'XXXXXXXXXXXXXXXX' } } }
    bank_marks(38, 1, 'standard', -7840, -9900, false, survey)
end

local function test_exposed_shoulder()
    local sides = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    local g = assert(scars.new_grid(40, 2, 'standard', data))
    local col, row = scars.world_to_cell(g, 0, 0, data)
    local x, y = scars.cell_center(g, col, row, data)
    for i, open in ipairs(sides) do
        local hits = { { x = x, y = y, weight = 12 } }
        for j, side in ipairs(sides) do
            if i ~= j then
                hits[#hits + 1] = { x = x + 1600 * side[1], y = y + 1600 * side[2], weight = 12 }
            end
        end
        local fought = scars.record_battle(g, hits, {}, data)
        fought = scars.record_battle(fought, hits, {}, data)
        local wire = assert(scars.encode_grid(fought, data))
        local saved = assert(scars.decode_grid(wire, data))
        local dx, dy = open[1], open[2]
        for seed = 1, 32 do
            local opts = { campaign_seed = seed }
            local plan = scars.plan_placements(saved, data, opts)
            local hole = assert(mark_in(plan.craters, col, row))
            local patch = assert(mark_in(plan.patches, col, row))
            local c, r = scars.world_to_cell(saved, hole.x, hole.y, data)
            check(c == col and r == row, 'hole stays on the shelled side of the boundary')
            check((hole.x - x) * dx + (hole.y - y) * dy >= 560, 'hole faces the only clean neighbour')
            local distance = (hole.x - patch.x) ^ 2 + (hole.y - patch.y) ^ 2
            check(distance >= ((patch.size + hole.size) / 2) ^ 2, 'individual hole stays off the patch')
            local again = assert(mark_in(scars.plan_placements(fought, data, opts).craters, col, row))
            check(
                again.x == hole.x and again.y == hole.y and again.angle == hole.angle,
                'same fringe on reload'
            )
        end
        local blocked = { { x = x + dx * 650, y = y + dy * 650, r = 580 } }
        local skip = scars.plan_placements(saved, data, { forbidden = blocked })
        check(not mark_in(skip.craters, col, row), 'blocked edge never pushes a hole back into the core')
        check(scars.encode_grid(saved, data) == wire, 'ground plan leaves recorded impacts intact')
    end
end

local function test_fringe_follows_front()
    for _, frame in ipairs({ 'wide', 'standard', 'compact' }) do
        local g = assert(scars.new_grid(40, 1, frame, data))
        for sign = -1, 1, 2 do
            local shift = sign * g.advance
            local impacts = { { x = 0, y = shift / 2, weight = 12 } }
            local fought = scars.record_battle(g, impacts, {}, data)
            local next_grid = assert(scars.shift_grid(fought, 40, 2, frame, shift, data))
            local before = scars.plan_placements(fought, data)
            local after = scars.plan_placements(next_grid, data)
            for _, layer in ipairs({ 'patches', 'craters' }) do
                local a = assert(before[layer][1], 'expected an original ' .. layer .. ' placement')
                local b = assert(after[layer][1], 'expected a shifted ' .. layer .. ' placement')
                check(b.x == a.x and b.y == a.y - shift, 'same mark on the common strip')
                check(b.angle == a.angle and b.size == a.size, 'advance does not reroll the marks')
            end
        end
    end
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
    -- Genuine empty close delivery ID persists across save_book/open_book so duplicate empty closes stay deduped.
    local saved_after_empty = scars.save_book(book, data)
    local reopened_empty = scars.open_book(saved_after_empty, data)
    local ok3_re, st3_re = scars.apply_closing_record(reopened_empty, 32, 2, pkt_empty, 'deliv-3', data)
    check(not ok3_re and st3_re == 'duplicate', 'genuine empty close keeps dedup across reload')

    -- Corrupt field dropped on open_book must NOT keep an orphaned delivery ID that blocks a good repair close!
    local repair_book = scars.open_book(nil, data)
    local r19 = assert(scars.new_grid(19, 1, 'wide', data, { era = 1916 }))
    r19 = scars.record_battle(r19, { { x = 0, y = 0, weight = 12 } }, {}, data, { month = 3 })
    local r19_chunks = assert(scars.encode_chunks(r19, data))
    check(scars.apply_closing_record(repair_book, 19, 1, r19_chunks, 'rep-19', data))
    local corrupt_saved = scars.save_book(repair_book, data)
    corrupt_saved.fields['19:1'] = { 'SCAR1:corrupt:00000000' }
    local dropped = {}
    local after_drop = scars.open_book(corrupt_saved, data, function(addr, reason)
        dropped[addr] = reason
    end)
    check(
        dropped['19:1'] == 'bad_checksum' and scars.resolve_field(after_drop, 19, 1) == nil,
        'corrupt 19:1 dropped'
    )
    local ok_rep, st_rep = scars.apply_closing_record(after_drop, 19, 1, r19_chunks, 'rep-19', data)
    check(
        ok_rep and st_rep == 'applied' and scars.resolve_field(after_drop, 19, 1) ~= nil,
        'same delivery_id repairs'
    )
end

local function test_budgets_seasons_forbidden_and_fifo_ring()
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local impacts, deaths = {}, {}
    for x = -10000, 10000, 1600 do
        for y = -12000, 12000, 1600 do
            impacts[#impacts + 1] = { x = x, y = y, weight = 14, in_wood = false }
            deaths[#deaths + 1] = { x = x, y = y, count = 10, side = 'F1' }
        end
    end
    g = scars.record_battle(g, impacts, deaths, data, { month = 6 })
    local g_aged = scars.age_grid(g, 6, 'Winter', data)
    local p_norm = scars.plan_placements(g_aged, data, {
        campaign_seed = 77,
        profile = 'normal',
        season = 'Winter',
        forbidden = { { x = 0, y = 0, r = 2000 } },
    })
    check(
        p_norm.remains == nil and p_norm.graves == nil and p_norm.wrecks == nil,
        'zero unapproved death/wreck props'
    )
    check(#p_norm.patches <= data.budgets.normal.max_patches, 'respects normal patch cap')
    check(#p_norm.craters <= data.budgets.normal.max_craters, 'respects normal crater cap')
    for i = 1, #p_norm.patches do
        local pt = p_norm.patches[i]
        check(scars.in_render_bounds(g_aged, pt.x, pt.y), 'patch inside render bounds')
        check(pt.x * pt.x + pt.y * pt.y > 2000 * 2000, 'patch outside forbidden zone')
        check(pt.material == data.materials.mud, 'winter selects stock mud crater material')
    end

    local p_weak = scars.plan_placements(g_aged, data, { campaign_seed = 77, profile = 'weak' })
    local p_repeat = scars.plan_placements(g_aged, data, { campaign_seed = 77, profile = 'weak' })
    check(#p_weak.patches <= data.budgets.weak.max_patches, 'weak budget enforced')
    check(
        #p_weak.patches == #p_repeat.patches and p_weak.patches[1].x == p_repeat.patches[1].x,
        'deterministic ground placement'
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

local function build_campaign_runtime(scars_cfg)
    local mod_root = 'mod/Data/luaversions/current/lua/V2/Mechanics/'
    local names = { 'depth', 'carry', 'parapet', 'held_ground', 'front_memory' }
    local modules = {}
    for i = 1, #names do
        local name = names[i]
        modules[#modules + 1] = {
            rule = assert(dofile(mod_root .. name .. '.lua')),
            data = assert(dofile(mod_root .. name .. 'Data.lua')),
        }
    end
    modules[#modules + 1] = { rule = scars, data = scars_cfg }
    local runtime = {
        config = util.copy(config),
        core = core,
        log = log_mod,
        store = store,
        util = util,
        modules = modules,
    }
    runtime.config.enabled = true
    runtime.config.effects = false
    runtime.config.receipt = false
    return runtime
end

local function test_panoramic_capacity()
    local g = assert(scars.new_grid(1, 4, 'panoramic', data, { era = 1916 }))
    check(g.cols == 24 and g.rows == 18, 'Paris includes both partial edges')
    local impacts = {}
    for c = 0, g.cols - 1 do
        for r = 0, g.rows - 1 do
            impacts[#impacts + 1] = {
                x = g.x_origin + c * data.cell_size + 1,
                y = g.y_origin + r * data.cell_size + 1,
                weight = 6,
                in_wood = (c + r) % 2 == 0,
            }
        end
    end
    g = scars.record_battle(g, impacts, {}, data, { month = 5 })
    local packet = assert(scars.encode_grid(g, data))
    local restored = assert(scars.validate_chunks(assert(scars.encode_chunks(g, data)), data))
    local count = 0
    for _ in pairs(restored.cells) do
        count = count + 1
    end
    check(count == 432 and assert(scars.encode_grid(restored, data)) == packet, 'all Paris cells round-trip')
end

local function make_400_cell_grid(cfg_400)
    local g = assert(scars.new_grid(32, 2, 'max400', cfg_400, { era = 1916 }))
    local impacts = {}
    for c = 0, 19 do
        for r = 0, 19 do
            impacts[#impacts + 1] = {
                x = g.x_origin + (c + 0.5) * cfg_400.cell_size,
                y = g.y_origin + (r + 0.5) * cfg_400.cell_size,
                weight = 6,
                in_wood = (c + r) % 3 == 0,
            }
        end
    end
    return scars.record_battle(g, impacts, {}, cfg_400, { month = 5 })
end

local function test_400_cell_dispatch_and_cold_store_with_campaign_slots()
    local cfg_400 = util.copy(data)
    cfg_400.frames.max400 =
        { half_x = 16000, half_y = 16000, clear_x = 15000, clear_y = 15000, shift_rows = 14 }
    local runtime = build_campaign_runtime(cfg_400)
    local root = store.start(runtime, 0, nil, false)
    check(root.slots.scars and not root.slots.scars.disabled, 'boots scars alongside campaign slots')

    local g400 = make_400_cell_grid(cfg_400)
    local chunks = assert(scars.encode_chunks(g400, cfg_400))
    check(#chunks >= 25, '400-cell record splits into many <=120 B chunks')
    local pre_grid = assert(scars.validate_chunks(chunks, cfg_400))
    local count = 0
    for _ in pairs(pre_grid.cells) do
        count = count + 1
    end
    check(count == 400, 'validate_chunks confirms exact 400 cells before dispatch')

    -- Dispatch real multi-chunk 400-cell close through V2/Core and cold-start V2/Store with all slots.
    core.dispatch(runtime, root, {
        kind = 'scars_close',
        round = 0,
        payload = { region = 32, depth = 2, chunks = chunks, delivery_id = 'close-400-1' },
    })
    check(not root.slots.scars.disabled, '400-cell multi-chunk scars_close succeeds without disabling slot')
    local cold = store.start(runtime, 0, util.copy(root), true)
    check(
        cold.slots.scars and not cold.slots.scars.disabled,
        'cold V2/Store.start succeeds with all campaign slots'
    )
    local restored = assert(scars.validate_chunks(cold.slots.scars.data.last.chunks, cfg_400))
    check(
        assert(scars.encode_grid(restored, cfg_400)) == assert(scars.encode_grid(g400, cfg_400)),
        '400-cell exact'
    )
end

local function test_v2_core_malformed_oob_and_lifecycle()
    local runtime = build_campaign_runtime(data)
    local root = store.start(runtime, 0, nil, false)

    -- Drive battle (with duplicate delivery_id), shift, age, and year events.
    local battle_ev = {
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
    }
    core.dispatch(runtime, root, battle_ev)
    core.dispatch(runtime, root, battle_ev)
    local g1 = assert(scars.validate_chunks(root.slots.scars.data.last.chunks, data))
    check(g1.battles == 1, 'duplicate scars_battle delivery_id does not double-count')

    -- Out-of-range region/depth, non-table impacts/deaths, and malformed close records must NOT wipe slot!
    local bad_events = {
        { kind = 'scars_battle', round = 0, payload = { region = 0, depth = 1, frame = 'standard' } },
        { kind = 'scars_battle', round = 0, payload = { region = 32, depth = 10, frame = 'standard' } },
        {
            kind = 'scars_battle',
            round = 0,
            payload = { region = 32, depth = 2, frame = 'standard', impacts = 'bad', deaths = 7 },
        },
        {
            kind = 'scars_shift',
            round = 0,
            payload = {
                src_region = 32,
                src_depth = 2,
                target_region = 32,
                target_depth = -1,
                target_frame = 'standard',
                signed_shift_u = -22400,
            },
        },
        {
            kind = 'scars_shift',
            round = 0,
            payload = {
                src_region = 32,
                src_depth = 2,
                target_region = 32,
                target_depth = 3,
                target_frame = 'standard',
                signed_shift_u = 22400.5,
            },
        },
        {
            kind = 'scars_close',
            round = 0,
            payload = {
                region = 32,
                depth = 2,
                record = { region = 32, depth = 2, cells = { ['0,0'] = 'bad' } },
                delivery_id = 'bad-tbl',
            },
        },
        {
            kind = 'scars_close',
            round = 0,
            payload = {
                region = 32,
                depth = 2,
                chunks = { 'SCAR1:corrupt:00000000' },
                delivery_id = 'bad-chk',
            },
        },
        {
            kind = 'scars_close',
            round = 0,
            payload = { region = 0, depth = 2, record = 'SCAR1:x', delivery_id = 'bad-reg' },
        },
    }
    for i = 1, #bad_events do
        core.dispatch(runtime, root, bad_events[i])
        check(not root.slots.scars.disabled, 'invalid event ' .. i .. ' leaves scars slot healthy')
    end
    check(root.slots.scars.data.last.addr == '32:2', 'prior valid slot state preserved across invalid events')

    -- Shift -> age -> year -> zeroing scars_close lifecycle through V2/Core + cold V2/Store.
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
    core.dispatch(
        runtime,
        root,
        { kind = 'scars_age', round = 0, payload = { months = 12, season = 'Summer' } }
    )
    core.dispatch(runtime, root, {
        kind = 'scars_year',
        round = 0,
        payload = { region = 32, depth = 3, new_era = 1918, baked_baseline = 2 },
    })
    local reloaded = store.start(runtime, 0, util.copy(root), true)
    local g3 = assert(scars.validate_chunks(reloaded.slots.scars.data.last.chunks, data))
    check(
        g3.region == 32 and g3.depth == 3 and g3.era == 1918 and g3.baked_baseline == 2,
        'shift/age/year reloaded'
    )

    -- Corrupting persisted slot state fails scars.valid on V2/Store load cleanly.
    local corrupt = util.copy(reloaded)
    corrupt.slots.scars.data.last.chunks = { 'SCAR1:tampered:00000000' }
    check(
        not pcall(store.start, runtime, 0, corrupt, true),
        'V2/Store rejects corrupt scars slot via scars.valid'
    )

    -- Empty closing record zeros 32:3 cleanly and survives cold reload.
    local zero_chunks = assert(scars.encode_chunks(assert(scars.new_grid(32, 3, 'standard', data)), data))
    core.dispatch(runtime, reloaded, {
        kind = 'scars_close',
        round = 0,
        payload = { region = 32, depth = 3, chunks = zero_chunks, delivery_id = 'close-zero-1' },
    })
    local after_zero = store.start(runtime, 0, util.copy(reloaded), true)
    check(
        after_zero.slots.scars.data.last.status == 'cleared' and after_zero.slots.scars.data.last.chunks == nil,
        'scars_close zeroed stale damage cleanly'
    )
end

local function test_endless_post_1918_campaign_dates()
    local book = scars.open_book(nil, data)
    local g = assert(scars.new_grid(32, 1, 'wide', data, { era = 1918, last_month = 48 }))
    g = scars.record_battle(g, {
        { x = 0, y = 0, weight = 4, in_wood = true },
        { x = 0, y = 0, weight = 4, in_wood = true },
        { x = 0, y = 0, weight = 4, in_wood = true },
    }, {}, data, { month = 48 })
    assert(scars.apply_closing_record(book, 32, 1, g, 'T1:32:1', data))
    local cell_key = assert(next(book.fields['32:1'].cells), 'expected shelled cell')

    check(scars.advance_book(book, { round = 48, year = 1918, month = 11 }, data) == true, 'anchor Nov 1918')
    check(scars.advance_book(book, { round = 49, year = 1918, month = 12 }, data) == true, 'advance Dec 1918')
    local q49 = book.fields['32:1'].cells[cell_key].quiet
    check(q49 == 1, 'one quiet month at Dec 1918')

    -- Crossing into Endless 1919+ must continue advancing, ageing, and persisting across save/load.
    check(
        scars.advance_book(book, { round = 50, year = 1919, month = 1 }, data) == true,
        'advance Jan 1919 (R50)'
    )
    check(
        scars.advance_book(book, { round = 60, year = 1919, month = 11 }, data) == true,
        'advance Nov 1919 (R60)'
    )
    local q60 = book.fields['32:1'].cells[cell_key].quiet
    check(q60 > q49 and q60 == 12, 'post-1918 months continue ageing scars')

    -- Persisted post-1918 date survives save_book -> open_book round-trip and keeps ageing into 1920+.
    local saved = scars.save_book(book, data)
    check(
        saved.date ~= nil and saved.date.round == 60 and saved.date.year == 1919 and saved.date.month == 11,
        'save_book preserves post-1918 date'
    )
    local reopened = scars.open_book(saved, data)
    check(
        reopened.date ~= nil and reopened.date.round == 60 and reopened.date.year == 1919,
        'open_book restores post-1918 date'
    )
    check(
        scars.advance_book(reopened, { round = 66, year = 1920, month = 5 }, data) == true,
        'advance May 1920 (R66)'
    )
    local c66 = reopened.fields['32:1'].cells[cell_key]
    check(c66.quiet == data.max_quiet and c66.scrub >= 1, 'post-1918 growing seasons regrow scrub')

    -- Torn post-1918 dates and out-of-range rounds remain strictly rejected without corrupting book.date.
    check(
        scars.advance_book(reopened, { round = 67, year = 1920, month = 5 }, data) == false,
        'torn post-1918 date rejected'
    )
    check(
        scars.advance_book(reopened, { round = 10000, year = 2748, month = 3 }, data) == false,
        'out-of-range round rejected'
    )
    check(reopened.date.round == 66 and reopened.date.year == 1920, 'rejected reads preserve prior date')
end

test_pack_unpack_and_keys()
test_record_age_monthly_equivalence_and_years()
test_signed_shifts_non_doubling_and_guards()
test_chunked_save_strict_decode_and_fault_isolation()
test_recomputed_checksum_negatives()
test_external_archive_many_fronts_and_late_return()
test_picture1_ground_and_woods_default()
test_interior_light_wear_not_edge()
test_banks()
test_exposed_shoulder()
test_fringe_follows_front()
test_repeated_returns_zeroing_and_duplicate_delivery()
test_budgets_seasons_forbidden_and_fifo_ring()
test_panoramic_capacity()
test_400_cell_dispatch_and_cold_store_with_campaign_slots()
test_v2_core_malformed_oob_and_lifecycle()
test_endless_post_1918_campaign_dates()
print('test_scars: PASS')
