-- Two independent campaign VMs, two tactical deployments and a cold mailbox.
-- With a staged tree, load only kit scripts into the shipped sandbox.
local host, confirm, factory = dofile('tools/lua/harness.lua')
local path, source = arg[1] or 'mod/Data/luaversions/current/lua/', arg[2]
local load, sandbox, restricted = host(source)
local folder = source and path .. 'MapScripts/' or 'tools/lua/'
local function noop() end
local function fixed(value)
    return function()
        return value
    end
end
local function configure(data)
    if not source then
        data.verdun, data.restart, data.roster, data.limit = true, true, true, 192
        data.region, data.route.region, data.depth, data.controlHP = 19, 19, 2, 317.5
        data.instance, data.route.start = data.route.next, data.route.next
        data.homeX, data.homeY, data.awayX = 4820, -9980, 6740
        data.nextY, data.northY, data.shift = -9980, 12420, 22400
    end
    confirm(data.verdun and data.region == 19 and data.restart and not data.ornes)
end
local function vm(link)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    env.V2Engine = link
    local modules = {}
    local function read(key)
        if key == 'MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01' then
            env.Main = noop
            return true
        end
        if key:match('^MapScripts%.V2_TEST%a+$') then
            return load(folder .. key:sub(12) .. '.lua', env) or true
        end
        confirm(key:match('^V2%.[%a%.]+$'), key)
        local data = load(path .. key:gsub('%.', '/') .. '.lua', env)
        if key == 'V2.Mechanics.carryData' then
            configure(data)
        end
        return data
    end
    function env.require(key)
        modules[key] = modules[key] or read(key)
        return modules[key]
    end
    return env
end
local function expect(log, text)
    local trace = table.concat(log, '\n')
    confirm(trace:find(text, 1, true), text .. ' missing: ' .. trace:sub(-950))
