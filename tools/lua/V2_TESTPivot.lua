-- A sale is irreversible. Never continue from an ambiguous result or wait a
-- frame for an opening. Only the successful, directly verified flip can debit.
local line = require('MapScripts.V2_TESTRampart')
local wound = require('MapScripts.V2_TESTWound')
local south, north = 269.97802734375, 90.022003173828125
local function vacant(t, old)
    local live = PGGame.Is_Object_Valid(old)
    assert(live == false or live == true and PGGame.Is_Object_In_State(old, 'Dead') == true, 'sale uncertain')
    t.observe(line.gap)
    t.observe(line.sockets)
end
local function place(t, index, turn, phase, old)
    local w = t.sites[index]
    w.tag, w.angle, w.hp = turn and 'B03' or 'B', turn and north or south, 800
    local target = { original = { id = index, tag = w.tag, x = w.x, angle = w.angle }, y = t.y }
    local ok, name = t.ask(V2Engine, t.seat, target)
    if old then
        vacant(t, old)
    end
    t.check('preview')
    if not ok then
        return false
    end
    local ref, why = PGServer.Request_Create_Structure(t.a, name, w.x, t.y, w.angle, false, true)
    t.check('request')
    if ref == nil and type(why) == 'string' and why ~= '' then
        t.log('refused ' .. why:sub(1, 48):gsub('[^%w _.:-]', '?'))
        return false
    end
    assert(ref and PGGame.Is_Object_Valid(ref) and (why == nil or why == ''), 'ambiguous creation')
    local id = PGGame.Get_Object_ID(ref)
    assert(t.runtime.util.integer(id, 1, 2 ^ 31 - 1) and id ~= 32767 and not t.used[id], 'reused ID')
    t.used[id], w.id, t.vacant = true, id, false
    line.direct(t, phase, { site = w, ref = ref })
    t.check(phase)
    return true
end
local function empty(t)
    local x = t.sites[2]
    local id = x.id
    local ref = PGGame.Get_Object_By_ID(id)
    assert(ref and PGGame.Is_Object_Valid(ref) and PGGame.Get_Object_ID(ref) == id, 'lost X')
    local function identity(actual, tag, _, _, _, side)
        assert(actual == id and tag == x.tag and side == 'F1', 'not our X')
    end
    t.read(nil, nil, false, nil, identity, ref)
    assert(V2Engine.Get_Trench_Occupied(id) == false and not t.stopped, 'unsafe X')
    return ref
end
local function watch(t)
    empty(t)
    line.direct(t, 'watch')
    t.observe(line.sockets)
    t.check('watch')
end
local function damage(t)
    local w = t.sites[2]
    t.observe(line.sockets)
    t.plan[w.id] = 401.5
    t.check('before wound')
    empty(t)
    wound('restore', w.id, 401.5, t.plan)
    w.hp = 401.5
    line.direct(t, 'wounded')
    t.check('wounded')
end
local function restore(t, old)
    assert(place(t, 2, false, 'restore', old), 'cannot restore')
    damage(t)
    t.observe(line.sockets)
    t.check('restored')
end
local function replace(t)
    line.census(t, 'preflight')
    t.locked = true
    if t.campaign then
        t.order()
    end
    t.observe(line.sockets)
    local id = t.sites[2].id
    t.check('selling ' .. id)
    local old = empty(t)
    t.trace = line.trace
    local ok, why = V2Engine.Remove_Structure(id)
    t.log('sale ' .. id .. ' accepted=' .. tostring(ok == true))
    assert(ok == true and why == nil, 'sale failed')
    t.pending, t.vacant = true, true
    t.check('sold')
    if not place(t, 2, true, 'north', old) then
        restore(t, old)
        error('flip refused: restored')
    end
    damage(t)
    t.observe(line.sockets)
    if t.campaign then
        t.direct(id, line.all)
    end
    t.check('debit 1')
    empty(t)
    Misc.GiveTacticalSupply(t.a, -1)
    t.funds = t.funds - 1
    t.observe(line.sockets)
    if t.campaign then
        t.debited()
    end
    t.check('paid')
    t.locked = false
end
local function prepare(t, ask, grid)
    t.runtime = line.runtime
    t.ask, t.plan, t.used, t.caps, t.inner = ask, {}, {}, {}, {}
    t.sites = { { x = 1460.0234375 }, { x = 3380 }, { x = 5300.03125 } }
    t.y = -9179.9765625
    t.bare = grid(V2Engine, t.read, 'bare', '-7660,-9980', '4820,12420')
    for id in pairs(t.bare) do
        t.used[id] = true
    end
    require('MapScripts.V2_TESTCompanies')(t.a, function()
        error('not empty')
    end)
    t.check('bare')
    assert(
        place(t, 2, false, 'centre') and place(t, 1, false, 'west') and place(t, 3, false, 'east'),
        'initial refusal'
    )
    t.west, t.east = t.sites[1].id, t.sites[3].id
end
return {
    -- Keep the message endpoint in the caller's sandbox.
    message = function(hud, row, text)
        local group = 'designerTextListBox'
        assert(row == group .. 'row2' and #text <= 38, 'HUD')
        hud.ListBoxText_Set_Text(group, row, text, false)
        hud.ListBoxText_Set_Hidden('designerTextGroup', false)
    end,
    -- Only the private occupation kit calls these. The shared order owns
    -- the gates, the receipt and the single spend; this VM pins the writes.
    sell = function(id)
        return V2Engine.Remove_Structure(id)
    end,
    place = function(a, name, x, y, angle)
        return PGServer.Request_Create_Structure(a, name, x, y, angle, false, true)
    end,
    debit = function(a, price)
        assert(price == 1, 'unexpected price')
        Misc.GiveTacticalSupply(a, -1)
    end,
    watch = watch,
    prepare = prepare,
    damage = damage,
    replace = replace,
    census = line.census,
    north = north,
}
