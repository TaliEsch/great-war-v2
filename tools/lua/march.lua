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
confirm(first and modules == 'DF modules 25/25 ok', modules)
confirm(resets == 2 and not first.prior and first.ticket == box.values['df.in'])
local load, sandbox, restricted = host(source)
local function extracted(name, env)
    return load(scripts .. assert(name:match('^tools/lua/(V2_TEST%a+%.lua)$')), env)
end
dofile('tools/lua/test_march_setup.lua')(extracted, function()
    return restricted and restricted:new():get_sandbox_env() or sandbox()
end, confirm)
print('March: first Allied campaign frame and tied setup, sealed Lua only (offline)')
