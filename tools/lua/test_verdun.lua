-- Two independent campaign VMs, two tactical deployments and a cold mailbox.
-- With a staged tree, load only kit scripts into the shipped sandbox.
local host, confirm, factory = dofile('tools/lua/harness.lua')
local kind = arg[3] or arg[1]
local remember = kind == 'holdline'
local order = remember or kind == 'occupation'
local path, source = arg[2] and arg[1] or 'mod/Data/luaversions/current/lua/', arg[2]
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
        data.occupation, data.remember = order, remember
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
        if key == 'MapScripts.V2_Craters' then
            return load(path .. 'MapScripts/V2_Craters.lua', env)
        end
        if not source and order and key == 'V2.Mechanics.parapetData' then
            return load(path .. 'V2/Mechanics/reverseData.lua', env)
        end
        if key:match('^MapScripts%.V2_TEST%a+$') then
            return load(folder .. key:sub(12) .. '.lua', env) or true
        end
        confirm(factory.settlement_module(key), key)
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
local function campaign_server(may)
    return {
        Get_Current_Defender_Strategic_Region = fixed(19),
        Get_Current_Front_Age = fixed(may and 17 or 18),
        Get_Current_Front_Battle_Count = fixed(may and 0 or 1),
    }
end
local function ground(env, link, may, fault)
    local make, api, map, french, german = factory.work_fixture(0, 0)
    local objects, ids = {}, { [11] = french, [12] = german }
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
    local server = campaign_server(may)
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
        if ref.occupied then
            confirm(remember and not may and ref.hp == 800 and hp == 317.5 and not ref.corrected)
            ref.corrected = true
            if fault == 'refuse heal' then
                return false, 'native refusal'
            end
            ref.hp, ref.Damaged = hp, true
            return true
        end
        confirm(ref.hp == 800 and not ref.occupied and hp == (not may and fault == 'damage' and 216 or 317.5))
        ref.hp, ref.Damaged = hp, true
        return true
    end
    local orders, asked = 0, 0
    local restoring = false
    link.Check_Structure_Placement = function(name, seat)
        if not may and fault == 'restore' and orders == 2 and not restoring then
            confirm(name == 'FIRING_TRENCH_BASIC')
            restoring = true
            return false, 'Obstruction', 1
        end
        confirm(
            name == (orders == 2 and not restoring and 'FIRING_TRENCH_BASIC' or 'FIRING_TRENCH_BASIC_03')
                and seat == (may and 11 or 12)
        )
        asked = asked + 1
        return true, 'Success', 0
    end
    local digs = {}
    local builder, offset = may and french or german, may and 80 or 180
    server.Request_Create_Structure = function(player, name, x, y, angle, free, persistent)
        confirm(player == builder and not free and persistent == not may and asked == orders + 1)
        orders = orders + 1
        if may and fault ~= 'no debit' then
            french.funds = french.funds - 2
        end
        local id = offset + orders
        local ref = add(id, name, x, y, player)
        if orders == 3 and not restoring then
            confirm(order and not may and angle == 269.97802734375)
            ref.facing = angle
        else
            confirm(orders <= 3 and angle == ref.facing)
        end
        digs[x > 0 and 'east' or 'west'] = ref
        return ref
    end
    return {
        ids = ids,
        objects = objects,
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
local function garrison(env, field, log, fault, side, ref)
    local chosen = field.digs[side]
    confirm(field.german.funds == 924 and chosen.id == 183 and chosen.hp == ref.hp)
    expect(log, (side == 'east' and 'East' or 'West') .. ' 183 empty / man')
    chosen.occupied, field.manned = true, chosen
    if fault == 'ghost' then
        env.PGGame.Get_Companies_Occupying_Trench = function(_, set)
            set.objects = {}
        end
        env.CTrenchPauseTimer()
        expect(log, 'garrison mismatch')
        return false
    end
    env.CTrenchPauseTimer()
    expect(log, 'R218 Begin')
    return true
end
local function settle(env, field, log, fault)
    local api = env.PGGame
    local all = api.Collect_Objects_By_Classification
    for _ = 1, 9 do
        field.french.funds = field.french.funds - 1
        env.CTrenchPauseTimer()
    end
    if fault == 'split' then
        local engine = env.V2Engine
        local original = engine.Get_Trench_Links
        engine.Get_Trench_Links = function(id)
            local points = original(id)
            if id == 90 then
                points[1].links = { { id = 95, point = 1 } }
            end
            return points
        end
        env.CTrenchPauseTimer()
        expect(log, 'short settlement peer 95')
        engine.Get_Trench_Links = original
    elseif fault == 'short' or fault == 'absent' then
        local missing = field.digs.west
        api.Collect_Objects_By_Classification = function(set)
            set.objects = { field.south, field.north, missing }
        end
        for i = 10, 29 do
            env.CTrenchPauseTimer()
            expect(log, 'short settlement missing ' .. (i == 10 and 183 or field.digs.west.id))
            missing = field.digs.east
        end
        if fault == 'short' then
            api.Collect_Objects_By_Classification = all
        end
    end
    confirm(field.german.funds == 925)
    env.CTrenchPauseTimer()
    if fault == 'absent' then
        expect(log, 'incomplete replacement')
    elseif fault == 'restore' then
        expect(log, 'restored free')
        confirm(field.digs.east.hp == 317.5 and field.digs.east.facing == 90.022003173828125)
    else
        expect(log, 'Occupation settled ')
        return true
    end
    confirm(field.german.funds == 925)
    return false
end
-- A destruction notice can arrive after the native call has returned. It can
-- carry the retired handle, a different expired reference or no object.
local function delayed(env, field, log, fault, old)
    local signal, german = field.signals, field.german
    local info = { Player = german, IsSelected = false }
    local reason
    if fault == 'dead' then
        info.Object = old
    elseif fault == 'late release' then
        info.Object = { expired = true }
    elseif fault == 'live release' then
        info.Object, reason = field.digs.west, 'different live release'
    elseif fault == 'late click' then
        info.IsSelected, info.Object, reason = true, field.digs.west, 'selection changed'
    elseif fault == 'bad commander' then
        info.Player, reason = nil, 'missing signal player'
    elseif fault == 'reused' or fault == 'dead reuse' then
        field.ids[old.id] = { id = old.id, Dead = fault == 'dead reuse' }
        reason = 'sold ID live'
    end
    if info.IsSelected then
        signal.ObjectSelected(info)
    else
        signal.ObjectUnselected(info)
    end
    if reason then
        for _ = 1, 15 do
            env.CTrenchPauseTimer()
        end
        expect(log, reason)
        confirm(german.funds == 925)
        return false
    end
    expect(log, 'Occupation post-sale release')
    confirm(german.funds == 925)
    return true
end
local postpone = {
    ['late release'] = true,
    dead = true,
    ['late click'] = true,
    ['live release'] = true,
    ['bad commander'] = true,
    ['nil release'] = true,
    reused = true,
    ['dead reuse'] = true,
}
local function approve(env, field, log, fault, ref)
    local signal = field.signals
    local function answer(button)
        env.ServerTacticalStrategicScriptEvent_Handler({
            StrategicEvent = 'V2_REVERSE_PARAPET',
            ScriptString = 'V2_REVERSE_' .. button,
        })
    end
    if fault == 'release' then
        signal.ObjectUnselected({ Object = ref, Player = field.german, IsSelected = false })
    elseif fault == 'keep' then
        answer('KEEP')
        answer('KEEP_CONFIRM')
        expect(log, 'Occupation STOP kept')
        confirm(not ref.expired and field.german.funds == 925)
        return false
    end
    field.french.funds = field.french.funds - 2
    answer('TURN')
    answer('TURN_CONFIRM')
    if fault == 'release' or fault == 'foreign' then
        expect(log, fault == 'foreign' and 'foreign charge' or 'unselected')
        confirm(ref.expired == (fault == 'foreign' or nil) and field.german.funds == 925)
        return false
    end
    return true
end
local function select_order(env, field, log, fault)
    local side = fault == 'west' and 'west' or 'east'
    local signal, ref = field.signals, field.digs[side]
    expect(log, 'Occupation ready ' .. field.digs.east.id)
    if fault == 'damage' then
        expect(log, 'craters pending')
        for _ = 1, 10 do
            env.CTrenchPauseTimer()
        end
        expect(log, 'craters placed 3')
    else
        expect(log, 'craters placed 0')
    end
    signal.ObjectSelected({ Object = ref, Player = field.german, IsSelected = true })
    expect(log, 'quote V2_REVERSE_PARAPET')
    if not approve(env, field, log, fault, ref) then
        return false
    end
    expect(log, 'Occupation built 183')
    if postpone[fault] and not delayed(env, field, log, fault, ref) then
        return false
    end
    if not settle(env, field, log, fault) then
        return false
    end
    return garrison(env, field, log, fault, side, ref)
end
local function exercise(env, field, log, fault)
    if fault == 'cache' then
        expect(log, 'no closure')
        field.signals.ObjectSelected({ Object = field.digs.east, Player = field.german, IsSelected = true })
        confirm(not table.concat(log, ';'):find('Occupation quote', 1, true))
        return false
    end
    return select_order(env, field, log, fault)
end
local function fortify(field)
    field.add(90, 'FIRING_TRENCH_BASIC_03', 9140, -5980, field.french)
    field.add(91, 'GRID_PLACE_BARBWIRE_00', 9620, -9500, field.french)
    field.add(92, 'TRENCH_SPUR_MG_VICKERS_02', 8820, -5020, field.french)
    field.add(93, 'TRENCH_SPUR_MORTAR_STOKES', 7860, -5020, field.french)
end
local corrected = { ['full reset'] = true, ['refuse heal'] = true, ['hurt rifles'] = true }
local function heal(field, fault)
    if corrected[fault] or fault == 'partial reset' or fault == 'other site' then
        local target = field.manned
        target.hp, target.Damaged = 800, false
        if fault == 'partial reset' then
            target.hp, target.Damaged = 520, true
        elseif fault == 'other site' then
            field.digs.west.hp, field.digs.west.Damaged = 600, true
        end
    end
end
local function prepare(log, field, env, may, fault)
    local dig = field.digs
    local expected = may and 317.5 or fault == 'damage' and 216 or 317.5
    confirm(dig.east.hp == expected and dig.west.hp == 800, table.concat(log, ';'):sub(-540))
    if may then
        dig.east.occupied, dig.west.occupied = true, true
    end
    fortify(field)
    for _ = 1, 10 do
        env.CTrenchPauseTimer()
    end
    expect(log, may and 'May settled' or 'M1 settled exact')
    if may then
        expect(log, 'M4 southern F1 91 GRID_PLACE_BARBWIRE_00')
    end
end
local function result(log, field, may, fault)
    if not may and remember then
        confirm(field.manned.corrected == corrected[fault], log[#log])
        if fault == 'partial reset' or fault == 'other site' or fault == 'hurt rifles' then
            expect(log, fault == 'hurt rifles' and 'garrison hurt' or 'wrong damage')
            return false
        end
    end
end
local function ready(log, field, env, may, fault, enter)
    prepare(log, field, env, may, fault)
    if not may and order and not exercise(env, field, log, fault) then
        return false
    end
    field.north.occupied = true
    if not may and remember then
        heal(field, fault)
    end
    enter('PRE_BATTLE_EVENTS')
    enter('BATTLE')
    return result(log, field, may, fault)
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
local function pilot(env, link, field, fault)
    local api, ids = env.PGGame, field.ids
    api.Get_Is_Campaign, api.Get_Instance_Name = env.Get_Is_Campaign, env.Get_Instance_Name
    api.Get_Player_Currency = api.Get_Player_Supply
    api.Get_Object_By_ID = function(id)
        return ids[id]
    end
    api.Collect_Objects_In_Range_Of_Point = function(set, x, y, radius)
        if radius == 80 then
            local socket = ids[(x < 0 and x < -3820 or x >= 0 and x < 1000) and 71 or 72]
            socket.x, socket.y = x, y
            set.objects = { socket }
        else
            set.objects = {}
        end
    end
    local rifles = { id = 218, owner = field.german, name = 'COMPANY_INFANTRY_GERMAN' }
    ids[218] = rifles
    api.Get_Company_Health = function(ref)
        confirm(ref == rifles)
        return fault == 'hurt rifles' and field.manned.corrected and 83 or 100
    end
    api.Get_Trench_Occupied_By_Company = function(ref)
        confirm(ref == rifles)
        return field.manned
    end
    api.Get_Companies_Occupying_Trench = function(ref, set)
        set.objects = ref.occupied and { rifles } or {}
    end
    local neutral, decoration = {}, 300
    api.Get_Environment_Player = fixed(neutral)
    env.PGServer.Create_Object = function(owner, mesh, x, y, angle)
        decoration = decoration + 1
        ids[decoration] =
            { id = decoration, name = mesh, owner = owner, class = 'DECORATION', x = x, y = y, facing = angle }
        return ids[decoration]
    end
    env.Phase01_ObjectiveObjects.Bonus_02 = { Obj = 'designerTextListBoxrow2' }
    field.signals = {}
    env.Register_Global_Signal = function(name, fn)
        field.signals[name] = fn
        return {}
    end
    env.Misc = {
        ListBoxText_Set_Text = noop,
        ListBoxText_Set_Hidden = noop,
        StartTacticalStrategicGameEvent = function(card)
            confirm(card == 'V2_REVERSE_PARAPET')
        end,
        GiveTacticalSupply = function(ref, n)
            confirm(ref == field.german and n == -1)
            ref.funds = ref.funds + n
        end,
    }
    function link.Remove_Structure(id)
        for i, w in ipairs(field.objects) do
            if w.id == id then
                table.remove(field.objects, i)
                if fault == 'foreign' then
                    field.french.funds = field.french.funds - 1
                end
                w.expired, w.Dead = fault ~= 'dead', fault == 'dead'
                if not postpone[fault] then
                    field.signals.ObjectUnselected({ Object = w, Player = field.german, IsSelected = false })
                end
                return true
            end
        end
    end
    if fault == 'cache' then
        link.On_Before_Cache_Tactical = fixed(false)
    end
    return env.require('MapScripts.V2_TESTOccupation')()
end
local function alter(field, may, fault)
    local dig, a = field.digs, field.a
    if fault == 'refused' then
        a.CPoints.CPointsOwned = 2
    end
    if may and fault == 'damage' then
        dig.east.hp = 216
    end
    if not may and (fault == 'still hurt' or fault == 'healed some') then
        field.manned.hp = 216
    end
    if not may and fault == 'combat' then
        dig.east.hp, dig.west.owner = 202, field.french
    elseif not may and fault == 'heal' then
        dig.east.hp = 400
    elseif not may and fault == 'drift' then
        dig.east.x = dig.east.x + 0.01
    end
end
local function native(env, field, link, fault)
    local function refuse()
        error('unexpected order')
    end
    local server = env.PGServer
    server.Get_Current_Front_Age = fixed(19)
    server.Get_Current_Front_Battle_Count = fixed(2)
    server.Request_Create_Structure, link.Set_Object_Health = refuse, refuse
    env.Misc.GiveTacticalSupply, env.Misc.StartTacticalStrategicGameEvent = refuse, refuse
    link.Remove_Structure, link.Check_Structure_Placement = refuse, refuse
    fortify(field)
    if fault ~= 'lost' then
        field.add(281, 'FIRING_TRENCH_BASIC_03', -3819.96875, 12420.01171875, field.german)
    end
    local east = field.add(283, 'FIRING_TRENCH_BASIC', 980.02734375, 14019.9765625, field.german)
    if fault ~= 'reset' then
        east.facing = 269.97802734375
    end
    if fault == 'still hurt' or fault == 'healed some' then
        -- A post-Begin loss must enter the June receipt. A partial rewind
        -- (even to the previously paid-for HP) is not a native full heal.
        east.hp, east.Damaged = fault == 'still hurt' and 216 or 317.5, true
    end
    return east
end
local function deployment(field, east, fault)
    if fault == 'late' then
        east.facing = 90.022003173828125
    elseif fault == 'debit' then
        field.german.funds = field.german.funds - 1
    elseif fault == 'late German' then
        field.add(305, 'FIRING_TRENCH_BASIC', 5050, 10500, field.german)
    elseif fault == 'late French' then
        field.add(305, 'FIRING_TRENCH_BASIC', 5050, -10500, field.french)
        field.french.funds = field.french.funds - 2
    end
end
local function held(env, field, link, log, east, fault)
    deployment(field, east, fault)
    for _ = 1, 12 do
        env.CTrenchPauseTimer()
    end
    confirm(not link.KV_Get('hold.ticket') and not link.cache and field.orders() == 0)
    if fault == 'damage' then
        expect(log, 'craters pending')
        expect(log, 'craters placed 3')
    end
    if fault == 'late French' then
        expect(log, 'Occupation matched R19_61_B works=7 healed=1')
        expect(log, 'Occupation hold complete supply=925/422')
    elseif fault == 'still hurt' or fault == 'refuse heal' then
        expect(log, 'Occupation matched R19_61_B works=7 healed=0')
        expect(log, 'Occupation hold complete supply=925/424')
    elseif fault and fault ~= 'damage' then
        local early = fault == 'lost' or fault == 'reset' or fault == 'healed some'
        expect(log, early and 'C3 pristine mismatch' or 'C3 settled mismatch')
        confirm(not table.concat(log):find('Occupation hold complete', 1, true))
    else
        expect(log, 'Occupation matched R19_61_B works=7 healed=1')
        expect(log, 'Occupation hold complete supply=925/424')
    end
end
local function battle(link, log, may, fault, visit)
    local env = vm(link)
    local field = ground(env, link, may, fault)
    local sent, ticks = 0, 0
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    env.ServerTacticalStrategicScriptEvent_Handler = function(data)
        if order and not may then
            return
        end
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
    local control = not may and order and pilot(env, link, field, fault)
    fetch('MapScripts.V2_TESTLanding')(
        fetch('MapScripts.V2_TESTWork'),
        fetch('MapScripts.V2_TESTLine'),
        control or may
    )
    local east = visit and native(env, field, link, fault)
    if control then
        control.bind()
    end
    env.FillTrenchDataByInstance()
    local function enter(phase)
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. phase })
    end
    enter('PRE_BATTLE')
    env.SetObjectiveText()
    if visit then
        return held(env, field, link, log, east, fault)
    end
    if not purchased(log, field, link, env, may, fault) then
        return
    end
    if ready(log, field, env, may, fault, enter) == false then
        return false
    end
    ticks = 0
    alter(field, may, fault)
    for _ = 1, 62 do
        env.CTrenchPauseTimer()
    end
    if may then
        swept(log, field, link, sent, fault, env)
    elseif order then
        expect(log, 'Occupation begin manned 183 rifles=218')
        expect(log, 'Occupation battle manned 183 rifles=218')
        link.cache()
        expect(log, 'Occupation closing complete')
        if fault == 'refuse heal' then
            expect(log, 'correction failed')
            expect(log, 'strict damage failed')
            confirm(field.manned.hp == 800)
        elseif fault == 'full reset' then
            expect(log, 'correction accepted')
            confirm(field.manned.hp == 317.5)
        end
    else
        arrived(log, field, link, sent, fault)
    end
end
local stops = {
    ['partial reset'] = true,
    ['other site'] = true,
    ['hurt rifles'] = true,
    ['late click'] = true,
    ['live release'] = true,
    ['bad commander'] = true,
    reused = true,
    ['dead reuse'] = true,
    release = true,
    ghost = true,
    foreign = true,
    absent = true,
    keep = true,
    restore = true,
    cache = true,
}
local function restart(mailbox, saved, fault)
    confirm(saved and saved.june and saved.june.before and saved.june.after)
    local link, log = mailbox(confirm)
    link.KV_Clear()
    local set, suppressions = link.KV_Set, 0
    function link.Set_Native_Recreate()
        suppressions = suppressions + 1
        return true
    end
    function link.KV_Set(key, value)
        if key == 'hold.ticket' then
            for _, required in ipairs({ 'hold.first', 'hold.last', 'c3.first', 'c3.last' }) do
                confirm(link.KV_Get(required), 'published an incomplete line')
            end
        end
        if fault == 'full' and key == 'c3.last' then
            return nil, 'ERR_FULL'
        end
        return set(key, value)
    end
    if fault == 'june' then
        saved.june.before = saved.june.after .. '0'
    elseif fault == 'may' then
        saved.after = saved.before .. '0'
    end
    local copy = campaign(link, log, saved)
    confirm(suppressions == 0 and not link.KV_Get('c3.ticket'))
    if fault == 'may' or fault == 'june' or fault == 'full' then
        expect(log, 'C3 campaign failed')
        confirm(not copy and not link.KV_Get('hold.ticket') and not link.KV_Get('hold.last'))
        return
    end
    expect(log, 'Occupation native hold R19_61_B')
    confirm(not copy.before and not copy.june.before)
    battle(link, log, false, fault, true)
    confirm(suppressions == 0)
end
local function live(mailbox, fault)
    local link, log, returned = mailbox(confirm)
    local fresh = campaign(link, log)
    battle(link, log, true, fault)
    returned()
    link.cache = nil
    function link.Set_Native_Recreate(enabled, region, depth, side)
        confirm(enabled == false and region == 19 and depth == 3 and side == 'GERMAN')
        return true
    end
    local saved = campaign(link, log, fresh)
    expect(log, 'M4 requested Bezonvaux R19_61')
    if battle(link, log, false, fault) == false then
        confirm(stops[fault])
        return
    end
    confirm(not stops[fault])
    returned()
    local closing = campaign(link, log, saved)
    if remember then
        expect(log, 'M3 saved R19_61_B')
        confirm(not link.KV_Get('hold.ticket'))
        restart(mailbox, closing, fault ~= 'late release' and fault ~= 'full reset' and fault or nil)
    else
        expect(log, 'Occupation returned')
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
if remember then
    live(helpers)
    for _, fault in ipairs({
        'late release',
        'may',
        'june',
        'full',
        'lost',
        'reset',
        'late',
        'debit',
        'late German',
        'late French',
        'still hurt',
        'healed some',
        'damage',
        'full reset',
        'partial reset',
        'refuse heal',
        'other site',
        'hurt rifles',
    }) do
        live(helpers, fault)
    end
    print('Holdline: two reports, cold reload, free native reconstruction with new IDs (doubles only)')
    return
end
if order then
    live(helpers)
    for _, fault in ipairs({
        'damage',
        'west',
        'release',
        'late release',
        'dead',
        'nil release',
        'late click',
        'live release',
        'bad commander',
        'reused',
        'dead reuse',
        'ghost',
        'foreign',
        'keep',
        'short',
        'split',
        'absent',
        'cache',
        'restore',
    }) do
        live(helpers, fault)
    end
    print('Occupation: live crossing, selection, paid turn, manned opening and closure (doubles only)')
    return
end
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
