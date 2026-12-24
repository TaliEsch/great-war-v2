local function deploy(confirm, env, link, fault)
    local function enter(stage)
        local phase = { PhaseName = 'GAME_PHASE_TACTICAL_' .. stage }
        local first, second = env.GamePhaseStarted_Handler(phase, 42)
        confirm(first == phase and second == 42)
    end
    confirm(not link.restored, 'wounded during initial fill')
    if fault == 'early objective' then
        env.SetObjectiveText()
    end
    enter(fault == 'invalid phase' and 'UNKNOWN' or 'PRE_BATTLE_INIT')
    enter('PRE_BATTLE')
    if fault == 'left deployment' then
        enter('BATTLE')
        enter('PRE_BATTLE')
    end
    for _ = 1, 2 do
        local i, j, k = env.SetObjectiveText(1, nil, 3)
        confirm(i == 1 and j == nil and k == 3)
    end
    link.deployed = true
    if fault == 'no timer' then
        return
    end
    for n = 1, 12 do
        link.tick = n
        if n == 10 then
            if fault == 'late repair' then
                link.repaired = true
            elseif fault == 'live' then
                enter('BATTLE')
            end
        end
        local i, j, k = env.CTrenchPauseTimer(n, nil, 3)
        confirm(i == n and j == nil and k == 3)
    end
end

local function reserve(confirm, env, game, link, fault, b)
    local row = 'designerTextListBoxrow2'
    env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = fault == 'wrong row' and '?' or row } }
    local function give(ref, amount)
        confirm(link.restored and ref == b and amount == 24 and not link.given)
        link.given = true
        if fault ~= 'refused grant' then
            link.funds = link.funds + amount
        end
    end
    local function show(group, name, text, translated)
        confirm(group == 'designerTextListBox' and name == row and translated == false and not link.shown)
        confirm(text == 'New ground: defender +24 Supply' and link.given and link.funds == 1074)
        link.shown = true
    end
    env.Misc = { GiveTacticalSupply = give, ListBoxText_Set_Text = show }
    function game.Get_Player_Currency(side)
        if side == b and fault == 'other balance' then
            return 1049
        end
        return game.Get_Player_Supply(side)
    end
    link.funds = fault == 'already paid' and 1074 or 1050
end

