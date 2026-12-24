-- Public CI drives the real transaction and menu with a tiny hostile field.
-- With extracted scripts, also run the generated terrain entry and stock HUD
-- in the game's own sandbox, without starting the game or simulating a save.
local host, confirm, fixture = dofile('tools/lua/harness.lua')
local dir, source = arg[1], arg[2]
local load, sandbox, restricted = host(source)
local instance = 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
local function noop() end
local function entry(env, campaign)
    local function base()
        if source then
            load(source .. 'lua/MapScripts/FAR_20x22_MAP_03.lua', env)
            confirm(
                env.CTrenchPauseTimer
                    and env.GamePhaseStarted_Handler
                    and env.ServerTacticalStrategicScriptEvent_Handler
            )
        else
            env.FillTrenchDataByInstance, env.SetObjectiveText = noop, noop
            env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = 'designerTextListBoxrow2' } }
            env.Misc, env.PGServer = {}, {}
        end
        env.CTrenchPauseTimer, env.GamePhaseStarted_Handler, env.ServerTacticalStrategicScriptEvent_Handler =
            noop, noop, noop
    end
    env.require = function(key)
        if key == 'MapScripts.FAR_20x22_MAP_03' then
            return base()
        end
        local path = (dir or 'mod/Data/luaversions/current/lua/') .. key:gsub('%.', '/') .. '.lua'
        if not dir and key:match('^MapScripts%.V2_TEST') then
            path = 'tools/lua/' .. key:sub(12) .. '.lua'
        end
        return load(path, env)
    end
    env.Get_Instance_Name = function()
        return instance
    end
    env.PG_Import, env.print, env.Get_Object_By_Name = sandbox().PG_Import, noop, noop
    env.Localize, env.Replace_Tokens = tostring, tostring
    if campaign then
        base()
        if source then
            env.PG_Import('Design.InstanceInfo').GetTxtTagInstance = function()
                return instance
            end
        end
        return env.require('MapScripts.V2_TESTBreach')(instance, true)
    elseif dir then
        load(dir .. 'MapScripts/' .. instance .. '.lua', env)
    else
        base()
        env.require('MapScripts.V2_TESTBreach')(instance)
    end
end
local function terrain(s)
    local env, objects = s.env, s.objects
    local function side(player, team, command, region, prefix)
        local hq = objects[team]
        hq.label, hq.team = command, team
        for i = 1, 2 do
            local claim = s.trench(20 + 2 * team + i, 'CAPTURE_POINT_' .. prefix .. '_0' .. i, 0, 0)
            claim.label, claim.team = claim.name .. '_000', team
            objects[claim.id] = claim
        end
        return {
            PlayerRef = player,
            TeamRef = team,
            FactionRef = player.side,
            CTrenchMapLoc = region,
            CTrenchObjRef = hq,
            CPoints = { CPointsMax = 2, CPointsOwned = 2 },
        }
    end
    objects[1] = s.trench(1, 'HQ', -7660, -9980)
    objects[2] = s.trench(2, 'HQ', 4820, 12420)
    for i = 3, 6 do
        objects[i] = s.trench(i, i < 5 and 'TRENCH_CONNECTOR_01_02' or 'TRENCH_CONNECTOR_01_05', i, 0)
    end
    env.MapData = {
        SideAInfo = side(s.a, 1, 'PLAYER_COMMAND_TRENCH', 'SOUTH', 'ALLIED'),
        SideBInfo = side(s.b, 2, 'GERMAN_COMMAND_TRNCH', 'NORTH', 'GERMAN'),
        UsePLayerTenchData = false,
        ShowInstanceNameTimer = true,
    }
    env.Get_Object_By_Name = function(name)
        for _, obj in pairs(objects) do
            if obj.label == name then
                return obj
            end
        end
    end
    env.Get_Capture_Point_Owning_Team = function(ref)
        return ref.team
    end
    env.Get_Object_Name = function(ref)
        return ref.label
    end
    local api = env.PGGame
    env.Is_Object_Valid, env.Get_Object_ID = api.Is_Object_Valid, api.Get_Object_ID
    api.Get_Object_By_Name = env.Get_Object_By_Name
    api.Get_Object_By_ID = function(id)
        return objects[id]
    end
    api.Collect_Objects_In_Range_Of_Point = function(set, x, y, radius)
        confirm(radius == 80 and not s.x)
        set.objects = {}
        for _, ref in pairs(objects) do
            if (ref.x - x) ^ 2 + (ref.y - y) ^ 2 <= radius ^ 2 then
                table.insert(set.objects, ref)
            end
        end
    end
    api.Collect_Player_Objects = function(set, player)
        confirm(player == s.b)
        set.objects = {}
        for _, ref in pairs(objects) do
            if player == ref.owner then
                table.insert(set.objects, ref)
            end
        end
    end
    s.buildings = function()
        if s.age < (s.complete or 10) then
            -- P201b: both HQ controls present, only one of W/X/E.
            if s.fault == 'hq' then
                return { s.x }
            end
            return { objects[1], objects[2], s.x }
        end
    end
    api.Collect_Objects_By_Classification = function(set, class)
        set.objects = {}
        if class == 'Building' and s.sales > 0 then
            s.firstScan = s.firstScan or s.age
            local short = s.buildings()
            if short then
                set.objects = short
                return
            end
        end
        for _, ref in pairs(objects) do
            if class == ref.class then
                table.insert(set.objects, ref)
            end
        end
    end
