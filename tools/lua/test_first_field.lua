-- The stock table is a double; the observer, roster reader and survey are real.
local function stock(env, host)
    local a, b = host.sides()
    env.MapData = { SideAInfo = { PlayerRef = a }, SideBInfo = { PlayerRef = b } }
    env.PG = {}
    env.PGGame, env.PGServer, env.V2Engine = host.game, {}, host.link
    local facts = host.facts
    function env.Get_Is_Campaign()
        return true
    end
    function env.Get_Is_Human_Attacker()
        return true
    end
    function env.Get_Instance_Name()
        return facts.instance:lower()
    end
    function env.Is_Player_Human(p)
        return p == a
    end
    function env.PGServer.Get_Current_Defender_Strategic_Region()
        return facts.region
    end
    function env.PGServer.Get_Current_Front_Age()
        return facts.age
    end
    function env.PGServer.Get_Current_Front_Battle_Count()
        return facts.previous
    end
    local function callback(...)
        host.calls = host.calls + 1
        return 'stock', nil, ...
    end
    env.FillTrenchDataByInstance = function()
        return 'fallback'
    end
    env.GamePhaseStarted_Handler, env.CTrenchPauseTimer, env.SetObjectiveText = callback, callback, callback
end

local function exercise(confirm, env, host, early, signal)
    local function phase(name)
        local data = { PhaseName = 'GAME_PHASE_TACTICAL_' .. name }
        local a, b, c, d = env.GamePhaseStarted_Handler(data, 'arg')
        confirm(a == 'stock' and b == nil and c == data and d == 'arg')
    end
    phase('PRE_BATTLE_INIT')
    phase('PRE_BATTLE')
    local _, _, arg = env.SetObjectiveText('once')
    confirm(arg == 'once')
    if signal == 'duplicate' then
        env.SetObjectiveText('again')
    end
    for i = 1, 9 do
        local name, none, number = env.CTrenchPauseTimer(i)
        confirm(name == 'stock' and none == nil and number == i)
    end
    confirm(host.values['df.in'] and not host.final)
    if early then
        phase('PRE_BATTLE_EVENTS')
    end
    env.CTrenchPauseTimer()
    confirm(not host.final)
    if not early and signal ~= 'direct' then
        phase('PRE_BATTLE_EVENTS')
    end
    phase('BATTLE')
    phase('BATTLE')
    local count = signal == 'direct' and 15 or signal == 'duplicate' and 17 or 16
    confirm(host.calls == count and not host.values['df.field'])
end

local function refusal(confirm, open)
    for _, early in ipairs({ true, false }) do
        local env, h = open(19, 2)
        local old = h.units[4].name
        if early then
            h.units[4].name = 'Trench_Unknown'
        end
        exercise(confirm, env, h)
        h.units[4].name = early and old or 'Trench_Unknown'
        assert(h.final, table.concat(h.messages, ';'))()
        local phase = early and 'end' or 'begin'
        local header = h.values['df.' .. phase]:match('^[^\n]+')
        confirm(table.concat(h.messages, ';'):find('Field retained ' .. phase .. ' ' .. header, 1, true))
        for _, key in ipairs({ 'df.begin', 'df.end' }) do
            local packet = assert(h.values[key], table.concat(h.messages, ';'))
            confirm(packet:match(':7:%d+:%d+\n') and not packet:match('\n4|') and not packet:match('0:4:1'))
        end
    end
end

