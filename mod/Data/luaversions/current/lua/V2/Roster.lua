-- Snapshot the stock field. No object handles survive a call, including the
-- two named command handles: a command can be lost between Begin and closing.
local roster = {}
local classes = {
    FIRING_TRENCH_BASIC = 'B',
    FIRING_TRENCH_ADVANCED = 'A',
    COMMUNICATION_TRENCH_TRIANGLE_TEST = 'C',
    TRENCH_SPUR_MG_GERMAN = 'M',
    TRENCH_SPUR_MG_VICKERS = 'M',
    TRENCH_SPUR_MORTAR_GERMAN = 'T',
    TRENCH_SPUR_MORTAR_STOKES = 'T',
}
local function kind(name, command)
    if command then
        assert(name == 'TRENCH_HQ_TRIANGLE', 'unidentified command')
        return 'H'
    end
    if name == 'TRENCH_SPUR_OBS_BALLOON_CP' or name == 'TRENCH_SPUR_OBS_BALLOON_ALLIES' then
        return 'O'
    end
    local tag = classes[name:gsub('_0[1-5]$', '')]
    if tag then
        return tag .. (name:match('_(0[1-5])$') or '')
    end
    if name:match('^TRENCH_CONNECTOR_') then
        return nil
    end
    -- Reserve bunkers have real connectors but no measured row kind. Never
    -- silently drop their endpoints or count a partial line as a native match.
    assert(
        not (name:match('^TRENCH_') or name:match('^FIRING_TRENCH') or name:match('^COMMUNICATION_TRENCH')),
        'unknown trench'
    )
    return nil
end

local function identity(game, ref, util)
    assert(ref and game.Is_Object_Valid(ref) == true, 'missing object')
    local id = game.Get_Object_ID(ref)
    assert(util.integer(id, 1, 2147483647) and id ~= 32767, 'invalid object')
    return id
end

local function owners(host, util)
    local game = host.game
    local a, b = host.sides()
    assert(identity(game, a, util) ~= identity(game, b, util), 'one player')
    local x, y = game.Get_Player_Faction(a), game.Get_Player_Faction(b)
    if x == 'Faction2' and y == 'Faction1' then
        return { [a] = 'F2', [b] = 'F1' }
    end
    assert(x == 'Faction1' and y == 'Faction2', 'unknown armies')
    return { [a] = 'F1', [b] = 'F2' }
end

local function command(game, util)
    local a = identity(game, game.Get_Object_By_Name('PLAYER_COMMAND_TRENCH'), util)
    local b = identity(game, game.Get_Object_By_Name('GERMAN_COMMAND_TRNCH'), util)
    assert(a ~= b, 'one command')
    return { [a] = true, [b] = false }
end

local function flags(game, ref)
    local function bit(state)
        local flag = game.Is_Object_In_State(ref, state)
        assert(type(flag) == 'boolean', 'unknown state')
        return flag and '1' or '0'
    end
    return bit('Dead') .. bit('Damaged') .. bit('CanGarrison')
end

local function row(ctx, ref, id, tag)
    local game, link, rule = ctx.game, ctx.link, ctx.rule
    local side = assert(ctx.players[game.Get_Object_Owner_Player(ref)], 'unknown owner')
    local x, y = game.Get_Object_X(ref), game.Get_Object_Y(ref)
    local first = ctx.commands[id]
    if first ~= nil then
        local field = ctx.field
        assert(
            math.floor(x + 0.5) == (first and field.homeX or field.awayX)
                and math.floor(y + 0.5) == (first and field.homeY or field.awayY),
            'wrong command'
        )
        ctx.commands[id] = nil
    end
    local hp, maximum = link.Get_Object_Health(id)
    local value = rule.row(
        id,
        tag,
        side,
        flags(game, ref),
        link.Get_Trench_Occupied(id),
        x,
        y,
        game.Get_Object_Facing(ref),
        hp,
        maximum
    )
    local links = {}
    if tag ~= 'O' then
        local points, why = link.Get_Trench_Links(id)
        assert(points and why == nil, 'missing sockets')
        links = points
    end
    return value .. rule.ends(id, links, ctx.util, tag)
end

local function buildings(ctx)
    local game = ctx.game
    local set = assert(game.Create_ObjectSet(), 'no set')
    assert(game.Collect_Objects_By_Classification(set, 'Building') == nil, 'no buildings')
    local seen, rows, n = {}, {}, 0
    for ref in game.ObjectSet_Values(set) do
        n = n + 1
        local id = identity(game, ref, ctx.util)
        assert(n <= 512 and not seen[id], 'ambiguous census')
        seen[id] = true
        local name = game.Get_Object_Type_Name(ref):upper()
        assert(#name <= 128 and name:match('^[%w_][%w_ %-]*$'), 'bad type')
        local tag = kind(name, ctx.commands[id] ~= nil)
        if tag then
            assert(#rows < ctx.field.limit, 'too many works')
            rows[#rows + 1] = row(ctx, ref, id, tag)
        end
    end
    assert(not next(ctx.commands), 'commands omitted')
    return rows
end

---@class V2RosterField
---@field instance string
---@field region integer
---@field depth integer
---@field age integer
---@field previous integer
---@field limit integer
---@field homeX integer
---@field homeY integer
---@field awayX integer
---@field awayY integer

-- Raw rows only. Survey must still validate the complete packet and graph.
---@param env table
---@param host table
---@param field V2RosterField
---@return {instance:string, region:integer, depth:integer, age:integer, previous:integer, count:integer, rows:string[]}
function roster.read(env, host, field)
    local util = env.rt.util
    local rows = buildings({
        game = host.game,
        players = owners(host, util),
        commands = command(host.game, util),
        field = field,
        util = util,
        rule = env.carry,
        link = host.link,
    })
    return {
        instance = field.instance,
        region = field.region,
        depth = field.depth,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    }
end
return roster
