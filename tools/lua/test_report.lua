-- Independent VMs and data copies. Only the temporary mailbox survives the battle in this replay.
local function mailbox(confirm, fault)
    local link, log, kv, returns = {}, {}, { ['c2.out'] = 'stale' }, false
    local function pop(key)
        local value = kv[key]
        kv[key] = nil
        return value ~= nil
    end
    function link.Log(level, msg)
        confirm(level == 'INFO' and #msg < 200 and not msg:find('stale'))
        if
            fault == 'log failure' and msg:match('^C2 work 2 ')
            or fault == 'strip log' and msg:match('^C3 strip ')
            or fault == 'joint log' and msg:match('^C2 joint 2 ')
            or fault == 'lost receipt' and msg:match('^C6 reload 2 ')
        then
            return false
        end
        log[#log + 1] = msg
        return true
    end
    function link.Get_Info()
        return { vm_id = fault == 'sentinel' and 0 or 61 }
    end
    function link.KV_Set(key, value)
        if fault == 'full' and key == 'c2.out' then
            return nil, 'ERR_FULL'
        end
        kv[key] = value
        return true
    end
    function link.KV_Get(key)
        return kv[key]
    end
    link.KV_Del = pop
    function link.KV_Clear()
        kv = {}
        return true
    end
    function link.Is_Tactical_Return()
        return returns
    end
    function link.Consume_Tactical_Return()
        confirm(returns)
        returns = false
        return fault ~= 'denied'
    end
    function link.On_Before_Cache_Tactical(fn)
        confirm(not link.cache)
        link.cache = fn
        return true
    end
    function link.Get_Object_Health(id)
        if fault == 'no health' and id == 14 then
            return nil, 'ERR_MISSING'
        end
        return id == 13 and 12.5 or 100, 100
    end
    function link.Get_Trench_Occupied(id)
        if fault == 'unknown' then
            return nil, 'ERR_INVALID'
        end
        return id == 14
    end
    return link, log, function()
        returns = true
    end
end

local function imports(confirm, env, root, path, load, damaged, source, factory)
    local function configure(module, key)
        if env.V2Engine.roster and key == 'V2.Mechanics.carryData' then
            if source then
                confirm(module.roster and module.limit == 192)
            else
                module.turning = env.V2Engine.turning
                module.ornes = env.V2Engine.ornes == true
                module.recovery = env.V2Engine.recovery == true
                module.roster, module.limit = true, 192
                if env.V2Engine.moving then
                    module.shift, module.nextY, module.northY =
                        module.advance, module.awayY - module.advance, 12420
                end
            end
        end
        if damaged and key == 'V2.Mechanics.carryData' then
            if source then
                confirm(
                    module.controlHP == 401.5
                        and module.restart == env.V2Engine.restart
                        and module.connected == env.V2Engine.connected
                        and module.held == (env.V2Engine.held == true)
                )
            else
                module.held = env.V2Engine.held == true
                module.controlHP, module.restart, module.connected =
                    401.5, env.V2Engine.restart, env.V2Engine.connected
            end
        end
    end
    env.require = function(key)
        if env.V2Engine.moving and key:match('^MapScripts%.V2_TEST%a+$') then
            return load(root .. key:sub(12) .. '.lua', env)
        end
        if key == 'MapScripts.V2_TESTBeach' then
            return load(root .. 'V2_TESTBeach.lua', env)
        elseif key == 'MapScripts.V2_TESTPaint' then
            confirm(env.V2Engine.roster)
            return load(root .. 'V2_TESTPaint.lua', env)
        elseif key == 'MapScripts.V2_TESTClaims' then
            confirm(env.V2Engine.roster)
            return load(root .. 'V2_TESTClaims.lua', env)
        elseif key == 'MapScripts.V2_TESTSettlement' then
            return load(root .. 'V2_TESTSettlement.lua', env)
        end
        confirm(factory.settlement_module(key))
        local module = load(path .. key:gsub('%.', '/') .. '.lua', env)
        configure(module, key)
        return module
    end
    if damaged then
        return load(root .. 'V2_TESTWound.lua', env)
    end
end

local function communication(trench, failure, roster, away, b)
    local pathName = failure == 'unknown comm' and 'UNKNOWN' or 'TEST_03'
    local comm = trench(19, 'COMMUNICATION_TRENCH_TRIANGLE_' .. pathName, 2000, 12000)
    if failure == 'split' then
        comm.y = 5279.9921875
    end
    if roster then
        away.owner, comm.owner = b, b
    end
    return comm
end

local function paint(api, failure)
    local flags = { [-9569] = 4, [9614] = 8, [2890] = 32, [-4780] = 64, [-7660] = 16, [8180] = 2, [-240] = 4 }
    function api.Get_Terrain_Region_Bits_At_Location(x, y)
        if not failure then
            return flags[x] or 32
        end
        if x == 3380 and y == 13219.9921875 then
            return failure == 'bad mask' and 2 ^ 32 or -2147483647
        elseif x == -4780 and y == -361 then
            return 2147483649
        elseif x == -7660 and y == 12420 then
            return 1
        end
        return 0
    end
    function api.Get_Terrain_Region_Name(bit)
        if not failure then
            local labels = { 'Allied_Home', 'Allied_01', 'Allied_02', 'German_Home', 'German_01', 'German_02' }
            return 'Capturable_Region_' .. labels[bit]
        end
        if bit == 31 then
            return failure == 'bad label' and 'invalid\nname' or 'Capturable_Region_German_01'
        elseif bit == 0 then
            return 'Road'
        end
    end
end

-- Rejected setup is spent even if the old identity later reappears.
local function rejected_setup(confirm, env, map, victory, sides)
    local objective = env.Phase01_ObjectiveObjects.MainObjective
    local points = map.SideBInfo.CPoints
    local handler = env.ServerTacticalStrategicScriptEvent_Handler
    local function reset()
        env.Phase01_ObjectiveObjects.MainObjective = objective
        env.ServerTacticalStrategicScriptEvent_Handler = handler
        objective.main_timer_count = 1800
        map.Override_Victory_Value, points.CPointsOwned, points.CPointsMax = 3, 3, 6
    end
    for _, change in ipairs({
        function()
            env.ServerTacticalStrategicScriptEvent_Handler = nil
        end,
        function()
            env.Phase01_ObjectiveObjects.MainObjective = {}
        end,
        function()
            points.CPointsOwned = 2
        end,
        function()
            points.CPointsMax = 5
        end,
        function()
            map.Override_Victory_Value = 7
        end,
    }) do
        local send, earned = victory(sides, function()
            return true
        end)
        change()
        confirm(not pcall(send) and not earned())
        reset()
        confirm(not pcall(send) and not earned())
    end
    objective.main_timer_count = 1200
    confirm(not pcall(victory, sides))
    reset()
end

local function setup_battle(confirm, env, map, link, wrap, work, sweep, wound, links)
    local sent, ticks = 0, 0
    local a, b = map.SideAInfo, map.SideBInfo
    a.CPoints, b.CPoints = { CPointsMax = 6, CPointsOwned = 3 }, { CPointsMax = 6, CPointsOwned = 3 }
    map.Override_Victory, map.Override_Victory_Value = true, 3
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    env.ServerTacticalStrategicScriptEvent_Handler = function(data)
        confirm(
            data.ScriptString == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue' and link.cache and ticks == 60
        )
        sent = sent + 1
    end
    env.CTrenchPauseTimer = function()
        ticks = ticks + 1
    end
    env.GamePhaseStarted_Handler = function(phase)
        confirm(type(phase.PhaseName) == 'string')
    end
    local victory = env.require('MapScripts.V2_TESTVictory')
    local function sides()
        return a, b
    end
    rejected_setup(confirm, env, map, victory, sides)
    local begin = wrap(victory, work, sweep, wound, links, 'setup')
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE_EVENTS' })
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    begin(a, b, sides)
    if link.repair then
        link.repair()
    end
    for _ = 1, 62 do
        env.CTrenchPauseTimer()
    end
    confirm(sent == ((link.repair or link.full) and 0 or 1), 'unexpected May decision')
end

local function battle(confirm, path, source, link, failure, host_fixture, factory, advance, damaged)
    local load, sandbox, restricted = host_fixture(source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local trench, api, map, a, b = factory.work_fixture(0, 0)
    map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = a, b
    local first = trench(13, 'FIRING_TRENCH_ADVANCED_01', 3380, 13219.9921875)
    first.owner, first.Damaged, first.facing = b, true, -90
    local other = trench(14, 'FIRING_TRENCH_BASIC', -240, 8120)
    local home = trench(15, 'COMMAND', 8180, -12380)
    local away = trench(16, 'COMMAND', -7660, 12420)
    if failure == 'moved' then
        away.y = 10000
    end
    local function wing(id, x)
        local item = trench(id, 'FIRING_TRENCH_BASIC', x, first.y)
        item.owner, item.facing = b, 269.97802734375
        return item
    end
    local west, east = wing(17, 1460.0234375), wing(18, 5300.03125)
    local comm = communication(trench, failure, link.roster, away, b)
    if link.roster then
        paint(api, failure)
    end
    function api.Get_Object_By_Name(name)
        return name == 'PLAYER_COMMAND_TRENCH' and home or away
    end
    function api.Collect_Objects_By_Classification(set, class)
        confirm(class == 'Building')
        set.objects = { home, first, other, away }
        if link.roster then
            set.objects[5] = comm
            local gun = failure == 'unknown spur' and 'UNKNOWN' or 'MG_GERMAN_03'
            set.objects[6] = trench(20, 'TRENCH_SPUR_' .. gun, 1000, 10000)
            set.objects[7] = trench(21, 'TRENCH_SPUR_MORTAR_GERMAN', 1610, 10000)
            set.objects[8] = trench(22, 'TRENCH_SPUR_OBS_BALLOON_CP', 1100, 9000)
            if link.moving then
                for i = 9, 11 do
                    set.objects[i] = trench(14 + i, 'FIRING_TRENCH_BASIC', i * 440, 9800)
                    set.objects[i].owner = b
                end
            end
            for i = 6, 8 do
                set.objects[i].owner = b
            end
            if link.full then
                set.objects[12], set.objects[13] = west, east
            end
        elseif link.connected then
            set.objects[5], set.objects[6] = west, east
        end
        if failure == 'missing' then
            set.objects[4] = nil
        end
        if failure == 'duplicate' then
            set.objects[5] = other
        end
    end
    local root = source and path .. 'MapScripts/' or 'tools/lua/'
    env.MapData, env.PGGame, env.V2Engine = map, api, link
    env.Get_Instance_Name = function()
        return failure == 'metz' and 'OTHER' or 'FAR_20x25_MAP_02_000_ALLIED_1916'
    end
    local wound = imports(confirm, env, root, path, load, damaged, source, factory)
    if wound then
        link.attach(first)
    end
    local offered = 0
    local function offer()
        offered = offered + 1
    end
    local sweep
    if advance then
        first.name, first.facing, first.Damaged = 'FIRING_TRENCH_BASIC', 269.97802734375, false
        if failure == 'attacker' then
            first.owner = a
        end
        sweep = load(root .. 'V2_TESTSweep.lua', env)
    end
    local wrap = load(root .. 'V2_TESTCarry.lua', env)
    local links = (link.connected or link.roster) and load(root .. 'V2_TESTLinks.lua', env) or nil
    local work = load(root .. 'V2_TESTWork.lua', env)
    if link.ornes then
        setup_battle(confirm, env, map, link, wrap, work, sweep, wound, links)
        return map, first, other, away
    end
    wrap(offer, work, sweep, wound, links)(a, b, function()
        return a, b
    end)
    confirm(offered == 1)
    return map, first, other, away
end

-- Re-enter the original stock field with fresh objects. The player's dig
-- appears only after the first deployment snapshot; never use a cached ID.
local function perturb(dug, b, fault)
    if fault == 'native' then
        dug.hp, dug.Damaged = 401.5, true
    elseif fault == 'wrong facing' then
        dug.facing = 90.1
    elseif fault == 'drift' then
        dug.x = dug.x + 1 / 128
    elseif fault == 'captured' then
        dug.owner = b
    elseif fault == 'other damage' then
        dug.hp, dug.Damaged = 401, true
    end
end

local function health(link, dug, row, confirm, cohort)
    local writes = 0
    function link.Get_Object_Health(id)
        if id == dug.id then
            return dug.hp or 800, 800
        end
        return 800, 800
    end
    function link.Get_Trench_Occupied(id)
        if id == row.id then
            return cohort(true)
        end
        return id == dug.id and cohort(false)
    end
    function link.Set_Object_Health(id, hp)
        writes = writes + 1
        confirm(id == dug.id and hp == 401.5 and not dug.Damaged and writes == 1)
        dug.hp, dug.Damaged = hp, true
        return true
    end
    return function()
        return writes
    end
end

local function hold_ticks(env, link, dug, fault, confirm)
    if fault == 'repaired' then
        dug.hp, dug.Damaged = 800, false
    end
    for _ = 1, 12 do
        env.CTrenchPauseTimer()
    end
    confirm(not link.KV_Get('held.dig'))
end

local function hold_field(context, link, later, fault)
    local confirm, root = context.confirm, context.root
    local load, sandbox, restricted = context.host(context.source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local make, game, map, a, b = context.factory.work_fixture(0, 0)
    map.CurrentModeStringCheck = 'CAMPAIGN'
    map.SideAInfo = { PlayerRef = a, FactionRef = a.side, TeamRef = 0 }
    map.SideBInfo = { PlayerRef = b, FactionRef = b.side, TeamRef = 1 }
    local home = make(26, 'COMMAND', 8180, -12380)
    local away = make(27, 'COMMAND', -7660, 12420)
    local row = make(20, 'FIRING_TRENCH_BASIC_03', 2220, -7180)
    local dug = make(later and 81 or 21, row.name, 8660, -8380)
    local built = later
    function game.Get_Object_By_Name(name)
        return name == 'PLAYER_COMMAND_TRENCH' and home or away
    end
    function game.Collect_Objects_By_Classification(set)
        set.objects = { home, away, row }
        if built then
            set.objects[4] = dug
            if not later and fault == 'two' then
                set.objects[5] = make(22, row.name, 8660, -9980)
            end
        end
    end
    if later then
        perturb(dug, b, fault)
    end
    local writes = health(link, dug, row, confirm, function(prior)
        if prior then
            return built and not later and fault ~= 'no infantry'
        end
        return fault == (later and 'occupied' or 'manned')
    end)
    local previous = later and 1 or 0
    local function yes()
        return true
    end
    local function stock(...)
        return ...
    end
    env.MapData, env.PGGame, env.V2Engine, env.PG = map, game, link, {}
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return 32
        end,
        Get_Current_Front_Age = function()
            return 17 + previous
        end,
        Get_Current_Front_Battle_Count = function()
            return previous
        end,
    }
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    env.Get_Is_Campaign, env.Get_Is_Human_Attacker = yes, yes
    env.Is_Player_Human = function(player)
        return player == a
    end
    env.Get_Instance_Name = function()
        return 'FAR_20X25_MAP_02_000_ALLIED_1916'
    end
    env.SetObjectiveText, env.GamePhaseStarted_Handler, env.CTrenchPauseTimer = stock, stock, stock
    local wound = imports(confirm, env, root, context.path, load, true, context.source, context.factory)
    local function script(name)
        return load(root .. 'V2_TEST' .. name .. '.lua', env)
    end
    local control = { state = script('State'), deploy = script('Deploy') }
    script('Finish')('hold', 11, script('Carry')(nil, script('Work'), nil, wound, nil, control))
    local function enter(name)
        local phase = { PhaseName = 'GAME_PHASE_TACTICAL_' .. name }
        local first, second = env.GamePhaseStarted_Handler(phase, 17)
        confirm(first == phase and second == 17)
    end
    enter('PRE_BATTLE_INIT')
    enter('PRE_BATTLE')
    confirm(env.Phase01_ObjectiveObjects.MainObjective.main_timer_count == (later and 1800 or 45))
    env.SetObjectiveText()
    for _ = 1, 9 do
        env.CTrenchPauseTimer()
    end
    confirm(writes() == 0)
    env.CTrenchPauseTimer()
    if later then
        hold_ticks(env, link, dug, fault, confirm)
    else
        built = true
        env.SetObjectiveText()
        confirm(writes() == 0)
        if fault ~= 'no infantry' then
            enter('PRE_BATTLE_EVENTS')
        end
        enter('BATTLE')
        if fault == 'second wound' then
            row.Damaged = true
        end
    end
    return writes()
end

local function check_hold(context, fresh, saved, fault)
    local confirm = context.confirm
    local nextLink, receipts, _, reload = fresh()
    reload(saved)
    confirm(nextLink.KV_Get('held.dig') and not nextLink.KV_Get('c3.ticket'), receipts[#receipts])
    local count = hold_field(context, nextLink, true, fault)
    local final = receipts[#receipts]
    if not fault or fault == 'native' or fault == 'no infantry' then
        confirm(count == (fault == 'native' and 0 or 1) and final == 'C6 held exact', final)
    elseif fault == 'repaired' then
        confirm(count == 1 and final == 'C6 settled failed', final)
    else
        confirm(count == 0 and final == 'C6 restore failed', final)
    end
end

-- Reload the save with the dig, then switch to the earlier save without it
-- in the same process. Even an accidental Begin may not arm a settlement.
local function other_save(context, fresh, start, saved, fault)
    local confirm = context.confirm
    local link, log, _, reload = fresh()
    reload(saved)
    confirm(link.KV_Get('held.dig') and not link.KV_Get('held.empty'))
    confirm(not reload(start) and log[#log] == 'C2 load empty')
    confirm(not link.KV_Get('held.dig') and not link.KV_Get('c2.in') and link.KV_Get('held.empty') == 'scan')
    if fault == 'read' then
        link.KV_Get = function(_)
            return nil, 'ERR_KV_REJECTED'
        end
    elseif fault then
        link.KV_Set(fault, 'stale')
    end
    local prior = #log
    confirm(hold_field(context, link, false) == 0 and not link.cache)
    if fault then
        confirm(log[#log] == 'C6 restore failed' and #log == prior + 1, log[#log])
    else
        confirm(not link.KV_Get('held.empty') and log[prior + 1]:match('^C6 other 1 20|B03|F1|'))
        confirm(log[#log] == 'C6 read only 1' and #log == prior + 2, log[#log])
    end
end

local function hold(context, trial, fault)
    local confirm = context.confirm
    local function fresh()
        local link, log, settle = mailbox(confirm)
        link.held, link.restart, link.connected = true, true, false
        local function boot(saved)
            local e = trial({
                probe = context.root .. 'V2_TESTReturn.lua',
                saved = saved,
                reload = saved ~= nil,
                link = link,
                wound = true,
                restart = true,
            })
            return e.V2_TESTSave
        end
        return link, log, settle, boot
    end
    local link, log, settle, boot = fresh()
    local start = boot()
    local writes = hold_field(context, link, false, fault)
    if fault == 'two' or fault == 'manned' then
        confirm(writes == 0 and log[#log] == 'C6 dig failed', log[#log])
        return
    end
    confirm(writes == 1 and link.cache, log[#log])
    link.cache()
    if fault == 'second wound' then
        confirm(log[#log] == 'C2 field failed' and not link.KV_Get('c2.out'))
        return
    end
    settle()
    local saved = boot(start)
    confirm(saved and saved.before and saved.after and not link.KV_Get('held.dig'), log[#log])
    check_hold(context, fresh, saved, fault)
    if not fault then
        other_save(context, fresh, start, saved)
        for _, conflict in ipairs({ 'held.dig', 'c2.in', 'held.empty', 'read' }) do
            other_save(context, fresh, start, saved, conflict)
        end
    end
end

local function same_network(result, boot, confirm)
    local data = result.root.slots.carry.data
    local rows = data.report.rows
    confirm(rows[6]:match('^20|M03|F2|') and rows[6]:match('#0:19:0$'))
    confirm(rows[7]:match('^21|T|F2|') and rows[7]:match('#$'))
    confirm(rows[8]:match('^22|O|F2|') and rows[8]:match('#$'))
    confirm(#rows == 8 and rows[1]:find('15|H|F1|', 1, true) == 1)
    confirm(rows[2]:match('#0:19:1$') and rows[4]:match('^16|H|F2|'))
    confirm(rows[5]:match('^19|C03|F2|') and rows[5]:match('#0:20:0,1:13:0$'))
    local again = boot(result).root.slots.carry.data
    for i, row in ipairs(rows) do
        confirm(row == data.opening.rows[i] and row == again.report.rows[i] and row == again.opening.rows[i])
    end
end

local function branches(link, fault)
    local reverse = { id = 13, point = 0 }
    local branch = { id = 19, point = 1 }
    local function edges(id)
        return {
            { point = 0, links = id == 13 and { branch } or (id == 19 and { { id = 20, point = 0 } } or {}) },
            { point = 1, links = id == 19 and fault ~= 'one way' and { reverse } or {} },
        }
    end
    local function trench(id)
        local result = edges(id)
        if link.moving and id == 19 then
            table.insert(result[1].links, { id = 23, point = 0 })
        elseif id == 23 then
            result[1].links, result[2].links = { { id = 19, point = 0 } }, { { id = 24, point = 0 } }
        elseif id == 24 then
            result[1].links = { { id = 23, point = 1 } }
        end
        return result
    end
    function link.Get_Trench_Links(id)
        if fault == 'unknown link' and id == 16 then
            return nil, 'ERR_INCOMPLETE: trench neighbour missing reciprocal point'
        elseif fault == 'partial code' and id == 16 then
            return nil, 'ERR_INCOMPLETE9: not a valid code'
        end
        assert(id ~= 22, 'balloon queried')
        if id == 20 and fault ~= 'extra end' then
            return { { point = 0, links = { { id = 19, point = 0 } } } }
        elseif id == 21 then
            return { { point = 0, links = link.moving and { { id = 13, point = 1 } } or {} } }
        end
        if link.moving and id == 13 then
            return { { point = 0, links = { branch } }, { point = 1, links = { { id = 21, point = 0 } } } }
        end
        return trench(id)
    end
    return reverse
end

local function check_rejection(fault, log, confirm)
    local codes = {
        ['unknown link'] = '16 ERR_INCOMPLETE',
        ['partial code'] = '16 UNKNOWN',
        ['extra end'] = '20 INVALID_POINTS',
    }
    if codes[fault] then
        confirm(log[#log - 2] == 'Line roster unreadable ' .. codes[fault], fault)
        local row = fault == 'extra end' and '20|M03|F2|' or '16|H|F2|'
        confirm(log[#log - 1]:find('Line roster rejected ' .. row, 1, true) == 1, fault)
    end
end

local function shared_receipts(result, boot, log, fault, confirm)
    if fault == 'split' then
        confirm(result and log[#log - 16] == 'C2 shared 16 5 0 2')
        confirm(log[#log - 10] == 'C2 boundary 1 13:0>19:1' and log[#log - 9] == 'C2 boundary 2 20:0>19:0')
        same_network(result, boot, confirm)
        return
    elseif fault == 'joint log' then
        confirm(result and log[#log] == 'C2 campaign failed' and log[#log - 1] == 'C2 joint 1 13:0>19:1')
        return
    elseif fault then
        confirm(not result and log[#log] == 'C2 campaign failed', fault)
        return
    end
    confirm(result, log[#log])
    confirm(log[#log - 17] == 'C2 shared 16 6 2 0')
    confirm(log[#log - 15] == 'C2 site 2 16 work -8380' and log[#log - 11] == 'C2 site 6 22 work -11800')
    confirm(log[#log - 10] == 'C2 joint 1 13:0>19:1' and log[#log - 9] == 'C2 joint 2 19:0>20:0')
    same_network(result, boot, confirm)
end

local function territory(log, fault, confirm)
    local n = #log
    if not fault then
        confirm(log[n - 18] == 'C2 mask AL1 4' and log[n] == 'C2 centres 8')
        return nil
    end
    if fault == 'bad mask' or fault == 'bad label' then
        confirm(log[n] == 'C2 claims failed')
        return nil
    end
    confirm(log[n - 14] == 'C2 mask AL1 0' and log[n - 11] == 'C2 mask DE2 2147483649')
    confirm(log[n - 9] == 'C2 mask 13 2147483649' and log[n - 7] == 'C2 mask 16 1')
    confirm(log[n - 2] == 'C2 region 0 Road' and log[n - 1] == 'C2 region 31 Capturable_Region_German_01')
    confirm(log[n] == 'C2 centres 8')
    return fault
end

local function network(context, trial, fault)
    local confirm = context.confirm
    local link, log, settle = mailbox(confirm, fault)
    link.roster = true
    local function boot(saved)
        return trial({
            probe = context.root .. 'V2_TESTReturn.lua',
            saved = saved,
            reload = saved ~= nil,
            link = link,
            roster = true,
        }).V2_TESTSave
    end
    local saved = boot(nil)
    local reverse = branches(link, fault)
    battle(confirm, context.path, context.source, link, fault, context.host, context.factory)
    local late = {
        ['bad mask'] = true,
        ['bad label'] = true,
        ['joint log'] = true,
        ['no opening'] = true,
        broken = true,
        split = true,
    }
    if fault and not late[fault] then
        confirm(not link.cache and log[#log] == 'C2 arm failed', fault)
        check_rejection(fault, log, confirm)
        return
    end
    confirm(link.cache, log[#log])
    local scan = fault
    fault = territory(log, fault, confirm)
    if fault == 'broken' then
        reverse.id = 14
    end
    local start = #log
    link.cache()
    if scan ~= 'broken' then
        local receipt
        for i = start + 1, #log do
            if log[i]:match('^C2 rear ') then
                confirm(not receipt)
                receipt = log[i]
            end
        end
        if not scan then
            confirm(receipt == 'C2 rear 6 2', receipt)
        elseif not fault then
            confirm(not receipt)
        else
            confirm(receipt == 'C2 rear blocked', receipt)
        end
    end
    if fault == 'broken' then
        confirm(not link.KV_Get('c2.out') and log[#log] == 'C2 field failed')
        return
    end
    if fault == 'no opening' then
        link.KV_Del('c3.start')
    end
    settle()
    local result = boot(saved)
    shared_receipts(result, boot, log, fault, confirm)
end

local invalid = {
    ['broken API'] = {},
    ['false success'] = { false, 'Success', 0 },
    ['wrong code'] = { true, 'Success', 2 },
    ['wrong reason'] = { true, 'Not Snapped', 0 },
    ['partial code'] = { false, 'Not Snapped', 2.5 },
    ['empty reason'] = { false, '', 2 },
}

local function query(context, link, log, fault)
    local root, confirm = context.root, context.confirm
    local load, sandbox, restricted = context.host(context.source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local _, _, _, _, _, objects = context.field(env, context.factory, link, fault)
    local seen, queries = {}, 0
    function link.Check_Structure_Placement(name, id, x, y, angle)
        queries = queries + 1
        link.created = queries
        confirm(id == 11 and not seen[name])
        seen[name] = { x, y, angle }
        if fault == 'moved' then
            objects[3].x = 0
        end
        local bad = invalid[fault]
        if bad then
            return bad[1], bad[2] or 'ERR_READ', bad[3]
        end
        if name == 'TRENCH_SPUR_MG_GERMAN_03' then
            return false, 'Not Snapped', 2
        end
        return true, 'Success', 0
    end
    imports(confirm, env, root, context.path, load, false, context.source, context.factory)
    env.FillTrenchDataByInstance = function()
        error('stock fort')
    end
    load(root .. 'V2_TESTGround.lua', env)('ADVANCE')
    load(root .. 'V2_TESTLanding.lua', env)(load(root .. 'V2_TESTWork.lua', env))
    env.FillTrenchDataByInstance()
    env.FillTrenchDataByInstance()
    if fault then
        confirm(log[#log] == 'C3 grid failed', fault)
        local expected = invalid[fault] and 1 or ({ charged = 5, moved = 5 })[fault] or 0
        confirm(queries == expected, fault)
        return
    end
    local trace = table.concat(log, ';')
    confirm(log[#log] == 'C3 grid unchanged pass=4 blocked=1', trace)
    confirm(trace:match('C3 grid before hq=2 sockets=4 .-C3 grid result .-C3 grid after hq=2 sockets=4 '))
    confirm(not trace:find('C3 grid early', 1, true))
    confirm(
        queries == 5
            and seen.COMMUNICATION_TRENCH_TRIANGLE_TEST_03
            and seen.TRENCH_SPUR_OBS_BALLOON_CP
            and seen.TRENCH_SPUR_MORTAR_GERMAN
    )
    local site = seen.FIRING_TRENCH_BASIC
    confirm(site[1] == 3380 and site[2] == -7580.0078125 and site[3] == 269.97802734375)
end

local function capture_grid(context, link, fault)
    local confirm = context.confirm
    branches(link)
    local problem = fault == 'bad mask' and fault or nil
    local map, _, other, away = battle(
        confirm,
        context.path,
        context.source,
        link,
        problem,
        context.host,
        context.factory,
        true,
        link.moving
    )
    if link.moving then
        away.owner = other.owner
    end
    map.Override_Victory, map.Override_Victory_Value = true, fault == 'loss' and 3 or 7
    map.SideAInfo.CPoints = { CPointsMax = 6, CPointsOwned = 6 }
    map.SideBInfo.CPoints = { CPointsMax = 6, CPointsOwned = 0 }
    link.cache()
    local sample = link.KV_Get('c3.paint')
    if fault == 'lost' then
        confirm(link.KV_Del('c3.paint'))
    elseif fault == 'crossed' then
        link.KV_Set('c3.paint', sample .. '\n')
    end
    return sample
end

-- Six sites after losing two spurs and a balloon. June's native IDs could
-- numerically coincide with May's; the receiving objects are not the old ones.
local function contacts(link, fault)
    local edges = { { 31, 0, 32, 1 }, { 32, 0, 33, 0 }, { 33, 1, 34, 0 } }
    function link.Get_Trench_Links(id)
        assert(
            id == 22
                or id >= 31 and id <= (link.again and 42 or 35)
                or link.recovery and (id == 23 or id >= 100 and id <= 104),
            'unexpected endpoint'
        )
        local points = { { point = 0, links = {} } }
        points[2] = { point = 1, links = {} }
        if link.junction and id == 23 then
            points[1].links = { { id = 111, point = 1 } }
        end
        local function include(a, p, b, q)
            if id == a and b <= 30 + link.created and (fault ~= 'bad link' or b ~= 33) then
                table.insert(points[1 + p].links, { id = b, point = q })
            end
        end
        for _, edge in ipairs(edges) do
            local a, p, b, q = unpack(edge)
            include(a, p, b, q)
            include(b, q, a, p)
        end
        return points
    end
end

local function works(context, env, link, fault)
    local confirm = context.confirm
    local _, a, b, add, _, objects = context.field(env, context.factory, link, fault)
    local returning = link.again == true
    local july = link.july == true
    link.cache, link.playerFunds, link.deployed = nil, nil, nil
    local time, points = 1800, { CPointsMax = 6, CPointsOwned = 3 }
    local map = env.MapData
    map.CurrentModeStringCheck = 'CAMPAIGN'
    map.SideAInfo.FactionRef, map.SideBInfo.FactionRef = 'Faction1', 'Faction2'
    map.SideAInfo.CPoints, map.SideBInfo.CPoints = points, { CPointsMax = 6, CPointsOwned = 3 }
    if returning or july then
        function link.Get_Trench_Occupied()
            return false
        end
        env.PGServer.Get_Current_Front_Battle_Count = function()
            return returning and link.ornes and 3 or 2
        end
        env.PGServer.Get_Current_Front_Age = function()
            return july and 19 or (link.ornes or fault == 'September') and 21 or fault == 'July' and 19 or 20
        end
    end
    env.Phase01_ObjectiveObjects = { MainObjective = { main_timer_count = 1800 } }
    map.Override_Victory, map.Override_Victory_Value = true, 3
    local offers, accepted = 0, 0
    env.ServerTacticalStrategicScriptEvent_Handler = function(data)
        confirm(data.ScriptString == 'HARDCHOICE_AI_SURRENDER_00_Choice_02_Continue')
        confirm(link.ornes and not returning and not july and link.cache and time == 1740)
        accepted = accepted + 1
    end
    env.AIEventTest = function(request)
        confirm(
            not returning
                and (time <= 1732 or fault == 'halt' and time == 1741 or fault == 'flag' and time == 1736)
                and request.faction == 'GERMANS'
                and request.event == 'SURRENDER'
        )
        offers = offers + 1
    end
    for _, obj in ipairs(objects) do
        obj.y = obj.y + (obj.y < 0 and -1600 or 1600)
    end
    if july then
        objects[1].x, objects[2].x = 4820, 6740
        function env.Get_Instance_Name()
            return 'V2_THIONVILLE_EXT_SLICE3_ALLIED_1916'
        end
    end
    objects[2].owner = b
    add(84, 'CAPTURE_POINT_ALLIED_01', -4820, -5800)
    add(85, 'INVISIBLE_FACTORY_OBJECT_PREBATTLE_BOMBARDMENT', 0, 0)
    add(86, 'INVISIBLE_TACTICAL_MODIFIER_OBJECT_CP', 0, 0)
    add(87, 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT', 8000, 14800)
    link.created = 0
    contacts(link, fault)
    env.MapData.MainTimer = {}
    function env.Get_Timer_Remaining_Time(timer)
        confirm(timer == env.MapData.MainTimer)
        return link.recovery and time or fault == 'wrong clock' and 1746 or 1740
    end
    local offered, writes, target
    function link.Check_Structure_Placement(name, id, x, y, angle)
        confirm(not offered and id == (returning and y > 0 and 12 or 11))
        offered = { name, x, y, angle }
        if fault == 'not snapped' and link.created == 1 then
            return false, 'Not Snapped', 2
        end
        return true, 'Success', 0
    end
    local function witness(item, name, x, y)
        confirm(x == 3380 and name == 'FIRING_TRENCH_BASIC' and (returning and y < -9179 or y == -9180.0078125))
        target = item
        item.y = returning and y or y - 1 / 128
        if fault == 'wrong turn' then
            item.facing = 90
        end
        writes = health(link, item, { id = 0 }, confirm, function()
            return false
        end)
    end
    function env.PGServer.Request_Create_Structure(player, name, x, y, angle, pop, persist)
        confirm(
            player == (returning and y > 0 and b or a) and not pop and persist and not link.KV_Get('c3.ticket')
        )
        confirm(offered[1] == name and offered[2] == x and offered[3] == y and offered[4] == angle)
        offered = nil
        if fault == 'refused' then
            return nil, 'refused'
        end
        link.created = link.created + 1
        local item = add(30 + link.created, name, x, y)
        item.facing, item.owner = angle, player
        if link.created == 3 then
            add(115, 'TRENCH_CONNECTOR_02C_02', x, y)
        end
        if link.created == 1 then
            if link.ornes and returning then
                confirm(x == 3380)
            else
                witness(item, name, x, y)
            end
        end
        return item, ''
    end
    if july or link.ornes and returning then
        local hits = 0
        local function current(id)
            for _, item in ipairs(objects) do
                if item.id == id then
                    return item
                end
            end
            error('not in current field')
        end
        function link.Get_Object_Health(id)
            return current(id).hp or 800, 800
        end
        function link.Set_Object_Health(id, hp)
            local item = current(id)
            confirm(hp == (item.x == 20 and 317.5 or 401.5) and not item.Damaged)
            item.hp, item.Damaged = hp, true
            hits = hits + 1
            return true
        end
        writes = function()
            return hits
        end
    end
    local function defenders(n)
        if n == 1 and returning then
            add(110, 'GRID_PLACE_BARBWIRE_00', -8000, 9800).owner = b
            add(111, 'FIRING_TRENCH_BASIC', -4600, 8800).owner = b
            link.junction = true
            function link.Get_Trench_Occupied(id)
                return id == 23
            end
        end
        if july then
            if n == 1 then
                add(120, 'GRID_PLACE_BARBWIRE_00', -8000, 9400).owner = b
            elseif n == 70 then
                objects[1].Damaged, objects[1].hp = true, 371.5
            end
            return
        end
        if n == 1 and not returning then
            add(101, 'FIRING_TRENCH_ADVANCED', 2900, 4420).owner = b
            add(102, 'FIRING_TRENCH_BASIC', -2860, 4420).owner = b
            add(103, 'FIRING_TRENCH_BASIC_01', 4340, 5220).owner = b
            add(104, 'FIRING_TRENCH_BASIC_01', -1420, 5220).owner = b
        end
        if n == 2 and returning and fault == 'September' then
            for _, item in ipairs(objects) do
                if item.owner == b and item.y == 5220 then
                    item.name = 'FIRING_TRENCH_ADVANCED_02'
                end
            end
        end
    end
    local function deploy_companies()
        link.playerFunds = fault == 'free' and 1125 or returning and 1122 or 1120
        if link.ornes then
            link.playerFunds = july and 1115 or returning and 1095 or 1099
        end
        if july then
            add(100, 'FIRING_TRENCH_BASIC_03', -4300, -9180)
            add(101, 'FIRING_TRENCH_BASIC_03', 20, -8380)
        elseif not returning then
            add(100, 'FIRING_TRENCH_BASIC_03', 5140, -8120)
        end
        function link.Get_Trench_Occupied(id)
            return id == 22 and fault ~= 'vacant' or returning and id == 23
        end
    end
    local function reserve()
        link.playerFunds = link.ornes and link.playerFunds + 375
            or link.recovery and (returning and 1497 or 1495)
            or 1500
    end
    local function campaign(n)
        time = math.max(fault == 'halt' and 1741 or 0, 1800 - math.max(0, n - 12))
        if link.ornes and n >= 72 and n < 102 then
            time = 1740
        end
        if n == 76 and fault == 'clock read' then
            time = -1
        end
        defenders(n)
        if n == 12 then
            deploy_companies()
        end
    end
    local function combat(n)
        if n == 13 and fault ~= 'no reserve' then
            reserve()
        end
        if n == 76 and fault == 'flag' then
            points.CPointsOwned = 2
        end
        if n ~= 70 then
            return
        end
        if fault == 'south' then
            add(110, 'FIRING_TRENCH_BASIC', -8000, -9800).owner = b
            add(111, 'GRID_PLACE_BARBWIRE_00', -8000, -9000).owner = b
        elseif fault == 'south gun' then
            add(110, 'TRENCH_SPUR_MG_GERMAN_03', -8000, -9800).owner = b
        elseif fault == 'lost in battle' then
            target.hp = 800
        elseif fault == 'charge in battle' then
            link.playerFunds = 1499
        end
    end
    return function()
        if fault == 'missing' then
            objects[#objects] = nil
        end
        if fault == 'extra' then
            add(92, 'FIRING_TRENCH_BASIC', 1250, 9000)
        end
        return function()
            return writes and writes() or 0
        end
    end, function(n)
        if n == 10 and fault == 'late repair' then
            target.hp = 800
        end
        combat(n)
        if link.recovery then
            campaign(n)
        end
        if n ~= 1 then
            return
        end
        if fault == 'cost' then
            link.playerFunds = 1200
        end
        if fault and fault:find('wire') then
            local item = add(110, 'GRID_PLACE_BARBWIRE_00', -8000, fault == 'wire south' and -9800 or 9800)
            item.owner = fault == 'wire French' and a or b
        end
        if fault == 'six' then
            for i = 1, 6 do
                add(92 + i, 'FIRING_TRENCH_BASIC', -7000 + i * 1920, 9800).owner = b
            end
            link.funds = 818
        end
    end, function(refused)
        if refused then
            confirm(offers == 0, 'unexpected offer')
            return
        end
        local function forced()
            return link.ornes and not july and not returning and 1 or 0
        end
        confirm(accepted == forced(), 'wrong accept')
        if july then
            confirm(offers == 0 and link.cache and points.CPointsOwned == 3)
            return link.cache()
        end
        confirm(offers == ((link.ornes or returning) and 0 or 1), 'wrong offers')
        if returning then
            confirm(not link.cache)
            return
        end
        map.Override_Victory, map.Override_Victory_Value = true, 7
        points.CPointsOwned, map.SideBInfo.CPoints.CPointsOwned = 6, 0
        objects[2].owner = a
        for _, item in ipairs(objects) do
            if item.id == 104 then
                item.name = 'FIRING_TRENCH_ADVANCED_05'
            end
        end
        if fault == 'shell' then
            local read = link.Get_Object_Health
            function link.Get_Object_Health(id)
                if id == 104 then
                    return 666, 800
                end
                return read(id)
            end
        end
        link.cache()
        link.cache()
    end
end

local function deployed(confirm, writes, log, fault)
    local complete = not fault or fault == 'six' or fault == 'south' or fault == 'wire'
    local settled = complete
        or fault == 'south gun'
        or fault == 'wrong clock'
        or fault == 'lost in battle'
        or fault == 'charge in battle'
        or fault == 'no reserve'
    confirm(writes() == ((settled or fault == 'late repair' or fault == 'live') and 1 or 0), fault)
    if settled then
        confirm(
            log[#log] == 'M1 settled exact' and log[#log - 1] == 'M1 line 6 joints=3 changed=1 max=0.0078125'
        )
    else
        confirm(not table.concat(log, ';'):find('M1 settled exact', 1, true), fault)
    end
    return complete
end

local function verify_funds(confirm, log, fault)
    if fault == 'six' then
        confirm(table.concat(log, ';'):find('M1 battle supply=1500/818', 1, true))
    elseif fault == 'wire' then
        confirm(table.concat(log, ';'):find('M1 battle north 110 GRID_PLACE_BARBWIRE_00', 1, true))
    elseif fault == 'wire French' or fault == 'wire south' then
        local text = table.concat(log, ';')
        confirm(text:find('census ?api', 1, true) and text:find('additional work', 1, true), fault)
    elseif fault == 'south gun' then
        confirm(table.concat(log, ';'):find('emplacement on captured ground', 1, true))
    elseif fault == 'south' then
        confirm(table.concat(log, ';'):find('M1 battle south 110', 1, true))
        confirm(table.concat(log, ';'):find('M1 battle south 111 GRID_PLACE_BARBWIRE_00', 1, true))
    elseif fault == 'no reserve' or fault == 'charge in battle' then
        local text = table.concat(log, ';')
        local actual = fault == 'no reserve' and '1125' or '1499'
        confirm(
            text:find('M1 battle supply=' .. actual .. '/', 1, true)
                and text:find('wrong attacker balance', 1, true)
        )
    end
end

local function observe_battle(confirm, env, log, fault, complete)
    for _, phase in ipairs({ 'PRE_BATTLE_EVENTS', 'BATTLE' }) do
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_' .. phase })
    end
    for i = 1, 63 do
        local j, k = env.CTrenchPauseTimer(12 + i, 2)
        confirm(j == 12 + i and k == 2)
        if i == 59 then
            confirm(not table.concat(log, ';'):find('M1 battle', 1, true))
        end
    end
    local _, receipts = table.concat(log, ';'):gsub('M1 battle exact', '')
    confirm(receipts == (complete and 1 or 0), fault)
    local _, reads = table.concat(log, ';'):gsub('M1 diagnostic done ', '')
    -- An out-of-order phase ends observation without invoking a census in the wrong phase.
    local failed = not complete and fault ~= 'early objective' and fault ~= 'live'
    confirm(reads == (failed and 1 or 0), tostring(fault) .. ' diagnostics=' .. reads)
    verify_funds(confirm, log, fault)
end

local function observe_clock(confirm, env, fault, link, log)
    for i = 13, 195 do
        env.CTrenchPauseTimer(i)
        if fault == 'halt' and i == 191 or fault == 'flag' and i == 75 then
            confirm(not link.cache, 'too early')
        end
    end
    if fault == 'halt' or fault == 'flag' then
        local marker = fault == 'halt' and 'M3 held 1741 points=3/3 ticks=120'
            or 'M3 flag 1736 points=2/3 ticks=4'
        local text = table.concat(log, ';')
        confirm(text:find(marker, 1, true) and not text:find('M3 later'), fault)
        return true
    end
end

local function expected_orders(confirm, link, fault, log)
    local attempts = {
        July = 0,
        old = 0,
        conflict = 0,
        third = 0,
        reload = 0,
        refused = 0,
        charged = 1,
        ['not snapped'] = 1,
        ['wrong turn'] = 1,
        ['bad link'] = 3,
    }
    confirm(
        link.created == (attempts[fault] or (link.july and 0 or link.again and (link.ornes and 12 or 10) or 5)),
        tostring(fault) .. ' ' .. link.created .. ' ' .. table.concat(log, ';', math.max(1, #log - 10))
    )
end

local function contested(confirm, link, env, log, writes, close)
    local first = #log
    confirm(writes() == (link.july and 0 or link.again and 2 or 1), table.concat(log, ';', #log - 9))
    if link.again then
        confirm(table.concat(log, ';'):find('command damage not replayed 22|H|F1|011|1|', 1, true))
    end
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    local function last()
        return link.again and 193 or 72
    end
    for n = 13, last() do
        env.CTrenchPauseTimer(n)
        if n == 192 then
            confirm(not link.cache)
        end
    end
    local text = table.concat(log, ';', first)
    if link.july then
        confirm(text:find('M3 northern F2 120 GRID_PLACE_BARBWIRE_00', 1, true))
    end
    confirm(
        text:find(
            link.july and 'M3 live 2' or link.again and 'M3 observed' or 'M3 accept tick=60 points=3/3',
            1,
            true
        ),
        text:sub(-680)
    )
    if link.again then
        confirm(text:find('|B03|F2|011|0|20|14020|89.975999999999999|317.5|800#', 1, true), text:sub(-900))
        confirm(text:find('|B03|F2|001|0|-4300|13220|89.975999999999999|800|800#', 1, true), text:sub(-900))
    end
    return close()
end

-- The successful return must still be pending after these isolated refusals.
local function refusals(confirm, env, link, wound)
    if not (link.ornes and link.again) then
        return
    end
    local function refused(reason, fn, ...)
        local ok, message = pcall(fn, ...)
        confirm(not ok and tostring(message):sub(-#reason) == reason, tostring(message))
    end
    local capture = env.require('MapScripts.V2_TESTCarry')(nil, nil, nil, nil, nil, 'recovery')
    local rt = env.require('MapScripts.V2_TESTSettlement').start(env.require, 'carry')
    local function external(y, side)
        local function read(_, _, _, visit)
            visit(120, 'GRID_PLACE_BARBWIRE_00', 0, y, nil, side)
        end
        refused('unknown work', capture, link, read, rt, rt.modules[1].data, nil, nil, {})
    end
    external(-8000, 'F2')
    external(8000, 'F1')
    local function incomplete(_, packet)
        local function get(key)
            if key ~= 'm3.open' then
                return link.KV_Get(key)
            end
        end
        local function take()
            return true
        end
        refused('incomplete July', packet, { KV_Get = get, KV_Del = take }, take)
    end
    env.require('MapScripts.V2_TESTLanding')(nil, incomplete)
    refused('unplanned wound', wound, 'restore', 100, 317.5, { [100] = 401.5 })
    refused('unexpected batch', wound, 'restore', 101, 317.5, { [101] = 317.5 })
end

-- Only the host boundary is doubled. Run the packaged B entry on an
-- accepted May packet with the wrong geometry for X. Stop before consent.
local function about_field(context, env, load, link, finish, log)
    local require_module, confirm = env.require, context.confirm
    env.require = function(key)
        if key == 'MapScripts.V2_Front' then
            return load(context.path .. 'MapScripts/V2_Front.lua', env)
        end
        if key ~= 'MapScripts.FAR_20x22_MAP_03' then
            return require_module(key)
        end
    end
    local signals = 0
    env.Register_Global_Signal = function(name, handler)
        confirm(name == 'ObjectHealthChanged' and type(handler) == 'function')
        signals = signals + 1
        return true
    end
    env.PGGame.Get_Player_Currency = env.PGGame.Get_Player_Supply
    load(context.root .. 'V2_FrontB.lua', env)
    env.FillTrenchDataByInstance()
    local writes = finish()
    context.deploy(confirm, env, link)
    local text = table.concat(log, ';')
    confirm(signals == 1 and writes() == 1 and text:find('M1 settled exact', 1, true), text:sub(-800))
    confirm(
        text:find('Breach settled supply=currency', 1, true) and text:find('no captured line', 1, true),
        text:sub(-950)
    )
    confirm(not text:find('Breach sale', 1, true))
end

local function rebuild(context, link, log, fault)
    local root, confirm = context.root, context.confirm
    local load, sandbox, restricted = context.host(context.source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local finish, tick, close = works(context, env, link, fault)
    local wound = imports(confirm, env, root, context.path, load, true, context.source, context.factory)
    refusals(confirm, env, link, wound)
    local function pass(...)
        return ...
    end
    env.GamePhaseStarted_Handler, env.SetObjectiveText = pass, pass
    env.CTrenchPauseTimer = function(n, ...)
        tick(n)
        return n, ...
    end
    env.FillTrenchDataByInstance = function()
        error('stock fort')
    end
    if fault == 'about' then
        return about_field(context, env, load, link, finish, log)
    end
    local field = { [true] = 'ORNES', [false] = 'ADVANCE' }
    load(root .. 'V2_TESTGround.lua', env)(field[not not link.july])
    load(root .. 'V2_TESTLanding.lua', env)(
        load(root .. 'V2_TESTWork.lua', env),
        load(root .. 'V2_TESTLine.lua', env)
    )
    env.FillTrenchDataByInstance()
    env.FillTrenchDataByInstance()
    local writes = finish()
    context.deploy(confirm, env, link, fault)
    expected_orders(confirm, link, fault, log)
    if link.recovery then
        if fault == 'July' then
            confirm(writes() == 0 and log[#log]:find('diagnostic done'))
            return
        end
        if link.ornes then
            return contested(confirm, link, env, log, writes, close)
        end
        confirm(writes() == 1, log[#log])
        env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
        if observe_clock(confirm, env, fault, link, log) then
            return close()
        end
        local normal = { September = true, shell = true }
        if fault and not normal[fault] then
            if fault == 'clock read' then
                confirm(table.concat(log, ';'):find('C3 clock failed', 1, true), log[#log])
            end
            confirm(
                not link.cache and not link.KV_Get('c2.out') and not table.concat(log, ';'):find('M3 later'),
                fault
            )
            return close(true)
        end
        confirm(table.concat(log, ';'):find('M3 later 1732', 1, true), table.concat(log, ';', #log - 12))
        return close()
    end
    observe_battle(confirm, env, log, fault, deployed(confirm, writes, log, fault))
end

local function reject_landing(confirm, fault, link, returned, requests, log)
    if fault:find('arm') or fault == 'lost drop' then
        confirm(link.Is_Tactical_Return() and not returned.root.slots.carry.data.report)
    end
    confirm(not link.KV_Get('c3.paint') and not link.KV_Get('c3.ticket'))
    confirm(requests == 0 and log[#log] == 'C3 campaign failed', fault)
end

local function moving_line(confirm, link, fault)
    local writes
    link.moving, link.connected, link.restart = true, false, false
    link.full = fault == 'full controls'
    function link.attach(item)
        writes = health(link, item, { id = 0 }, confirm, function()
            return link.full
        end)
        if fault == 'lost wound' then
            function link.repair()
                item.hp, item.Damaged = 800, false
            end
        elseif link.full then
            function link.Get_Trench_Occupied(id)
                return id == 13 or id == 17 or id == 18
            end
        end
    end
    return function()
        return writes()
    end
end

local function requested(confirm, link, log, sample, requests, moving)
    confirm(
        requests == 1 and link.KV_Get('c3.ticket') == 'R32_61' and link.KV_Get('c3.paint') == sample,
        log[#log]
    )
    confirm(log[#log - 1] == (moving and 'C3 rear 6 3' or 'C3 rear 6 2') and sample:match('^Rear:'))
end

local function stars_only(confirm, link, log, settle, boot, saved)
    local text = table.concat(log, ';')
    confirm(text:find('M3 rejected work 104: wrong wound', 1, true), log[#log])
    confirm(text:find('M3 offender 104|A05|F2|', 1, true))
    confirm(not link.KV_Get('c3.start') and link.KV_Get('c2.out') == 'rejected R32_61_B')
    settle()
    local june = boot(saved)
    confirm(june and not june.june and log[#log] == 'M3 stars only R32_61_B', log[#log])
    confirm(not link.KV_Get('c2.out'))
    local reading = boot(june)
    confirm(reading and not reading.june and log[#log] == 'M3 stars loaded R32_61_B', log[#log])
    confirm(not reading.before and not link.KV_Get('c3.ticket'))
    confirm(not boot(reading) and log[#log] == 'C3 campaign failed')
end

local function corrupt(both, util, closed)
    for _, entry in ipairs({ 'may', 'june', both.july and 'july' or nil }) do
        for _, key in ipairs({ 'before', 'after' }) do
            local copy = util.copy(both)
            local part = entry == 'may' and copy or copy[entry]
            part[key] = part[key] .. '0'
            closed(copy)
        end
    end
    local lost = util.copy(both)
    lost.june.root.slots.carry.data.opening.rows[3] = nil
    closed(lost)
end

-- The live reading is not the settlement. Model another hit, the death of
-- a witness, and the disappearance of a demolished work from the iterator.
local function outcome(confirm, rule, field, util, three)
    local july = util.copy(three.july.root.slots.carry.data)
    local june = three.june.root.slots.carry.data
    local function change(id, old, replacement)
        local report = july.report
        for i, row in ipairs(report.rows) do
            if row:match('^' .. id .. '|') then
                if not replacement then
                    table.remove(report.rows, i)
                    report.count = report.count - 1
                else
                    local text, n = row:gsub(old, replacement)
                    confirm(n == 1)
                    report.rows[i] = text
                end
                return
            end
        end
        error('missing July purchase')
    end
    local function survivors()
        local sites = rule.retreat(june, july, field, util)
        local remaining = {}
        for _, site in ipairs(sites.works) do
            if site.y >= 13000 then
                confirm(site.original.side == 'F2' and site.original.tag == 'B03')
                remaining[site.original.x] = site.final.hp
            end
        end
        return remaining
    end
    change(101, '|317%.5|', '|318|')
    confirm(not pcall(survivors))
    change(101, '|318|', '|180.5|')
    confirm(survivors()[20] == 180.5)
    change(100, '|001|', '|110|')
    confirm(not pcall(survivors))
    change(100, '|800|800#', '|0|800#')
    local one = survivors()
    confirm(one[20] == 180.5 and not one[-4300])
    change(101)
    confirm(not next(survivors()))
end

local function crossing(context, link, log, settle, boot, saved, requests, fault)
    local confirm = context.confirm
    local rule, cfg, rt = context.factory.mechanic('carry', context.source, 'drills')
    local util = rt.util
    cfg.limit, cfg.roster, cfg.controlHP, cfg.recovery = 192, true, 401.5, true
    cfg.shift, cfg.nextY, cfg.northY = cfg.advance, cfg.awayY - cfg.advance, 12420
    cfg.ornes = link.ornes
    local field = rule.second(cfg, util)
    if fault == 'shell' then
        rebuild(context, link, log, fault)
        stars_only(confirm, link, log, settle, boot, saved)
        return confirm(requests() == 1)
    end
    rebuild(context, link, log)
    local token = 'R32_61_B'
    local first, last = link.KV_Get('c3.start'), link.KV_Get('c2.out')
    confirm(first and last, log[#log])
    local opening = rule.decode(first, token, field, util)
    confirm(opening.count == 12)
    confirm(table.concat(log, ';'):find('M3 changed June 104|B01|F2|', 1, true))
    confirm(last:find('104|A05|F2|', 1, true))
    local function closed(prior)
        confirm(boot(prior) == nil and log[#log] == 'C3 campaign failed', log[#log])
        confirm(not link.KV_Get('c3.ticket') and not link.Is_Tactical_Return())
    end
    link.KV_Clear()
    closed(util.copy(saved))
    local function arrive(before, after)
        link.KV_Set('c3.start', before)
        link.KV_Set('c2.out', after)
        settle()
    end
    arrive(last, first)
    closed(util.copy(saved))
    arrive(first, last)
    link.KV_Set('c3.paint', 'leftover')
    closed(util.copy(saved))
    arrive(first, last)
    local both = boot(util.copy(saved))
    local function ornes()
        confirm(both and both.crossing == token and requests() == 2, table.concat(log, ';', #log - 4))
        link.july = true
        rebuild(context, link, log)
        confirm(link.KV_Get('c2.out'), log[#log])
        settle()
        local three = boot(both)
        confirm(
            three and three.july and not three.crossing and requests() == 2,
            table.concat(log, ';', #log - 4)
        )
        local missing = util.copy(three)
        missing.july.before = nil
        closed(missing)
        outcome(confirm, rule, field, util, three)
        corrupt(three, util, closed)
        local rejected = util.copy(three)
        rejected.july = nil
        closed(rejected)
        if link.turning then
            -- Synthetic July is valid in itself but not the registered source.
            closed(util.copy(three))
            confirm(requests() == 2)
            confirm(not link.KV_Get('m3.open'))
            return confirm(not link.KV_Get('m3.close'))
        end
        local restart = boot(util.copy(three))
        confirm(
            restart and requests() == 3 and link.KV_Get('m3.open') and link.KV_Get('m3.close'),
            table.concat(log, ';', #log - 4)
        )
        confirm(
            not restart.before
                and not restart.june.before
                and not restart.july.before
                and not restart.july.after
        )
        link.july, link.again = false, true
        rebuild(context, link, log)
        confirm(not link.KV_Get('m3.open') and not link.KV_Get('m3.close'))
        return closed(restart)
    end
    if link.ornes then
        return ornes()
    end
    confirm(both and both.june and log[#log] == 'M3 saved ' .. token, log[#log - 1])
    confirm(not link.KV_Get('c2.out') and not link.KV_Get('c3.start') and not link.KV_Get('c3.ticket'))
    arrive(first, last)
    closed(util.copy(both))
    corrupt(both, util, closed)
    link.KV_Set('c2.out', last)
    closed(util.copy(both))
    confirm(requests() == 1)
    local reloaded = boot(util.copy(both))
    confirm(reloaded and requests() == 2 and log[#log] == 'C3 requested ' .. token, log[#log - 1])
    confirm(link.KV_Get('c3.first') == first and link.KV_Get('c3.last') == last)
    confirm(link.KV_Get('c3.ticket') == token and not link.KV_Get('c3.paint'))
    confirm(not reloaded.before and not reloaded.june.before)
    link.again = true
    rebuild(context, link, log, fault)
    if fault == 'September' then
        local receipt = table.concat(log, ';')
        confirm(receipt:find('M1 battle review', 1, true) and receipt:find('M3 changed %d+|A05|F2|'))
    end
    link.KV_Clear()
    closed(util.copy(reloaded))
    confirm(requests() == 2)
end

local function observe_month(env, log, confirm)
    local game = env.PG_Import('Libs.PGGame')
    local function allied(player)
        return player == 11
    end
    local function identity(number)
        return number
    end
    local function one()
        return 1
    end
    game.Get_First_Player_Of_Faction, game.Is_Player_Human = identity, allied
    game.Get_Campaign_Date_Year, game.Get_Campaign_Date_Month = one, one
    game.Get_Player_Currency, game.Get_Player_Strategic_Currency = identity, identity
    local prior = #log
    local function measure(now, expected)
        env.V2_TESTFrame(now)
        confirm(#log == prior + expected, log[#log])
    end
    measure(1, 0)
    measure(3, 0)
    game.Get_Player_Currency = function() end
    measure(4, 1)
    confirm(log[#log] == 'M3 watch failed')
    game.Get_Player_Currency = identity
    measure(6, 1)
    measure(7, 2)
    measure(10, 3)
    confirm(log[#log] == log[#log - 1] and log[#log]:find('M3 watch', 1, true))
    confirm(log[#log]:find('supply=11 gold=11 rows=', 1, true))
    for _ = 1, 3 do
        table.remove(log)
    end
end

local function landing(context, trial, fault, arrival, moving)
    local confirm = context.confirm
    local link, log, settle = mailbox(confirm)
    local requests = 0
    link.roster = true
    link.turning = moving == 'about'
    link.ornes = moving == 'ornes' or link.turning
    link.recovery = moving == 'recovery' or link.ornes
    local writes
    if moving then
        writes = moving_line(confirm, link, fault)
    end
    function link.Set_Native_Recreate(enabled, region, depth)
        requests = requests + 1
        confirm(enabled == false and region == 32 and depth == (link.ornes and requests == 2 and 3 or 2))
        return true
    end
    local function boot(saved)
        local env = trial({
            probe = context.root .. 'V2_TESTAdvance.lua',
            saved = saved,
            reload = saved ~= nil,
            link = link,
            roster = true,
            frameFault = fault,
            wound = moving,
            restart = false,
        })
        if link.recovery and env.V2_TESTSave then
            observe_month(env, log, confirm)
        end
        return env.V2_TESTSave
    end
    local saved = boot(nil)
    local sample = capture_grid(context, link, fault)
    local function stopped()
        if link.repair then
            confirm(table.concat(log, ';'):find('changed X wound', 1, true))
            confirm(writes() == 1 and requests == 0 and not sample and not link.KV_Get('c2.out'))
            return true
        end
        if link.full then
            if link.ornes then
                confirm(log[#log]:match('^C2 setup stopped .*no empty control$'), log[#log])
            else
                confirm(log[#log] == 'C3 control none', log[#log])
            end
            confirm(writes() == 0 and requests == 0 and not sample and not link.KV_Get('c2.out'))
            return true
        end
    end
    if stopped() then
        return
    end
    settle()
    local returned = boot(saved)
    if fault then
        return reject_landing(confirm, fault, link, returned, requests, log)
    end
    requested(confirm, link, log, sample, requests, moving)
    local function june_only()
        return arrival and arrival ~= 'July' and arrival ~= 'September' and arrival ~= 'shell'
    end
    if moving then
        confirm(writes() == 1)
        confirm(table.concat(log, ';'):find('C3 control 13|B|F2|', 1, true), table.concat(log, ';'))
        confirm(log[#log - 2] == 'C3 left back=0 destroyed=3 captured=3 kept=6 F2=9', log[#log - 2])
        if link.recovery then
            if june_only() then
                return rebuild(context, link, log, arrival)
            end
            return crossing(context, link, log, settle, boot, returned, function()
                return requests
            end, arrival)
        end
        rebuild(context, link, log, arrival)
    elseif arrival then
        query(context, link, log, arrival ~= true and arrival or nil)
    end
    boot(returned)
    confirm(requests == 1 and not link.KV_Get('c3.paint') and not link.KV_Get('c3.ticket'))
end

local function source_cases(context)
    local load, sandbox, restricted = context.host(context.source)
    local env = restricted and restricted:new():get_sandbox_env() or sandbox()
    local source = load(context.root .. 'V2_TESTSettlement.lua', env).source
    local may = { before = ':146:12310:1996064666', after = ':146:12312:1359850591' }
    local june = { before = ':41:3306:2065884094', after = ':41:3306:263922407' }
    local july = { before = ':8:562:1326362746', after = ':8:564:1084357675' }
    source(may, june, 'R32_2', july)
    context.confirm(not pcall(source, may, june, 'R32_3', july))
    for _, pair in ipairs({ may, june, july }) do
        for key, value in pairs(pair) do
            pair[key] = value .. '1'
            context.confirm(not pcall(source, may, june, 'R32_2', july))
            pair[key] = value
        end
    end
end

local function return_cases(context, trial, mode)
    if mode == 'about' or not context.source then
        source_cases(context)
        landing(context, trial, nil, nil, 'about')
        if context.source then
            landing(context, trial, nil, 'about', 'about')
            return true
        end
    end
    if mode == 'ornes' or not context.source then
        landing(context, trial, 'full controls', nil, 'ornes')
        landing(context, trial, 'lost wound', nil, 'ornes')
        landing(context, trial, nil, nil, 'ornes')
        if context.source then
            return true
        end
    end
    if mode == 'recovery' or not context.source then
        for _, fault in ipairs({
            false,
            'free',
            'vacant',
            'flag',
            'clock read',
            'halt',
            'no reserve',
            'July',
            'September',
            'shell',
        }) do
            landing(context, trial, nil, fault, 'recovery')
        end
        if context.source then
            return true
        end
    end
end

local function arrival_cases(context, trial, mode)
    if return_cases(context, trial, mode) then
        return true
    end
    if mode == 'network' or not context.source then
        landing(context, trial, 'full controls', nil, true)
        for _, case in ipairs({
            false,
            'not snapped',
            'charged',
            'cost',
            'conflict',
            'six',
            'wire',
            'wire French',
            'wire south',
            'wrong clock',
            'lost in battle',
            'charge in battle',
            'no reserve',
            'south',
            'south gun',
            'refused',
            'wrong turn',
            'bad link',
            'early objective',
            'late repair',
            'live',
            'old',
            'missing',
            'extra',
            'third',
            'reload',
        }) do
            landing(context, trial, nil, case, true)
        end
        if context.source then
            return true
        end
    end
    if mode == 'landing' or not context.source then
        landing(context, trial)
        for _, problem in ipairs({ true, 'lost HQ', 'old', 'third', 'charged', 'moved', 'reload' }) do
            landing(context, trial, nil, problem)
        end
        for problem in pairs(invalid) do
            landing(context, trial, nil, problem)
        end
        for _, fault in ipairs({ 'loss', 'lost', 'bad mask', 'crossed', 'lost arm', 'stale arm', 'lost drop' }) do
            landing(context, trial, fault)
        end
        if context.source then
            return true
        end
    end
    return false
end

local function special(context, trial, mode)
    if arrival_cases(context, trial, mode) then
        return true
    end
    local source = context.source
    if mode == 'c2' or not source then
        network(context, trial)
        for _, fault in ipairs({
            'one way',
            'unknown link',
            'partial code',
            'unknown comm',
            'unknown spur',
            'extra end',
            'broken',
            'no opening',
            'joint log',
            'split',
            'bad mask',
            'bad label',
        }) do
            network(context, trial, fault)
        end
        if source then
            return true
        end
    end
    if mode == 'recreate' or not source then
        hold(context, trial)
        for _, fault in ipairs({
            'native',
            'no infantry',
            'two',
            'manned',
            'second wound',
            'drift',
            'wrong facing',
            'captured',
            'occupied',
            'other damage',
            'repaired',
        }) do
            hold(context, trial, fault)
        end
        if source then
            return true
        end
    end
end

return function(trial, confirm, path, source, host_fixture, factory, revisit, advance, mode)
    if not trial then
        return mailbox
    end
    local root = source and path .. 'MapScripts/' or 'tools/lua/'
    local context = {
        confirm = confirm,
        root = root,
        path = path,
        source = source,
        host = host_fixture,
        factory = factory,
        field = advance and advance.field,
        deploy = advance and advance.deploy,
    }
    if special(context, trial, mode) then
        return
    end
    if advance then
        advance.run(trial, confirm, root, source, host_fixture, factory, mailbox, function(link, fault, damaged)
            return battle(confirm, path, source, link, fault, host_fixture, factory, true, damaged)
        end, path, imports, mode)
        if source then
            return
        end
    end
    if revisit then
        revisit(trial, confirm, root, source, host_fixture, factory, mailbox)
        if source then
            return
        end
    end
    local function verify(link, log, result, saved, boot)
        confirm(not link.Is_Tactical_Return() and not link.KV_Get('c2.out'))
        confirm(result and result.root ~= saved.root and not saved.root.slots.carry.data.report, log[#log])
        local rows = result.root.slots.carry.data.report.rows
        confirm(#rows == 2 and rows[1] == '13|A01|F2|011|0|3380|13219.9921875|-90|12.5|100')
        confirm(rows[2]:find('14|B|F1|001|1|-240|8120|', 1, true) == 1)
        local reload = boot(result)
        local copy = reload.root.slots.carry.data.report.rows
        confirm(copy ~= rows and #copy == 2 and log[#log] == 'C2 load 2 ' .. rows[2])
        for i, row in ipairs(rows) do
            confirm(
                log[3 + i] == 'C2 work ' .. i .. ' ' .. row
                    and log[6] == 'C2 post-load frame'
                    and log[7 + i] == 'C2 return ' .. i .. ' ' .. row
                    and copy[i] == row
            )
        end
    end
    local function read_once(link, log, fault)
        link.cache()
        local calls = #log
        link.cache()
        confirm(#log == calls)
        if fault == 'log failure' then
            confirm(not link.KV_Get('c2.out') and log[#log] == 'C2 field failed')
        end
    end
    local function run(fault)
        local link, log, settle = mailbox(confirm, fault)
        local function boot(saved)
            local e = trial({
                probe = root .. 'V2_TESTReturn.lua',
                saved = saved,
                reload = saved ~= nil,
                link = link,
            })
            return e.V2_TESTSave
        end
        local saved = boot(nil)
        if fault == 'sentinel' then
            confirm(not saved and not link.KV_Get('c2.in') and log[1] == 'C2 campaign failed')
            return
        end
        confirm(saved and saved.ticket == 'R32_61' and not link.KV_Get('c2.out'), log[1])
        battle(confirm, path, source, link, fault, host_fixture, factory)
        if fault == 'metz' then
            confirm(not link.cache)
            return
        end
        confirm(link.cache and not link.KV_Get('c2.in'), log[2])
        read_once(link, log, fault)
        if fault == 'manual' then
            confirm(not boot(saved) and not link.KV_Get('c2.out') and log[#log] == 'C2 load empty')
            return
        end
        if fault == 'ticket' then
            saved.ticket = 'R32_7'
        end
        if fault == 'truncated' then
            link.KV_Set('c2.out', link.KV_Get('c2.out'):sub(1, -2))
        end
        settle()
        local result = boot(saved)
        if fault then
            confirm(not result and log[#log] == 'C2 campaign failed', fault)
            return
        end
        verify(link, log, result, saved, boot)
        settle()
        local again = boot(result)
        confirm(again.root.slots.carry.data.report.rows[2] == result.root.slots.carry.data.report.rows[2])
        confirm(log[#log] == 'C2 campaign failed')
    end
    run()
    for _, fault in ipairs({
        'sentinel',
        'log failure',
        'manual',
        'ticket',
        'truncated',
        'metz',
        'no health',
        'unknown',
        'missing',
        'duplicate',
        'moved',
        'full',
        'denied',
    }) do
        run(fault)
    end
end
