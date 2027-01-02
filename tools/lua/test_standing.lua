-- The engine double only records exact requests. Exercise the real dispatch,
-- ordinary closing packet, two unrelated regions and a cold ticket change.
local function bridge(transport)
    local box = transport.mailbox()
    function box.api.clear()
        box.rules = {}
        return true
    end
    function box.api.rule(id, depth, side, leaf)
        local name = table.concat({ id, depth, side, leaf or 'override' }, ':')
        assert(not box.rules[name], 'duplicate rule')
        box.rules[name] = true
        return not box.fail
    end
    return box
end

local function returnTrip(confirm, env, transport, standing)
    local box = bridge(transport)
    local state, phase = standing.resume(env, box.api, nil, false)
    standing.arm(env, box.api, state)
    confirm(phase == 'fresh' and not next(box.rules))
    transport.deliver(env, box, 32, 17, 2, 192, 1)
    state, phase = standing.resume(env, box.api, state, true)
    confirm(phase == 'return' and state.book.fields['32:1'].count == 192)
    standing.arm(env, box.api, state)
    box.values['df.in'] = nil
    box.returned = true
    state, phase = standing.resume(env, box.api, state, true)
    confirm(phase:match('no closing record') and state.book.fields['32:1'].count == 192)
    local cold = bridge(transport)
    local loaded, why = standing.resume(env, cold.api, state, true)
    standing.arm(env, cold.api, loaded)
    confirm(why == 'load' and state.ticket ~= loaded.ticket and cold.values['df.g.b1'])
    confirm(not cold.rules['32:1:ALLIED:override'])
end

-- The on-screen asset, not depth 1, determines whether a suppression needs
-- a stock leaf. Hold, advance, reload and return on a synthetic custom chain.
local function customOpening(confirm, env, transport, standing, north)
    local original = env.depthData
    local copy = env.rt.util.copy
    env.depthData = copy(original)
    local site = env.depthData.sites.opening
    site.stock, site.late, site.title, site.instance = nil, nil, 'Approach', 'V2_OPENING_1916'
    local first, here = copy(north.first), copy(north.here)
    here.instance, first.opening.instance, first.report.instance = site.instance, site.instance, site.instance
    local session = env.ground.open(env)
    session.record(here, first)
    local function reload()
        local box = bridge(transport)
        local state = { version = 3, ticket = 'DF_1_9', book = session.save() }
        local cold = standing.resume(env, box.api, state, true)
        standing.arm(env, box.api, cold)
        return box, cold.ticket
    end
    local hold = reload()
    confirm(not hold.rules['32:1:ALLIED:override'] and hold.rules['32:2:ALLIED:override'])
    session.record(north.there, north.second)
    local box, ticket = reload()
    confirm(box.rules['32:1:ALLIED:override'] and not box.rules['32:1:ALLIED:V2_OPENING_1916'])
    local plan = standing.plan(env, box.api, ticket, here)
    confirm(plan.returning and plan.report.instance == here.instance)
    confirm(not pcall(standing.plan, env, box.api, ticket, north.here))
    env.depthData = original
end

local function refusals(confirm, env, transport, standing, north)
    local box = bridge(transport)
    local collect = env.settlement.collect
    box.returned, box.values['df.in'], box.values['df.end'] = true, 'bad', 'stale'
    confirm(not pcall(collect, env, box.api, 'bad', true))
    confirm(box.returned and box.calls == 0 and not next(box.values))
    confirm(not pcall(collect, env, box.api, 'DF_1_1', 1) and box.returned)
    box.returned, box.values['df.begin'] = false, 'stale'
    confirm(not pcall(collect, env, box.api, 'DF_1_1', true) and not next(box.values))
    confirm(not pcall(standing.resume, env, box.api, 'bad', true))
    local session = env.ground.open(env)
    local function commands(field, report)
        local empty = env.rt.util.copy(report)
        empty.count, empty.rows = 2, { report.rows[1]:match('^.-#'), report.rows[2]:match('^.-#') }
        session.record(field, { opening = empty, report = empty })
    end
    commands(north.there, north.second.report)
    local first = bridge(transport)
    standing.arm(env, first.api, { ticket = 'DF_1_2', book = session.save() })
    confirm(not next(first.rules))
    commands(north.here, north.first.report)
    commands(north.there, north.second.report)
    standing.arm(env, box.api, { ticket = 'DF_1_3', book = session.save() })
    confirm(not next(box.rules) and box.values['df.in'] == 'DF_1_3')
end

local function rearm(env, transport, standing, session)
    local state = { version = 3, ticket = 'DF_1_7', book = session.save() }
    local box = bridge(transport)
    local cold = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, cold)
    return cold, box
end

