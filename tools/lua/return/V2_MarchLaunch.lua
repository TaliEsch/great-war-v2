-- Allied campaign only. Stock startup and the one-shot observer still own the frame.
require('MapScripts.V2_Return')

-- No upvalues. The observer cancels again on any error, including a lost log.
function V2_ReturnRoute(phase, link, state, env)
    if phase == 'campaign' then
        return 'CAMPAIGN_STRATEGIC_ALLIES_01'
    elseif phase == 'modules' then
        local rules = require('MapScripts.V2_MarchRules')(link)
        if V2Engine.Clear_Native_Recreate_Rules then
            link.clear = V2Engine.Clear_Native_Recreate_Rules
            link.rule = assert(V2Engine.Set_Native_Recreate_Rule, 'missing standing rules')
            rules.resume = rules.standing.resume
        end
        return rules
    elseif phase == 'reset' then
        if V2Engine.Clear_Native_Recreate_Rules then
            assert(V2Engine.Clear_Native_Recreate_Rules() == true, 'standing reset failed')
        end
        assert(V2Engine.Set_Native_Recreate(true) == true, 'native reset failed')
        return
    end
    assert(phase == 'commit', 'wrong phase')
    if not state.prior then
        return
    end
    link.recreate = V2Engine.Set_Native_Recreate
    link.suppressed = V2Engine.Get_Native_Recreate_Suppressed
    local aim, why = env.crossing.request(true, env, link, state, 'ALLIED')
    local line
    if aim then
        line = table.concat({ 'DF request', aim.side, aim.region, aim.depth, aim.previous, aim.count }, ' ')
    else
        local reason = type(why) == 'string' and why:gsub('^.-:%d+: ', ''):gsub('%c', ' ') or 'no offer'
        line = 'DF stock: ' .. reason:sub(1, 150)
    end
    assert(link.Log('INFO', line) == true, 'missing request log')
end
