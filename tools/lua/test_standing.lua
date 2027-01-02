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
    confirm(why == 'load' and state.ticket ~= loaded.ticket and cold.values['df.g.32.1'])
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
    box.values['df.g.' .. run.here.region .. '.2'] = nil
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
            cp_owners = { CAPTURE_POINT_GERMAN_01_000 = 'F1', CAPTURE_POINT_ALLIED_01_000 = 'F2' },
        }, env.held_groundData, env.rt.util)
    end
    return book
end

local function checkFlags(confirm, env, box, state, loaded)
    local hg, data = env.held_ground, env.held_groundData
    local session = env.ground.open(env, loaded.book)
    local packets = 0
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local raw = box.values[hg.kv_key(region, depth, data)]
            if depth == session.latest(region) then
                local pkt = assert(hg.decode_packet(raw, loaded.ticket, data))
                local field = assert(session.visit(region, depth)).field
                confirm(not hg.decode_packet(raw, state.ticket, data))
                confirm(pkt.holder == defender(route))
                confirm(pkt.region == region and pkt.depth == depth and pkt.instance == field.instance)
                confirm(
                    pkt.flags.CAPTURE_POINT_GERMAN_01_000 == 'F1'
                        and pkt.flags.CAPTURE_POINT_ALLIED_01_000 == 'F2'
                )
                packets = packets + 1
            else
                confirm(raw == nil)
            end
        end
    end
    confirm(packets == 29 and loaded.held_ground.serial == packets)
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
            local slot = 'df.g.' .. region .. '.' .. depth
            local visit = assert(session.visit(region, depth), 'missing saved visit')
            local report = env.carry.decode(box.values[slot], ticket, visit.field, env.rt.util)
            confirm(report.count == 192 and report.instance == visit.field.instance)
            takeRules(region, depth, hold, site)
            if depth ~= hold then
                local plan = standing.plan(env, box.api, ticket, visit.field)
                confirm(plan.returning and plan.count > 0 and plan.report.instance == visit.field.instance)
                returns = returns + 1
            end
        end
    end
    confirm(returns == 47 and not next(box.rules))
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
    confirm(phase == 'load' and loaded.ticket ~= state.ticket and reads == 29)
    standing.arm(env, box.api, loaded)
    checkFlags(confirm, env, box, state, loaded)
    confirm(box.values['other.mod'] == 'leave alone' and box.values['df.hg.end'] == nil)
    local keys = 0
    for key in pairs(box.values) do
        confirm(#key <= 64)
        keys = keys + 1
    end
    -- 76 reports, 29 captures, index, commit key and the unrelated value.
    confirm(keys == 108)
    local session = env.ground.open(env, loaded.book)
    checkReturns(confirm, env, standing, session, box, loaded.ticket)

    -- Lose one territory between saves. Its flag packet must vanish while
    -- its works and the other twenty-eight front sectors remain available.
    local cold = bridge(transport)
    local lost = env.held_ground.kv_key(19, session.latest(19), env.held_groundData)
    cold.values[lost] = assert(box.values[lost], 'missing Verdun flags')
    cold.api.region_state = function(region)
        local current = box.api.region_state(region)
        if region == 19 then
            current.holder = 'F2'
        end
        return current
    end
    local changed = standing.resume(env, cold.api, loaded, true)
    standing.arm(env, cold.api, changed)
    confirm(reads == 58 and cold.values[lost] == nil)
    for region in pairs(env.depthData.routes) do
        local depth = session.latest(region)
        confirm(cold.values['df.g.' .. region .. '.' .. depth] ~= nil)
        local slot = env.held_ground.kv_key(region, depth, env.held_groundData)
        confirm((cold.values[slot] ~= nil) == (region ~= 19))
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
            and latest_fail_box.values['df.g.32.1'] ~= nil
            and latest_fail_box.values['df.g.32.2'] == nil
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
        type(big_box.values['df.g.32.1']) == 'string'
            and #big_box.values['df.g.32.1'] == 16384
            and type(big_box.values['df.g.32.1.2']) == 'string'
            and #big_box.values['df.g.32.1.2'] > 0
            and #big_box.values['df.g.32.1.2'] <= 16384
    )
    local big_plan = standing.plan(env, big_box.api, big_state.ticket, north.there)
    confirm(big_plan and big_plan.count > 0)
    -- Shrinking back to <= 16 KiB removes stale .2 chunk cleanly.
    big_session.record(north.here, north.first)
    big_state.book = big_session.save()
    big_box.values['df.in'] = nil
    standing.arm(env, big_box.api, big_state)
    confirm(big_box.values['df.g.32.1'] ~= nil and big_box.values['df.g.32.1.2'] == nil)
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
            and bad_encode_box.values['df.g.32.1'] == nil
            and bad_encode_box.rules['32:2:ALLIED:override'] == nil
            and bad_encode_box.values['df.g.19.2'] ~= nil
            and bad_encode_box.rules['19:3:GERMAN:override'] == true
    )
    latest_encode_failure(confirm, env, transport, standing, north, south)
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
    box.values['df.g.32.1'] = box.values['df.g.19.2']
    confirm(not pcall(standing.plan, env, box.api, cold.ticket, north.target))
    confirm(standing.plan(env, box.api, cold.ticket, south.target).returning)
    box = bridge(transport)
    box.fail = true
    confirm(not pcall(standing.arm, env, box.api, cold) and not next(box.rules))
    confirm(not box.values['df.in'] and not box.values['df.g'])
    confirm(cold.book.fields['19:2'] and cold.book.fields['32:1'])
    oversized_standing(confirm, env, transport, standing, north, south)
end