end
local function controls(s)
    local env, misc = s.env, s.env.Misc
    env.PG = { IsLoad = s.fault == 'load' }
    env.Get_Is_Campaign = function()
        return s.campaign or s.fault == 'campaign'
    end
    env.Is_Player_Human = function(ref)
        return ref == s.a
    end
    env.PGGame.Get_Player_Supply = function(ref)
        return ref.funds
    end
    env.PGGame.Get_Player_Currency = function(ref)
        return ref.currency or ref.funds
    end
    env.Register_Global_Signal = function(kind, fn)
        confirm(kind == 'ObjectHealthChanged')
        s.loss = fn
        return {}
    end
    local row = 0
    misc.ListBoxText_Add_Text = function(group)
        row = row + 1
        return group .. 'row' .. row
    end
    misc.ConvertSectoTimeFormatString = function()
        return 'timer'
    end
    misc.TextControl_Set_Hidden, misc.Control_Begin_Flash, misc.ListBoxText_Set_Hidden = noop, noop, noop
    misc.ListBoxText_Set_Text = function(_, id, text)
        confirm(id == 'designerTextListBoxrow2')
        s.last = text
    end
    misc.StartTacticalStrategicGameEvent = function(name)
        confirm(not s.menu and name == 'V2_TURN_AT_X')
        s.menu = name
    end
    misc.GiveTacticalSupply = function(player, amount)
        s.charges = s.charges + 1
        confirm(player == s.a and amount == -1)
        if s.fault ~= 'lost debit' then
            player.funds = player.funds + amount
        end
    end
    s.answer = function(action)
        env.ServerTacticalStrategicScriptEvent_Handler({
            StrategicEvent = s.menu,
            ScriptString = 'V2_X_' .. action,
        })
    end
    s.phase = function(name)
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name })
    end
    s.wait = function(n)
        for _ = 1, n do
            if s.sales > 0 then
                s.age = s.age + 1
            end
            if s.delay then
                s.delay = s.delay - 1
                if s.delay == 0 and s.fault ~= 'never joined' then
                    s.delay = nil
                    s.join()
                end
            end
            env.CTrenchPauseTimer()
        end
    end
end
local function joints(s, id)
    local points = { { point = 0, links = {} }, { point = 1, links = {} } }
    local function pair(l, p, r, q)
        if not l or not r then
            return
        end
        if l.id == id then
            table.insert(points[p + 1].links, { id = r.id, point = q })
        end
        if r.id == id then
            table.insert(points[q + 1].links, { id = l.id, point = p })
        end
    end
    if s.x and not s.delay then
        local north = s.x.facing < 180
        pair(s.w, 0, s.x, north and 0 or 1)
        pair(s.e, 1, s.x, north and 1 or 0)
    end
    if s.extra then
        pair(s.w, 1, { id = 999 }, 1)
    end
    return points
