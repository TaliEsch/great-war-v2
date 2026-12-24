-- Execute the sealed campaign and the same setup edge cases as the suite.
local host, confirm = dofile('tools/lua/harness.lua')
local _, campaign = dofile('tools/lua/test_return.lua')
local _, mailbox = dofile('tools/lua/test_settlement.lua')
local dir, source = assert(arg[1], 'missing kit root'), arg[2]
local scripts = dir .. 'MapScripts/'
local ctx = {
    host = host,
    confirm = confirm,
    dir = dir,
    source = source,
    sealed = true,
    march = scripts,
    entry = scripts .. 'V2_MarchLaunch.lua',
}
local box, resets = mailbox(), 0
box.api.Set_Native_Recreate = function(allow, ...)
    confirm(allow == true and select('#', ...) == 0)
    resets = resets + 1
    return true
end
local first, _, _, _, modules = campaign(ctx, box)
confirm(first and modules == 'DF modules 28/28 ok', modules)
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
local function extracted(name, env)
    return load(scripts .. assert(name:match('^tools/lua/(V2_TEST%a+%.lua)$')), env)
end
dofile('tools/lua/test_march_setup.lua')(extracted, function()
    return restricted and restricted:new():get_sandbox_env() or sandbox()
end, confirm)
print('March: first Allied campaign frame and tied setup, sealed Lua only (offline)')
