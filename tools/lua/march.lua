-- Execute the sealed campaign and the same setup edge cases as the suite.
local host, confirm = dofile('tools/lua/harness.lua')
local _, campaign, context = dofile('tools/lua/test_return.lua')
local _, mailbox, deliver = dofile('tools/lua/test_settlement.lua')
local ctx = context(host, confirm, arg[1], (arg[2] or ''):match('.+'), 'V2_MarchLaunch.lua')
local dir, source, scripts = ctx.dir, ctx.source, ctx.march
local box, resets = mailbox(), 0
local function reset(allow, ...)
    confirm(allow == true and select('#', ...) == 0)
    resets = resets + 1
    return true
end
box.api.Set_Native_Recreate = reset
local player = arg[3] == 'front'
local function observe(target)
    local scopes = {}
    function target.api.Clear_Native_Recreate_Rules()
        scopes = {}
        return true
    end
    function target.api.Set_Native_Recreate_Rule(region, depth, side, leaf)
        confirm(region == 32 or region == 19 and not leaf)
        confirm(side == 'ALLIED' or side == 'GERMAN')
        local name = side .. ':' .. (leaf or tostring(region))
        confirm(not scopes[name])
        scopes[name] = depth
        return true
    end
    target.api.Set_Native_Recreate = reset
    return function()
        for _, side in ipairs({ 'ALLIED:', 'GERMAN:' }) do
            local prefix = side .. 'FAR_20X25_MAP_02_000_ALLIED'
            for _, year in ipairs({ '', '_1916', '_1918' }) do
                confirm(scopes[prefix .. year] == 1, prefix .. year)
            end
            confirm(scopes[side .. '32'] == 1 and scopes[side .. '19'] == 2)
        end
    end
end
local check = player and observe(box)
local first, _, _, _, modules = campaign(ctx, box)
confirm(first and modules == 'DF modules 31/31 ok', modules)
confirm(resets == 2 and not first.prior and first.ticket == box.values['df.in'])
local load, sandbox, restricted = host(source)
-- Exercise the real stock text cache and restricted_require when stock is
-- present. Read only sealed paths. A failed chunk may come back as a string.
local function native(loader)
    local api = getfenv(loader.restricted_require)
    local names, inputs = {}, {}
    api.PG_Print = function() end
    api.PG_User_String = function(name)
        confirm(name == 'MapScripts.V2_MarchRules' or name:match('^V2%.[%w_%.]+$'))
        local path = dir .. name:gsub('%.', '/') .. '.lua'
        local key = name:match('([^.]+)$'):lower()
        confirm(not names[key] or names[key] == path, 'ambiguous Lua filename ' .. key)
        names[key], inputs[path] = path, true
        return path
    end
    api.ReadTextFile = function(path)
        confirm(inputs[path])
        local file = assert(io.open(path, 'rb'))
        local text = file:read('*a')
        assert(file:close())
        return text
    end
    local env = loader:new():get_sandbox_env()
    local line
    local function log(level, message)
        confirm(level == 'INFO' and not line)
        line = message
        return true
    end
    local rules = env.require('MapScripts.V2_MarchRules')
    local loaded = rules({ Log = log })
    confirm(line == modules and loaded.history.id == 'history')
    confirm(env.require('V2.Mechanics.history') ~= loaded.history, 'cached table')
end
if restricted then
    native(restricted)
end
local function seats()
    local vm = restricted and restricted:new():get_sandbox_env() or sandbox()
    vm.require = function(name)
        confirm(name:match('^V2%.[%w_%.]+$'))
        return load(dir .. name:gsub('%.', '/') .. '.lua', vm)
    end
    local env = load(scripts .. 'V2_MarchRules.lua', vm)({
        Log = function()
            return true
        end,
    })
    local function battle(region, depth)
        box.vm = box.vm + 1
        local ticket = box.values['df.in']
        local field = deliver(env, box, region, 16 + depth, depth - 1, 8, depth, 90)
        -- North-facing basics use the opposite variant on this line.
        for _, key in ipairs({ 'df.begin', 'df.end' }) do
            local packet = env.carry.decode(box.values[key], ticket, field, env.util)
            for i = 3, #packet.rows do
                packet.rows[i] = packet.rows[i]:gsub('|B|', '|B03|')
            end
            box.values[key] = env.carry.encode(packet, ticket, field, env.util)
        end
    end
    local function returned(state)
        confirm(state.version == 3 and not state.prior and not next(state.book.fields))
        for step, field in ipairs({ { 32, 1 }, { 19, 2 }, { 32, 2 }, { 19, 3 } }) do
            battle(field[1], field[2])
            state = assert(campaign(ctx, box, state))
            confirm(not box.returned and state.book.serial == step)
        end
        assert(check, 'missing campaign observer')()
        local cold = mailbox()
        local again = observe(cold)
        local saved, _, diagnostic = campaign(ctx, cold, state)
        confirm(not diagnostic and saved.ticket ~= state.ticket and saved.book.serial == 4, diagnostic)
        confirm(cold.values['df.in'] == saved.ticket and cold.values['df.g'])
        again()
    end
    local old = mailbox()
    old.api.Set_Native_Recreate = reset
    local disabled, _, warning = campaign(ctx, old)
    confirm(
        not disabled and warning and warning:find('standing rules required') and not next(old.values),
        warning
    )
    returned(first)
    ctx.german, box = true, mailbox()
    ctx.entry = scripts .. 'V2_Guided_German.lua'
    ctx.guided =
        dofile('tools/lua/test_guided.lua')(load, confirm, scripts, dofile('tools/lua/test_luxury.lua'), true)
    check = observe(box)
    returned(assert(campaign(ctx, box)))
end
if player then
    seats()
    print('Player: stock campaign startup, return and cold load on both sides (offline)')
    return
end
local function extracted(name, env)
    return load(scripts .. assert(name:match('^tools/lua/(V2_TEST%a+%.lua)$')), env)
end
dofile('tools/lua/test_march_setup.lua')(extracted, function()
    return restricted and restricted:new():get_sandbox_env() or sandbox()
end, confirm)
print('March: first Allied campaign frame and tied setup, sealed Lua only (offline)')