-- The 1916 campaign can start one star down at Verdun. No tactical
-- history on the outer field, but its shared strip has already seen action.
local function recoveredStar(confirm, env, transport, standing, run)
    local session = env.ground.open(env)
    session.record(run.there, run.second)
    local cold, box = rearm(env, transport, standing, session)
    local prefix = run.here.region .. ':1:'
    for _, side in ipairs({ 'ALLIED', 'GERMAN' }) do
        confirm(box.rules[prefix .. side .. ':override'], 'missing outer field ' .. prefix .. side)
        confirm(not box.rules[run.here.region .. ':2:' .. side .. ':override'])
    end
    confirm(not cold.book.fields[run.here.region .. ':1'])
    local plan = standing.plan(env, box.api, cold.ticket, run.target)
    confirm(not plan.returning and plan.count == 4)
    local works = env.carry.census(plan.report, run.target, env.rt.util)
    local wounded
    for _, work in ipairs(works) do
        if work.tag ~= 'H' then
            confirm(work.side ~= run.side and plan.captured[work.id] == work.side)
            confirm(#work.peers == 1 and not work.occupied)
            if work.x == -4700 then
                wounded = work
            end
        end
    end
    confirm(wounded and wounded.hp == 317.5 and wounded.tag == 'B03' and wounded.angle == 90)
    confirm(wounded.rawY == (run.here.region == 19 and -9100 or 9100))
    box.values['df.g.b1'] = nil
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, run.target))
end

local function deeper(confirm, env, transport, standing, north, deep)
    local session = env.ground.open(env)
    local function back(field)
        local cold, box = rearm(env, transport, standing, session)
        if field.depth ~= 1 then
            confirm(box.rules['32:' .. field.depth .. ':ALLIED:override'])
        end
        return standing.plan(env, box.api, cold.ticket, field)
    end
    session.record(north.here, north.first)
    session.record(deep.here, deep.first)
    session.record(north.here, north.first)
    -- Auto-resolved D2: the last tactical close was D1, D3 still inherits D2.
    confirm(not back(deep.there).returning)
    session.record(deep.there, deep.second)
    local both = back(deep.here)
    local sides = {}
    for _, side in pairs(both.captured) do
        sides[side] = true
    end
    confirm(both.returning and sides.F1 and sides.F2)
    session = env.ground.open(env)
    session.record(north.here, north.first)
    session.record(deep.here, deep.first)
    session.record(deep.there, deep.second)
    local two = back(deep.here)
    session.record(deep.here, { opening = two.report, report = two.report })
    confirm(back(north.here).returning)
end

local function defender(route)
    return route.defender == 'Faction1_Strategic' and 'F1' or 'F2'
end

-- A brand-new border can reach an old battlefield. Arming the next depth
-- previews it with the age on the closing report, not a fabricated later age.
local function freshBorder(confirm, env, transport, standing, north)
    local map = assert(env.depth.field(env.depthData, 32, 1, 0, 0))
    local first = env.carry.battle(env.carryData, map, 0, 0, env.rt.util)
    local pair = env.rt.util.copy(north.first)
    for _, report in ipairs({ pair.opening, pair.report }) do
        report.instance, report.age, report.previous = first.instance, 0, 0
    end
    local session = env.ground.open(env)
    session.record(first, pair)
    local cold, box = rearm(env, transport, standing, session)
    confirm(cold.book.fields['32:1'].age == 0 and box.rules['32:2:ALLIED:override'])
    local nextMap = assert(env.depth.field(env.depthData, 32, 2, 0, 0))
    local nextField = env.carry.battle(env.carryData, nextMap, 0, 0, env.rt.util)
    local plan = standing.plan(env, box.api, cold.ticket, nextField)
    confirm(not plan.returning and plan.count == 2 and plan.report.age == 0)
    confirm(not pcall(env.carry.battle, env.carryData, nextMap, -1, 0, env.rt.util))
end

-- Publish one contested result per region alongside the full works history.
-- Capture names exercise the protocol, not a physical census of these fields.
local function disputed(env, saved)
    local session = env.ground.open(env, saved)
    local book
    for region, route in pairs(env.depthData.routes) do
        local depth = session.latest(region)
        local field = assert(session.visit(region, depth)).field
        book = env.held_ground.apply_snapshot(book, {
            region = region,
            depth = depth,
            instance = field.instance,
            previous = 3,
            holder = defender(route),
            hq_owners = { PLAYER_COMMAND_TRENCH = 'F1', GERMAN_COMMAND_TRNCH = 'F2' },
            cp_owners = {
                CAPTURE_POINT_GERMAN_01_000 = 'F1',
                CAPTURE_POINT_GERMAN_02_000 = 'F1',
                CAPTURE_POINT_GERMAN_03_000 = 'F1',
                CAPTURE_POINT_ALLIED_01_000 = 'F2',
                CAPTURE_POINT_ALLIED_02_000 = 'F2',
                CAPTURE_POINT_ALLIED_03_000 = 'F2',
            },
        }, env.held_groundData, env.rt.util)
    end
    return book
end

local function unpack_hg_packets(box)
    local by_addr = {}
    for i = 1, 8 do
        local bucket = box.values['df.hg.b' .. i]
        if type(bucket) ~= 'string' then
            break
        end
        for line in bucket:gmatch('[^\n]+') do
            local r_s, d_s = line:match('^HG1:[^:]+:(%d+):(%d+):')
            if r_s and d_s then
                by_addr[r_s .. ':' .. d_s] = line
            end
        end
    end
    return by_addr
end

