-- This separate entry cannot start a campaign or install a legacy scope.
-- Direct entry only. Saved bytecode reaches V2_TEST_June_Frame instead.
require('MapScripts.V2_MarchLaunch')
V2_TEST_OriginalRoute = V2_ReturnRoute
function V2_ReturnRoute(phase, ...)
    local result = V2_TEST_OriginalRoute(phase, ...)
    if phase == 'modules' then
        assert(result.resume, 'standing rules required')
        result.resume = function(env, link, saved, loading)
            assert(loading and saved and link.Is_Tactical_Return() == false, 'manual June load only')
            local book = require('MapScripts.V2_TEST_Import')(env, link, saved)
            return env.standing.resume(env, link, { version = 3, book = book, ticket = saved.ticket }, true)
        end
    end
    return result
end
