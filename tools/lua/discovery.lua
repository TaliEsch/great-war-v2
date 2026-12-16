-- Feed map RPC payloads to the shipped skirmish AI in a second Lua environment.
-- Only the handoff, object bindings and eligibility are under test. No simulation
-- of native placement, pathing, fog, force assessment or orders.
local _, confirm = dofile('tools/lua/harness.lua')
return function(source, load, sandbox, restricted)
    local function noop() end
    local function empty()
        return {}
    end
    local function names(list)
        local seen, n = {}, 0
        for k, r in pairs(list) do
            assert(type(k) == 'number' and not seen[r.name], r.name)
            seen[r.name] = true
            n = n + 1
        end
        return seen, n
    end
    local function exercise(human, refs, request, drop, reply, team)
        local cpu = 3 - human
        team = team or { 0, 1, 2 }
        local owner = { [team[1]] = 1, [team[2]] = 2, [team[3]] = 3 }
        confirm(owner[0] and owner[1] and owner[2] == 3)
        local host = sandbox()
        host.PG_Print = noop
        local game, server = host.PG_Require('Libs.PGGame'), host.PG_Require('Libs.PGServer')
        local ai = restricted:new():get_sandbox_env()
        ai.print = noop
        ai.GetTime = function()
            return 2457
        end
        ai.PG_Import = host.PG_Import
        local function provide(key)
            local module = load(source .. 'pglua/' .. key:gsub('%.', '/') .. '.lua', host)
            local lib = ai.PG_Import(key)
            for _, k in ipairs(module[1]) do
                lib[k] = assert(module[k], k)
            end
            return lib
        end
        local misc = provide('Design.Misc')
        local offense = provide('AI.OffenseManager')
        local defense = provide('AI.DefenseManager')
        local function lib(key)
            return ai.PG_Import(key)
        end
        local files = {
            ['AI.data.ATTACK'] = true,
            ['AI.data.ATTACK_ALLIES'] = true,
            ['AI.data.ModCompanyData'] = true,
            ['AI.data.DefaultData'] = true,
            ['AI.data.EVENT_LIBRARY'] = true,
        }
        local template = request.LoadTrenchData
        local pub = template and template:match('^TrenchTemplates%.(PUB_20x25_MAP_01_00_TMP_%u+_000)$')
        local localField = reply ~= nil
        local function register_template()
            local side = cpu == 1 and 'SOUTH' or 'NORTH'
            if localField then
                confirm(
                    CROSSING_TEMPLATES
                        and template == 'TrenchTemplates.' .. FIELD_STEM .. '_TMP_' .. side .. '_000'
                )
                files[template] = true
            elseif pub then
                confirm(pub == 'PUB_20x25_MAP_01_00_TMP_' .. side .. '_000')
                files[template] = true
            elseif template then
                assert(
                    template:match('^TrenchTemplates%.FAR_20x22_MAP_0[45]_TMP_%u+_00[012]$')
                        or template:match('^TrenchTemplates%.FAR_20x25_MAP_03_TMP_%u+_00[012]$')
                        or template:match('^TrenchTemplates%.FAR_20x25_MAP_03_V1_TMP_%u+_00[012]$'),
                    template
                )
                files[template] = true
            end
        end
        register_template()
        local cache = {}
        function ai.require(key)
            if key == 'AI.AICommon' then
                return
            end
            assert(files[key], key)
            if not cache[key] then
                local dir = pub
                        and key == template
                        and 'work/game/SampleMods/SkirmishTestMap/Data/luaversions/current/lua/'
                    or source .. 'lua/'
                local path = dir .. key:gsub('%.', '/') .. '.lua'
                if localField and key == template then
                    path = CROSSING_TEMPLATES .. key:match('%.(.+)$') .. '.lua'
                end
                cache[key] = load(path, ai) or true
            end
            return cache[key]
        end
        local pending, seen, missing = {}, {}, 0
        local function lib_timer(_, name)
            return {
                Start = function(_, loop, delay, callback)
                    confirm(not loop and not pending[name])
                    pending[name] = { delay, callback }
                end,
            }
        end
        lib('Design.Timer').Create = lib_timer
        ai.PGAI = {
            Initialize_This_Player = function(id)
                confirm(id == cpu)
            end,
            Get_Local_Player = function()
                return cpu
            end,
        }
        function game.Get_Player_Faction(id)
            return 'Faction' .. id
        end
        function game.Is_Player_Human(id)
            return id == human
        end
        function game.Get_Player_Team_ID(id)
            return confirm(team[id])
        end
        function game.Get_Object_Owner_Player(obj)
            return confirm(owner[obj.team])
        end
        function game.Get_Object_By_Name(name)
            return refs[name]
        end
        function game.Get_Object_Name(obj)
            return obj.name
        end
        function game.Is_Object_Valid(obj)
            return obj ~= nil and refs[obj.name] == obj
        end
        function game.Get_Object_X(obj)
            return obj.easting or 100
        end -- constant catches averaging over a hole
        function game.Get_Object_Y(obj)
            return obj.northing or 0
        end
        game.Create_ObjectSet, game.Get_Players = empty, noop
        function game.ObjectSet_Values()
            local n = 0
            return function()
                n = n + 1
                if n <= 3 then
                    return n
                end
            end
        end
        function game.Get_Is_Campaign()
            return false
        end
        function game.Is_Object_In_State()
            return false
        end
        function game.Get_Player_Max_Population()
            return 30
        end
        function game.Get_Player_Currency()
            return 1000
        end
        function game.Get_Object_Attribute_Value()
            return 0
        end
        game.Register_Global_Signal = noop
        function game.Register_Object_Signal(obj, signal, cb, params)
            confirm(
                signal == 'ObjectCaptureEvent'
                    and cb == offense.ControlPointContested
                    and params.self == offense
            )
            if obj then
                seen[obj] = (seen[obj] or 0) + 1
            else
                missing = missing + 1
            end
        end
        server.Get_Current_Defender_Strategic_Region, server.Server_Register_Bark_Finished_Event = noop, noop
        misc.GetDifficulty = function()
            return 0
        end
        lib('Design.Companies').NewList = empty
        for _, module in ipairs({
            'Design.AIAllocation',
            'Design.AnnouncementManager',
            'AI.PreBattleManager',
            'AI.AbilityManager',
            'AI.EventManager',
            'Design.TrenchManager',
            'AI.DefenseManager',
        }) do
            lib(module).Init = noop
        end
        defense.AllocateDefenses = noop
        local allocation, purchase
        if localField then
            purchase = assert(loadfile('tools/lua/purchases.lua'))()(
                host,
                source,
                load,
                provide,
                game,
                server,
                misc,
                cpu,
                reply
            )
        end
        lib('AI.PreBattleManager').PurchaseTrenches = function(_, player, budget, layout)
            confirm(player == cpu and layout == cache[template] and #layout > 0 and not allocation)
            if pub then
                confirm(#layout == (cpu == 1 and 160 or 172))
            end
            allocation = budget
            if purchase then
                return purchase(_, player, budget, layout)
            end
            return 0
        end
        local function initialize()
            load(source .. 'lua/AI/TGWAI.lua', ai)
            ai.InitializeAI(cpu)
            confirm(pending.Initialize[1] == 0)
            pending.Initialize[2]()
            confirm(
                pending.SetupDefense[1] == 5
                    and ai.AIData.Allocations.PreBattle.SpawnTarget == 'GERMAN_COMMAND_TRNCH'
            )
            if not drop then
                ai.LoadGameplayData(request.LoadGameplayData)
            end
            if template then
                ai.LoadTrenchData(template)
            end
            pending.SetupDefense[2]()
        end
        initialize()
        local gd = ai.AIData
        local function check_allocation()
            confirm(gd == offense.GameplayData and gd.AIPlayer == cpu and gd.HumanPlayer == human)
            confirm(allocation == (template and (drop and 500 or 400) or nil))
        end
        check_allocation()
        local mine, enemy = gd.MyHQTrench, gd.AttackTargets.HQTrench
        local function check_deployment()
            confirm(mine == refs[gd.Allocations.PreBattle.SpawnTarget] and mine == defense.SpawnTarget)
            if drop then
                confirm(mine.team == 1 and enemy.team == 0 and gd.DisableDefense and not next(gd.Events))
                return
            end
            confirm(mine.team == team[cpu] and enemy.team == team[human])
            return true
        end
        if not check_deployment() then
            return
        end
        local all = gd.AttackTargets.Targets
        local found, n = names(all)
        local own, a = names(gd.MyControlPoints)
        local other, b = names(gd.EnemyControlPoints)
        local function check_owners()
            confirm(missing == 1 and (localField or a == b) and a + b == n)
            for name, r in pairs(refs) do
                assert(found[name] and seen[r] == (r == enemy and 2 or 1), name)
                confirm(
                    own[name] == (r.team == team[cpu] or nil) and other[name] == (r.team == team[human] or nil)
                )
            end
        end
        check_owners()
        local function check_positions()
            local avg = misc.GetAveragePosition(all)
            -- LuaJIT 2.1 with these files; # on a table with holes is not portable.
            confirm(gd.AllowTrenchSorting and gd.SpawnReinforcementsAwayFromEnemies)
            if n == 8 then
                confirm(#all == 8 and avg.x == 100)
            else
                if localField and FIELD_COORDS then
                    local function check_coordinates()
                        local x, y = 0, 0
                        for _, r in pairs(refs) do
                            x = x + r.easting
                            y = y + r.northing
                        end
                        confirm(
                            n == 6
                                and a == 3
                                and #all == a
                                and math.abs(avg.x - x / a) < 1e-6
                                and math.abs(avg.y - y / a) < 1e-6
                        )
                    end
                    check_coordinates()
                elseif localField then
                    confirm(n == 5 and a == cpu + 1 and #all == a and avg.x == -400 / a and avg.y == -180 / a)
                else
                    confirm((n == 4 or n == 6) and #all == a and avg.x == 200)
                end
                local function check_slots()
                    for i = 1, a do
                        confirm(own[all[i].name])
                    end
                    for i = a + 1, 4 do
                        confirm(not all[i])
                    end
                    for i = 5, 4 + b do
                        confirm(other[all[i].name])
                    end
                end
                check_slots()
            end
        end
        check_positions()
        local function find_points()
            -- Exhaust current ownership without altering the original deployment lists.
            -- Keep HQs fixed so we never hit the manager's empty-list fallback.
            gd.EnemyForces = { GetList = empty }
            local points = {}
            for _, r in pairs(refs) do
                if r ~= mine and r ~= enemy then
                    points[#points + 1] = r
                end
            end
            return points
        end
        local points = find_points()
        local function scan_ownership()
            for mask = 0, 2 ^ #points - 1 do
                local expected, lost = 1, false
                for j, p in ipairs(points) do
                    local theirs = math.floor(mask / 2 ^ (j - 1)) % 2 == 1
                    p.team = team[theirs and human or cpu]
                    if theirs then
                        expected = expected + 1
                        lost = lost or own[p.name] or false
                    end
                end
                local choices, retake = offense:GetPriorityTargets()
                local keys, count = names(choices)
                confirm(count == expected and keys[enemy.name] and retake == lost)
                for _, r in ipairs(choices) do
                    confirm(r.team == team[human])
                end
                local values = offense:GetPriorityTargets(false, nil, nil, true)
                for _, entry in ipairs(values) do
                    confirm(entry.value == 0 and keys[entry.target.name])
                end
            end
        end
        scan_ownership()
        return 2 ^ #points
    end
    local function symmetrical(perSide)
        local refs = {}
        for i, side in ipairs({ 'ALLIED', 'GERMAN' }) do
            local hq = i == 1 and 'PLAYER_COMMAND_TRENCH' or 'GERMAN_COMMAND_TRNCH'
            refs[hq] = { name = hq, team = i - 1, northing = i == 1 and 8000 or -8000 }
            for j = 1, perSide do
                local point = 'CAPTURE_POINT_' .. side .. '_0' .. j .. '_000'
                refs[point] = { name = point, team = i - 1, northing = 0 }
            end
        end
        return refs
    end
    local queue = {}
    local cases = {}
    local function collect(seat, refs, requests, reply, team)
        if reply then
            -- Keep the named opening independent of both the lobby and the CPU.
            for name, r in pairs(refs) do
                local allied = name == 'PLAYER_COMMAND_TRENCH' or name:match('^CAPTURE_POINT_ALLIED_')
                assert(r.team == team[allied and 1 or 2], name)
            end
            team = { unpack(team) }
            local key = seat .. ':' .. reply .. ':' .. team[1]
            confirm(not cases[key])
            cases[key] = true
        end
        local copy = {}
        for k, r in pairs(refs) do
            copy[k] = { name = r.name, team = r.team, northing = r.northing, easting = r.easting }
        end
        queue[#queue + 1] = { seat, copy, requests, false, reply, team }
    end
    local function run()
        local extra = CROSSING_TEMPLATES and 12 or 0
        confirm(#queue == (SOLO_FIELD and 0 or 48 + 72 + 6) + extra)
        local states = 0
        for _, case in ipairs(queue) do
            states = states + exercise(unpack(case))
        end
        if SOLO_FIELD then
            confirm(extra == 12 and states == (FIELD_COORDS and 16 or 8) * extra)
            print('Single-field AI handoffs:', extra, 'ownership queries:', states)
            return
        end
        local function check_symmetry()
            for human = 1, 2 do
                local req = { LoadGameplayData = human == 1 and 'AI.data.ATTACK' or 'AI.data.ATTACK_ALLIES' }
                states = states + exercise(human, symmetrical(1), req) -- F1
                states = states + exercise(human, symmetrical(3), req) -- full list
                for _, case in ipairs(queue) do
                    if case[1] == human and case[3].LoadTrenchData:find('20x22') then
                        exercise(human, symmetrical(2), case[3], true)
                        break
                    end
                end
            end
        end
        check_symmetry()
        confirm(states == 904 + 78 * 16 + (FIELD_COORDS and 16 or 8) * extra)
        print(
            'Stock AI handoffs: 48 + 72 Belgian + 6 sample + 2 F1 + 2 dense; +',
            extra,
            'private; ownership queries:',
            states,
            '; missing profile controls: 2'
        )
    end
    return collect, run
end
