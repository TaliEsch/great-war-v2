-- One reinforcement, two human companies. Exercise real Store/Core, not pathfinding.
local _, check, fixture = dofile('tools/lua/harness.lua')
local rule, cfg, rt = fixture.mechanic('block', arg[1])
check(not rt.config.enabled and not rt.config.effects)
rt.config.enabled, rt.modules = true, { { rule = rule, data = cfg } }
local function pos(x, y)
    return { x = x, y = y }
end
local function forward(x, y, progress)
    return { x = x, y = y, prior = pos(x, y - progress) }
end
local function sample()
    return {
        kind = 'block_allocate',
        round = 0,
        company = 73,
        reserve = pos(0, 4800),
        guarded = true,
        hq = pos(0, 12000),
        lanes = { [51] = pos(0, 0), [52] = pos(11500, 11000) },
        covered = { [51] = false, [52] = false },
        contacts = { [32] = forward(0, -3150, 750), [33] = forward(0, -3300, 700) },
        vacancies = { [88] = pos(0, 3000), [86] = pos(0, 4100), [91] = pos(0, 4100) },
    }
end
local count = 0
local function trial(event, reason, root)
    root = root or rt.store.start(rt, 0, nil, false)
    rt.core.dispatch(rt, root, event)
    local slot = root.slots.block
    check(not slot.disabled and not next(root.active) and slot.data.reason == reason, reason)
    check((slot.data.trench ~= nil) == (reason == 'block'))
    count = count + 1
    return slot.data, root
end
local function failures()
    local e = sample()
    e.guarded = false
    local _, root = trial(e, 'guard')
    e = sample()
    e.lanes[53] = pos(-6000, 0)
    trial(e, 'guard')
    e.lanes[53] = nil
    e.lanes[52] = nil
    trial(e, 'guard')
    e.lanes[52] = pos(0, 0)
    trial(e, 'guard')
    e = sample()
    e.lanes[52] = pos(2500, 0)
    e.contacts[32].prior = pos(1550, -3900)
    trial(e, 'quiet')
    e = sample()
    e.contacts[32].prior = nil
    trial(e, 'quiet', root)
    e.contacts[32].prior = pos(0, -3150)
    trial(e, 'quiet')
    e.contacts[32].prior = pos(0, -2800)
    trial(e, 'quiet')
    e.contacts[32] = nil
    trial(e, 'quiet')
    e.contacts = {}
    trial(e, 'quiet')
    e = sample()
    e.contacts[41] = pos(9500, 8000)
    trial(e, 'divided')
    e.contacts[41] = pos(0, 10500)
    trial(e, 'breach')
    e = sample()
    e.covered[51] = true
    trial(e, 'covered')
    e.covered[51] = nil
    trial(e, 'covered')
    e = sample()
    e.vacancies = { [84] = pos(2201, 4100), [81] = pos(0, 6100), [80] = pos(0, -500) }
    trial(e, 'race')
    e = sample()
    e.reserve = pos(0, 12000)
    trial(e, 'race')
    e = sample()
    e.contacts[34] = pos(0, 4500)
    trial(e, 'race')
    e = sample()
    e.lanes[52] = pos(2000, 0)
    e.contacts[34] = pos(1000, 0)
    trial(e, 'divided')
    return root
end
local before = failures()
local result, battle = trial(sample(), 'block', before)
check(result.company == 73 and result.point == 51 and result.trench == 86 and result.margin == 25)
check(not rule.valid(result, cfg, 1, rt.util))
local extra = rt.util.copy(result)
extra.other = true
check(not rule.valid(extra, cfg, 0, rt.util))
local second = sample()
second.company = 85
second.vacancies[86] = nil
check(trial(second, 'block', battle).company == 73)
check(trial(second, 'block').trench == 91)
-- Rotate the entire situation by 90 degrees and swap which point is threatened.
local rotated = sample()
local function rotate(t)
    if t.x then
        t.x, t.y = -t.y, t.x
    end
    for _, v in pairs(t) do
        if type(v) == 'table' then
            rotate(v)
        end
    end
end
rotate(rotated)
rotated.lanes[51], rotated.lanes[52] = rotated.lanes[52], rotated.lanes[51]
local mirror = trial(rotated, 'block')
check(mirror.point == 52 and mirror.trench == 86 and mirror.margin == result.margin)
-- Malformed readings must never reach the adapter as a recommendation.
local invalid = { 32767, 0, -1, 0.5, math.huge, 51, 86 }
for _, bad in ipairs(invalid) do
    local event, root = sample(), rt.store.start(rt, 0, nil, false)
    event.company = bad
    rt.core.dispatch(rt, root, event)
    check(root.slots.block.disabled and not next(root.slots.block.data))
end
print('block: allocation decisions, invalid IDs', count, #invalid)