local function checkFlags(confirm, env, box, state, loaded)
    local hg, data = env.held_ground, env.held_groundData
    local session = env.ground.open(env, loaded.book)
    local packed = unpack_hg_packets(box)
    local packets = 0
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            confirm(box.values[hg.kv_key(region, depth, data)] == nil)
            local raw = packed[region .. ':' .. depth]
            if depth == session.latest(region) then
                local pkt = assert(hg.decode_packet(raw, loaded.ticket, data))
                local field = assert(session.visit(region, depth)).field
                confirm(not hg.decode_packet(raw, state.ticket, data))
                confirm(pkt.holder == defender(route))
                confirm(pkt.region == region and pkt.depth == depth and pkt.instance == field.instance)
                local key = hg.address(region, depth)
                local before, after = state.held_ground.fields[key], loaded.held_ground.fields[key]
                confirm(before.flags ~= after.flags and #data.cp_order == 6)
                for _, name in ipairs(data.cp_order) do
                    confirm(pkt.flags[name] and pkt.flags[name] == before.flags[name])
                    confirm(after.flags[name] == pkt.flags[name])
                end
                packets = packets + 1
            else
                confirm(raw == nil)
            end
        end
    end
    confirm(packets == 105 and loaded.held_ground.serial == packets)
end

local function checkReturns(confirm, env, standing, session, box, ticket)
    local function takeRules(region, depth, held, site)
        local leaves = site.stock and { site.instance, site.late, site.early, 'override' } or { 'override' }
        for _, side in ipairs({ 'ALLIED', 'GERMAN' }) do
            for _, leaf in ipairs(leaves) do
                local key = table.concat({ region, depth, side, leaf }, ':')
                confirm((box.rules[key] == true) == (depth ~= held), key .. ' hold=' .. held)
                box.rules[key] = nil
            end
        end
    end
    local returns = 0
    for region, route in pairs(env.depthData.routes) do
        local hold = session.latest(region)
        for depth, name in pairs(route.sites) do
            local site = env.depthData.sites[name]
            local visit = assert(session.visit(region, depth), 'missing saved visit')
            confirm(box.values['df.g.' .. region .. '.' .. depth] == nil)
            takeRules(region, depth, hold, site)
            if depth ~= hold then
                local plan = standing.plan(env, box.api, ticket, visit.field)
                confirm(plan.returning and plan.count > 0 and plan.report.instance == visit.field.instance)
                returns = returns + 1
            end
        end
    end
    confirm(returns == 156 and not next(box.rules))
end

-- Keep the original 76-field capacity gate independently of the larger campaign.
local function previousFront(confirm, env, transport, standing, state)
    local book, flags = state.book, state.held_ground
    local old = { version = book.version, serial = book.serial, fields = {} }
    local carried = { version = flags.version, serial = flags.serial, fields = {} }
    local total = 0
    for _, id in ipairs({
        14,
        15,
        16,
        19,
        20,
        21,
        23,
        24,
        29,
        32,
        33,
        37,
        38,
        39,
        40,
        41,
        43,
        57,
        61,
        62,
        85,
        88,
        91,
        100,
        104,
        105,
        134,
        153,
        154,
    }) do
        for depth in pairs(env.depthData.routes[id].sites) do
            local key = id .. ':' .. depth
            old.fields[key] = assert(book.fields[key], key)
            carried.fields[key] = flags.fields[key]
            total = total + 1
        end
    end
    local box = bridge(transport)
    box.values['other.mod'] = 'leave alone'
    standing.arm(env, box.api, { version = 3, ticket = state.ticket, book = old, held_ground = carried })
    local keys = 0
    for _ in pairs(box.values) do
        keys = keys + 1
    end
    confirm(total == 76)
    confirm(keys <= 70 and box.values['df.g.b1'] ~= nil and box.values['df.hg.b1'] ~= nil)
end

-- After a cold restart, every old battlefield must be available at once.
-- The one native hold per region is the latest tactical visit, not a fixed depth.
local function fullFront(confirm, env, transport, standing, saved)
    local box = bridge(transport)
    -- A different campaign may have visited every depth in this process.
    -- A cold save must revoke even stale flags at otherwise untouched depths.
    box.values['other.mod'] = 'leave alone'
    box.values['df.hg.end'] = 'old battle'
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            box.values[env.held_ground.kv_key(region, depth, env.held_groundData)] = 'old flag'
        end
    end
    local state = { version = 3, ticket = 'DF_1_9', book = saved, held_ground = disputed(env, saved) }
    local prior = env.ground.open(env, saved)
    local reads = 0
    box.api.region_state = function(region)
        reads = reads + 1
        return { region = region, depth = prior.latest(region), holder = defender(env.depthData.routes[region]) }
    end
    local loaded, phase = standing.resume(env, box.api, state, true)
    confirm(phase == 'load' and loaded.ticket ~= state.ticket and reads == 105)
    standing.arm(env, box.api, loaded)
    checkFlags(confirm, env, box, state, loaded)
    confirm(box.values['other.mod'] == 'leave alone' and box.values['df.hg.end'] == nil)
    local keys = 0
    for key in pairs(box.values) do
        confirm(#key <= 64)
        keys = keys + 1
    end
    -- Packed buckets use far fewer KV keys than 261+105 per-field entries.
    previousFront(confirm, env, transport, standing, loaded)
    confirm(keys <= 120 and box.values['df.g.b1'] ~= nil and box.values['df.hg.b1'] ~= nil)
    local session = env.ground.open(env, loaded.book)
    checkReturns(confirm, env, standing, session, box, loaded.ticket)

    -- Lose one territory between saves. Its flag packet must vanish while
    -- its works and the other 104 front sectors remain available.
    local cold = bridge(transport)
    local lost = env.held_ground.kv_key(19, session.latest(19), env.held_groundData)
    cold.values[lost] = 'stale per-field Verdun flag'
    cold.api.region_state = function(region)
        local current = box.api.region_state(region)
        if region == 19 then
            current.holder = 'F2'
        end
        return current
    end
    local changed = standing.resume(env, cold.api, loaded, true)
    standing.arm(env, cold.api, changed)
    confirm(reads == 210 and cold.values[lost] == nil)
    local packed_after = unpack_hg_packets(cold)
    for region in pairs(env.depthData.routes) do
        local depth = session.latest(region)
        confirm(cold.values['df.g']:find('df.g.' .. region .. '.' .. depth .. ':', 1, true) ~= nil)
        confirm((packed_after[region .. ':' .. depth] ~= nil) == (region ~= 19))
    end
end

local function build_oversized_report(env, field)
    local rows = {
        env.carry.row(1, 'H', 'F1', '001', false, field.homeX, field.homeY, 90.022003173828125, 2000, 2000)
            .. '#',
        env.carry.row(2, 'H', 'F2', '001', false, field.awayX, field.awayY, 90.022003173828125, 2000, 2000)
            .. '#',
        env.carry.row(3, 'B', 'F2', '011', false, 3380, 9200, 269.97802734375, 541.5, 800) .. '#',
        env.carry.row(4, 'B', 'F2', '011', false, 5300, 9200, 269.97802734375, 612.5, 800) .. '#',
    }
    for idx = 5, 175 do
        local px = -9200.25 + idx * 88.125 + 1 / 7
        local py = -8600.5 + (idx % 4) * 900.25 + 1 / 9
        local edges = {}
        if idx > 5 then
            edges[#edges + 1] = '0:' .. (idx - 1) .. ':1'
        end
        if idx < 175 then
            edges[#edges + 1] = '1:' .. (idx + 1) .. ':0'
        end
        rows[idx] = env.carry.row(
            idx,
            'B03',
            'F1',
            '011',
            false,
            px,
            py,
            90.022003173828125,
            541.6666666666666,
            800
        ) .. '#' .. table.concat(edges, ',')
    end
    return {
        instance = field.instance,
        region = field.region,
        depth = field.depth,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    }
end

local function latest_encode_failure(confirm, env, transport, standing, north, south)
    local two_depth = env.ground.open(env)
    two_depth.record(north.here, north.first)
    two_depth.record(north.there, north.second)
    two_depth.record(south.here, south.first)
    local two_state = { version = 3, ticket = 'DF_31_8', book = two_depth.save() }
    local latest_fail_box = bridge(transport)
    local real_encode = env.carry.encode
    env.carry.encode = function(rep, ...)
        if rep.region == 32 and rep.depth == 2 then
            error('forced latest depth encode failure')
        end
        return real_encode(rep, ...)
    end
    local ok_latest = pcall(standing.arm, env, latest_fail_box.api, two_state)
    env.carry.encode = real_encode
    confirm(
        ok_latest
            and latest_fail_box.values['df.in'] == two_state.ticket
            and latest_fail_box.values['df.g']:find('df.g.32.1:', 1, true) ~= nil
            and latest_fail_box.values['df.g']:find('df.g.32.2:', 1, true) == nil
            and latest_fail_box.rules['32:1:ALLIED:override'] == nil
            and latest_fail_box.rules['32:1:GERMAN:override'] == nil
            and latest_fail_box.rules['32:3:ALLIED:override'] == nil
            and latest_fail_box.rules['32:3:GERMAN:override'] == nil
            and latest_fail_box.rules['19:3:GERMAN:override'] == true
    )
end

local function oversized_standing(confirm, env, transport, standing, north, south)
    local big_report = build_oversized_report(env, north.here)
    local big_session = env.ground.open(env)
    big_session.record(north.here, { opening = big_report, report = big_report })
    big_session.record(south.here, south.first)
    local big_state = { version = 3, ticket = 'DF_31_7', book = big_session.save() }
    local big_box = bridge(transport)
    standing.arm(env, big_box.api, big_state)
    confirm(
        type(big_box.values['df.g.b1']) == 'string'
            and #big_box.values['df.g.b1'] == 16384
            and type(big_box.values['df.g.b2']) == 'string'
            and #big_box.values['df.g.b2'] > 0
            and #big_box.values['df.g.b2'] <= 16384
    )
    local big_plan = standing.plan(env, big_box.api, big_state.ticket, north.there)
    confirm(big_plan and big_plan.count > 0)
    -- Shrinking back to <= 16 KiB removes stale trailing df.g.b2 bucket cleanly.
    big_session.record(north.here, north.first)
    big_state.book = big_session.save()
    big_box.values['df.in'] = nil
    standing.arm(env, big_box.api, big_state)
    confirm(big_box.values['df.g.b1'] ~= nil and big_box.values['df.g.b2'] == nil)
    -- Per-field encode error skips only that field without wiping other regions' rules or df.in.
    local bad_encode_box = bridge(transport)
    local real_encode = env.carry.encode
    env.carry.encode = function(rep, ...)
        if rep.region == 32 then
            error('forced single-field encode failure')
        end
        return real_encode(rep, ...)
    end
    local ok_iso = pcall(standing.arm, env, bad_encode_box.api, big_state)
    env.carry.encode = real_encode
    confirm(
        ok_iso
            and bad_encode_box.values['df.in'] == big_state.ticket
            and bad_encode_box.values['df.g']:find('df.g.32.1:', 1, true) == nil
            and bad_encode_box.rules['32:2:ALLIED:override'] == nil
            and bad_encode_box.values['df.g']:find('df.g.19.2:', 1, true) ~= nil
            and bad_encode_box.rules['19:3:GERMAN:override'] == true
    )
    latest_encode_failure(confirm, env, transport, standing, north, south)
end

local function capped_bridge(transport, max_entries)
    local box = bridge(transport)
    local max_bytes = 16384
    local raw_set, raw_del = box.api.KV_Set, box.api.KV_Del
    local used = 0
    box.api.KV_Set = function(name, value)
        if
            type(name) ~= 'string'
            or #name == 0
            or #name > 64
            or type(value) ~= 'string'
            or #value > max_bytes
        then
            return nil, 'ERR_KV_REJECTED'
        end
        if box.values[name] == nil and used >= max_entries then
            return nil, 'ERR_KV_REJECTED'
        end
        local fresh = box.values[name] == nil
        local ok, why = raw_set(name, value)
        if ok and fresh then
            used = used + 1
        end
        return ok, why
    end
    box.api.KV_Del = function(name)
        local had = box.values[name] ~= nil
        local ok, why = raw_del(name)
        if ok and had then
            used = used - 1
        end
        return ok, why
    end
    box.used = function()
        return used
    end
    return box
end

local function clone_depth_with_261(depth_data)
    local routes, sites = {}, {}
    local total = 0
    for k, v in pairs(depth_data.sites) do
        sites[k] = v
    end
    for r, route in pairs(depth_data.routes) do
        routes[r] = route
        for _ in pairs(route.sites) do
            total = total + 1
        end
    end
    local rid = 200
    while total < 261 do
        rid = rid + 1
        if not routes[rid] then
            local r_sites = {}
            local span = math.min(4, 261 - total)
            for dep = 1, span do
                local sname = 'synr' .. rid .. 'd' .. dep
                sites[sname] = {
                    title = 'R' .. rid .. ': D' .. dep,
                    instance = 'V2_SYN_R' .. rid .. '_D' .. dep .. '_1916',
                    homeX = 20,
                    homeY = -10780,
                    awayX = 20,
                    awayY = 11620,
                }
                r_sites[dep] = sname
                total = total + 1
            end
            routes[rid] = {
                source = 19,
                frame = 'wide',
                attacker = 'Faction1_Strategic',
                defender = 'Faction2_Strategic',
                originMaximum = 2,
                maximum = span,
                year = 1916,
                sites = r_sites,
            }
        end
    end
    local data = {}
    for k, v in pairs(depth_data) do
        data[k] = v
    end
    data.routes, data.sites = routes, sites
    return data
end

local function simple_pair(env, f)
    local lo, hi = -8380, 9220
    if f.advance == 19200 then
        lo, hi = -6780, 7620
    end
    local y1, y2, t1, t2, a1, a2 = lo, hi, 'B03', 'B', 90.022003173828125, 269.97802734375
    if f.homeY >= 0 then
        y1, y2, t1, t2, a1, a2 = hi, lo, 'B', 'B03', 269.97802734375, 90.022003173828125
    end
    local rows = {
        env.carry.row(1, 'H', 'F1', '001', false, f.homeX, f.homeY, 90.022003173828125, 2000, 2000) .. '#',
        env.carry.row(2, 'H', 'F2', '001', false, f.awayX, f.awayY, 90.022003173828125, 2000, 2000) .. '#',
        env.carry.row(3, t1, 'F1', '001', false, 20, y1, a1, 800, 800) .. '#',
        env.carry.row(4, t2, 'F2', '001', false, 20, y2, a2, 800, 800) .. '#',
    }
    local rep = {
        region = f.region,
        depth = f.depth,
        instance = f.instance,
        age = 17,
        previous = 0,
        count = #rows,
        rows = rows,
    }
    return { opening = rep, report = rep }
end

local function synthetic_261_campaign(env)
    local orig = env.depthData
    local data = clone_depth_with_261(orig)
    env.depthData = data
    local session = env.ground.open(env)
    local hg_book = { version = 1, serial = 0, fields = {} }
    local hg_n, sample_field = 0, nil
    for region, route in pairs(data.routes) do
        for dep in pairs(route.sites) do
            local map = assert(env.depth.field(data, region, dep, 17, 0))
            local f = env.carry.battle(env.carryData, map, 17, 0, env.rt.util)
            session.record(f, simple_pair(env, f))
            if region == 32 and dep == 1 then
                sample_field = f
            end
        end
        if hg_n < 60 or region == 32 then
            local m1 = assert(env.depth.field(data, region, 1, 17, 0))
            hg_book = env.held_ground.apply_snapshot(hg_book, {
                region = region,
                depth = 1,
                instance = m1.instance,
                previous = 0,
                holder = defender(route),
                hq_owners = env.held_groundData.hq_objects,
                cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1' },
            }, env.held_groundData, env.rt.util)
            hg_n = hg_n + 1
        end
    end
    return orig,
        { version = 3, ticket = 'DF_261_1', book = session.save(), held_ground = hg_book },
        sample_field
end

local function partial_headroom_and_legacy(confirm, env, transport, standing, north, south)
    -- Partial df.g.b* truncation: 32:1 (older, oversized ~17 KiB) + 32:2 (newer, small) + 19:2 (newest, small).
    -- With 302 foreign keys in a 320-slot bridge, only 2 slots remain above the 16-slot headroom:
    -- 19:2 and 32:2 fit in df.g.b1 while 32:1 overflows into df.g.b2..b3 and is omitted.
    local big_report = build_oversized_report(env, north.here)
    local sess = env.ground.open(env)
    sess.record(north.here, { opening = big_report, report = big_report })
    sess.record(north.there, north.second)
    sess.record(south.here, south.first)
    local state = { version = 3, ticket = 'DF_PART_1', book = sess.save() }

    -- 1) Partial truncation: 32:2 and 19:2 publish in df.g.b1; 32:1 (visited, omitted) MUST NOT
    -- be armed with a neighbour-substitution rule from 32:2.
    local part = capped_bridge(transport, 320)
    for i = 1, 303 do
        assert(part.api.KV_Set('other.p' .. i, 'v'))
    end
    -- Also seed a stale non-contiguous trailing bucket and legacy key to verify cleanup.
    assert(part.api.KV_Set('df.g.32.1', 'stale-legacy'))
    assert(part.api.KV_Set('df.g.b5', 'stale-gap-bucket'))
    standing.arm(env, part.api, state)
    confirm(part.values['df.in'] == state.ticket and part.values['df.g.b1'] ~= nil, 'partial b1 kept')
    confirm(part.values['df.g.b2'] == nil and part.values['df.g.b5'] == nil, 'stale gap bucket cleared')
    confirm(part.values['df.g.32.1'] == nil, 'legacy key cleared')
    confirm(part.values['df.g']:find('df.g.19.2:', 1, true) ~= nil, 'newest 19:2 kept')
    confirm(part.values['df.g']:find('df.g.32.2:', 1, true) ~= nil, 'newer 32:2 kept')
    confirm(part.values['df.g']:find('df.g.32.1:', 1, true) == nil, 'oldest oversized 32:1 omitted')
    for rule_key in pairs(part.rules) do
        confirm(not rule_key:match('^32:1:'), 'omitted visited 32:1 must not arm neighbour rule: ' .. rule_key)
    end
    confirm(part.rules['19:3:GERMAN:override'] == true, 'other region rule still armed')

    -- 2) Multi-bucket cross-boundary slice read: 19:2 starts at offset 1 in b1, pushing 32:1 across b1->b2.
    local span_sess = env.ground.open(env)
    span_sess.record(north.here, { opening = big_report, report = big_report })
    span_sess.record(south.here, south.first)
    local span_state = { version = 3, ticket = 'DF_PART_2', book = span_sess.save() }
    local full_b = capped_bridge(transport, 320)
    standing.arm(env, full_b.api, span_state)
    confirm(full_b.values['df.g.b1'] ~= nil and full_b.values['df.g.b2'] ~= nil, 'multi-bucket layout')
    local off32, len32 = full_b.values['df.g']:match('df%.g%.32%.1:%d+:%d+:(%d+):(%d+)')
    confirm(tonumber(off32) > 1 and tonumber(off32) + tonumber(len32) - 1 > 16384, '32:1 spans b1->b2')
    local plan32 = standing.plan(env, full_b.api, span_state.ticket, north.there)
    confirm(plan32 and plan32.count > 0, 'cross-bucket 32:1 decoded cleanly')

    -- 3) Legacy per-key index fallback: standing.plan still reads legacy df.g.<r>.<d> when indexed.
    local leg = bridge(transport)
    local leg_s = env.ground.open(env)
    leg_s.record(north.here, north.first)
    local leg_v = assert(leg_s.visit(32, 1))
    local raw_text = env.carry.encode(leg_v.report, state.ticket, leg_v.field, env.rt.util)
    local header = raw_text:match('^[^\n]+')
    local idx = state.ticket .. '\ndf.g.32.1:1:' .. tostring(env.carry.checksum(header))
    leg.values['df.g'] = tostring(env.carry.checksum(idx)) .. '\n' .. idx
    leg.values['df.g.32.1'] = raw_text
    local leg_plan = standing.plan(env, leg.api, state.ticket, north.there)
    confirm(leg_plan and not leg_plan.returning and leg_plan.count > 0, 'legacy df.g.<r>.<d> fallback works')
end

local function legacy_v1_v2_and_orphan_return(confirm, env, transport, standing)
    -- 1) Loading an old schema v1 or v2 save migrates cleanly to a fresh v3 book and arms df.in.
    for _, old_ver in ipairs({ 1, 2 }) do
        local box = bridge(transport)
        local old_save = { version = old_ver, ticket = 'DF_10_5', older = {} }
        local ok, res, phase = pcall(standing.resume, env, box.api, old_save, true)
        confirm(ok and type(res) == 'table' and res.version == 3, 'v' .. old_ver .. ' save must migrate to v3')
        confirm(phase == 'load' and type(res.ticket) == 'string', 'v' .. old_ver .. ' gets fresh ticket')
        standing.arm(env, box.api, res)
        confirm(
            box.values['df.in'] == res.ticket and box.values['df.g'] ~= nil,
            'v' .. old_ver .. ' arms cleanly'
        )
    end

    -- 2) Returning from a battle with saved == nil or legacy v1/v2 save must not brick future returns.
    for _, old_state in ipairs({ false, { version = 2, ticket = 'DF_10_5', older = {} } }) do
        local ret_box = bridge(transport)
        ret_box.returned = true
        ret_box.values['df.in'] = 'DF_10_5'
        ret_box.values['df.field'] = '32:1:17:0'
        ret_box.values['df.end'] = 'stale'
        local arg = old_state or nil
        local ok_ret, res_ret = pcall(standing.resume, env, ret_box.api, arg, true)
        confirm(
            ok_ret and type(res_ret) == 'table' and res_ret.version == 3,
            'orphan return recovers to fresh v3'
        )
        confirm(not ret_box.returned, 'orphan tactical return flag consumed')
        confirm(
            ret_box.values['df.field'] == nil and ret_box.values['df.end'] == nil,
            'stale handoff keys cleared'
        )
        standing.arm(env, ret_box.api, res_ret)
        confirm(ret_box.values['df.in'] == res_ret.ticket, 'recovered campaign arms df.in for next battle')
    end

    -- 3) Truly invalid non-table, unknown-version, or corrupt v3 saves still fail closed.
    local bad_box = bridge(transport)
    confirm(not pcall(standing.resume, env, bad_box.api, { version = 0, ticket = 'DF_1_1', book = {} }, true))
    confirm(not pcall(standing.resume, env, bad_box.api, { version = 3, ticket = 'DF_1_1' }, true))
    confirm(not pcall(standing.resume, env, bad_box.api, { version = 99, ticket = 'DF_1_1', book = {} }, true))
    -- Direct settlement.collect without allow_orphan still rejects ticketless returns.
    local strict_box = bridge(transport)
    strict_box.returned = true
    confirm(not pcall(env.settlement.collect, env, strict_box.api, nil, true))