end
local function campaign(link, log, saved)
    local env = vm(link)
    local active = {}
    local function register(fn)
        active[fn] = true
    end
    local frames = { Get_Registered_Funcs = fixed(active), Register_Function = register }
    local game = {
        Get_First_Player_Of_Faction = function(id)
            confirm(id == 12)
            return id
        end,
        Is_Player_Human = fixed(true),
        Get_Campaign_Game_Round = fixed(1),
        Get_Campaign_Date_Year = fixed(1916),
        Get_Campaign_Date_Month = fixed(5),
        Get_Player_Currency = fixed(1900),
        Get_Player_Strategic_Currency = fixed(6000),
    }
    function env.PG_Import(name)
        if name == 'Libs.FrameUpdate' then
            return frames
        end
        confirm(name == 'Libs.PGGame', name)
        return game
    end
    env.PG, env.V2_TESTSave = { IsLoad = saved ~= nil }, saved
    env.require('MapScripts.V2_TESTAdvance')
    if saved then
        register(env.V2_TESTFrame)
    end
    local prior = #log
    env.Main()
    if saved then
        confirm(prior == #log and env.V2_TESTWaiting and active[env.V2_TESTFrame], log[#log])
        env.V2_TESTFrame(0)
    end
    if env.V2_TESTSave and env.V2_TESTSave.reading then
        env.V2_TESTFrame(1)
        env.V2_TESTFrame(4)
        confirm(log[#log]:match('watch R19_61 .*supply=1900 gold=6000'), log[#log])
    end
    return env.V2_TESTSave
end
local function ground(env, link, may, fault)
    local make, api, map, french, german = factory.work_fixture(0, 0)
    local objects, ids = {}, {}
    local function add(id, name, x, y, owner)
        local ref = make(id, name, x, y)
        ref.owner, ref.facing = owner, 90.022003173828125
        ref.maximum = name == 'COMMAND' and 2000 or 800
        ref.hp = ref.maximum
        objects[#objects + 1], ids[id] = ref, ref
        return ref
    end
    local south = add(68, 'COMMAND', may and 4819.984375 or -7659.9765625, -9979.98828125, french)
    local north = add(70, 'COMMAND', may and 6740.015625 or 4819.984375, 12419.984375, german)
    for i = 1, 4 do
        add(70 + i, 'TRENCH_CONNECTOR_01_' .. (i % 2 == 0 and '02' or '05'), i, i, french)
    end
    api.Get_Object_By_Name = function(name)
        return name == 'PLAYER_COMMAND_TRENCH' and south or north
    end
    api.Collect_Objects_By_Classification = function(set)
        set.objects = objects
    end
    api.Get_Player_Supply = function(player)
        return player.funds
    end
    french.funds, german.funds = 424, 925
    local a, b = map.SideAInfo, map.SideBInfo
    for n, side in ipairs({ a, b }) do
        side.TeamRef, side.FactionRef = n - 1, side.PlayerRef.side
        side.CPoints = { CPointsMax = 6, CPointsOwned = 3 }
    end
    map.Override_Victory, map.Override_Victory_Value, map.CurrentModeStringCheck = true, 3, 'CAMPAIGN'
    env.Is_Player_Human = function(ref)
        return ref == german
    end
    env.Get_Is_Campaign, env.Get_Is_Human_Attacker = fixed(true), fixed(true)
    env.Get_Instance_Name = fixed('V2_THIONVILLE_EXT_SLICE' .. (may and '3' or '2') .. '_ALLIED_1916')
    env.PG, env.PGGame, env.MapData = {}, api, map
    local server = {
        Get_Current_Defender_Strategic_Region = fixed(19),
        Get_Current_Front_Age = fixed(may and 17 or 18),
        Get_Current_Front_Battle_Count = fixed(may and 0 or 1),
    }
    env.PGServer = server
    link.Get_Trench_Occupied = function(id)
        return ids[id].occupied == true
    end
    link.Get_Trench_Links = function(id)
        if id == 92 or id == 93 then
            return { { point = 0, links = {} } }
        end
        return { { point = 0, links = {} }, { point = 1, links = {} } }
    end
    link.Get_Object_Health = function(id)
        return ids[id].hp, ids[id].maximum
    end
    link.Set_Object_Health = function(id, hp)
        local ref = ids[id]
        confirm(ref.hp == 800 and not ref.occupied and hp == (not may and fault == 'damage' and 216 or 317.5))
        ref.hp, ref.Damaged = hp, true
        return true
    end
    local orders, asked = 0, 0
    link.Check_Structure_Placement = function(name, seat)
        confirm(name == 'FIRING_TRENCH_BASIC_03' and seat == (may and 11 or 12))
        asked = asked + 1
        return true, 'Success', 0
    end
    local digs = {}
    server.Request_Create_Structure = function(player, name, x, y, angle, free, persistent)
        confirm(
            player == (may and french or german) and not free and persistent == not may and asked == orders + 1
        )
        orders = orders + 1
        if may and fault ~= 'no debit' then
            french.funds = french.funds - 2
        end
        local id = (may and 80 or 180) + orders
        local ref = add(id, name, x, y, player)
        confirm(orders <= 2 and angle == ref.facing)
        digs[x > 0 and 'east' or 'west'] = ref
        return ref
    end
    return {
        add = add,
        a = a,
        b = b,
        french = french,
        german = german,
        south = south,
        north = north,
        digs = digs,
        orders = function()
            return orders
        end,
    }
end
local function purchased(log, field, link, env, may, fault)
    local dig = field.digs
    if fault == 'no debit' then
        expect(log, 'lost order')
        confirm(field.orders() == 1 and not link.cache)
        return false
    end
    confirm(field.orders() == 2 and field.french.funds == (may and 420 or 424), log[#log])
    if may and fault == 'occupied' then
        dig.east.occupied = true
    end
    env.CTrenchPauseTimer()
    if may and fault == 'occupied' then
        expect(log, 'unsafe dig')
        confirm(dig.east.hp == 800 and not link.cache)
        return false
    end
    return true
end
local function ready(log, field, env, may, fault, enter)
    local dig = field.digs
    local expected = may and 317.5 or fault == 'damage' and 216 or 317.5
    confirm(dig.east.hp == expected and dig.west.hp == 800, table.concat(log, ';'):sub(-540))
    if may then
        dig.east.occupied, dig.west.occupied = true, true
    end
    field.add(90, 'FIRING_TRENCH_BASIC_03', 9140, -5980, field.french)
    field.add(91, 'GRID_PLACE_BARBWIRE_00', 9620, -9500, field.french)
    field.add(92, 'TRENCH_SPUR_MG_VICKERS_02', 8820, -5020, field.french)
    field.add(93, 'TRENCH_SPUR_MORTAR_STOKES', 7860, -5020, field.french)
    for _ = 1, 10 do
        env.CTrenchPauseTimer()
    end
    expect(log, may and 'May settled' or 'M1 settled exact')
    if may then
        expect(log, 'M4 southern F1 91 GRID_PLACE_BARBWIRE_00')
    end
    field.north.occupied = true
    enter('PRE_BATTLE_EVENTS')
    enter('BATTLE')
end
local function arrived(log, field, link, sent, fault)
    local dig = field.digs
    local special = { drift = 'drift', combat = 'M1 battle review', heal = 'healed dig' }
    expect(log, special[fault] or 'M1 battle exact')
    confirm(
        sent == 0
            and not link.cache
            and dig.east.owner == field.german
            and dig.east.y == 14019.9765625
            and dig.west.y == 12420.01171875
    )
end
local function swept(log, field, link, sent, fault, env)
    local a, b = field.a, field.b
    if fault == 'refused' then
        expect(log, 'lost point')
        confirm(sent == 0 and not table.concat(log, ';'):find('accept tick', 1, true))
        return
    end
    expect(log, 'May accept tick=60')
    confirm(sent == 1 and link.cache)
    a.CPoints.CPointsOwned, b.CPoints.CPointsOwned, env.MapData.Override_Victory_Value = 6, 0, 7
    if fault ~= 'unearned' then
        field.south.owner = field.german
    end
    link.cache()
    if fault == 'unearned' then
        expect(log, 'closing failed')
        confirm(not link.KV_Get('c2.out'))
        return
    end
    expect(log, 'C2 field C2:R19_61:')
end
local function battle(link, log, may, fault)
    local env = vm(link)
    local field = ground(env, link, may, fault)
    local dig, a = field.digs, field.a
    local sent, ticks = 0, 0
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    env.ServerTacticalStrategicScriptEvent_Handler = function(data)
        confirm(
            may
                and ticks == 60
                and link.cache
                and data.ScriptString == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue'
        )
        sent = sent + 1
    end
    env.FillTrenchDataByInstance, env.SetObjectiveText, env.GamePhaseStarted_Handler =
        noop, noop, function(_) end
    env.CTrenchPauseTimer = function()
        ticks = ticks + 1
    end
    local fetch = env.require
    fetch('MapScripts.V2_TESTLanding')(fetch('MapScripts.V2_TESTWork'), fetch('MapScripts.V2_TESTLine'), may)
    env.FillTrenchDataByInstance()
    local function enter(phase)
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. phase })
    end
    enter('PRE_BATTLE')
    env.SetObjectiveText()
    if not purchased(log, field, link, env, may, fault) then
        return
    end
    ready(log, field, env, may, fault, enter)
    ticks = 0
    if fault == 'refused' then
        a.CPoints.CPointsOwned = 2
    end
    if may and fault == 'damage' then
        dig.east.hp = 216
    end
    if not may and fault == 'combat' then
        dig.east.hp, dig.west.owner = 202, field.french
    elseif not may and fault == 'heal' then
        dig.east.hp = 400
    elseif not may and fault == 'drift' then
        dig.east.x = dig.east.x + 0.01
    end
    for _ = 1, 62 do
        env.CTrenchPauseTimer()
    end
    if may then
        swept(log, field, link, sent, fault, env)
    else
        arrived(log, field, link, sent, fault)
    end
end
local function run(mailbox, fault)
    local link, log, returned = mailbox(confirm)
    local fresh = campaign(link, log)
    confirm(fresh and link.KV_Get('c2.in') == 'R19_61', log[#log])
    battle(link, log, true, fault)
    if not link.KV_Get('c2.out') then
        return
    end
    returned()
    local saved = campaign(link, log, fresh)
    expect(log, 'C6 saved pair R19_61')
    confirm(saved.before and saved.after and not link.KV_Get('c3.ticket'))
    link, log = mailbox(confirm)
    if fault ~= 'stale' then
        link.KV_Clear()
    end
    if fault == 'stamp' then
        saved.before = saved.after
    end
    local requests = 0
    function link.Set_Native_Recreate(enabled, region, depth, side)
        confirm(enabled == false and region == 19 and depth == 3 and side == 'GERMAN')
        requests = requests + 1
        return true
    end
    campaign(link, log, saved)
    if fault == 'stale' or fault == 'stamp' then
        expect(log, 'C3 campaign failed')
        confirm(requests == 0 and not link.KV_Get('c3.ticket'))
        return
    end
    expect(log, 'M4 requested Bezonvaux R19_61')
    confirm(requests == 1)
    battle(link, log, false, fault)
end
local helpers = dofile('tools/lua/test_report.lua')(nil)
run(helpers)
for _, fault in ipairs({
    'no debit',
    'damage',
    'drift',
    'occupied',
    'stale',
    'stamp',
    'unearned',
    'refused',
    'combat',
    'heal',
}) do
    run(helpers, fault)
end
print('Verdun: two campaign processes and both deployments (host doubles only)')
