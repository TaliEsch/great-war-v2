-- No captured locals on strategic globals. The two reports have already passed
-- C2 validation and Store readback; never concatenate them into one saved string.
require('MapScripts.V2_TESTReturn')
function V2_TESTRequest(link, ticket, first, last, paint)
    local function stage(key, value)
        assert(link.KV_Set(key, value) == true and link.KV_Get(key) == value, 'failed staging')
    end
    stage('c3.first', first)
    stage('c3.last', last)
    if paint then
        stage('c3.paint', paint)
    end
    stage('c3.ticket', ticket)
    assert(link.Set_Native_Recreate(false, 32, 2) == true, 'request refused')
    link.Log('INFO', 'C3 requested ' .. ticket)
end

function Main()
    V2_TESTOriginalMain()
    if type(V2Engine) == 'table' and not pcall(V2_TESTReceive, V2Engine, V2_TESTRequest) then
        pcall(V2Engine.KV_Clear)
        pcall(V2Engine.Log, 'INFO', 'C3 campaign failed')
    end
end
