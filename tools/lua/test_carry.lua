-- No native calls or receipts here. The reducer gets only complete first-field packets.
return function(confirm, fixture, source)
    local rule, cfg, rt = fixture.mechanic('carry', source)
    rt.config.enabled = true
    rt.modules = { { rule = rule, data = cfg } }
    local function restore(root)
        return rt.store.start(rt, 0, root, true)
    end
    local function record(report, confirmed)
        return { kind = 'carry_return', round = 0, confirmed = confirmed, payload = report }
    end
    local function dispatch(payload, confirmed)
        local root = rt.store.start(rt, 0)
        rt.core.dispatch(rt, root, record(payload, confirmed))
        confirm(not next(root.active))
        return root, root.slots.carry
    end
    local function copy(t)
        return rt.util.copy(t)
    end
    local rows = {}
    for i = 1, 128 do
        rows[i] = rule.row(i, 'A01', 'F1', '001', false, 8659.9921875, -8380.0234375, -90, 100, 100)
    end
    local last = rule.row(208, 'B', 'F2', '011', true, 3380, 13219.9921875, 270, 57.125, 100)
    confirm(last == '208|B|F2|011|1|3380|13219.9921875|270|57.125|100')
    rows[128] = last
    local report = { instance = cfg.instance, region = 32, depth = 1, count = 128, rows = rows }
    local _, noSignal = dispatch(report, false)
    confirm(not noSignal.disabled and not next(noSignal.data))
    local root, slot = dispatch(report, true)
    confirm(not slot.disabled and slot.data.report.rows ~= rows)
    local resumed = restore(root)
    local old = resumed.slots.carry.data.report
    confirm(old.rows ~= slot.data.report.rows and old.rows[128] == last)
    for i = 1, 128 do
        confirm(old.rows[i] == rows[i])
    end
    local change = copy(report)
    change.rows[1] = change.rows[1]:gsub('A01', 'B03')
    rt.core.dispatch(rt, resumed, record(change, true))
    confirm(resumed.slots.carry.data.report.rows[1] == rows[1], 'second report replaced the field')
    local function refuse(mutate)
        local bad = copy(report)
        mutate(bad)
        local _, rejected = dispatch(bad, true)
        confirm(rejected.disabled and not next(rejected.data), 'incomplete report')
        local restored = copy(root)
        restored.slots.carry.data.report = bad
        confirm(not pcall(restore, restored), 'accepted invalid save')
    end
    for key, value in pairs({ instance = 'wrong', region = 20, depth = 2, count = 129, extra = true }) do
        refuse(function(t)
            t[key] = value
        end)
    end
    for _, i in ipairs({ 1, 64, 128 }) do
        refuse(function(t)
            t.rows[i] = nil
        end)
    end
    for _, row in ipairs({
        false,
        rows[1],
        '',
        last .. '|0',
        last .. '\n',
        last .. string.char(0),
        string.rep('a', 129),
        last:gsub('^208', '32767'),
        last:gsub('^208', '0208'),
        last:gsub('B', 'B06'),
        last:gsub('F2', 'F0'),
        last:gsub('011', '0?1'),
        last:gsub('3380', '15000'),
        last:gsub('270', '361'),
        last:gsub('57.125', '101'),
        last:gsub('57.125', '1e999'),
        (last:gsub('57.125', '57.1250')),
    }) do
        refuse(function(t)
            t.rows[128] = row
        end)
    end
    refuse(function(t)
        t.rows.zero = t.rows[1]
    end)
    refuse(function(t)
        t.rows[0], t.rows[128] = t.rows[128], nil
    end)
    confirm(not pcall(rule.row, 1, 'A', 'F1', '001', nil, 0, 0, 0, 1, 1))
    confirm(not pcall(rule.row, 1, 'B', 'F2', '001', true, 0, 0, math.huge, 1, 1))
end
