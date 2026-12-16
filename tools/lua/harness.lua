-- Shared trusted offline fixtures. Pass nil in CI where stock sources are absent.
return function(source)
    local function load(path, env)
        return setfenv(assert(loadfile(path)), env)()
    end
    local function sandbox()
        local libs = {['Utils.LazyAPI'] = {Copy_API_Into_Table = function() end}}
        local function import(name)
            if not libs[name] then libs[name] = {} end
            return libs[name]
        end
        local e = {PG_Import=import, PG_Require=import, print=function() end}
        e._G = e
        return setmetatable(e, {__index=_G})
    end
    -- Use the actual restricted user global table for private script chunks. The
    -- harness itself and engine library doubles are outside that table.
    local host = sandbox()
    host.PG_Require('Utils.SaveLoad.Functions').Blacklist_Function = function() end
    local restricted = source and load(source .. 'pglua/Utils/Sandbox.lua', host).Sandbox
    return load,sandbox,restricted,host
end