-- P247b refused a closing census without identifying which check failed.
-- A valid row with a one-way contact is not an unreadable work to omit.
local function lost_joint(confirm, open)
    local closing = false
    local env, h = open(19, 2, nil, function(_, host)
        local sockets = host.link.Get_Trench_Links
        function host.link.Get_Trench_Links(id)
            local points = sockets(id)
            if closing and id == 4 then
                points[2].links = {}
            end
            return points
        end
    end)
    exercise(confirm, env, h)
    closing = true
    h.final()
    confirm(h.messages[#h.messages] == 'Field skipped closing: missing return link', h.messages[#h.messages])
    confirm(not h.values['df.begin'] and not h.values['df.end'] and not h.values['df.field'])
end

-- An unreadable former survivor disqualifies the hold, not the next report.
local function incomplete(confirm, open)
    local env, h = open(19, 2)
    exercise(confirm, env, h)
    h.final()
    local old = h.values
    confirm(old['df.end']:match('\n4|'))
    env, h = open(19, 2, old)
    h.units[4].name = 'Trench_Unknown'
    exercise(confirm, env, h)
    local trace = table.concat(h.messages, ';')
    confirm(trace:find('Field deployment partial TRENCH_UNKNOWN 4 ', 1, true), trace)
    confirm(trace:find('Field missing 4', 1, true) and not trace:match('Field native'), trace)
    confirm(trace:match('Field hold incomplete DF_9_2 matched %d/8'), trace)
    assert(h.final, trace)()
    confirm(h.values['df.field'] == '19:2:19:2')
    for _, key in ipairs({ 'df.begin', 'df.end' }) do
        local text = h.values[key]
        confirm(text:match('DF_9_2') and text:match(':7:%d+:%d+\n') and not text:match('\n4|'), text)
    end
end

local function unavailable(confirm, open)
    for _, reason in ipairs({ 'field name', 'front count', 'front age', 'attacker faction', 'defender faction' }) do
        local env, h = open(19, 2)
        local function absent() end
        if reason == 'field name' then
            env.Get_Instance_Name = absent
        elseif reason == 'front count' then
            env.PGServer.Get_Current_Front_Battle_Count = absent
        elseif reason == 'front age' then
            env.PGServer.Get_Current_Front_Age = absent
        else
            local a, b = h.sides()
            local missing = reason == 'attacker faction' and a or b
            local original = env.PGGame.Get_Player_Faction
            env.PGGame.Get_Player_Faction = function(who)
                if who ~= missing then
                    return original(who)
                end
            end
        end
        exercise(confirm, env, h)
        local trace = table.concat(h.messages, ';')
        confirm(not h.final and trace:find('missing ' .. reason, 1, true), trace)
    end
end

local function test(confirm, fixture, source, load, restricted, visit, roster)
    local function open(region, depth, old, fault, march)
        local _, _, _, lib, _, sandbox = fixture.mechanic('carry', source)
        local env = restricted and restricted:new():get_sandbox_env() or sandbox()
        local data = lib('Mechanics/depthData')
        if march and march.configure then
            march.configure(data)
        end
        local host = visit(fixture, source, region, depth, data)
        local map = lib('Mechanics/depth').field(data, region, depth)
        local h = roster(host.facts.attacker == 'Faction2_Strategic', map)
        host.game, host.sides, host.calls, host.units = h.game, h.sides, 0, h.units
        for k, v in pairs(h.link) do
            if k ~= 'Log' then
                host.link[k] = v
            end
        end
        if old then
            local m = host.values
            host.facts.previous, host.facts.age = 2, 19
            m['df.in'], m['df.prior'] = 'DF_9_2', old['df.field']
            m['df.oldBegin'] = old['df.begin']:gsub('DF_3_1', 'DF_9_2')
            m['df.oldEnd'] = old['df.end']:gsub('DF_3_1', 'DF_9_2')
        end
        function env.require(name)
            if host.template and name:match('^TrenchTemplates%.') then
                return host.template
            end
            if march and name:match('^MapScripts%.V2_') then
                return load('tools/lua/return/' .. name:sub(12) .. '.lua', env) or true
            elseif march and name == 'V2.Deployment' then
                march.module = 'Deployment'
                return march
            end
            if name == 'MapScripts.FAR_20x22_MAP_03' then
                stock(env, host)
                if fault then
                    fault(env, host)
                end
                return
            end
            if name == 'V2.Mechanics.depthData' then
                return data
            end
            if name == 'V2.Config' then
                return host.rt.config
            end
            return lib(assert(name:match('^V2%.(.+)')):gsub('%.', '/'))
        end
        local entry = march and 'V2_MarchOrders' or 'V2_FirstField'
        local site = data.sites[data.routes[region].sites[depth]]
        if march and site and site.parent then
            entry = 'V2_ApproachOrders'
        end
        load('tools/lua/return/' .. entry .. '.lua', env)
        return env, host
    end
    refusal(confirm, open)
    lost_joint(confirm, open)
    unavailable(confirm, open)
    incomplete(confirm, open)
    for _, r in ipairs({ 19, 32 }) do
        for d = 2, 3 do
            local env, host = open(r, d)
            env.MapData.TrenchDataNorthPlayer, env.MapData.TrenchDataSouthPlayer = 'old', 'old'
            env.FillTrenchDataByInstance()
            local leaf = host.facts.instance
            local prefix = 'TrenchTemplates.' .. leaf:upper() .. '_TMP_'
            confirm(env.MapData.InstanceName == leaf:lower() and env.MapData.UsePLayerTenchData == false)
            confirm(
                env.MapData.TrenchDataNorth == prefix .. 'NORTH_000'
                    and env.MapData.TrenchDataSouth == prefix .. 'SOUTH_000'
            )
            confirm(not env.MapData.TrenchDataNorthPlayer and not env.MapData.TrenchDataSouthPlayer)
            exercise(confirm, env, host)
            assert(host.final, table.concat(host.messages, ';'))()
            confirm(host.values['df.field'] == r .. ':' .. d .. ':18:1')
            env, host = open(r, d, host.values)
            exercise(confirm, env, host)
            confirm(
                table.concat(host.messages, ';'):find('Field native DF_9_2 matched 8 healed 0', 1, true),
                table.concat(host.messages, ';')
            )
            host.final()
            confirm(host.values['df.field'] == r .. ':' .. d .. ':19:2')
        end
    end
    local env, host = open(19, 2)
    exercise(confirm, env, host, true)
    confirm(not host.final and host.values['df.in'])
    env, host = open(19, 2)
    exercise(confirm, env, host, false, 'direct')
    confirm(host.final and not host.values['df.in'])
    env, host = open(19, 2)
    exercise(confirm, env, host, false, 'duplicate')
    confirm(host.messages[1] == 'DF tactical observer unavailable: unexpected objective')
    confirm(not host.final and host.values['df.in'])
    env, host = open(32, 2, nil, function(_, h)
        h.facts.instance = 'FAR_20X25_MAP_02_000_ALLIED_1916'
    end)
    confirm(env.FillTrenchDataByInstance() == 'fallback' and not env.MapData.InstanceName)
    exercise(confirm, env, host)
    confirm(
        not host.final
            and not host.values['df.in']
            and host.messages[1] == 'Field skipped deployment: unknown ground'
    )
    for _, fault in ipairs({
        function(_, h)
            h.rt.config.enabled = false
        end,
        function(e)
            e.V2Engine = nil
        end,
        function(e)
            e.PG.IsLoad = true
        end,
        function(e)
            e.Get_Is_Campaign = error
        end,
        function(e)
            e.Get_Is_Human_Attacker = function()
                return false
            end
        end,
        function(_, h)
            h.facts.region = 5
        end,
        function(_, h)
            h.facts.instance = 'FAR_20X25_MAP_02_000_ALLIED_1916'
        end,
        function(e)
            e.Is_Player_Human = function()
                return true
            end
        end,
    }) do
        env, host = open(19, 2, nil, fault)
        exercise(confirm, env, host)
        confirm(not host.final and host.values.foreign == 'keep')
    end
    return open
end

return test, stock, exercise