end

local function orphan_return_negative_paths(confirm, env, transport, standing)
    -- 1) Disabled config refuses before consuming the return latch or deleting KV.
    local dis_box = bridge(transport)
    dis_box.returned = true
    dis_box.values['df.field'] = '32:1:17:0'
    env.rt.config.enabled = false
    local ok_dis = pcall(standing.resume, env, dis_box.api, nil, true)
    env.rt.config.enabled = true
    confirm(not ok_dis, 'disabled config refuses orphan return')
    confirm(
        dis_box.returned == true and dis_box.values['df.field'] == '32:1:17:0',
        'disabled leaves latch and KV untouched'
    )

    -- 2) Unconfirmed / failing Consume_Tactical_Return fails closed.
    local unc_box = bridge(transport)
    unc_box.returned = true
    unc_box.values['df.field'] = '32:1:17:0'
    unc_box.api.Consume_Tactical_Return = function()
        return false, 'busy'
    end
    confirm(not pcall(standing.resume, env, unc_box.api, nil, true))
    confirm(unc_box.returned == true, 'failed consume leaves return latch active')

    -- 3) Partial KV_Del failure during orphan cleanup tries all remaining keys and throws.
    local del_box = bridge(transport)
    del_box.returned = true
    del_box.values['df.in'] = 'DF_10_5'
    del_box.values['df.field'] = '32:1:17:0'
    del_box.values['df.end'] = 'stale'
    local raw_del = del_box.api.KV_Del
    del_box.api.KV_Del = function(name)
        if name == 'df.field' then
            return nil, 'io error'
        end
        return raw_del(name)
    end
    confirm(not pcall(standing.resume, env, del_box.api, nil, true))
    confirm(
        del_box.values['df.in'] == nil
            and del_box.values['df.end'] == nil
            and del_box.values['df.field'] == '32:1:17:0',
        'partial KV_Del failure cleans other keys and refuses recovery'
    )