end
-- P201b: retained W/E and outer ends. Repeat the two loose ends, new X
-- and rebuilt joint IDs. Paid facing and truncated durations are synthetic.
local function sockets(s, west, east, left, right)
    local objects, y = s.objects, -9179.9765625
    if s.left then
        objects[s.left], objects[s.right] = nil, nil
    end
    s.left, s.right = west, east
    objects[west] = s.trench(west, 'TRENCH_CONNECTOR_' .. left, 2420.0078125, y)
    objects[east] = s.trench(east, 'TRENCH_CONNECTOR_' .. right, 4339.984375, y)
end
local function open_gap(s)
    sockets(s, 1971, 1970, '01_05', '01_02')
    local objects = s.objects
    if s.fault == 'missing end' then
        objects[1970] = nil
    elseif s.fault == 'not loose' then
        objects[1971].name = 'TRENCH_CONNECTOR_02C_02'
    elseif s.fault == 'duplicate' then
        objects[2099] = s.trench(2099, objects[1970].name, objects[1970].x, objects[1970].y)
    elseif s.fault == 'moved end' then
        objects[1971].y = objects[1971].y + 0.001
    elseif s.fault == 'outer lost' then
        objects[81] = nil
    end
end
local function bridge(s)
    local objects = s.objects
    local link = {}
    s.env.V2Engine = link
    link.Log = function(_, text)
        if text:find('STOP') then
            s.stop = s.stop or text
        end
        if text:find('Line stopped 82:') or text:find('Breach flank 82 ') then
            s.eastTrace = true
        end
        if text == 'Line stopped joins 1:0/0:1 outside=0' then
            s.restored = true
        end
        if text:find('Breach stopped scan') then
            s.scans = (s.scans or 0) + 1
        end
        if text:find('Breach review') or text:find('Breach short census') then
            s.review = text
        end
        if text:find('Breach loss') then
            s.hit = text
        end
        return true
    end
    link.Get_Object_Health = function(id)
        return objects[id].hp, id < 3 and 2000 or 800
    end
    link.Get_Trench_Occupied = function(id)
        return objects[id].occupied
    end
    link.Get_Trench_Links = function(id)
        if s.fault == 'unreadable flank' and s.sales == 1 and id == 79 then
            return nil, 'ERR_GONE'
        end
        if not objects[id] then
            return nil, 'ERR_GONE'
        end
        return joints(s, id)
    end
    link.Set_Object_Health = function(id, n)
        s.wounds = s.wounds + 1
        confirm(s.x.id == id and s.x.hp == 800 and not s.x.occupied and n == 401.5)
        s.x.hp, s.x.Damaged = n, true
        if s.fault == 'round' and s.sales == 1 then
            s.x.hp = 401
        end
        return true
    end
    link.Remove_Structure = function(id)
        s.sales, s.age = s.sales + 1, 0
        confirm(id == s.x.id and not s.x.occupied and s.x.hp == 401.5)
        if s.fault == 'no sale' then
            return nil, 'ERR'
        end
        s.x.expired = s.fault ~= 'still live'
        if s.fault == 'refund' then
            s.a.funds = s.a.funds + 1
        end
        if s.fault == 'enemy spend' then
            s.b.funds = 60
        elseif s.fault == 'enemy build' then
            objects[90] = s.trench(90, 'FIRING_TRENCH_BASIC', 200, 9000)
            objects[90].owner = s.b
        end
        if s.fault == 'shaken' then
            s.w.hp = 799
        end
        objects[id], s.x = nil, nil
        open_gap(s)
        return true
    end
    link.Check_Structure_Placement = function(name, id)
        confirm(id == s.a.id)
        if s.fault == 'blocked' and name == 'FIRING_TRENCH_BASIC_03' then
            return false, 'Blocked', 4
        end
        if s.fault == 'bad preview' and s.sales == 1 then
            return nil, 'ERR'
        end
        return true, 'Success', 0
    end
