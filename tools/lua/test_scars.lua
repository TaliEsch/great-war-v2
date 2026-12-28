-- Offline Lua 5.1 verification for V2/Mechanics/scars.lua and scarsData.lua.
local _, check = dofile('tools/lua/harness.lua')
local data = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scarsData.lua'))
local scars = assert(dofile('mod/Data/luaversions/current/lua/V2/Mechanics/scars.lua'))

local function test_pack_unpack_roundtrip()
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

local function test_record_age_and_year_transitions()
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1914 }))
    -- Battle 1: shelling + wood hits + deaths.
    local impacts = {}
    for i = 1, 12 do
        impacts[i] = { x = 1000, y = 2000, weight = 1, in_wood = true }
    end
    local deaths = {
        { x = 1000, y = 2000, count = 4, side = 'F1' },
        { x = 1000, y = 2000, count = 3, side = 'F2' },
        { x = -3000, y = 0, count = 2, side = 'F1' },
    }
    g = scars.record_battle(g, impacts, deaths, data, { month = 4 })
    local c1, r1 = scars.world_to_cell(g, 1000, 2000, data)
    local cell = g.cells[c1 .. ',' .. r1]
    check(
        cell and cell.shell == 3 and cell.wood == 3 and cell.dead == 2 and cell.bias == 3,
        'battle 1 recorded'
    )
    check(cell.fresh == 3 and cell.quiet == 0, 'battle 1 fresh')

    -- Quiet 12 months through Summer: heavy shell softens by 1 (never <2), scrub regrows, canopy stays wood=3.
    local aged = scars.age_grid(g, 12, 'Summer', data)
    local ac = aged.cells[c1 .. ',' .. r1]
    check(
        ac.shell == 2 and ac.wood == 3 and ac.scrub == 1 and ac.fresh == 0,
        '12m ageing & scrub without canopy revive'
    )

    -- Crossing 1914 -> 1916 -> 1918 preserves destroyed woods and applies baked_baseline anti-doubling.
    local y18 = scars.transition_year(aged, 1918, 2)
    check(
        y18.era == 1918 and y18.baked_baseline == 2 and y18.cells[c1 .. ',' .. r1].wood == 3,
        'year transition'
    )
    local plan_baked = scars.plan_placements(y18, data, { campaign_seed = 42, profile = 'normal' })
    check(
        #plan_baked.patches == 0 and #plan_baked.woods == 1,
        'baked_baseline prevents crater doubling while keeping wood'
    )

    -- Late-start 1916 historical seed applies only to empty Depth-1 fronts, never overwrites fought grids.
    local d1 = assert(scars.new_grid(32, 1, 'standard', data, { era = 1916 }))
    local seeded = scars.apply_historical_seed(d1, 1916, data)
    check(next(seeded.cells) ~= nil, '1916 depth-1 empty front receives light historical seed')
    local d2 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    check(next(scars.apply_historical_seed(d2, 1916, data).cells) == nil, 'depth-2 quiet rear stays clean')
end

local function test_signed_shift_and_geo_mismatch_guard()
    -- Standard frame (+22400 = 14 rows) round-trip Bezonvaux -> Ornes -> Bezonvaux.
    local b = assert(scars.new_grid(32, 2, 'standard', data, { world_row_offset = 0 }))
    local impacts = {
        { x = 2000, y = 10000, weight = 12, in_wood = true }, -- overlap strip (row >= 14)
        { x = -2000, y = -8000, weight = 6, in_wood = false }, -- rear of Bezonvaux (row < 14)
    }
    b = scars.record_battle(b, impacts, {}, data, { month = 10 })
    local c_ov, r_ov = scars.world_to_cell(b, 2000, 10000, data)
    check(r_ov >= 14, 'overlap point sits in northern rows >= 14')

    local ornes, err = scars.shift_grid(b, 32, 3, 'standard', 22400, data)
    check(ornes ~= nil and err == nil, 'exact +22400 shift succeeds')
    check(ornes.world_row_offset == 14 and ornes.front_passed == true, '14-row offset & front_passed')
    local ocell = ornes.cells[c_ov .. ',' .. (r_ov - 14)]
    check(ocell and ocell.shell == 3 and ocell.wood == 3, 'overlap cell shifted losslessly by 14 rows')

    -- Returning to Bezonvaux (-22400) preserves rear rows intact.
    local back = assert(scars.shift_grid(ornes, 32, 2, 'standard', -22400, data, b))
    local c_re, r_re = scars.world_to_cell(back, -2000, -8000, data)
    check(
        back.cells[c_re .. ',' .. r_re] and back.cells[c_re .. ',' .. r_re].shell == 2,
        'rear preserved on return'
    )

    -- Compact frame (+19200 = 12 rows).
    local comp = assert(scars.new_grid(50, 1, 'compact', data))
    comp = scars.record_battle(comp, { { x = 0, y = 10000, weight = 5 } }, {}, data)
    local comp_next = assert(scars.shift_grid(comp, 50, 2, 'compact', 19200, data))
    check(comp_next.world_row_offset == 12, 'compact +19200 shifts by exact 12 rows')

    -- Geographic mismatches MUST refuse transfer cleanly (lead 28 Dec 02:27).
    local bad_r, why_r = scars.shift_grid(b, 19, 3, 'standard', 22400, data)
    check(bad_r == nil and why_r == 'geo_mismatch_region', 'refuses cross-region transfer')
    local bad_f, why_f = scars.shift_grid(b, 32, 3, 'compact', 22400, data)
    check(bad_f == nil and why_f == 'geo_mismatch_frame', 'refuses cross-frame transfer')
    local bad_s, why_s = scars.shift_grid(b, 32, 3, 'standard', 19200, data)
    check(bad_s == nil and why_s == 'geo_mismatch_shift', 'refuses wrong shift magnitude')
