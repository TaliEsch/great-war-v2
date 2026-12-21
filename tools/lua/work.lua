-- Stock sandbox optional. All gameplay inputs, references and results here are synthetic.
local host_fixture, confirm, support = dofile('tools/lua/harness.lua')
local load, sandbox, restricted = host_fixture(arg and arg[1])
local env = restricted and restricted:new():get_sandbox_env() or sandbox()
local x, y = 2420, -1180
local trench, api, map, one, two = support.work_fixture(x, y)
local strip = trench(1, 'Firing_Trench_Basic_02', 0, 0)
local neighbour = trench(2, 'FIRING_TRENCH_ADVANCED', -480, 800)
local unrelated = { id = 3, name = 'Test debris-01' }
local objects, queries, steps, counts = {}, 0, 0, 0
local nearby, radius
local function collect(set, u, v, r)
    confirm(not next(set) and u == x and v == y and (r == 1000 or r == 80))
    queries = queries + 1
    radius = r
    set.objects = r == 80 and nearby or objects
end
api.Collect_Objects_In_Range_Of_Point = collect
local values = api.ObjectSet_Values
function api.ObjectSet_Values(set)
    return values(set, function()
        steps = steps + 1
    end)
end
local occupation = api.Get_Trench_Occupation
function api.Get_Trench_Occupation(...)
    counts = counts + 1
    return occupation(...)
end
env.PGGame, env.MapData = api, map
local read = load('tools/lua/V2_TESTWork.lua', env)
confirm(read(x, 0 / 0) == '?' and read('2420', y) == '?' and read(math.huge, y) == '?')
confirm(queries == 0)
local function check(expected, ...)
    objects, steps, counts = { ... }, 0, 0
    local before = queries
    local row, extra = read(x, y)
    confirm(row == expected and extra == nil, tostring(row) .. ' not ' .. expected)
    local calls = expected:sub(1, 1) == '?' and 2 or 1
    confirm(radius == (calls == 1 and 1000 or 80))
    confirm(queries == before + calls and steps <= 129 * calls and counts <= 2)
end
local basic = 'B02 2420,-1180 @90 F1 001 0/1'
check('none')
check('none', unrelated)
check(basic, unrelated, strip)
confirm(counts == 2)
check('multi', neighbour, strip)
confirm(counts == 0)
check('multi', strip, neighbour)
strip.class = 'BUILDING'
check(basic, strip)
strip.class = 'Building'
check('?dup/?dup', strip, strip)
check('?dup/?dup', strip, trench(1, 'FIRING_TRENCH_BASIC', 960, 0))
check('?id/?id', neighbour, strip, { id = 4, expired = true })
check('A 1940,-380 @90 F1 001 0/1', neighbour)
check('B 3380,-1180 @90 F1 001 0/1', trench(5, 'FIRING_TRENCH_BASIC', 960, 0))
check('A05 1420,-1180 @90 F1 001 0/1', trench(6, 'FIRING_TRENCH_ADVANCED_05', -1000, 0))
check('none', trench(7, 'FIRING_TRENCH_BASIC', 800, 601))
check('?pos/?pos', trench(8, 'FIRING_TRENCH_BASIC_06', 0, 0))
check('?id/?id', { id = 0, name = 'OTHER' })
check('?id/?id', { id = 32767, name = 'OTHER' })
check('?id/?id', { id = 2 ^ 31, name = 'OTHER' })
check('?id/?id', { id = 1.5, name = 'OTHER' })
check('?id/?id', { id = math.huge, name = 'OTHER' })
check('?pos/?pos', { id = 100, name = 'OTHER\n' })
check('?pos/?pos', { id = 101, name = string.rep('A', 129) })
check('?pos/?pos', { id = 102, name = 'FIRING_TRENCH_BASIC', class = 'Unit' })
check('?pos/?pos', trench(9, 'FIRING_TRENCH_BASIC', 0 / 0, 0))
check('?pos/?pos', trench(10, 'FIRING_TRENCH_BASIC', 0, math.huge))
local many = { strip }
for i = 2, 129 do
    many[i] = { id = 100 + i, name = 'UNIT' }