end
local function ends(s, y)
    if s.creates == 3 then
        s.objects[81] = s.trench(81, 'TRENCH_CONNECTOR_01_02', 499.98046875, y)
        s.objects[83] = s.trench(83, 'TRENCH_CONNECTOR_01_05', 6260.015625, y)
        sockets(s, 80, 84, '02C_02', '02C_02')
    elseif s.sales > 0 then
        s.delay = s.fault == 'late joints' and 10 or 1
        s.join = function()
            local west = 1973
            sockets(s, west, west + 1, '02C_02', '02C_02')
            if s.fault == 'moved joint' then
                s.objects[west].x = 2420
            elseif s.fault == 'missing joint' then
                s.objects[west] = nil
            elseif s.fault == 'paid branch' then
                s.extra = true
            end
        end
    end
end
local function built(s, turn, name, x, y, angle)
    local id = ({ 76, 79, 82 })[s.creates] or (100 + s.creates)
    if s.sales > 0 then
        id = 1972
    end
    if s.sales == 1 and s.fault == 'reuse' then
        id = 76
    end
    local ref = s.trench(id, name, x, y)
    s.objects[id] = ref
    ref.hp, ref.facing, ref.occupied, ref[s.b] = 800, angle, false, 0
    if x == 3380 then
        s.x = ref
    elseif x == 1460.0234375 then
        s.w = ref
    elseif x == 5300.03125 then
        s.e = ref
    end
    ends(s, y)
    if turn and s.fault == 'occupied new' then
        ref.occupied = true
    end
    if turn and s.fault == 'drift' then
        ref.y = y + 0.041
    elseif s.fault == 'snap' then
        ref.x, ref.y = x + 0.0078125, y - 0.03125
    end
    return ref
end
local function create(s, player, name, x, y, angle, cost, persist)
    s.creates = s.creates + 1
    local turn = name == 'FIRING_TRENCH_BASIC_03'
    confirm(player == s.a and cost == false and persist == true and y == -9179.9765625)
    confirm(angle == (turn and 90.022003173828125 or 269.97802734375))
    if turn and (s.fault == 'refuse' or s.fault == 'p201b') then
        return nil, 'blocked'
    end
    if turn and s.fault == 'ambiguous' then
        return nil
    end
    if turn and s.fault == 'raised' then
        error('uncertain')
    end
    return built(s, turn, name, x, y, angle)
end
-- Exercise the campaign adapter after the line has already been accepted.
-- No empty preview, rehearsal or second acknowledgement on captured ground.
local function capture(s, turn, bind)
    local env = s.env
    local api = env.PGServer
    env.Get_Is_Human_Attacker = function()
        return true
    end
    api.Get_Current_Defender_Strategic_Region = function()
        return 32
    end
    api.Get_Current_Front_Battle_Count = function()
        return 3
    end
    api.Get_Current_Front_Age = function()
        return 21
    end
    local cfg = env.require('V2.Mechanics.carryData')
    if not dir then
        cfg.ornes, cfg.turning, cfg.recovery, cfg.roster, cfg.limit = true, true, true, true, 192
        cfg.nextY, cfg.northY, cfg.shift, cfg.controlHP = -9980, 12420, 22400, 401.5
    end
    local line = env.require('MapScripts.V2_TESTRampart')
    local links = env.require('MapScripts.V2_TESTLinks')
    -- Rampart sees only the bare socket API. The campaign frame comes from Line's settlement.
    local function fetch(key)
        if key == 'V2.Mechanics.carryData' then
            return cfg
        end
        return env.require(key)
    end
    local runtime = env.require('MapScripts.V2_TESTSettlement').start(fetch, 'carry')
    local rule = runtime.modules[1].rule
    local frame = { runtime = runtime, cfg = rule.second(cfg, runtime.util), again = true, visit = 2 }
    local function describe(id, tag, x, y, angle, side, flags, pending)
        local obj = s.objects[id]
        local row = rule.row(id, tag, side, flags, obj.occupied, x, y, angle, obj.hp, id < 3 and 2000 or 800)
        if pending then
            return row .. '#'
        end
        return row .. links('roster', runtime, { { id = id, tag = tag, row = row } })
    end
    local read = env.require('MapScripts.V2_TESTWork')
    env.FillTrenchDataByInstance = function()
        env.require('MapScripts.V2_TESTLanding')(read, function(_, _, ask, grid)
            local baseline = grid(env.V2Engine, read, 'bare', '-7660,-9980', '4820,12420')
            s.objects[2].owner = s.b
            for i = 1, 2 do
                s.objects[i].occupied, s.objects[i].hp = false, 2000
            end
            local keys, labels = { [1] = 68, [2] = 70 }, { [68] = true, [70] = true }
            for i, x in ipairs({ 3380, 1460.0234375, 5300.03125, -3819.96875 }) do
                local ref =
                    create(s, s.a, 'FIRING_TRENCH_BASIC', x, -9179.9765625, 269.97802734375, false, true)
                keys[assert(ref).id], labels[i] = i, true
            end
            local plan = { [76] = 401.5 }
            env.require('MapScripts.V2_TESTWound')('restore', 76, 401.5, plan)
            local function scan(phase)
                local rows = line.all(keys, describe, labels)
                if phase == 'turned' and s.fault == 'second short' and s.age == 10 then
                    rows[4] = nil
                end
                return rows
            end
            s.journey = turn(frame, keys, baseline, ask, plan, scan, describe)
        end)
    end
    bind()
