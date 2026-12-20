-- First-visit and second-visit IDs deliberately inhabit disjoint worlds.
local function arrival(confirm, env, fixture, root, path, load, link, fault, imports)
    local make, game, map, a, b = fixture.work_fixture(0, 0)
    map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = a, b
    local left = make(22, 'COMMAND', -7660, -8380)
    local right = make(23, 'COMMAND', 4820, 10820)
    local objects = { left, right }
    local function add(id, name, x, y)
        local obj = make(id, name, x, y)
        objects[#objects + 1] = obj
        return obj
    end
    local function ends(trench, id)
        add(id, 'TRENCH_CONNECTOR_01_02', trench.x - 960, trench.y)
        add(id + 1, 'TRENCH_CONNECTOR_01_05', trench.x + 960, trench.y)
    end
    ends(left, 24)
    ends(right, 26)
    if fault == 'conflict' then
        add(30, 'CRATE', 3400, -7540)
    end
    if fault == 'old' then
        add(30, 'COMMUNICATION_TRENCH', 12000, -9000)
    end
    if fault == 'lost HQ' then
        right.y = 10000
    end
    local calls = 0
    game.Get_Player_Supply = function(side)
        if calls > 0 and fault == 'charged' then
            return 100
        end
        return side == a and 1125 or 1120
    end
    function game.Get_Object_By_Name(name)
        return name == 'PLAYER_COMMAND_TRENCH' and left or right
    end
    function game.Collect_Objects_By_Classification(set)
        set.objects = objects
    end
    env.PG, env.PGGame, env.MapData, env.V2Engine = { IsLoad = fault == 'reload' }, game, map, link
    env.Get_Is_Campaign = function()
        return true
    end
    env.Get_Is_Human_Attacker = env.Get_Is_Campaign
    env.Is_Player_Human = function(player)
        return player == a
    end
    env.Get_Instance_Name = function()
        return 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916'
    end
    env.PGServer = {
        Get_Current_Front_Battle_Count = function()
            return fault == 'third' and 2 or 1
        end,
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Get_Current_Front_Age = function()
            return 18
        end,
    }
    function env.PGServer.Request_Create_Structure(side, kind, x, y, angle, pop, persistence)
        calls = calls + 1
        confirm(side == a and kind == 'FIRING_TRENCH_BASIC' and not pop and persistence == true)
        confirm(x == 3380 and y == -7580.0078125 and angle == 269.97802734375)
        confirm(not link.KV_Get('c3.ticket') and not link.KV_Get('c3.last'))
        if fault == 'refused' then
            return nil, 'BLOCKED'
        end
        local item = add(31, kind, x, y)
        item.facing = angle
        if fault == 'nudged' then
            item.x = item.x + 0.001
        end
        if fault == 'turned' then
            item.facing = 90
        end
        if fault ~= 'no ends' then
            ends(item, 32)
            if fault == 'broken' then
                objects[#objects].x = item.x - 960
            end
        end
        return item, ''
    end
    imports(confirm, env, root, path, load)
    env.FillTrenchDataByInstance = function()
        error('stock fort')
    end
    env.SetObjectiveText = function(...)
        return ...
    end
    load(root .. 'V2_TESTGround.lua', env)('ADVANCE')
    load(root .. 'V2_TESTPlace.lua', env)(load(root .. 'V2_TESTWork.lua', env))
    for _ = 1, 2 do
        env.FillTrenchDataByInstance()
    end
    if fault == 'late' then
        objects[7].owner = b
    end
    for _ = 1, 2 do
        local i, j, k = env.SetObjectiveText(1, nil, 3)
        confirm(i == 1 and j == nil and k == 3)
    end
    return calls
end

return function(trial, confirm, root, source, host, factory, mailbox, begin, path, imports)
    local function run(fault, expected)
        local link, log, settle = mailbox(confirm, fault)
        local requests = 0
        function link.Set_Native_Recreate(allow)
            confirm(allow == false and not link.Is_Tactical_Return())
            requests = requests + 1
            return fault ~= 'no suppression'
        end
        function link.Get_Trench_Occupied(id)
            return id == 14
        end
        function link.Get_Object_Health()
            return 800, 800
        end
        local function boot(saved)
            return trial({
                link = link,
                probe = root .. 'V2_TESTAdvance.lua',
                reload = saved ~= nil,
                saved = saved,
            }).V2_TESTSave
        end
        local function reloaded(result)
            local reload = boot(result)
            local data = reload.root.slots.carry.data
            confirm(requests == 1 and not link.KV_Get('c3.ticket') and not link.KV_Get('c3.first'))
            for _, key in ipairs({ 'opening', 'report' }) do
                local original = result.root.slots.carry.data[key].rows
                confirm(data[key].rows ~= original and #data[key].rows == #original)
                for i, line in ipairs(original) do
                    confirm(data[key].rows[i] == line)
                end
            end
            confirm(not link.KV_Get('c3.last'))
        end
        local saved = boot()
        local function first_battle()
            local map, item = begin(link, fault)
            map.Override_Victory, map.Override_Victory_Value = true, fault == 'loss' and 3 or 7
            map.SideAInfo.CPoints = { CPointsMax = 6, CPointsOwned = 6 }
            map.SideBInfo.CPoints = { CPointsMax = 6, CPointsOwned = 0 }
            item.owner = map.SideBInfo.PlayerRef
            if fault == 'different' then
                item.id = 45
            end
            if fault == 'injured' then
                item.Damaged = true
            end
            confirm(link.cache, fault .. ': ' .. table.concat(log, '; '))
            link.cache()
            link.cache()
            if fault == 'lost start' then
                link.KV_Del('c3.start')
            end
            if fault ~= 'manual' then
                settle()
            end
        end
        first_battle()
        local result = boot(saved)
        if expected == 'no staging' then
            confirm(requests == 0 and not link.KV_Get('c3.ticket'), fault)
            return
        end
        confirm(requests == 1 and result.root.slots.carry.data.opening.rows[2], table.concat(log, '; '))
        if fault == 'after return' then
            reloaded(result)
            return
        end
        if fault == 'truncated' then
            link.KV_Set('c3.last', 'short')
        end
        local load, sandbox, restricted = host(source)
        local env = restricted and restricted:new():get_sandbox_env() or sandbox()
        local calls = arrival(confirm, env, factory, root, path, load, link, fault, imports)
        confirm(calls == (expected == 'no request' and 0 or 1), fault .. ': ' .. table.concat(log, '; '))
        if not expected then
            confirm(
                log[#log] == 'C3 deploy exact' and log[#log - 9] == 'C3 immediate exact',
                table.concat(log, '; ')
            )
        elseif expected == 'mismatch' then
            confirm(log[#log] == 'C3 deploy mismatch', fault)
        else
            confirm(log[#log] == 'C3 placement failed', fault)
        end
    end
    run('ok')
    run('after return')
    for _, fault in ipairs({ 'loss', 'attacker', 'different', 'injured', 'manual', 'lost start', 'denied' }) do
        run(fault, 'no staging')
    end
    for _, fault in ipairs({ 'no suppression', 'old', 'lost HQ', 'truncated', 'conflict', 'third', 'reload' }) do
        run(fault, 'no request')
    end
    for _, fault in ipairs({ 'charged', 'turned', 'nudged', 'late', 'broken', 'no ends', 'refused' }) do
        run(fault, 'mismatch')
    end
end