end

local function full_261_and_headroom(confirm, env, transport, standing)
    local orig, state, sample_field = synthetic_261_campaign(env)
    local capped = capped_bridge(transport, 320)
    local ok_arm, arm_err = pcall(standing.arm, env, capped.api, state)
    confirm(ok_arm, '261-field standing.arm failed: ' .. tostring(arm_err))
    confirm(capped.values['df.in'] == state.ticket and capped.values['df.g'] ~= nil, 'missing df.in or df.g')
    confirm(next(capped.rules) ~= nil, 'standing recreate rules were wiped')
    confirm(capped.used() <= 213, 'expected at least 1/3 KV headroom, used=' .. tostring(capped.used()))
    local plan = standing.plan(env, capped.api, state.ticket, sample_field)
    confirm(plan and plan.returning and plan.count > 0, 'failed to decode packed 261-field plan')

    -- Tight store (308/320 foreign keys): keeps headroom, commits df.in, never loses saved data.
    local tight = capped_bridge(transport, 320)
    for i = 1, 308 do
        assert(tight.api.KV_Set('other.k' .. i, 'v'))
    end
    local ok_tight, tight_err = pcall(standing.arm, env, tight.api, state)
    confirm(ok_tight, 'tight-store standing.arm failed: ' .. tostring(tight_err))
    confirm(tight.values['df.in'] == state.ticket and tight.values['df.g'] ~= nil, 'tight store missing df.in')
    confirm(
        tight.values['other.k1'] == 'v' and tight.values['other.k308'] == 'v',
        'tight store touched foreign keys'
    )
    confirm(state.book.fields['32:1'] ~= nil and state.held_ground.fields['32:1'] ~= nil, 'saved book modified')

    -- Completely full store (320/320 foreign keys): fails cleanly without wiping saved data or foreign keys.
    local full = capped_bridge(transport, 320)
    for i = 1, 320 do
        assert(full.api.KV_Set('other.k' .. i, 'v'))
    end
    local ok_full = pcall(standing.arm, env, full.api, state)
    confirm(not ok_full and not next(full.rules), 'completely full store should not arm partial rules')
    confirm(
        full.values['other.k1'] == 'v' and full.values['other.k320'] == 'v',
        'full store wiped foreign keys'
    )
    confirm(
        state.book.fields['32:1'] ~= nil and state.held_ground.fields['32:1'] ~= nil,
        'full store wiped saved state'
    )

    env.depthData = orig