end
local function start(fault, campaign)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local turn, bind = entry(env, campaign)
    local trench, api, _, a, b = fixture.work_fixture(0, 0)
    a.funds, b.funds = fault == 'poor' and 0 or 80, 70
    if fault == 'p201b' then
        a.funds, b.funds = 6650, 11447
    end
    env.PGGame = api
    local s = {
        fault = fault,
        campaign = campaign,
        env = env,
        trench = trench,
        a = a,
        b = b,
        objects = {},
        sales = 0,
        creates = 0,
        wounds = 0,
        charges = 0,
    }
    controls(s)
    terrain(s)
    bridge(s)
    env.PGServer.Request_Create_Structure = function(...)
        return create(s, ...)
    end
    if campaign then
        capture(s, turn, bind)
    end
    s.phase('PRE_BATTLE_INIT')
    if dir and fault == 'campaign' then
        local ok, err = pcall(env.FillTrenchDataByInstance)
        confirm(not ok and err:find(instance .. ': instance', 1, true))
        s.stop = err
        return s
    end
    env.FillTrenchDataByInstance()
    env.MapData.CurrentModeStringCheck = campaign and 'CAMPAIGN' or 'SKIRMISH'
    s.phase('PRE_BATTLE')
    env.SetObjectiveText()
    s.wait(10)
    confirm(not s.menu)
    if campaign then
        s.journey('settled')
    else
        s.wait(1)
    end
    return s
end
local function field(fault)
    local s = start(fault)
    confirm(s.menu and s.last == 'X quoted / 80', s.stop or fault)
    confirm(s.x.id == 76 and s.w.id == 79 and s.e.id == 82 and s.wounds == 1)
    return s
end
local function ready(fault)
    local s = field(fault)
    s.answer('TURN')
    confirm(s.sales == 0 and s.last == 'X turn / 80')
    s.answer('TURN_CONFIRM')
    return s
