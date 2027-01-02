-- No strategic result is inferred from the order, age or battle count.
-- Count plain payload, not game serializer overhead. Synthetic centres here
-- test storage, not physical placement on an actual battlefield.
local function bytes(item)
    if type(item) ~= 'table' then
        return type(item) == 'string' and #item or 8
    end
    local total = 0
    for key, value in pairs(item) do
        total = total + bytes(key) + bytes(value)
    end
    return total
end

local function capacity(confirm, book, env, transport, fields)
    local session = book.open(env)
    local ticket = 'DF_31_1'
    local function record(region, level)
        local box = transport.mailbox()
        box.values['df.in'] = ticket
        local field = transport.deliver(env, box, region, 17, 3, 192, level)
        local function report(key)
            return env.carry.decode(box.values[key], ticket, field, env.rt.util)
        end
        session.record(field, { opening = report('df.begin'), report = report('df.end') })
    end
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            record(region, depth)
        end
    end
    local saved = session.save()
    local size, maximum = bytes(saved), 0
    for _, entry in pairs(saved.fields) do
        maximum = math.max(maximum, bytes(entry))
    end
    local restored = book.open(env, saved)
    confirm(saved.serial == fields and maximum <= 16384 and bytes(restored.save()) == size)
    confirm(size <= fields * 12 * 1024 and maximum < 12 * 1024)
    for region, route in pairs(env.depthData.routes) do
        for depth in pairs(route.sites) do
            local visit = assert(restored.visit(region, depth))
            confirm(visit.report.count == 192 and visit.field.region == region and visit.field.depth == depth)
        end
    end
    local intact = restored.save()
    saved.fields['32:2'].rows[4] = string.rep('x', 254)
    local partial = book.open(env, saved)
    confirm(partial.visit(32, 2).report.count == 191 and partial.visit(19, 2).report.count == 192)
    confirm(partial.save().fields['32:2'].count == 191)
    return intact
end

local function checkStrip(confirm, rows, run, plan)
    confirm(rows[5].tag == 'A' and rows[6].side == run.side)
    if run.there.shift == 19200 then
        confirm(rows[5].side ~= run.side and plan.captured[5] == rows[5].side)
    else
        confirm(not plan.captured[5])
    end
end

local function checkProjection(confirm, env, plan, run, option)
    local rows = {}
    for _, work in ipairs(env.carry.census(plan.report, run.target, env.rt.util)) do
        rows[work.id] = work
    end
    checkStrip(confirm, rows, run, plan)
    if option == 'dead' then
        confirm(not rows[3] and not rows[4] and rows[5].connections == '')
    else
        local turned = option == 'preTurn'
        confirm(rows[3].hp == 317.5 and rows[3].side ~= run.side and plan.captured[3] == rows[3].side)
        confirm(rows[3].tag == (turned and 'B03' or 'A'))
        confirm(rows[5].connections == (turned and '0:3:0' or '0:3:1'))
        confirm(rows[4].connections == (turned and '1:3:1' or '1:3:0'))
    end
end

local function projection(confirm, fixture, source, observed, env, book, region, depth, option, shape)
    local project, run = observed(fixture, source, region, depth, option, shape)
    if shape then
        local rows = assert(project())
        confirm(rows[13].rawY == shape.direction * (run.there.shift - 9800))
        confirm(rows[13].side ~= run.side and rows[6].side == run.side)
        local shaped = { depthData = run.depthData }
        for key, value in pairs(env) do
            shaped[key] = shaped[key] or value
        end
        env = shaped
    end
    local session = book.open(env)
    session.record(run.here, run.first)
    local capture = assert(book.plan(env, session, run.there))
    confirm(not capture.returning and capture.count == (run.there.shift == 19200 and 3 or 2))
    confirm(not book.plan(env, session, run.here))
    session.record(run.there, run.second)
    local saved = session.save()
    session = book.open(env, saved)
    session.record(run.there, run.second)
    session = book.open(env, session.save())
    -- Another front can have a lower count, even after two tactical battles.
    if shape and shape.returnAge then
        run.target.age = shape.returnAge
    end
    run.target.previous = 0
    run.target.instance = assert(env.depth.field(env.depthData, region, depth, run.target.age, 0)).instance
    local plan = assert(book.plan(env, session, run.target))
    confirm(plan.returning and not book.plan(env, session, run.there))
    checkProjection(confirm, env, plan, run, option)
    local pair = { opening = plan.report, report = plan.report }
    session.record(run.target, pair)
    local again = assert(book.plan(env, book.open(env, session.save()), run.there))
    confirm(again.returning and again.count > 0)
