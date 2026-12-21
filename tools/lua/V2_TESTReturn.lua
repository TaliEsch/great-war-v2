-- Private single-battle control. Only the short ticket and Store root survive the campaign save.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_TESTOriginalMain = Main

-- Globals must have no upvalues. Build the runtime anew on each invocation.
function V2_TESTReadReturn(link)
    local returned = link.Is_Tactical_Return()
    if returned == true then
        assert(
            link.Consume_Tactical_Return() == true and link.Is_Tactical_Return() == false,
            'ambiguous return'
        )
        return true, link.KV_Get('c2.out')
    end
    return returned
end

function V2_TESTReceive(link, onward)
    local runtime, fresh, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    local function start()
        V2_TESTSave = nil
        assert(link.KV_Clear() == true, 'stale campaign')
        local id = link.Get_Info().vm_id
        local ticket = 'R32_' .. tostring(id)
        assert(#ticket <= 32 and ticket:match('^R32_[1-9]%d*$'), 'unknown VM')
        assert(link.KV_Set('c2.in', ticket) == true and link.KV_Get('c2.in') == ticket, 'cannot tag battle')
        V2_TESTSave = { root = fresh, ticket = ticket }
        link.Log('INFO', 'C2 pending ' .. ticket)
    end
    if not PG.IsLoad then
        return start()
    end
    -- No fall-through from a manual load. Invalidate the ticket before reading any packet.
    local saved = V2_TESTSave
    V2_TESTSave = nil
    local root = runtime.store.start(runtime, 0, saved.root, true)
    local slot = root.slots.carry
    local rule = runtime.modules[1].rule
    local ticket = saved.ticket
    assert(type(ticket) == 'string' and ticket:match('^R32_[1-9]%d*$') and #ticket <= 32, 'invalid ticket')
    assert(not slot.disabled, 'invalid slot')
    -- Reject another battle without erasing an independently validated previous field.
    if slot.data.report then
        V2_TESTSave = { root = root, ticket = ticket }
    end
    local returned, packet = V2_TESTReadReturn(link)
    local first = onward and returned == true and link.KV_Get('c3.start')
    assert(link.KV_Clear() == true, 'uncleared report')
    if returned == false then
        -- Retain only an already verified report. A pre-battle manual load never arms another battle.
        if not slot.data.report then
            link.Log('INFO', 'C2 load empty')
            return
        end
    else
        assert(returned == true and not slot.data.report, 'not the first return')
        local report = rule.decode(packet, ticket, cfg, runtime.util)
        local opening
        if onward then
            opening = rule.decode(first, ticket, cfg, runtime.util)
        end
        runtime.core.dispatch(
            runtime,
            root,
            { kind = 'carry_return', round = 0, confirmed = true, payload = report, opening = opening }
        )
    end
    local text = rule.encode(slot.data.report, ticket, cfg, runtime.util)
    assert(returned == false or packet == text, 'changed at settlement')
    V2_TESTSave = { root = root, ticket = ticket }
    local function receipt()
        local phase = returned and 'return' or 'load'
        assert(link.Log('INFO', 'C2 ' .. phase .. ' ' .. text:match('^[^\n]+')) == true, 'no return reading')
        for i, row in ipairs(slot.data.report.rows) do
            assert(link.Log('INFO', 'C2 ' .. phase .. ' ' .. i .. ' ' .. row) == true, 'missing row')
        end
        if onward and returned then
            assert(rule.encode(slot.data.opening, ticket, cfg, runtime.util) == first, 'changed opening')
            -- A missing or untraceable work must block the request, not erase the old field.
            local strip = rule.strip(slot.data.opening, slot.data.report, cfg, runtime.util)
            for index, crossing in ipairs(strip) do
                local state = crossing.destroyed and 'ruin' or 'work'
                local line = 'C3 strip ' .. index .. '/' .. #strip .. ' ' .. state .. ' ' .. crossing.final.id
                assert(link.Log('INFO', line) == true, 'missing strip receipt')
            end
            assert(#strip > 0, 'empty strip')
            onward(link, ticket, first, text)
        end
    end
    receipt()
end

function Main()
    V2_TESTOriginalMain()
    if type(V2Engine) == 'table' and not pcall(V2_TESTReceive, V2Engine) then
        pcall(V2Engine.KV_Clear)
        pcall(V2Engine.Log, 'INFO', 'C2 campaign failed')
    end
end