end
check(basic, unpack(many, 1, 128))
check('?cap/?cap', unpack(many))
confirm(steps == 258 and counts == 0)
nearby = { strip }
check('?cap/' .. basic, unpack(many))
local function visitor()
    local samples, before = {}, queries
    local function visit(ref, id, sample)
        confirm(strip == ref and strip.id == id)
        samples[#samples + 1] = sample
    end
    nearby = many
    confirm(read(x, y, false, visit) == '?cap' and radius == 80 and queries == before + 1)
    nearby = { strip, trench(7, 'FIRING_TRENCH_BASIC', 0, 2) }
    confirm(read(x, y, false, visit) == 'multi' and #samples == 0)
    nearby = { strip }
    read(x, y, false, visit)
    confirm(#samples == 1 and samples[1].owner == '?')
    map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = one, two
    confirm(read(x, y, false, visit) == basic and #samples == 2)
    local data = samples[2]
    confirm(data.tag == 'B02' and data.owner == 'F1' and data.flags == '001')
    confirm(
        data.degree == 90 and data.angle == 89.976 and data.x == x and data.y == y and data.companies == '0/1'
    )
    local calls = 0
    local function placed(id, tag, u, v, angle, side, flags)
        calls = calls + 1
        confirm(id == 1 and tag == data.tag and u == x and v == y and angle == data.angle)
        confirm(side == 'F1' and flags == '001')
        return 'observed'
    end
    local beforeDirect = queries
    confirm(read(nil, nil, false, nil, placed, strip) == 'observed')
    for _, ref in ipairs({
        unrelated,
        { id = 4, expired = true },
        trench(9, 'FIRING_TRENCH_BASIC', 0 / 0, 0),
        trench(10, 'FIRING_TRENCH_BASIC', 0, math.huge),
    }) do
        confirm(not pcall(read, nil, nil, false, nil, placed, ref))
    end
    confirm(calls == 1 and queries == beforeDirect)
    strip.owner = { id = one.id, side = one.side }
    read(x, y, false, visit)
    confirm(#samples == 3 and samples[3].owner == '?')
    strip.owner = one
    map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = two, one
end
visitor()
strip.facing = -360
local widest = '?cap/B02 2420,-1180 @-360 F1 001 0/1'
check(widest, unpack(many))
-- Replay the actual Work result through both objective rows at the length boundary.
local function partial()
    local rows = {}
    env.Misc = {
        ListBoxText_Set_Text = function(_, row, text)
            rows[row] = text
        end,
    }
    local current, first = 'designerTextListBoxrow2', 'designerTextListBoxrow3'
    env.Phase01_ObjectiveObjects = { Bonus_02 = { Obj = current }, MainObjective = { Obj = first } }
    env.require = function(key)
        confirm(key == 'MapScripts.V2_TESTWork')
        return read
    end
    env.SetObjectiveText = function() end
    env.FillTrenchDataByInstance = env.SetObjectiveText
    env.GamePhaseStarted_Handler = function(_) end
    env.Get_Is_Campaign = function()
        return true
    end
    load('tools/lua/V2_TESTSurvey.lua', env)
    env.FillTrenchDataByInstance()
    map.CurrentModeStringCheck = 'CAMPAIGN'
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_PRE_BATTLE' })
    env.SetObjectiveText()
    confirm(#widest == 36 and rows[first] == 'E ' .. widest and rows[current] == 'D0 ' .. widest)
    env.GamePhaseStarted_Handler({ PhaseName = 'GAME_PHASE_TACTICAL_BATTLE' })
    confirm(rows[current] == 'L0 ' .. widest)
end
partial()
strip.facing = 90
check('?dup/' .. basic, strip, strip)
nearby = { neighbour }
check('?cap/none', unpack(many))
nearby = nil
-- Same work, changed owner, then destruction. Neither faction nor occupation implies the other.
strip.owner, strip.Damaged = two, true
strip[one], strip[two] = 2, 0
check('B02 2420,-1180 @90 F2 011 2/0', strip)
strip.Dead, strip.CanGarrison, strip[one] = true, false, 0
check('B02 2420,-1180 @90 F2 110 0/0', strip)
check('none')
strip.owner, strip.Damaged, strip.facing = nil, 1, -math.huge
strip[two] = 3
check('B02 2420,-1180 @? ? 1?0 0/?', strip)
strip[one], strip[two] = -1, 0.5
check('B02 2420,-1180 @? ? 1?0 ?/?', strip)
map.SideBInfo.PlayerRef = two
local unknown = 'A 1940,-380 @90 F1 001 ?/?'
check(unknown, neighbour)
confirm(counts == 0)
map.SideBInfo.PlayerRef = { id = 12, side = 'Faction1' }
check(unknown, neighbour)
map.SideBInfo.PlayerRef = one
two.side = 'Faction1'
check(unknown, neighbour)
two.side = 'Faction2'
map.SideAInfo.PlayerRef, map.SideBInfo.PlayerRef = one, two
neighbour.limit = 0
check(unknown, neighbour)
neighbour.limit = 2
check('A 1940,-380 @90 F1 001 0/1', neighbour)
env.MapData = nil
check(unknown, neighbour)
env.MapData = map
local function player_control()
    local home = trench(21, 'HQ_WEST', 0, 2000)
    local away = trench(22, 'HQ_EAST', 0, -2000)
    local dig = trench(23, 'Firing_Trench_Basic_03', -3600, -9600)
    local list = { home, away, neighbour }
    api.Get_Object_By_Name = function(name)
        if name == 'PLAYER_COMMAND_TRENCH' then
            return home
        end
        confirm(name == 'GERMAN_COMMAND_TRNCH')
        return away
    end
    local invalid
    api.Collect_Objects_By_Classification = function(set, kind)
        if invalid then
            return invalid()
        end
        confirm(kind == 'Building' and not next(set))
        set.objects = list
    end
    local function expect(row)
        local before = queries
        local got = read(-14400, -8000, true)
        confirm(got == row and queries == before, tostring(got))
    end
    expect('none')
    list[4] = dig
    expect('B03 -1180,-10780 @90 F1 001 0/1')
    local seen = {}
    local function record(id, name, u, v)
        seen[id] = { name, u, v }
    end
    confirm(read(-14400, -8000, true, record) == 'B03 -1180,-10780 @90 F1 001 0/1')
    confirm(seen[21][1] == 'HQ_WEST' and seen[22][1] == 'HQ_EAST' and seen[2][1] == neighbour.name)
    confirm(seen[23][1] == dig.name:upper() and seen[23][2] == dig.x and seen[23][3] == dig.y)
    home.x = nil
    confirm(read(-14400, -8000, true, record) == '?api')
    home.x = x
    dig.y = -8000
    expect('none')
    dig.y = -8000.1
    expect('B03 -1180,-8000 @90 F1 001 0/1')
    dig.y = -14400.1
    expect('none')
    dig.y = -14400
    expect('B03 -1180,-14400 @90 F1 001 0/1')
    list[5] = trench(24, 'Firing_Trench_Basic', 480, -7200)
    expect('multi')
    list[5] = home
    expect('?dup')
    list = { home, dig }
    expect('?hq')
    list[3] = away
    for i = 4, 512 do
        list[i] = { id = 1000 + i, name = 'Building' }
    end
    expect('B03 -1180,-14400 @90 F1 001 0/1')
    list[513] = unrelated
    expect('?cap')
    away.id = home.id
    expect('?hq')
    away.id = 22
    invalid = function()
        return false
    end
    expect('?set')
    invalid = function()
        error('collection failed')
    end
    expect('?api')
    away.expired = true
    expect('?hq')
    away = nil
    expect('?hq')
    confirm(read(-2, -2, true) == '?')
end
player_control()
local function fail()
    error('not available\n')
end
api.Get_Object_Facing, api.Get_Object_Owner_Player, api.Get_Trench_Occupation = fail, fail, fail
api.Is_Object_In_State = nil
check('A 1940,-380 @? ? ??? ?/?', neighbour)
api.Get_Object_Type_Name = fail
check('?pos/?pos', strip)
api.ObjectSet_Values = fail
check('?api/?api')
api.Collect_Objects_In_Range_Of_Point = fail
confirm(read(x, y) == '?api/?api')
local function reject()
    return false
end
api.Collect_Objects_In_Range_Of_Point = reject
confirm(read(x, y) == '?set/?set')
api.Create_ObjectSet = function()
    return nil
end
api.Collect_Objects_In_Range_Of_Point = fail
confirm(read(x, y) == '?set/?set')
env.PGGame = nil
confirm(read(x, y) == '?api/?api')
