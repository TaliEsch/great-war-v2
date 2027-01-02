-- Actual entry points with synthetic engine bindings, never a simulated selector verdict.
local host_fixture, confirm, fixture = dofile('tools/lua/harness.lua')
local repository = 'mod/Data/luaversions/current/lua/'
local dir, source = arg[1] or repository, arg[2]
local function dispatch_flag(flag, extra)
    if flag == '--depth-table' or flag == '--player-maps' then
        confirm(not extra and not arg[3], 'no other arguments with ' .. flag)
        local rule, cfg, _, lib = fixture.mechanic('depth')
        if flag == '--player-maps' then
            lib('Mechanics/V2_CampaignFields')(cfg)
        end
        io.write(dofile('tools/lua/depth_table.lua')(cfg, flag == '--player-maps' and rule))
        return true
    end
    if flag == '--soak' then
        confirm(not extra and not arg[3], 'no other arguments with --soak')
        local EngineMocks = dofile('tools/lua/engine_mocks.lua')
        print(dofile('tools/lua/campaign_soak.lua')(confirm, EngineMocks, function()
            return EngineMocks.make_sandbox_require(loadfile, repository)
        end, os.clock))
        return true
    end
    return false
end
if dispatch_flag(dir, source) then
    return
end
local load, sandbox, restricted, _, field = host_fixture(source)
local stock = 'MapScripts.FAR_20x22_MAP_03'
local function trial(entry, raw, count, age, defender, fault)
    local env = restricted and restricted:new():get_sandbox_env() or setmetatable({}, { __index = getfenv(0) })
    local called, imports, lines = 0, {}, {}
    local function emit(...)
        lines[#lines + 1] = table.concat({ ... }, ' ')
    end
    env.Get_Instance_Name = function()
        return raw
    end
    env.PGServer = {
        Get_Current_Defender_Strategic_Region = function()
            return defender
        end,
        Get_Current_Front_Battle_Count = function()
            return count
        end,
        Get_Current_Front_Age = function()
            if fault == 'read' then
                error('offline')
            end
            return age
        end,
    }
    if fault == 'server' then
        env.PGServer = nil
    end
    env.Misc = {
        ListBoxText_Set_Text = function(group, row, text, use_id)
            if fault == 'hud' then
                error('offline')
            end
            emit(group, row, text, tostring(use_id))
        end,
        ListBoxText_Add_Text = function(group, text, use_id)
            emit(group, text, tostring(use_id))
            return 24
        end,
        ListBoxText_Set_Hidden = function(group, hidden)
            emit(group, tostring(hidden))
        end,
    }
    env.require = function(key)
        confirm(not imports[key])
        imports[key] = true
        if key == stock then
            env.SetObjectiveText = function(value)
                confirm(value == 17 and (#lines == 0 or called == 1))
                called = called + 1
                env.MapData = { CurrentModeStringCheck = fault == 'skirmish' and 'SKIRMISH' or 'CAMPAIGN' }
                env.Phase01_ObjectiveObjects = { Bonus_01 = { Obj = 23 } }
                return 42, nil, 17
            end
            return true
        end
        confirm(key == 'MapScripts.V2_Front')
        return load(dir .. 'MapScripts/V2_Front.lua', env)
    end
    load(dir .. 'MapScripts/V2_Front' .. entry .. '.lua', env)
    raw = 'NORMALIZED_AFTER_LOAD'
    local a, b, c = env.SetObjectiveText(17)
    confirm(imports[stock] and called == 1 and a == 42 and b == nil and c == 17)
    if fault == 'repeat' then
        env.SetObjectiveText(17)
        confirm(called == 2 and #lines == 6 and lines[1] == lines[4] and lines[3] == lines[6])
    end
    return lines
end
for _, entry in ipairs({ 'A', 'B' }) do
    -- Deliberate contradictions: a witness is not allowed to manufacture a match.
    for _, n in ipairs({ 0, 1 }) do
        for _, year in ipairs({ '1916', '1918' }) do
            local id = 'FAR_20x25_MAP_02_000_ALLIED_' .. year
            local lines = trial(entry, id, n, 17, 32)
            confirm(lines[1] == 'designerTextListBox 23 DF ' .. entry .. '  R32  N' .. n .. '  Age17 false')
            confirm(
                lines[2] == 'designerTextListBox ' .. id .. ' false' and lines[3] == 'designerTextGroup false'
            )
            confirm(#lines == 3)
        end
    end
end
local bad = trial('B', nil, -1, 17, -1, 'read')
confirm(bad[1] == 'designerTextListBox 23 DF B  R?  N?  Age? false' and bad[2] == 'designerTextListBox ? false')
confirm(#trial('A', 'FAR_MAP_I_NORMAL_SIDE_A', 0, 17, 32, 'skirmish') == 0)
confirm(#trial('A', 'FAR_MAP_I_NORMAL_SIDE_A', 0, 17, 32, 'hud') == 0)
local absent = trial('A', 'RAW', 0, 17, 32, 'server')
confirm(
    absent[1] == 'designerTextListBox 23 DF A  R?  N?  Age? false'
        and absent[2] == 'designerTextListBox RAW false'
)
confirm(trial('B', 'RAW', 1, 18, 32, 'repeat')[5] == 'designerTextListBox 24 RAW false')

-- Private packaging: let the shipped field itself import the bindings, create
-- MapData and allocate the objective rows. Only the native calls are doubles.
if source then
    local env = restricted:new():get_sandbox_env()
    local verify = field(dir, env, 'A')
    verify()
end
print('Deep Front: two entry tags, contradictory engine reports, unknowns and HUD fallback (offline)')

-- The standalone campaign rule is not a dependency of either extracted witness.
if dir == repository then
    dofile('tools/lua/test_ground_frost.lua')(dir, confirm, load, sandbox, restricted)
    dofile('tools/lua/test_depth.lua')(confirm, fixture, source, dofile('tools/lua/depth_table.lua'))
    local history, start, facts = dofile('tools/lua/test_history.lua')
    history(confirm, fixture, source)
    dofile('tools/lua/test_craters.lua')(confirm, fixture, source, load, restricted, repository)
    dofile('tools/lua/test_carry.lua')(confirm, fixture, source)
    dofile('tools/lua/test_after_battle.lua')(confirm, fixture, source)
    local paths = dofile('tools/lua/history_paths.lua')
    dofile('tools/lua/test_history_paths.lua')(paths)
    dofile('tools/lua/test_ground_paths.lua')(fixture, source, paths)
    local transport = dofile('tools/lua/test_settlement.lua')(confirm, fixture, source)
    local control, campaign = dofile('tools/lua/test_return.lua')
    control(confirm, host_fixture, source, repository, transport)
    dofile('tools/lua/test_guided.lua')(
        load,
        confirm,
        repository .. 'MapScripts/',
        dofile('tools/lua/test_luxury.lua')
    )
    local crossing, push = dofile('tools/lua/test_frontier.lua')
    crossing(confirm, fixture, source)
    dofile('tools/lua/test_push.lua')(confirm, fixture, source, push)
    local observed = dofile('tools/lua/test_recover.lua')(confirm, fixture, source, start, facts, push)
    local rules = dofile('tools/lua/test_standing.lua')
    dofile('tools/lua/test_ground_book.lua')(confirm, fixture, source, observed, transport, rules)
    dofile('tools/lua/test_arrival.lua')(confirm, fixture, source, start, facts, push)
    local visit = dofile('tools/lua/test_survey.lua')(confirm, fixture, source)
    local roster = dofile('tools/lua/test_roster.lua')(confirm, fixture, source)
    local returning =
        dofile('tools/lua/test_crossing.lua')(confirm, fixture, source, transport, start, push, visit, observed)
    dofile('tools/lua/test_march_setup.lua')(load, function()
        return restricted and restricted:new():get_sandbox_env() or setmetatable({}, { __index = getfenv(0) })
    end, confirm)
    dofile('tools/lua/test_landing_host.lua')(confirm, fixture, source, roster)
    local fresh, relief = dofile('tools/lua/test_front_relief.lua')(confirm, fixture, source, roster)
    local fieldTest, _, exercise = dofile('tools/lua/test_first_field.lua')
    local marchPlayer = fieldTest(confirm, fixture, source, load, restricted, visit, roster)
    dofile('tools/lua/test_march.lua')(
        confirm,
        host_fixture,
        source,
        repository,
        transport,
        marchPlayer,
        campaign,
        exercise,
        push,
        fixture,
        returning
    )
    dofile('tools/lua/test_parapet.lua')(confirm, fixture, source)
    dofile('tools/lua/test_entrench.lua')(confirm, fixture, source)
    local player = dofile('tools/lua/test_player_turn.lua')(confirm, fixture, source)
    local offers = dofile('tools/lua/test_orders.lua')(confirm, fixture, source, player)
    dofile('tools/lua/test_deployment.lua')(confirm, fixture, source, offers, fresh, relief)
    dofile('tools/lua/test_turn.lua')(confirm, host_fixture, source, fixture)
end