end

local function newPose(confirm, env, book, run)
    local session = book.open(env)
    session.record(run.here, run.first)
    local changed = env.rt.util.copy(run.second)
    for _, report in ipairs({ changed.opening, changed.report }) do
        report.rows[3] = report.rows[3]:gsub('|B03|', '|B02|'):gsub('|90|', '|31|')
    end
    session.record(run.there, changed)
    local back = assert(book.plan(env, session, run.target))
    local found = false
    for _, work in ipairs(env.carry.census(back.report, run.target, env.rt.util)) do
        confirm(work.id ~= 3 and (work.id ~= 5 or work.connections == ''))
        if work.tag == 'B02' then
            found = back.captured[work.id] == work.side
        end
    end
    confirm(found)
end

local function checkDirections(confirm, fixture, source, observed, env, book)
    for _, mode in ipairs({ 'preTurn', 'dead', 'upgrade' }) do
        projection(confirm, fixture, source, observed, env, book, 32, 1, mode)
        projection(confirm, fixture, source, observed, env, book, 32, 2, mode)
        projection(confirm, fixture, source, observed, env, book, 19, 2, mode)
        local verdun = { campaign = true, direction = -1 }
        for depth = 1, 3 do
            projection(confirm, fixture, source, observed, env, book, 19, depth, mode, verdun)
        end
        local north = { campaign = true, direction = 1 }
        for _, region in ipairs({ 16, 20, 23, 33, 40 }) do
            projection(confirm, fixture, source, observed, env, book, region, 1, mode, north)
        end
        for _, region in ipairs({ 14, 15, 21, 29, 38, 39, 41, 43, 61, 62, 85, 88, 100, 104, 105, 134, 153, 154 }) do
            projection(confirm, fixture, source, observed, env, book, region, 1, mode, north)
        end
        for depth = 1, 2 do
            for _, region in ipairs({ 24, 37, 57, 91 }) do
                projection(confirm, fixture, source, observed, env, book, region, depth, mode, north)
            end
            for _, region in ipairs({ 16, 20, 23, 33, 40 }) do
                projection(confirm, fixture, source, observed, env, book, region, depth + 1, mode, north)
            end
        end
        -- Re-enter each opening via a newly exposed border. Earlier age,
        -- same wound and links. A second cold load must still reach the next field.
        local fresh = { campaign = true, direction = 1, returnAge = 0 }
        for _, region in ipairs({
            15,
            16,
            20,
            21,
            23,
            29,
            32,
            33,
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
            100,
            104,
            134,
            153,
            154,
        }) do
            projection(confirm, fixture, source, observed, env, book, region, 1, mode, fresh)
        end
        -- The south army on a dated approach need not be the invader.
        -- Cross every new native seam, including both lengths of advance.
        for _, region in ipairs({ 1, 2, 26, 58 }) do
            projection(confirm, fixture, source, observed, env, book, region, 1, mode, {
                campaign = true,
                direction = -1,
                returnAge = 0,
            })
        end
        for _, region in ipairs({ 31, 50, 54 }) do
            projection(confirm, fixture, source, observed, env, book, region, 1, mode, fresh)
        end
        -- A new direction of attack can expose Kemmelberg, not just Wulvergem.
        projection(confirm, fixture, source, observed, env, book, 57, 2, mode, fresh)
        projection(confirm, fixture, source, observed, env, book, 32, 3, mode, north)
        -- Étrépilly to Chambry: French command on the north, Germans advance north.
        projection(confirm, fixture, source, observed, env, book, 19, 2, mode, {
            frame = 'standard',
            direction = 1,
            anchors = { { 7220, 11620, -9100, -10780 }, { -5740, 12420, 7220, -10780 } },
        })
    end
end

