-- Snapshot the stock field. The survey keeps no handles between readings.
-- Direct deployment clients must release their own bindings before Begin.
local roster = {}
local classes = {
    FIRING_TRENCH_BASIC = 'B',
    FIRING_TRENCH_ADVANCED = 'A',
    COMMUNICATION_TRENCH_TRIANGLE_TEST = 'C',
    TRENCH_RESERVE_BUNKER = 'R',
    TRENCH_SPUR_MG_CONCRETE_GERMAN = 'K',
    TRENCH_SPUR_MG_CONCRETE_ALLIES = 'K',
    TRENCH_SPUR_MORTAR_CONCRETE_GERMAN = 'L',
    TRENCH_SPUR_MORTAR_CONCRETE_ALLIES = 'L',
    TRENCH_SPUR_ANTIAIR_GERMAN = 'D',
    TRENCH_SPUR_ANTIAIR_ALLIES = 'D',
    TRENCH_SPUR_AMMODUMP_GERMAN = 'U',
    TRENCH_SPUR_AMMODUMP_ALLIES = 'U',
    TRENCH_SPUR_MG_GERMAN = 'M',
    TRENCH_SPUR_MG_VICKERS = 'M',
    TRENCH_SPUR_MORTAR_GERMAN = 'T',
    TRENCH_SPUR_MORTAR_STOKES = 'T',
}
-- These stock company wrappers are classified as Building in 17044257,
-- but the men and their guns never belong to the ground record.
local companies = {
    TRENCH_ARTILLERY_COMPANY_GERMAN_00 = true,
    TRENCH_ARTILLERY_COMPANY_BRITISH_00 = true,
    TRENCH_ARTILLERY_COMPANY_FRENCH_75_00 = true,
    TRENCH_LIGHT_FIELD_GUN_COMPANY_GERMAN_00 = true,
}

local function command_type(name)
    return name == 'TRENCH_HQ_TRIANGLE' or name:match('^STRUCTURE_FACTION%d_HQ_')
end

local function kind(name, first)
    if first ~= nil then
        local faction = first and '1' or '2'
        assert(
            name == 'TRENCH_HQ_TRIANGLE'
                or name:match('^STRUCTURE_FACTION' .. faction .. '_HQ_0[0-5]_SPAWN_OBJECT$'),
            'unidentified command'
        )
        return 'H'
    end
    assert(not command_type(name), 'extra command')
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

local function command(game, util, bind)
    local first = game.Get_Object_By_Name('PLAYER_COMMAND_TRENCH')
    local second = game.Get_Object_By_Name('GERMAN_COMMAND_TRNCH')
    local a = identity(game, first, util)
    local b = identity(game, second, util)
    assert(a ~= b, 'one command')
    if bind then
        bind(a, first)
        bind(b, second)
    end
    return { [a] = true, [b] = false }, a, b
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

local function inspect(ctx, ref, id, name)
    assert(name ~= 'UNKNOWN_TYPE', 'bad type')
    local tag = kind(name, ctx.commands[id])
    if tag then
        return ctx.rule.read_work(row(ctx, ref, id, tag), ctx.field, ctx.util)
    end
end

local function note(ctx, text)
    assert(ctx.link.Log('INFO', 'Field ' .. ctx.phase .. ' ' .. text) == true, 'missing observation')
end

local function check_site(ctx, work, id)
    if ctx.phase then
        local key = string.format('%.17g,%.17g', work.x + 0, work.rawY + 0)
        local other = ctx.sites[key]
        if other then
            note(ctx, 'doubled ' .. other .. ' ' .. id)
        end
        ctx.sites[key] = id
    end
end

