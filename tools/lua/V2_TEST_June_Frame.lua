-- The June save restores the old observer as bytecode, but its frame still
-- imports Settlement by name. Only the TEST archive routes that import here.
local settlement = require('V2.V2_TEST_June_Settlement')
local original = settlement.frame

function settlement.frame(env, link, saved, loading, watching)
    if not watching then
        -- Includes the importer's isolated read of the old envelope.
        return original(env, link, saved, loading, watching)
    end
    link.clear = assert(V2Engine.Clear_Native_Recreate_Rules, 'missing standing reset')
    assert(link.clear() == true, 'standing reset failed')
    link.rule = assert(V2Engine.Set_Native_Recreate_Rule, 'missing standing rules')
    assert(loading and saved and link.Is_Tactical_Return() == false, 'manual June load only')
    -- The saved observer constructs only the legacy environment. Load the
    -- complete rules again, just for this one strategic callback.
    local rules = require('MapScripts.V2_MarchRules')(link)
    local book = require('MapScripts.V2_TEST_Import')(rules, link, saved)
    local prior = { version = 3, book = book, ticket = saved.ticket }
    local record, phase = rules.standing.resume(rules, link, prior, true)
    assert(record.version == 3 and not record.prior, 'legacy request')
    rules.standing.arm(rules, link, record)
    -- Version three has no prior field: the saved commit cannot arm a count request.
    return record, nil, phase
end

return settlement
