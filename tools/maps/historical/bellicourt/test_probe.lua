-- Pure Lua stubs. No game modules or engine simulation.
local script = ...
local function run(mode)
    local events, trace, queries = {}, {}, 0
    local api = {}
    function api.Get_Instance_Name()
        return mode == 'other' and 'OTHER' or 'V2_BELLICOURT_PROBE'
    end
    function api.Register_Global_Signal(name, callback)
        assert(name == 'GamePhaseStarted' and not events[name], 'unexpected phase registration')
        if mode == 'failed' then
            return nil
        end
        events[name] = callback
        return {}
    end
    function api.Create_ObjectSet()
        return {}
    end
    function api.Collect_Objects_By_Type(objects, kind)
        queries = queries + 1
        if mode == 'empty' then
            return
        end
        local function add(name, x, y, faction, team)
            objects[#objects + 1] =
                { kind = kind:lower(), name = name, x = x, y = y, faction = faction, team = team }
        end
        local function magnets()
            for i = 0, 9 do
                local ys = { 11760, 8600, 400, -9220, -12300 }
                add(kind .. '_00' .. i, i < 5 and -11920 or 11920, ys[i % 5 + 1], 'Environment')
            end
            if mode == 'partial' then
                objects[1].name = 'bad\nvalue'
            end
        end
        if kind == 'MARKER_PLAYER_START' then
            add(kind .. '_000', 8660, -380)
            add(kind .. '_001', -8620, -380)
        elseif kind == 'STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT' then
            if mode ~= 'partial' then
                add('EAST', 8660, -380, 'Faction2')
            end
        elseif kind == 'STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT' then
            add('WEST', -8620, -380, 'Faction1')
        elseif kind == 'CAPTURE_POINT_ALLIED_01' then
            add(kind .. '_000', -280, 8600, 'Faction1', 1)
        elseif kind == 'CAPTURE_POINT_GERMAN_01' then
            add(kind .. '_000', 320, 400, 'Faction2', 0)
            if mode == 'partial' then
                add('UNEXPECTED', 0, 0)
            end
        elseif kind == 'CAPTURE_POINT_GERMAN_02' then
            if mode == 'partial' then
                error('private error detail')
            end
            add(kind .. '_000', 0, -9220, 'Faction2', 0)
        elseif kind == 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT' then
            magnets()
        else
            error('unexpected collection')
        end
    end
    function api.ObjectSet_Values(objects)
        local i = 0
        return function()
            i = i + 1
            return objects[i]
        end
    end
    function api.Is_Object_Valid(o)
        return o ~= nil
    end
    function api.Get_Object_Name(o)
        return o.name
    end
    function api.Get_Object_Type_Name(o)
        return o.kind
    end
    function api.Get_Object_X(o)
        return o.x
    end
    function api.Get_Object_Y(o)
        return o.y
    end
    function api.Get_Terrain_Region_Bits_At_Location(x, y)
        assert(x and y, 'missing terrain coordinate')
        return 8
    end
    function api.Get_Capture_Point_Owning_Team(o)
        return assert(o.team, 'missing claim team')
    end
    function api.Get_Object_Owner_Player(o)
        return o.faction
    end
    function api.Get_Player_Faction(f)
        return f
    end
    local env = {
        PG = { IsLoad = mode == 'load' },
        PG_Import = function(lib)
            assert(lib == 'Libs.PGGame', 'unexpected import')
            return api
        end,
        print = function(row)
            trace[#trace + 1] = row
        end,
        type = type,
        tostring = tostring,
        string = string,
        pcall = pcall,
        ipairs = ipairs,
    }
    setfenv(assert(loadstring(script)), env)()
    env.Main()
    env.Main()
    local signal = events.GamePhaseStarted
    if mode == 'load' or mode == 'other' or mode == 'failed' then
        assert(not signal and #trace == (mode == 'load' and 0 or 1), 'unexpected trace on refusal')
        return
    end
    signal(nil)
    signal({ PhaseName = 'UNRELATED' })
    assert(#trace == 1 and queries == 0, 'premature query')
    for _, name in ipairs({ 'PRE_BATTLE_INIT', 'PRE_BATTLE', 'BATTLE' }) do
        for _ = 1, 3 do
            signal({ PhaseName = 'GAME_PHASE_TACTICAL_' .. name })
        end
    end
    assert(queries == 21, 'expected seven queries per phase')
    local function count(s, n)
        local matches = 0
        for _, row in ipairs(trace) do
            assert(
                not row:find('\n') and row:find('[V2_BELLICOURT_PROBE] ', 1, true) == 1,
                'invalid probe trace'
            )
            if row:find(s, 1, true) then
                matches = matches + 1
            end
        end
        assert(matches == n, s .. ' expected ' .. n .. ', got ' .. matches)
    end
    count('phase=GAME_PHASE_TACTICAL_', 3)
    if mode == 'empty' then
        assert(#trace == 25, 'empty trace count')
        count(' missing=', 21)
        count(' missing=10', 3)
    elseif mode == 'partial' then
        count('STRUCTURE_FACTION2_HQ_00_SPAWN_OBJECT missing=1', 3)
        count('CAPTURE_POINT_GERMAN_01 overflow', 3)
        count('CAPTURE_POINT_GERMAN_02 unavailable', 3)
        count('name=?', 3)
        count('private error', 0)
        count('UNEXPECTED', 0)
    else
        assert(#trace == 55, 'full trace count')
        count('name=EAST x=8660 y=-380', 3)
        count('name=WEST x=-8620 y=-380', 3)
        count('owningTeam=0 objectFaction=Faction2', 6)
        count('owningTeam=1 objectFaction=Faction1', 3)
        count('regionBits=8 objectFaction=Environment', 30)
        count('MAGNET_OBJECT_009 x=11920 y=-12300', 3)
    end
end
for _, mode in ipairs({ 'ok', 'empty', 'partial', 'other', 'load', 'failed' }) do
    run(mode)
end