local function fill_dense_rows(carry, field, rows, ys, side, tag, ang, cap)
    for _, y in ipairs(ys) do
        for x = -10540, 10580, 1920 do
            local near_hq = (math.abs(x - field.homeX) < 100 and math.abs(y - field.homeY) < 100)
                or (math.abs(x - field.awayX) < 100 and math.abs(y - field.awayY) < 100)
            if #rows < cap and not near_hq and math.abs(x) + 962 < field.clearX then
                local hp = (#rows == 2 and side == 'F1') and 200 or 800
                local flags = hp < 800 and '011' or '001'
                rows[#rows + 1] = carry.row(#rows + 1, tag, side, flags, false, x, y, ang, hp, 800) .. '#'
            end
        end
    end
end

local function make_dense_report(carry, field, f1_ys, f2_ys, cap)
    local rows = {
        carry.row(1, 'H', 'F1', '001', false, field.homeX, field.homeY, 90.022003173828125, 2000, 2000) .. '#',
        carry.row(2, 'H', 'F2', '001', false, field.awayX, field.awayY, 90.022003173828125, 2000, 2000) .. '#',
    }
    fill_dense_rows(carry, field, rows, f1_ys, 'F1', 'B03', 90.022003173828125, cap)
    fill_dense_rows(carry, field, rows, f2_ys, 'F2', 'B', 269.97802734375, cap)
    return {
        region = field.region,
        depth = field.depth,
        instance = field.instance,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    }
end

local function dense_thionville_fixture(env)
    local m1 = assert(env.depth.field(env.depthData, 32, 1, 17, 0))
    local f1 = env.carry.battle(env.carryData, m1, 17, 0, env.rt.util)
    local m2 = assert(env.depth.field(env.depthData, 32, 2, 18, 1))
    local f2 = env.carry.battle(env.carryData, m2, 18, 1, env.rt.util)
    local m2n = assert(env.depth.field(env.depthData, 32, 2, 19, 2))
    local t2 = env.carry.battle(env.carryData, m2n, 19, 2, env.rt.util)
    local r1 = make_dense_report(env.carry, f1, { -9980 }, { 9220, 10820, 12420, 14020 }, 120)
    return f1, f2, t2, r1
end

local function dense_strip_merge(confirm, env, book, notes)
    local f1, f2, t2, r1 = dense_thionville_fixture(env)
    -- Legal 155-work battle on 32:2 + legal 48-work shared strip on 32:1 => 203 > 192 works combined.
    local r2 = make_dense_report(
        env.carry,
        f2,
        { -6780, -5180, -3580, -1980, -380 },
        { 1220, 2820, 4420, 6020, 7620, 9220, 10820, 12420 },
        155
    )
    confirm(r1.count <= 192 and r2.count <= 192)
    local sess = book.open(env)
    sess.record(f2, { opening = r2, report = r2 })
    sess.record(f1, { opening = r1, report = r1 })
    local before_notes = #notes
    local merged, why = book.plan(env, sess, t2)
    confirm(merged ~= nil, 'SOAK-07: dense >192 merge must trim instead of crashing: ' .. tostring(why))
    confirm(merged.report.count == 192, 'trimmed cleanly to 192 limit')
    local works = env.carry.census(merged.report, t2, env.rt.util)
    local hqs, f1_n, f2_n, kept_damaged = 0, 0, 0, false
    for _, w in ipairs(works) do
        if w.tag == 'H' then
            hqs = hqs + 1
        elseif w.side == 'F1' then
            f1_n = f1_n + 1
            if w.hp == 200 then
                kept_damaged = true
            end
        else
            f2_n = f2_n + 1
        end
    end
    confirm(hqs == 2 and f1_n > 0 and f2_n > 0, 'both HQs and both armies preserved')
    confirm(not kept_damaged, 'damaged rear F1 work trimmed ahead of healthy front works')
    local logged_limit = false
    for i = before_notes + 1, #notes do
        if notes[i]:find(': limit', 1, true) then
            logged_limit = true
            break
        end
    end
    confirm(logged_limit, 'logged trimmed work omissions')
end

local function dense_strip_anchors_and_two_neighbours(confirm, env, book)
    local f1, f2, t2, r1 = dense_thionville_fixture(env)

    -- Linked works, comm-trench anchor protection, and single-work-side preservation:
    -- F2 has 1 damaged firing anchor (B, hp=200) linked to 1 healthy comm trench (C, hp=600);
    -- trimming must protect the sole F2 firing anchor so connected() never wipes F2.
    local f1_dense = make_dense_report(
        env.carry,
        f2,
        { -6780, -5180, -3580, -1980, -380, 1220, 2820, 4420, 6020, 7620, 9220, 10820 },
        {},
        153
    )
    local sole_f2_id = #f1_dense.rows + 1
    local comm_f2_id = sole_f2_id + 1
    f1_dense.rows[sole_f2_id] = env.carry.row(
        sole_f2_id,
        'B',
        'F2',
        '011',
        false,
        -10540,
        12420,
        269.97802734375,
        200,
        800
    ) .. '#0:' .. tostring(comm_f2_id) .. ':1'
    f1_dense.rows[comm_f2_id] = env.carry.row(
        comm_f2_id,
        'C',
        'F2',
        '000',
        false,
        -8620,
        12420,
        269.97802734375,
        600,
        600
    ) .. '#1:' .. tostring(sole_f2_id) .. ':0'
    for id = 3, sole_f2_id - 2, 2 do
        f1_dense.rows[id] = f1_dense.rows[id] .. '0:' .. tostring(id + 1) .. ':1'
        f1_dense.rows[id + 1] = f1_dense.rows[id + 1] .. '1:' .. tostring(id) .. ':0'
    end
    f1_dense.count = #f1_dense.rows
    local sess_l = book.open(env)
    sess_l.record(f2, { opening = f1_dense, report = f1_dense })
    sess_l.record(f1, { opening = r1, report = r1 })
    local merged_l, why_l = book.plan(env, sess_l, t2)
    confirm(merged_l ~= nil, 'SOAK-07 linked dense merge must prune edges cleanly: ' .. tostring(why_l))
    confirm(merged_l.report.count <= 192, 'linked dense merge capped at <= 192')
    local works_l = env.carry.census(merged_l.report, t2, env.rt.util)
    local kept_f2_anchor = 0
    for _, w in ipairs(works_l) do
        if w.side == 'F2' and w.tag == 'B' then
            kept_f2_anchor = kept_f2_anchor + 1
        end
    end
    confirm(kept_f2_anchor == 1, 'sole F2 firing anchor preserved over comm trench and denser F1 works')

    -- Two-neighbour dense merge: both depth 1 and depth 3 are newer than depth 2, pushing combined count > 192;
    -- pass 1 captured strip shares imported protection and merged.captured contains only surviving IDs.
    local m3 = assert(env.depth.field(env.depthData, 32, 3, 18, 1))
    local f3 = env.carry.battle(env.carryData, m3, 18, 1, env.rt.util)
    local r3 = make_dense_report(env.carry, f3, { -14020, -12420, -10820, -9220 }, { 9980 }, 120)
    local r2_mid = make_dense_report(
        env.carry,
        f2,
        { -6780, -5180, -3580, -1980, -380 },
        { 1220, 2820, 4420, 6020, 7620 },
        140
    )
    local sess_2n = book.open(env)
    sess_2n.record(f2, { opening = r2_mid, report = r2_mid })
    sess_2n.record(f1, { opening = r1, report = r1 })
    sess_2n.record(f3, { opening = r3, report = r3 })
    local merged_2n, why_2n = book.plan(env, sess_2n, t2)
    confirm(merged_2n ~= nil, 'two-neighbour dense merge must succeed: ' .. tostring(why_2n))
    confirm(merged_2n.report.count == 192, 'two-neighbour dense merge trimmed cleanly to 192')
    local surviving_ids = {}
    for _, w in ipairs(env.carry.census(merged_2n.report, t2, env.rt.util)) do
        surviving_ids[w.id] = w.side
    end
    local cap_f1, cap_f2 = 0, 0
    for id, side in pairs(merged_2n.captured) do
        confirm(surviving_ids[id] == side, 'every captured ID must survive in final report with matching side')
        if side == 'F1' then
            cap_f1 = cap_f1 + 1
        elseif side == 'F2' then
            cap_f2 = cap_f2 + 1
        end
    end
    confirm(cap_f1 > 0 and cap_f2 > 0, 'both neighbours captured strips preserved across two-neighbour trim')
end

local function refusals(confirm, env, book, run, other)
    for _, bad in ipairs({ false, 1, {}, { version = 1, serial = -1, fields = {} } }) do
        confirm(not pcall(book.open, env, bad))
    end
    local session = book.open(env)
    confirm(not session.latest(32) and not session.latest(999))
    for _, key in ipairs({ 'ordinary', 'defender', 'homeY', 'maximum', 'instance' }) do
        local field = env.rt.util.copy(run.here)
        field[key] = false
        confirm(not pcall(session.record, field, run.first))
    end
    session.record(run.here, run.first)
    session.record(other.here, other.first)
    local saved = session.save()
    saved.fields['32:1'].rows[1] = 'damaged HQ'
    local cold = book.open(env, saved)
    confirm(not cold.latest(32) and cold.latest(19) == 2)
end

return function(confirm, fixture, source, observed, transport, rules)
    local carry, base, rt, lib = fixture.mechanic('carry', source)
    local notes = {}
    local env = {
        carry = carry,
        carryData = base,
        rt = rt,
        frontier = lib('Frontier'),
        recover = lib('Recover'),
        push = lib('Push'),
        depth = lib('Mechanics/depth'),
        depthData = lib('Mechanics/depthData'),
        log = function(line)
            notes[#notes + 1] = line
        end,
    }
    local book = lib('V2_Front_GroundBook')
    capacity(confirm, book, env, transport, 5)
    local pilot = env.depthData
    env.depthData = lib('Mechanics/V2_CampaignFields')(lib('Mechanics/depthData'))
    -- 248 surveyed fields, 12 dated approaches and the original Thionville opening.
    local campaign = capacity(confirm, book, env, transport, 261)
    env.depthData = pilot
    checkDirections(confirm, fixture, source, observed, env, book)
    local session = book.open(env)
    local _, north = observed(fixture, source, 32, 1, 'preTurn')
    local _, south = observed(fixture, source, 19, 2, 'dead')
    local _, deep = observed(fixture, source, 32, 2, 'upgrade')
    local _, verdun = observed(fixture, source, 19, 1, 'preTurn', { campaign = true, direction = -1 })
    local _, soissons = observed(fixture, source, 23, 1, 'preTurn', { campaign = true, direction = 1 })
    rules(confirm, env, transport, lib, north, south, deep, campaign, { verdun, soissons })
    newPose(confirm, env, book, north)
    dense_strip_merge(confirm, env, book, notes)
    dense_strip_anchors_and_two_neighbours(confirm, env, book)
    refusals(confirm, env, book, north, south)
    session.record(north.here, north.first)
    session.record(south.here, south.first)
    session.record(north.there, north.second)
    session.record(south.there, south.second)
    session.record(deep.there, deep.second)
    local saved = session.save()
    confirm(saved.serial == 5 and session.latest(19) == 3 and session.latest(32) == 3)
    session = book.open(env, saved)
    local before = session.visit(32, 1)
    confirm(before.serial == 1 and before.report.count == 6)
    local works = carry.census(before.report, before.field, rt.util)
    confirm(works[3].side == 'F2' and not works[3].occupied and works[3].hp == 318.5)
    confirm(works[3].connections == '0:4:1,1:5:0' and works[5].connections == '0:3:1')
    before.report.rows[3] = 'changed'
    confirm(session.visit(32, 1).report.rows[3] ~= 'changed')
    saved.fields['32:1'].rows[3] = saved.fields['32:1'].rows[3]:gsub('318%.5', '319.5')
    saved.fields['19:2'] = saved.fields['32:2']
    session = book.open(env, saved)
    local after = session.visit(32, 1)
    works = carry.census(after.report, after.field, rt.util)
    confirm(#works == 5 and works[3].id == 4 and works[3].connections == '' and works[4].connections == '')
    confirm(not session.visit(19, 2) and session.latest(19) == 3 and session.latest(32) == 3)
    confirm(table.concat(notes, '\n'):match('Ground partial 32:1 omit row 3'))
    local cold = book.open(env, session.save())
    confirm(cold.visit(32, 1).report.count == 5)
    cold.record(north.there, north.second)
    cold.record(north.there, north.second)
    confirm(cold.latest(32) == 2 and cold.visit(32, 2).serial == 7 and cold.visit(32, 3).serial == 5)
    confirm(cold.visit(19, 3).serial == 4 and cold.visit(32, 1).serial == 1)
end
