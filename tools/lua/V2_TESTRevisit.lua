-- C1 is a fresh, two-battle control. No saved globals or second attempt.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_TESTOriginalMain = Main

function V2_TESTRevisit(link)
    if not PG.IsLoad then
        assert(link.KV_Clear() == true and link.Is_Tactical_Return() == false, 'stale campaign')
        assert(link.Log('INFO', 'C1 fresh') == true and link.KV_Set('c1', 'may') == true, 'missing opening')
        return
    end
    local ticket = link.KV_Get('c1')
    assert(link.KV_Clear() == true, 'stale ticket')
    assert(link.Is_Tactical_Return() == true and link.Consume_Tactical_Return() == true, 'not a return')
    assert(link.Is_Tactical_Return() == false and ticket == 'stock', 'missing first field')
    -- Stock creates stored works before the tactical script starts. Ask in campaign, once.
    assert(link.KV_Set('c1', 'june') == true and link.KV_Get('c1') == 'june', 'missing next visit')
    assert(link.Set_Native_Recreate(false) == true, 'request refused')
    link.Log('INFO', 'C1 requested')
end

function Main()
    V2_TESTOriginalMain()
    if type(V2Engine) == 'table' and not pcall(V2_TESTRevisit, V2Engine) then
        pcall(V2Engine.KV_Clear)
        pcall(V2Engine.Log, 'INFO', 'C1 campaign failed')
    end
end