end

local function test_serialization_and_per_field_fault_isolation()
    local g1 = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    g1 = scars.record_battle(
        g1,
        { { x = 800, y = 1200, weight = 12, in_wood = true } },
        { { x = 800, y = 1200, count = 5, side = 'F2' } },
        data
    )
    local g2 = assert(scars.new_grid(19, 1, 'wide', data, { era = 1916 }))
    g2 = scars.record_battle(g2, { { x = -1200, y = 400, weight = 6 } }, {}, data)

    local p1 = assert(scars.encode_grid(g1, data))
    local p2 = assert(scars.encode_grid(g2, data))
    check(#p1 < 200, 'compact sparse packet size')

    -- Old save (nil) opens cleanly with empty fields.
    local old = scars.open_book(nil, data)
    check(old.version == 1 and next(old.fields) == nil, 'old save loads cleanly')

    -- Corrupting ONE field drops ONLY that field; healthy neighbor survives (Claude point 3).
    local dropped = {}
    local saved = {
        version = 1,
        fields = {
            ['32:2'] = p1,
            ['19:1'] = p2 .. 'corrupted',
        },
    }
    local book = scars.open_book(saved, data, function(addr, reason)
        dropped[addr] = reason
    end)
    check(
        book.fields['32:2'] ~= nil and book.fields['19:1'] == nil,
        'drops only damaged field, keeps healthy field'
    )
    check(dropped['19:1'] == 'bad_checksum', 'reports bad_checksum on dropped field')
    local resaved = scars.save_book(book, data)
    check(resaved.fields['32:2'] == p1 and resaved.fields['19:1'] == nil, 'save_book preserves healthy packet')
end

local function test_placement_bounds_graves_and_fifo_ring()
    local g = assert(scars.new_grid(32, 2, 'standard', data, { era = 1916 }))
    local impacts, deaths = {}, {}
    for x = -10000, 10000, 1600 do
        for y = -12000, 12000, 1600 do
            impacts[#impacts + 1] = { x = x, y = y, weight = 14, in_wood = false }
            deaths[#deaths + 1] = { x = x, y = y, count = 10, side = 'F1' }
        end
    end
    g = scars.record_battle(g, impacts, deaths, data, { month = 6 })
    -- Age 6 months so exposed bodies clear and grave eligibility triggers.
    local g_aged = scars.age_grid(g, 6, 'Winter', data)

    -- Standing front (front_passed == false, no rear cells): ZERO graves in no man's land!
    local p_stand = scars.plan_placements(g_aged, data, {
        campaign_seed = 77,
        profile = 'normal',
        season = 'Winter',
        forbidden = { { x = 0, y = 0, r = 2000 } },
    })
    check(#p_stand.graves == 0, 'zero graves in standing no man land')
    check(#p_stand.remains == 0, 'exposed remains cleared after 5+ quiet months')
    check(#p_stand.patches <= data.budgets.normal.max_patches, 'respects normal patch cap')
    check(#p_stand.wrecks <= data.budgets.normal.max_wrecks, 'respects normal wreck cap')
    for i = 1, #p_stand.patches do
        local pt = p_stand.patches[i]
        check(scars.in_render_bounds(g_aged, pt.x, pt.y), 'patch inside carry.lua render bounds')
        check(pt.x * pt.x + pt.y * pt.y > 2000 * 2000, 'patch outside forbidden zone')
        check(pt.material == data.materials.mud, 'winter selects stock mud crater material')
    end

    -- Once front_passed == true, quiet graves appear cleanly up to budget.
    g_aged.front_passed = true
    local p_passed = scars.plan_placements(g_aged, data, { campaign_seed = 77, profile = 'weak' })
    check(
        #p_passed.graves > 0 and #p_passed.graves <= data.budgets.weak.max_graves,
        'graves appear once front_passed'
    )
    check(#p_passed.patches <= data.budgets.weak.max_patches, 'weak budget enforced')

    -- Determinism check.
    local p_repeat = scars.plan_placements(g_aged, data, { campaign_seed = 77, profile = 'weak' })
    check(
        #p_passed.patches == #p_repeat.patches and p_passed.patches[1].x == p_repeat.patches[1].x,
        'deterministic'
    )

    -- FIFO decal ring: oldest vanishes first, never stops drawing new ones (Claude point 4).
    local ring = scars.new_decal_ring(3)
    check(scars.fifo_push_decal(ring, { id = 1 }) == nil)
    check(scars.fifo_push_decal(ring, { id = 2 }) == nil)
    check(scars.fifo_push_decal(ring, { id = 3 }) == nil)
    local ev1 = scars.fifo_push_decal(ring, { id = 4 })
    local ev2 = scars.fifo_push_decal(ring, { id = 5 })
    check(ev1 and ev1.id == 1 and ev2 and ev2.id == 2, 'FIFO evicts oldest marks first')
    check(ring.count == 3 and ring.evicted == 2, 'ring stays capped while admitting new marks')
end

test_pack_unpack_roundtrip()
test_record_age_and_year_transitions()
test_signed_shift_and_geo_mismatch_guard()
test_serialization_and_per_field_fault_isolation()
test_placement_bounds_graves_and_fifo_ring()
print('test_scars: PASS')
