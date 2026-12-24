-- Exercise both entries as extracted. No imported game maps, saves or engine.
local host, confirm = dofile('tools/lua/harness.lua')
local _, campaign = dofile('tools/lua/test_return.lua')
local _, stock, exercise = dofile('tools/lua/test_first_field.lua')
local _, boards, bind = dofile('tools/lua/test_roster.lua')
local _, mailbox = dofile('tools/lua/test_settlement.lua')
local ctx = {
    confirm = confirm,
    dir = assert(arg[1], 'missing extracted Lua root'),
    source = arg[2],
    host = host,
    sealed = true,
}
ctx.entry = ctx.dir .. 'MapScripts/V2_Return.lua'
-- Ornes: both stock spawn objects, two French works and a German player dig
-- with one numbered joint. Read the two firing trenches before the commands.
local function ornes(g, previous)
    local units = g.units
    local red, blue = g.sides()
    units[1].name = 'Structure_Faction1_HQ_00_Spawn_Object'
    units[2].name = 'Structure_Faction2_HQ_00_Spawn_Object'
    units[3].name, units[3].x, units[3].y = 'Firing_Trench_Advanced_03', -11500, -3580
    units[4].name, units[4].player, units[4].x, units[4].y = 'Firing_Trench_Basic_03', blue, 9140, -5980
    units[6].name, units[6].player = 'Firing_Trench_Basic', red
    function g.game.Get_Object_Facing(ref)
        return ref.id >= 5 and 269.97802734375 or 90.02197265625
    end
    local status = g.game.Is_Object_In_State
    function g.game.Is_Object_In_State(ref, key)
        if ref.id == 5 and previous == 0 then
            return key == 'Damaged'
        end
        return status(ref, key)
    end
    local health = g.link.Get_Object_Health
    function g.link.Get_Object_Health(id)
        if id == 5 and previous == 0 then
            return 300, 600
        end
        return health(id)
    end
    local buildings = { units[3], units[4], units[1], units[2], units[5], units[6] }
    if previous == 1 then
        units[7].name, units[7].player = 'Firing_Trench_Basic', blue
        buildings[7] = units[7]
    end
    function g.game.Create_ObjectSet()
        return buildings
    end
    function g.game.Collect_Objects_By_Classification(set, kind)
        confirm(#set == 6 + previous and kind == 'Building')
    end
    function g.link.Get_Trench_Occupied(id)
        return id == 2 or id == 6
    end
    local sockets = g.link.Get_Trench_Links
    function g.link.Get_Trench_Links(id)
        if id == 5 or id == 6 then
            local points = sockets(id - 2)
            points[id - 4].links[1].id = 11 - id
            return points
        end
        return sockets(1)
    end
end

local function battle(box, previous)
    local load, sandbox, restricted = host(ctx.source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local g = boards({ homeX = 4820, homeY = -9980, awayX = 6740, awayY = 12420 }, true)
    bind(g)
    ornes(g, previous)
    g.calls, g.values = 0, box.values
    g.facts = {
        instance = 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916',
        region = 19,
        age = 17 + previous,
        previous = previous,
    }
    local messages, imports = {}, {}
    for key, fn in pairs(box.api) do
        if key:match('^KV_') then
            g.link[key] = fn
        end
    end
    function g.link.Log(level, line)
        confirm(level == 'INFO' and #line <= 512)
        messages[#messages + 1] = line
        return true
    end
    function g.link.On_Before_Cache_Tactical(cb)
        confirm(not g.final)
        g.final = cb
        return true
    end
    function env.require(name)
        if name == 'MapScripts.FAR_20x22_MAP_03' then
            confirm(not env.MapData)
            stock(env, g)
            return
        end
        confirm(name:match('^V2%.'))
        imports[name] = imports[name] or load(ctx.dir .. name:gsub('%.', '/') .. '.lua', env)
        return imports[name]
    end
    load(ctx.dir .. 'MapScripts/V2_FirstField.lua', env)
    exercise(confirm, env, g)
    if previous == 1 then
        local trace = table.concat(messages, ';')
        confirm(
            trace:find('Field extra 7', 1, true)
                and trace:find('Field native DF_31_3 matched 6 healed 1', 1, true),
            trace
        )
    else
        -- An enemy company entered the named German HQ before the ceasefire.
        g.units[2].player = g.blue
    end
    assert(g.final, table.concat(messages, ';'))()
    confirm(g.values['df.field'] == '19:2:' .. (17 + previous) .. ':' .. previous)
    box.returned = true
end
local box = mailbox()
local first = assert(campaign(ctx, box, nil, 'omitted'))
battle(box, 0)
box.vm = 32
local returned = assert(campaign(ctx, box, first))
confirm(returned.prior.field == '19:2:17:0' and not box.returned)
local cold = mailbox()
local restored = assert(campaign(ctx, cold, returned))
confirm(restored.prior.field == returned.prior.field and restored.ticket ~= returned.ticket)
battle(cold, 1)
print('Extracted private entries: offline May, tactical return, fresh VM load, June line matched')