end
local function refusals()
    for _, fault in ipairs({ 'campaign', 'load', 'poor' }) do
        local s = start(fault)
        confirm(s.stop and not s.menu and s.creates == 0 and s.sales == 0 and s.charges == 0, fault)
    end
    local cases = {
        keep = function(s)
            s.answer('KEEP')
            s.answer('KEEP_CONFIRM')
            confirm(s.last == 'X kept / paid 0')
        end,
        late = function(s)
            s.answer('TURN')
            s.phase('BATTLE')
        end,
        premature = function(s)
            s.answer('TURN_CONFIRM')
        end,
        mismatch = function(s)
            s.answer('KEEP')
        end,
        replay = function(s)
            s.answer('TURN')
            s.answer('TURN')
        end,
        currency = function(s)
            s.answer('TURN')
            s.a.currency = 79
        end,
        enemy = function(s)
            s.answer('TURN')
            s.b.currency = 69
        end,
        foreign = function(s)
            s.answer('TURN')
            s.x.owner = s.b
        end,
        changed = function(s)
            s.answer('TURN')
            s.x.name = 'FIRING_TRENCH_BASIC_02'
        end,
        centre = function(s)
            s.answer('TURN')
            s.x.occupied = true
        end,
        reentry = function(s)
            s.answer('TURN')
            s.env.PGGame.Get_Player_Supply = function(ref)
                s.answer('TURN_CONFIRM')
                return ref.funds
            end
        end,
    }
    for fault, attempt in pairs(cases) do
        local s = field(fault)
        attempt(s)
        s.answer('TURN_CONFIRM')
        s.wait(15)
        confirm(s.sales == 0 and s.charges == 0 and s.creates == 3 and s.wounds == 1, fault)
    end
end
local function interrupted()
    local cases = {
        replay = function(s)
            s.answer('TURN_CONFIRM')
        end,
        begin = function(s)
            s.phase('PRE_BATTLE_EVENTS')
        end,
        purchase = function(s)
            s.a.funds = 70
        end,
        occupied = function(s)
            s.x.occupied = true
        end,
        lost = function(s)
            s.objects[s.x.id] = nil
        end,
    }
    for fault, attempt in pairs(cases) do
        local s = ready(fault)
        s.wait(4)
        attempt(s)
        s.wait(6)
        confirm(s.stop and s.sales == 1 and s.charges == 1 and s.creates == 4, fault)
    end
end
local function failed_orders()
    for _, fault in ipairs({ 'refund', 'still live', 'no sale', 'round', 'reuse', 'enemy spend' }) do
        local s = ready(fault)
        s.wait(10)
        confirm(s.firstScan == 10 and s.scans == 1 and s.eastTrace, fault)
        local requests = (fault == 'round' or fault == 'reuse') and 4 or 3
        confirm(s.stop and s.sales == 1 and s.charges == 0 and s.creates == requests, fault)
    end
end
local function observations()
    for _, fault in ipairs({
        'missing end',
        'moved end',
        'not loose',
        'duplicate',
        'shaken',
        'outer lost',
        'unreadable flank',
        'enemy build',
        'never joined',
        'moved joint',
        'missing joint',
        'paid branch',
        'drift',
        'occupied flank',
        'branch',
        'partial',
        'moved',
        'extra',
        'replaced',
        'french',
    }) do
        local s = field(fault)
        s.w.occupied, s.extra = fault == 'occupied flank', fault == 'branch'
        s.answer('TURN')
        s.answer('TURN_CONFIRM')
        if fault == 'partial' then
            s.objects[82] = nil
        elseif fault == 'moved' then
            s.objects[81].x = 500
        elseif fault == 'replaced' then
            s.objects[83].id = 99
        elseif fault == 'extra' or fault == 'french' then
            s.objects[91] = s.trench(91, 'FIRING_TRENCH_BASIC', 100, fault == 'extra' and 0 or 9000)
        end
        s.wait(30)
        confirm(not s.stop and s.review and s.last == 'X check line / paid 1 / 79', fault .. tostring(s.stop))
        confirm(s.firstScan == 10 and s.sales == 1 and s.charges == 1, fault)
    end
end
local function failed_turns()
    for _, fault in ipairs({ 'blocked', 'refuse' }) do
        local s = ready(fault)
        confirm(
            s.stop and s.sales == 1 and s.creates == (fault == 'blocked' and 4 or 5) and s.charges == 0,
            fault
        )
        confirm(s.wounds == 2 and s.x.hp == 401.5 and s.x.facing == 269.97802734375)
    end
