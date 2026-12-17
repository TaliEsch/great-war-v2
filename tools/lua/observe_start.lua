-- Compare an independently loaded copy of the ordinary six-piece control
-- against the staged observer. The engine calls are still test doubles.
local _, confirm = dofile('tools/lua/harness.lua')
local reports, terrain, anchors = {}, {}, {}
for name, x, y, bits in OBSERVER_ANCHORS:gmatch('([%w_]+) (%-?%d+) (%-?%d+) (%d+)') do
    x, y = assert(tonumber(x), 'invalid easting'), assert(tonumber(y), 'invalid northing')
    terrain[x] = terrain[x] or {}
    confirm(not terrain[x][y])
    terrain[x][y] = tonumber(bits)
    anchors[name] = { name = name, easting = x, northing = y }
end
local function trial(make, run, seat, reply, mode, swapped)
    local t = make(reply)
    if swapped then
        t.team = { 1, 0, 2 }
    end
    local messages, balance, exits = {}, { [seat] = 900, [3 - seat] = 800 }, {}
    local prefix = 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_00'
    for n = 0, 9 do
        local name = prefix .. n
        exits[name] = confirm(anchors[name])
    end
    if mode == 'control' or mode == 'controlEarly' then
        t.map = 'tools/maps/studio/V2_BELLICOURT_00.lua'
    end
    local lookup, credit = t.lookup, t.credit
    function t.lookup(ref, name)
        if mode == 'broken' and name == prefix .. 2 then
            error('private exception')
        end
        return exits[name] or lookup(ref, name)
    end
    function t.credit(api, id)
        credit(api, id)
        function api.Get_Player_Currency(player)
            if mode == 'broken' and player == seat then
                error('no supply source')
            end
            return balance[player]
        end
        function api.Get_Terrain_Region_Bits_At_Location(x, y)
            if mode == 'broken' and x < 0 then
                return nil
            end
            return confirm(terrain[x][y])
        end
        local state = api.Add_Object_State
        function api.Add_Object_State(object, key)
            assert(object, 'early weather without player')
            state(object, key)
        end
    end
    local writes = 0
    if mode == 'load' then
        function t.handoff(g)
            g.PG.IsLoad = true
            g.ServerTacticalStrategicScriptEvent_Handler({
                ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue',
            })
            g.PG.IsLoad = false
        end
        function t.early()
            confirm(writes == 1)
        end
    end
    function t.log(s)
        if not s:find('[V2CHK] ', 1, true) then
            return
        end
        writes = writes + 1
        if mode == 'mute' then
            error('no diagnostic sink')
        end
        messages[#messages + 1] = s:sub(9)
        return true
    end
    local function early()
        function t.early(signals)
            local ok, err = pcall(signals.GamePhaseStarted, { PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
            confirm(not ok and err:find('early weather without player', 1, true))
        end
        run(t, seat, reply)
        if mode == 'controlEarly' then
            confirm(writes == 0)
        else
            confirm(writes == 2 and messages[2] == 'deployment early human=? ai=?')
        end
    end
    if mode == 'load' then
        run(t, seat, reply)
        confirm(writes == 1)
        return
    end
    if mode == 'early' or mode == 'controlEarly' then
        early()
        return
    end
    function t.deployed()
        balance[3 - seat] = 850
    end
    function t.battle(signals)
        assert(writes == (mode == 'control' and 0 or 22), writes)
        signals.ServerTacticalStrategicScriptEvent({
            ScriptString = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_02_Continue',
        })
    end
    local trace
    function t.result(...)
        trace = table.concat({ ... }, '|')
    end
    run(t, seat, reply)
    assert(trace and writes == (mode == 'control' and 0 or 22), writes)
    if mode == 'control' or mode == 'mute' then
        confirm(#messages == 0)
        return trace
    end
    local function check_messages()
        local human = mode == 'broken' and '?' or '900'
        local function expect(n, s)
            assert(messages[n] == s, tostring(messages[n]) .. ' expected ' .. s)
        end
        expect(1, 'entry early human=? ai=?')
        expect(2, 'start ready human=' .. human .. ' ai=800')
        expect(3, 'human=' .. (seat == 1 and 'allied' or 'german'))
        local function position(i, key, team)
            local obj = confirm(anchors[key])
            local x, y = obj.easting, obj.northing
            local bits = mode == 'broken' and x < 0 and '?' or tostring(terrain[x][y])
            local pos = ' x=' .. x .. ' y=' .. y .. ' bits=' .. bits .. (team and ' team=' .. team or '')
            expect(i, key .. (mode == 'broken' and key == prefix .. 2 and ' ?' or pos))
        end
        position(4, 'PLAYER_COMMAND_TRENCH', t.team[1])
        position(5, 'GERMAN_COMMAND_TRNCH', t.team[2])
        position(6, 'CAPTURE_POINT_ALLIED_01_000', t.team[1])
        position(7, 'CAPTURE_POINT_GERMAN_01_000', t.team[2])
        position(8, 'CAPTURE_POINT_GERMAN_02_000', t.team[2])
        for n = 0, 9 do
            position(9 + n, prefix .. n)
        end
        if mode == 'normal' then
            reports[#reports + 1] = table.concat(messages, '\n')
        end
        expect(19, 'deployment ready human=' .. human .. ' ai=800')
        expect(20, 'offer ready human=' .. human .. ' ai=850')
        expect(21, (reply == 'decline' and 'decline' or 'accept') .. ' ready human=' .. human .. ' ai=850')
        expect(22, 'battle ready human=' .. human .. ' ai=850')
    end
    check_messages()
    return trace
end

return function(make, run)
    for seat = 1, 2 do
        trial(make, run, seat, 'accept', 'load')
        trial(make, run, seat, 'accept', 'controlEarly')
        trial(make, run, seat, 'accept', 'early')
        for _, swap in ipairs({ false, true }) do
            for _, reply in ipairs({ 'accept', 'decline', 'refuse' }) do
                local control = trial(make, run, seat, reply, 'control', swap)
                for _, mode in ipairs({ 'normal', 'broken', 'mute' }) do
                    confirm(trial(make, run, seat, reply, mode, swap) == control)
                end
            end
        end
    end
    OBSERVER_RUNS = table.concat(reports, '\n\n')
    print('Bellicourt setup: 36 matched diagnostic paths; 2 early phase pairs')
end