-- First-visit and second-visit IDs deliberately inhabit disjoint worlds.
local function field(env, fixture, link, fault)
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
    game.Get_Player_Supply = function(side)
        if link.deployed and (fault == 'P108l' and side == b or fault == 'late cost' and side == a) then
            return 818
        end
        if link.created and link.created > 0 and fault == 'charged' then
            return 100
        end
        return side == a and (link.playerFunds or 1125) or link.funds or 1120
    end
    function game.Get_Object_By_Name(name)
        return name == 'PLAYER_COMMAND_TRENCH' and left or right
    end
    function game.Collect_Objects_By_Classification(set)
        if link.connected and (link.created or 0) >= 2 and not link.filled then
            -- P108q: the pending deletion of a cap hides the new work.
            link.truncated = true
            set.objects = { left, right }
            return
        end
        if link.deployed and link.tick == 10 then
            if fault == 'P108l' or fault == 'south' then
                ends({ x = -1200, y = fault == 'south' and -8000 or 8000 }, 35)
            elseif fault == 'new end' then
                objects[#objects].id = 37
            end
        end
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
    return game, a, b, add, ends, objects
end

local function arrival(confirm, env, fixture, root, path, load, link, fault, imports, damaged, source)
    local game, a, b, add, ends, objects = field(env, fixture, link, fault)
    local calls = 0
    local function perturb(item)
        if fault == 'P108i' or fault == 'later drift' then
            item.y = item.y - 1 / 128
        elseif fault == 'extra step' then
            item.y = item.y - 2 / 128
        end
        if fault == 'nudged' then
            item.x = item.x + 0.001
        end
        if fault == 'turned' then
            item.facing = 90
        end
    end
    function env.PGServer.Request_Create_Structure(side, kind, x, y, angle, pop, persistence)
        calls = calls + 1
        link.created = calls
        confirm(side == a and kind == 'FIRING_TRENCH_BASIC' and not pop and persistence == true)
        confirm(
            x == ({ 3380, 1460.0234375, 5300.03125 })[calls] and y == -7580.0078125 and angle == 269.97802734375
        )
        confirm(not link.KV_Get('c3.ticket') and not link.KV_Get('c3.last'))
        if fault == 'refused' then
            return nil, 'BLOCKED'
        end
        if calls == 2 and fault == 'refused west' then
            return nil, 'BLOCKED'
        end
        local item = add(({ 31, 41, 51 })[calls], kind, x, y)
        item.facing = angle
        if damaged then
            link.attach(item)
        end
        perturb(item)
        if calls == 2 then
            add(42, 'TRENCH_CONNECTOR_01_02', x - 960, item.y)
        elseif calls == 3 then
            add(52, 'TRENCH_CONNECTOR_01_05', x + 960, item.y)
        elseif fault ~= 'no ends' then
            ends(item, 32)
            if fault == 'broken' then
                objects[#objects].x = item.x - 960
            end
        end
        return item, ''
    end
    local wound = imports(confirm, env, root, path, load, damaged, source, fixture)
    env.FillTrenchDataByInstance = function()
        error('stock fort')
    end
    local function passthrough(...)
        return ...
    end
    env.SetObjectiveText, env.GamePhaseStarted_Handler = passthrough, passthrough
    if fault ~= 'no timer' then
        env.CTrenchPauseTimer = passthrough
    end
    local watch = damaged and load(root .. 'V2_TESTDeploy.lua', env)
    load(root .. 'V2_TESTGround.lua', env)('ADVANCE')
    local links = link.connected and load(root .. 'V2_TESTLinks.lua', env) or nil
    local grant
    if link.allowance then
        reserve(confirm, env, game, link, fault, b)
        grant = load(root .. 'V2_TESTEntrench.lua', env)
    end
    load(root .. 'V2_TESTPlace.lua', env)(load(root .. 'V2_TESTWork.lua', env), wound, watch, links, grant)
    for _ = 1, 2 do
        env.FillTrenchDataByInstance()
    end
    link.filled = true
    confirm(not link.truncated, 'read a delete-pending set')
    if fault == 'missing cap' then
        objects[#objects] = nil
    end
    if fault == 'late' then
        objects[7].owner = b
    end
    deploy(confirm, env, link, fault)
    return calls
end

-- Wound only after confirming the right empty work in each of two distinct VMs.
local function wounds(link, fault)
    local targets, writes = {}, {}
    function link.attach(item)
        targets[item.id] = item
    end
    function link.Set_Object_Health(id, hp)
        if id == 31 then
            link.restored = true
        end
        writes[#writes + 1] = id
        if (id == 13 and fault == 'unhurt') or (id == 31 and fault == 'denied HP') then
            return nil, 'ERR_NO'
        end
        local item = targets[id]
        if id == 31 and fault == 'later drift' then
            item.y = item.y + 1 / 128
        end
        item.hp = fault == 'rounded' and math.floor(hp) or hp
        item.Damaged = not (id == 31 and fault == 'flag')
        return true
    end
    function link.Get_Object_Health(id)
        if #writes == 2 and fault == 'lost reading' then
            return nil, 'ERR_LOST'
        end
        if id == 31 and link.deployed then
            assert(link.tick == 10, 'wrong settled tick')
        end
        if id == 31 and link.repaired then
            return 800, 800
        end
        return targets[id] and targets[id].hp or 800, 800
    end
    return writes
end

-- IDs change on arrival. Check endpoint numbers, including the direction back.
local function connections(link, fault)
    local function tip(n, neighbor)
        local links = {}
        if neighbor then
            links[1] = { id = neighbor, point = 1 - n }
        end
        return { point = n, links = links }
    end
    local function centre_points(id, west, east)
        if id == 31 and link.created < 3 then
            local extra = fault == 'stray centre' and 19
            local first = link.created == 2 and fault ~= 'no west' and west
            return { tip(0, first), tip(1, extra) }
        end
        return { tip(0, west), tip(1, east) }
    end
    function link.Get_Trench_Links(id)
        local west, centre, east = 17, 13, 18
        if id >= 31 then
            west, centre, east = 41, 31, 51
        end
        if id == west then
            if link.deployed and fault == 'read lost' then
                return nil, 'ERR_READ'
            end
            if link.closing and fault == 'lost branch' then
                return { tip(0), tip(1, centre) }
            end
            return { tip(0, (id == 17 or fault == 'branch') and 99), tip(1, centre) }
        end
        if id == east then
            local lost = fault == 'one way' and id == 51
            return { tip(0, not lost and centre), tip(1) }
        end
        assert(id == centre, 'wrong centre')
        return centre_points(id, west, east)
    end
end

-- A cold load has neither the old ticket in RAM nor a pending battle.
local function restart_field(confirm, link, log, boot, result, fault)
    confirm(log[#log] == 'C6 saved pair R32_61' and result.before ~= result.after)
    confirm(not link.KV_Get('c3.ticket') and not link.KV_Get('c3.first') and not link.KV_Get('c3.last'))
    link.KV_Clear()
    local data = result.root.slots.carry.data
    if fault == 'swapped' then
        result.before, result.after = result.after, result.before
    elseif fault == 'missing stamp' then
        result.before = nil
    elseif fault == 'retagged' then
        result.ticket = 'R32_62'
    elseif fault == 'changed row' then
        data.report.rows[2] = data.report.rows[2]:gsub('|F1|', '|F2|')
    elseif fault == 'changed order' then
        data.opening.rows[1], data.opening.rows[2] = data.opening.rows[2], data.opening.rows[1]
    end
    local loaded = boot(result)
    confirm(loaded and not loaded.before and not loaded.after, fault)
    return loaded
end

local function matched(confirm, link, log, loaded, fault)
    confirm(log[#log - 1] == 'C6 matched R32_61', fault)
    for _, target in ipairs({ { 'first', 'opening' }, { 'last', 'report' } }) do
        local body = link.KV_Get('c3.' .. target[1])
        local rows = loaded.root.slots.carry.data[target[2]].rows
        confirm(body:match('^[^\n]+\n(.*)') == table.concat(rows, '\n') .. '\n')
    end
    if fault == 'P108l' then
        confirm(link.KV_Get('c3.ticket') == 'R32_61')
    end
end

local function refused(run)
    for _, fault in ipairs({ 'already paid', 'other balance', 'wrong row', 'refused grant', 'denied HP' }) do
        run(fault, 'restore', true, 2)
    end
end

local function paid(confirm, link, expected, fault, log)
    confirm((link.given == true) == (not expected or fault == 'refused grant'), fault)
    confirm((link.shown == true) == not expected, table.concat(log, '; '))
    if expected then
        return false
    end
    local immediate = #log - (fault == 'P108l' and 13 or 11)
    confirm(log[immediate] == 'C3 immediate exact', table.concat(log, '; '))
    confirm(log[immediate + 1] == 'C3 reserve before 1125/1050 B +24')
    confirm(log[immediate + 2] == 'C3 reserve after 1125/1074' and log[#log] == 'C3 settled exact')
    confirm(log[#log - 1] == 'C3 settled supply=1125/' .. (fault == 'P108l' and '818' or '1074'))
    return true
end

local function run_advance(trial, confirm, root, source, host, factory, mailbox, begin, path, imports, mode)
    local function count(writes, attempts, arrived, fault)
        if not writes then
            return
        end
        confirm(#writes == (arrived and attempts or math.min(attempts, 1)), fault)
        confirm((not writes[1] or writes[1] == 13) and (not writes[2] or writes[2] == 31), fault)
    end
    local function mismatch(log, expected, fault)
        confirm(log[#log] == 'C3 ' .. expected .. ' mismatch', fault)
        if fault == 'new end' or fault == 'south' then
            confirm(log[#log - 1] == 'C3 settled supply=1125/1120', fault)
        end
    end
    local function verify(log, expected, fault, damaged)
        if fault == 'P108l' then
            confirm(log[#log] == 'C3 settled exact' and log[#log - 1] == 'C3 settled supply=1125/818')
        elseif damaged and not expected then
            confirm(log[#log] == 'C3 settled exact' and log[#log - 9] == 'C3 immediate exact', fault)
            confirm(log[#log - 20] == 'C3 ready exact' and log[#log - 29] == 'C3 pristine exact', fault)
        elseif expected == 'restore' or expected == 'settled' then
            mismatch(log, expected, fault)
        elseif expected == 'pristine' or expected == 'immediate' then
            confirm(log[#log] == 'C3 ' .. expected .. ' exact', fault)
        elseif not expected then
            confirm(
                log[#log] == 'C3 deploy exact' and log[#log - 9] == 'C3 immediate exact',
                table.concat(log, '; ')
            )
        elseif expected == 'mismatch' then
            mismatch(log, 'deploy', fault)
        else
            confirm(log[#log] == 'C3 placement failed', fault)
        end
    end
    local allowance = false
    local function run(fault, expected, damaged, attempts, restart, requestsExpected)
        local link, log, settle = mailbox(confirm, fault)
        link.allowance = allowance
        link.restart = restart == true
        link.connected = requestsExpected ~= nil
        if link.connected then
            connections(link, fault)
        end
        local requests = 0
        function link.Set_Native_Recreate(allow, region, depth)
            confirm(allow == false and region == 32 and depth == 2 and not link.Is_Tactical_Return())
            requests = requests + 1
            return fault ~= 'no suppression'
        end
        function link.Get_Trench_Occupied(id)
            return id == 14 or id == 13 and fault == 'occupied'
        end
        function link.Get_Object_Health()
            return 800, 800
        end
        local writes = damaged and wounds(link, fault)
        local function boot(saved)
            return trial({
                wound = damaged,
                restart = link.restart,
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
        local function unstaged(result)
            confirm(requests == 0 and not link.KV_Get('c3.ticket'), fault)
            if fault == 'lost origin' or fault == 'strip log' then
                confirm(log[#log] == 'C3 campaign failed' and not link.KV_Get('c3.last'), fault)
                local keep = boot(result).root.slots.carry.data
                confirm(keep.opening.count == 2 and keep.report.count == 2 and requests == 0, fault)
            end
        end
        local saved = boot()
        local function first_battle()
            local map, item, second = begin(link, fault, damaged)
            if fault == 'lost origin' then
                second.id = 42
            end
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
            link.closing = true
            link.cache()
            link.cache()
            if fault == 'lost start' then
                link.KV_Del('c3.start')
            end
            if fault ~= 'manual' then
                settle()
            end
        end
        local function second_battle()
            local load, sandbox, restricted = host(source)
            local env = restricted and restricted:new():get_sandbox_env() or sandbox()
            local calls =
                arrival(confirm, env, factory, root, path, load, link, fault, imports, damaged, source)
            confirm(
                calls == (requestsExpected or expected == 'no request' and 0 or 1),
                fault .. ': ' .. table.concat(log, '; ')
            )
            count(writes, attempts, true, fault)
            if fault == 'lost reading' then
                confirm(log[#log - 1] == 'C4 restore id=31 accepted=true hp=unknown')
            end
            if link.allowance and paid(confirm, link, expected, fault, log) then
                return
            elseif link.connected and not expected then
                confirm(
                    log[#log] == 'C3 settled exact' and log[#log - 1] == 'Line settled joins 0:1/1:0 outside=0',
                    table.concat(log, '; ')
                )
            else
                verify(log, expected, fault, damaged)
            end
        end
        first_battle()
        count(writes, attempts, false, fault)
        local result = boot(saved)
        if restart and result and result.after then
            confirm(requests == 0, 'armed before a load')
            result = restart_field(confirm, link, log, boot, result, fault)
        end
        if expected == 'no staging' then
            return unstaged(result)
        end
        confirm(requests == 1 and result.root.slots.carry.data.opening.rows[2], table.concat(log, '; '))
        if restart then
            matched(confirm, link, log, result, fault)
        elseif link.connected then
            confirm(
                log[#log - 1]:match('^C3 strip 3/3 work ') and link.KV_Get('c3.first'):sub(1, 8) == '0:1/1:0\n',
                table.concat(log, '; ')
            )
        elseif fault == 'no suppression' then
            confirm(log[#log - 2] == 'C3 strip 1/1 work 13', table.concat(log, '; '))
            confirm(log[#log - 1]:match('^C3 reason .*request refused$'))
            confirm(log[#log] == 'C3 campaign failed')
        else
            confirm(log[#log - 1] == 'C3 strip 1/1 work 13', table.concat(log, '; '))
        end
        if fault == 'after return' then
            reloaded(result)
            return
        end
        if fault == 'truncated' then
            link.KV_Set('c3.last', 'short')
        end
        second_battle()
    end
    local function include(id)
        return not source or mode == id
    end
    if include('deepfront') then
        allowance = true
        run('P108i', nil, true, 2)
        run('P108l', nil, true, 2)
        run('conflict', 'no request', true, 1)
        run('charged', 'blocked damage', true, 1)
        refused(run)
        allowance = false
        if source then
            return
        end
    end
    if include('c5') then
        run('lost start', 'no staging', true, 1, false, 0)
        run('lost branch', 'no staging', true, 1, false, 0)
        run('P108i', nil, true, 2, false, 3)
        run('charged', 'blocked damage', true, 1, false, 1)
        run('refused west', 'blocked damage', true, 1, false, 2)
        run('stray centre', 'blocked damage', true, 1, false, 1)
        run('branch', 'blocked damage', true, 1, false, 2)
        run('no west', 'blocked damage', true, 1, false, 2)
        run('missing cap', 'restore', true, 1, false, 3)
        run('nudged', 'blocked damage', true, 1, false, 1)
        run('one way', 'blocked damage', true, 1, false, 3)
        run('read lost', 'settled', true, 2, false, 3)
        if source then
            return
        end
    end
    if include('c6') then
        for _, fault in ipairs({
            'lost origin',
            'strip log',
            'manual',
            'swapped',
            'missing stamp',
            'retagged',
            'changed row',
            'changed order',
            'lost receipt',
        }) do
            run(fault, 'no staging', true, 1, true)
        end
        run('after return', nil, true, 1, true)
        run('P108i', nil, true, 2, true)
        run('P108l', nil, true, 2, true)
        for _, fault in ipairs({ 'new end', 'late cost', 'south', 'late repair' }) do
            run(fault, 'settled', true, 2, true)
        end
        run('charged', 'blocked damage', true, 1, true)
        run('conflict', 'no request', true, 1, true)
        if source then
            return
        end
    end
    if include('c4') then
        run('lost origin', 'no staging', true, 1)
        run('strip log', 'no staging', true, 1)
        run('damaged', nil, true, 2)
        run('P108i', nil, true, 2)
        run('extra step', 'blocked damage', true, 1)
        run('later drift', 'restore', true, 2)
        run('after return', nil, true, 1)
        run('attacker', 'no staging', true, 0)
        run('occupied', 'no staging', true, 0)
        run('loss', 'no staging', true, 1)
        run('rounded', 'no staging', true, 1)
        run('unhurt', 'no staging', true, 1)
        run('conflict', 'no request', true, 1)
        for _, fault in ipairs({ 'charged', 'broken', 'refused', 'nudged', 'turned' }) do
            run(fault, 'blocked damage', true, 1)
        end
        run('denied HP', 'restore', true, 2)
        run('lost reading', 'restore', true, 2)
        run('flag', 'restore', true, 2)
        run('late repair', 'settled', true, 2)
        run('late', 'restore', true, 1)
        run('early objective', 'pristine', true, 1)
        run('no timer', 'pristine', true, 1)
        run('left deployment', 'pristine', true, 1)
        run('invalid phase', 'pristine', true, 1)
        run('live', 'immediate', true, 2)
        if source then
            return
        end
    end
    run('ok')
    run('after return')
    for _, fault in ipairs({
        'loss',
        'attacker',
        'different',
        'injured',
        'manual',
        'lost start',
        'denied',
        'lost origin',
        'strip log',
    }) do
        run(fault, 'no staging')
    end
    for _, fault in ipairs({ 'no suppression', 'old', 'lost HQ', 'truncated', 'conflict', 'third', 'reload' }) do
        run(fault, 'no request')
    end
    for _, fault in ipairs({ 'charged', 'turned', 'nudged', 'late', 'broken', 'no ends', 'refused' }) do
        run(fault, 'mismatch')
    end
end

return { run = run_advance, field = field, deploy = deploy }