end
local function uncertain_turns()
    for _, fault in ipairs({ 'bad preview', 'ambiguous', 'raised', 'occupied new' }) do
        local s = ready(fault)
        confirm(
            s.stop
                and s.sales == 1
                and s.creates == (fault == 'bad preview' and 3 or 4)
                and s.wounds == 1
                and s.charges == 0,
            fault
        )
    end
end
local function failed_payments()
    for _, fault in ipairs({ 'lost debit', 'replay' }) do
        local s = ready(fault)
        s.answer('TURN_CONFIRM')
        confirm(s.stop and s.sales == 1 and s.creates == 4 and s.wounds == 2 and s.charges == 1, fault)
    end
end
local function late_construction()
    local s = field('snap')
    s.objects[88] = s.trench(88, 'FIRING_TRENCH_BASIC', 100, 9000)
    s.objects[88].owner, s.b.funds = s.b, 60
    s.answer('TURN')
    s.wait(12)
    s.answer('TURN_CONFIRM')
    s.objects[89] = s.trench(89, 'TRENCH_CONNECTOR_01_02', 1060, 9000)
    s.b.funds = 31
    s.wait(10)
    confirm(not s.stop and s.last == 'X north / paid 1 / 79' and s.charges == 1, s.stop)
end
local function muster(s)
    local api = s.env.PGGame
    local rifle = { id = 401, name = 'COMPANY_INFANTRY_FRENCH', owner = s.a, class = 'Company' }
    local victim =
        { id = 402, name = 'COMPANY_INFANTRY_GERMAN', owner = s.b, class = 'Company', x = 3380, y = -9700 }
    local soldier = { id = 403, name = 'UNIT_INF_FRENCH_00', owner = s.a, class = 'Infantry' }
    s.objects[401], s.objects[402], s.objects[403] = rifle, victim, soldier
    s.x.occupied = true
    api.Get_Trench_Occupied_By_Company = function()
        return s.x
    end
    api.Get_Companies_Occupying_Trench = function(_, set)
        set.objects = { rifle }
    end
    api.Get_Company_From_Object = function()
        return rifle
    end
    local range = false
    s.env.PGServer.Is_Target_Within_Company_Firing_Range = function()
        return range
    end
    s.phase('PRE_BATTLE_EVENTS')
    s.phase('BATTLE')
    return soldier, victim, function()
        range = true
    end
end
local function fire()
    local s = ready('fire')
    s.wait(9)
    confirm(s.last == 'X paid 1 / HOLD INPUT / 79', s.stop)
    s.wait(1)
    confirm(
        not s.stop and s.last == 'X north / paid 1 / 79' and s.charges == 1 and s.sales == 1 and s.x.id == 1972,
        s.stop
    )
    local soldier, victim, allow = muster(s)
    s.wait(2)
    local event = { Object = victim, Attacker = soldier, OldHealth = 5, NewHealth = 4 }
    s.loss(event)
    victim.y = -8000
    s.loss(event)
    allow()
    victim.y = 0 / 0
    s.loss(event)
    victim.y = -8000
    soldier.name = 'PROJECTILE'
    s.loss(event)
    soldier.name = 'UNIT_INF_FRENCH_00'
    s.x.occupied = false
    s.loss(event)
    s.x.occupied = true
    event.NewHealth = 5
    s.loss(event)
    confirm(not s.stop and not s.hit, s.stop)
    event.NewHealth = 4
    s.loss(event)
    confirm(s.hit and s.hit:find('tick=2 X=1972 rifle=401 source=403 company=402 victim=402', 1, true), s.stop)