end

return function(confirm, env, transport, lib, north, south, deep, campaign, openings)
    local standing = lib('V2_Front_Standing')
    env.rt.config.enabled = true
    env.settlement = lib('Settlement')
    env.ground = lib('V2_Front_GroundBook')
    local original = env.depthData
    env.depthData = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    freshBorder(confirm, env, transport, standing, north)
    for _, run in ipairs(openings) do
        recoveredStar(confirm, env, transport, standing, run)
        refusals(confirm, env, transport, standing, run)
    end
    env.held_ground = lib('Mechanics/held_ground')
    env.held_groundData = lib('Mechanics/held_groundData')
    env.held_ground_rt = lib('V2_HeldGround')
    fullFront(confirm, env, transport, standing, campaign)
    full_261_and_headroom(confirm, env, transport, standing)
    env.held_ground, env.held_groundData, env.held_ground_rt = nil, nil, nil
    env.depthData = original
    returnTrip(confirm, env, transport, standing)
    -- The two-date observer has no fixed banks: never arm the reverse opening.
    local pilot = env.ground.open(env)
    pilot.record(north.there, north.second)
    local prior, mailbox = rearm(env, transport, standing, pilot)
    for key in pairs(mailbox.rules) do
        confirm(not key:match('^32:1:'))
    end
    confirm(not pcall(standing.plan, env, mailbox.api, prior.ticket, north.target))
    refusals(confirm, env, transport, standing, north)
    deeper(confirm, env, transport, standing, north, deep)
    customOpening(confirm, env, transport, standing, north)
    local box = bridge(transport)
    local session = env.ground.open(env)
    session.record(north.here, north.first)
    session.record(south.here, south.first)
    local state = { version = 3, ticket = 'DF_31_2', book = session.save() }
    standing.arm(env, box.api, state)
    confirm(box.rules['32:2:ALLIED:override'] and box.rules['19:3:GERMAN:override'])
    for _, run in ipairs({ north, south }) do
        local forward = standing.plan(env, box.api, state.ticket, run.there)
        confirm(forward.count == 2 and not forward.returning)
        -- The shared command retains its fixture pose. The fresh one must match the native post.
        local posts = 0
        for _, work in ipairs(env.carry.census(forward.report, run.there, env.rt.util)) do
            if work.tag == 'H' then
                confirm(work.angle == (work.side == run.side and 90 or 90.022003173828125))
                posts = posts + 1
            end
        end
        confirm(posts == 2)
    end
    session.record(north.there, north.second)
    session.record(south.there, south.second)
    state.book = session.save()
    box = bridge(transport)
    local cold = standing.resume(env, box.api, state, true)
    standing.arm(env, box.api, cold)
    local leaf = '32:1:ALLIED:FAR_20X25_MAP_02_000_ALLIED_'
    confirm(box.rules[leaf .. '1916'] and box.rules[leaf .. '1918'])
    confirm(box.rules['19:2:GERMAN:override'] and not box.rules['19:3:GERMAN:override'])
    confirm(not box.rules['32:2:ALLIED:override'])
    confirm(standing.plan(env, box.api, cold.ticket, north.target).returning)
    confirm(standing.plan(env, box.api, cold.ticket, south.target).returning)
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, north.there))
    confirm(not pcall(standing.plan, env, box.api, state.ticket, north.target))
    -- Corrupting the packed bucket byte for 32:1 rejects 32:1 while leaving 19:2 valid.
    local raw_idx = box.values['df.g']
    local off32 = tonumber(raw_idx:match('df%.g%.32%.1:%d+:%d+:(%d+):%d+'))
    assert(off32, 'missing 32:1 offset')
    local b1 = box.values['df.g.b1']
    box.values['df.g.b1'] = b1:sub(1, off32) .. 'X' .. b1:sub(off32 + 2)
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, north.target))
    confirm(standing.plan(env, box.api, cold.ticket, south.target).returning)
    box = bridge(transport)
    box.fail = true
    confirm(not pcall(standing.arm, env, box.api, cold) and not next(box.rules))
    confirm(not box.values['df.in'] and not box.values['df.g'])
    confirm(cold.book.fields['19:2'] and cold.book.fields['32:1'])
    oversized_standing(confirm, env, transport, standing, north, south)
    partial_headroom_and_legacy(confirm, env, transport, standing, north, south)
    legacy_v1_v2_and_orphan_return(confirm, env, transport, standing)
    orphan_return_negative_paths(confirm, env, transport, standing)
end