local function collect(ctx, ref, id)
    local readable, name = pcall(ctx.game.Get_Object_Type_Name, ref)
    if not readable or type(name) ~= 'string' or #name > 128 or not name:match('^[%w_][%w_ %-]*$') then
        name = 'UNKNOWN_TYPE'
    else
        name = name:upper()
    end
    if companies[name] and ctx.commands[id] == nil then
        ctx.guns = ctx.guns + 1
        ctx.out[id] = true
        return
    end
    local ok, work = pcall(inspect, ctx, ref, id, name)
    if not ok then
        local reason = type(work) == 'string' and work:match('([%a][%a ]*)$') or 'read failed'
        if ctx.phase then
            note(ctx, 'partial ' .. name .. ' ' .. id .. ' ' .. reason:sub(1, 64))
        end
        assert(ctx.phase and ctx.commands[id] == nil and not command_type(name), 'refused work')
        ctx.out[id] = true
        return
    end
    if work then
        check_site(ctx, work, id)
        ctx.commands[id] = nil
        assert(#ctx.works < ctx.field.limit, 'too many works')
        ctx.works[#ctx.works + 1] = work
    end
end

local function buildings(ctx)
    local game = ctx.game
    local set = assert(game.Create_ObjectSet(), 'no set')
    assert(game.Collect_Objects_By_Classification(set, 'Building') == nil, 'no buildings')
    local seen, n = {}, 0
    for ref in game.ObjectSet_Values(set) do
        n = n + 1
        local id = identity(game, ref, ctx.util)
        assert(n <= 512 and not seen[id], 'ambiguous census')
        seen[id] = true
        collect(ctx, ref, id)
    end
    assert(not next(ctx.commands), 'commands omitted')
    if ctx.phase and ctx.guns > 0 then
        note(ctx, 'companies outside ' .. ctx.guns)
    end
end

-- Prune only known exclusions. An orphan or an asymmetric contact between
-- included rows must still fail the full graph check, never silently vanish.
local function retained(rule, works, out)
    local ids, rows = {}, {}
    for _, work in ipairs(works) do
        if not out[work.id] then
            ids[work.id] = work.id
        end
    end
    for _, work in ipairs(works) do
        if ids[work.id] then
            for _, endpt in ipairs(work.peers) do
                assert(ids[endpt.peer] or out[endpt.peer], 'unseen contact')
            end
            rows[#rows + 1] = work.line:match('^.-#') .. rule.present(work, ids)
        end
    end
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

local function context(env, host, field, bind)
    local util = env.rt.util
    local commands, first, second = command(host.game, util, bind)
    return {
        game = host.game,
        players = owners(host, util),
        commands = commands,
        field = field,
        util = util,
        rule = env.carry,
        link = host.link,
    },
        first,
        second
end

-- Read the exact returned object, even if Collect_Objects has not caught up.
-- Never repair a lost reference by looking up its number.
---@param env table
---@param host table
---@param field V2RosterField
---@param bind fun(id:integer,ref:any)
---@return fun(ref:any):table
---@return integer
---@return integer
---@return table
function roster.direct(env, host, field, bind)
    local ctx, first, second = context(env, host, field, bind)
    local function read(ref)
        local id = identity(ctx.game, ref, ctx.util)
        assert(ctx.game.Get_Object_By_ID(id) == ref, 'stale binding')
        local name = ctx.game.Get_Object_Type_Name(ref):upper()
        return assert(inspect(ctx, ref, id, name), 'unknown work')
    end
    return read, first, second, ctx.players
end

-- Raw rows only. Survey must still validate the complete packet and graph.
---@param env table
---@param host table
---@param field V2RosterField
---@param phase? string
---@return {instance:string, region:integer, depth:integer, age:integer, previous:integer, count:integer, rows:string[]}
---@return table
function roster.read(env, host, field, phase)
    local ctx = context(env, host, field)
    ctx.phase, ctx.sites, ctx.guns, ctx.works, ctx.out = phase, {}, 0, {}, {}
    buildings(ctx)
    local rows = retained(ctx.rule, ctx.works, ctx.out)
    return {
        instance = field.instance,
        region = field.region,
        depth = field.depth,
        age = field.age,
        previous = field.previous,
        count = #rows,
        rows = rows,
    },
        ctx.out
end
-- Both halves must use the same exclusion list, even for a failure first
-- observed at ceasefire. An absent work without a positive refusal stays fatal.
---@param env table
---@param report table
---@param field table
---@param out table
function roster.trim(env, report, field, out)
    if next(out) then
        local works = env.carry.fieldworks(report, field, env.rt.util)
        report.rows = retained(env.carry, works, out)
        report.count = #report.rows
    end
end

return roster