end
-- P201b sold 76 at 6650, restored 1972 for free; a same-frame scan
-- stopped after X. Replay via an actual refusal, not another rehearsal card.
local function restored()
    local s = start('p201b')
    s.answer('TURN')
    s.answer('TURN_CONFIRM')
    confirm(s.stop and s.stop:find('flip refused: restored') and s.a.funds == 6650, s.stop)
    confirm(s.x.id == 1972 and s.x.hp == 401.5 and s.sales == 1 and s.charges == 0)
    for _ = 1, 9 do
        s.wait(1)
        local short = s.buildings()
        confirm(#short == 3 and short[3] == s.x and not s.firstScan)
    end
    confirm(s.left == 1973 and s.right == 1974 and s.w.id == 79 and s.e.id == 82)
    s.wait(1)
    confirm(s.firstScan == 10 and s.eastTrace and s.restored)
end
local function buy(fault)
    local s = start(fault, true)
    confirm(s.menu and s.last == 'X quoted / 80', s.stop or fault)
    s.answer('TURN')
    confirm(s.sales == 0 and s.charges == 0)
    local function disturb()
        s.objects[104].hp = 799
    end
    if fault == 'order' then
        disturb()
    elseif fault == 'during' then
        local sale = s.env.V2Engine.Remove_Structure
        s.env.V2Engine.Remove_Structure = function(id)
            disturb()
            return sale(id)
        end
    end
    s.answer('TURN_CONFIRM')
    if fault == 'settlement' then
        disturb()
    end
    s.wait(10)
    return s
end
local function inherited()
    for _, fault in ipairs({ 'order', 'during', 'settlement', 'release', 'good' }) do
        local s = buy(fault)
        confirm(s.sales == (fault == 'order' and 0 or 1), fault)
        if fault == 'order' or fault == 'during' then
            confirm(s.stop and s.charges == 0, fault)
        elseif fault == 'settlement' then
            confirm(s.stop and s.charges == 1, fault)
        else
            confirm(not s.stop and s.charges == 1 and s.last == 'X north / paid 1 / 79', s.stop)
            s.a.funds = 76
            muster(s)
            s.journey('begin')
            s.a.funds = fault == 'release' and 452 or 451
            confirm(pcall(s.journey, 'battle') == (fault == 'good'), s.stop or fault)
        end
    end
end
local function deadline(s, fault, campaign)
    if fault ~= 'timeout' then
        confirm(not s.stop and s.last == 'X north / paid 1 / 79', s.stop)
    elseif campaign then
        confirm(s.stop and s.stop:find('short census at tick 30', 1, true), s.stop)
    else
        confirm(not s.stop and s.last == 'X check line / paid 1 / 79', s.stop)
    end
end
local function timing(campaign)
    for _, fault in ipairs({ 'late joints', 'short', 'hq', 'timeout' }) do
        local s = start(fault, campaign)
        s.complete = ({ timeout = 31, ['late joints'] = 10 })[fault] or 30
        s.answer('TURN')
        s.answer('TURN_CONFIRM')
        s.wait(9)
        confirm(not s.firstScan and not s.stop and s.charges == 1, s.stop)
        s.wait(1)
        confirm(s.firstScan == 10, fault)
        if s.complete > 10 then
            s.wait(19)
            confirm(not s.stop and s.review and s.last == 'X paid 1 / HOLD INPUT / 79', s.stop)
            s.wait(1)
        end
        deadline(s, fault, campaign)
        s.wait(3)
        confirm(s.sales == 1 and s.charges == 1 and s.wounds == 2)
    end
end
local function strict()
    for _, fault in ipairs({
        'shaken',
        'missing end',
        'moved end',
        'not loose',
        'duplicate',
        'enemy build',
        'outer lost',
        'unreadable flank',
        'drift',
        'never joined',
        'paid branch',
        'moved joint',
    }) do
        local s = buy(fault)
        confirm(s.stop and s.sales == 1, fault)
        local paid = fault == 'never joined' or fault == 'paid branch' or fault == 'moved joint'
        confirm(s.charges == (paid and 1 or 0), fault)
    end
    local s = buy('second short')
    confirm(not s.stop and s.review and s.last == 'X paid 1 / HOLD INPUT / 79', s.stop)
    s.wait(1)
    confirm(not s.stop and s.last == 'X north / paid 1 / 79' and s.charges == 1, s.stop)
end
if not dir or arg[3] == 'about' then
    timing(true)
    strict()
    inherited()
end
if not dir or arg[3] ~= 'about' then
    restored()
    timing(false)
    refusals()
    interrupted()
    failed_orders()
    observations()
    failed_turns()
    uncertain_turns()
    failed_payments()
    late_construction()
    fire()
end
