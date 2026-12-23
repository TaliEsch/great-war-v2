-- Private single-battle control. Only short receipts and the Store root survive a campaign save.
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
    local settlement = require('MapScripts.V2_TESTSettlement')
    local runtime, fresh, cfg = settlement.start(require, 'carry')
    local transfer = onward or cfg.held or cfg.roster
    local function ticket_prefix()
        return cfg.verdun and 'R19_' or 'R32_'
    end
    local prefix = ticket_prefix()
    local pattern = '^' .. prefix .. '[1-9]%d*$'
    local function start()
        V2_TESTSave = nil
        assert(link.KV_Clear() == true, 'stale campaign')
        local id = link.Get_Info().vm_id
        local ticket = prefix .. tostring(id)
        assert(#ticket <= 32 and ticket:match(pattern), 'unknown VM')
        assert(link.KV_Set('c2.in', ticket) == true and link.KV_Get('c2.in') == ticket, 'cannot tag battle')
        V2_TESTSave = { root = fresh, ticket = ticket }
        if cfg.recovery or cfg.verdun then
            local frames = PG_Import('Libs.FrameUpdate')
            assert(not frames.Get_Registered_Funcs()[V2_TESTFrame], 'stale callback')
            frames.Register_Function(V2_TESTFrame)
            assert(frames.Get_Registered_Funcs()[V2_TESTFrame], 'no observer')
            V2_TESTSave.reading = 0
        end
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
    assert(type(ticket) == 'string' and ticket:match(pattern) and #ticket <= 32, 'invalid ticket')
    assert(not slot.disabled, 'invalid slot')
    local function receipt(phase, body, rows)
        assert(link.Log('INFO', phase .. ' ' .. body:match('^[^\n]+')) == true, 'no return reading')
        for i, row in ipairs(rows) do
            assert(link.Log('INFO', phase .. ' ' .. i .. ' ' .. row) == true, 'missing row')
        end
    end
    local returned, packet = V2_TESTReadReturn(link)
    local function occupation()
        if cfg.remember and slot.data.report then
            assert(cfg.occupation and cfg.verdun and not saved.july, 'wrong archive')
            V2_TESTSave = settlement.resume(link, nil, receipt, runtime, root, saved, returned, packet)
            return true
        end
        if cfg.occupation then
            assert(cfg.verdun and returned == true, 'occupation needs a tactical return')
            if slot.data.report then
                -- The second field has no onward ticket. Never interpret a missing
                -- packet as an invitation to play the first one again.
                assert(not packet and link.KV_Clear() == true, 'unexpected second packet')
                assert(link.Log('INFO', 'Occupation returned') == true, 'lost close')
                return true
            end
        end
        return false
    end
    local function resumed()
        if occupation() then
            return true
        end
        if cfg.verdun and returned == false then
            for _, key in ipairs({
                'c2.in',
                'c2.out',
                'c3.start',
                'c3.first',
                'c3.last',
                'c3.ticket',
                'c3.paint',
            }) do
                settlement.empty(link, key)
            end
        end
        if not cfg.recovery then
            -- Keep the separately validated old field even on a duplicate battle.
            if slot.data.report then
                V2_TESTSave = { root = root, ticket = ticket }
            end
            return false
        end
        assert(onward and cfg.roster, 'not a recovery')
        if slot.data.report then
            V2_TESTSave = settlement.resume(link, onward, receipt, runtime, root, saved, returned, packet)
            return true
        end
        assert(returned and not saved.june and not saved.before and not saved.after, 'missing approach')
        return false
    end
    if resumed() then
        return
    end
    local function first_packet()
        return transfer and returned == true and link.KV_Get('c3.start')
    end
    local first = first_packet()
    local function claims()
        if cfg.roster and onward and returned == true then
            return link.KV_Get('c3.paint')
        end
    end
    local paint = claims()
    assert(link.KV_Clear() == true, 'uncleared report')
    local function empty_load()
        if cfg.held then
            -- A cleared pre-battle save can ask for a read, never another settlement.
            assert(
                link.KV_Set('held.empty', 'scan') == true and link.KV_Get('held.empty') == 'scan',
                'no control'
            )
        end
        assert(link.Log('INFO', 'C2 load empty') == true, 'missing control')
    end
    local joints
    local function read_opening()
        if cfg.connected then
            assert(type(first) == 'string', 'missing contacts')
            joints, first = first:match('^([01]:[01]/[01]:[01])\n(.*)$')
            assert(joints and joints:sub(1, 1) ~= joints:sub(5, 5), 'wrong joints')
        end
        return rule.decode(first, ticket, cfg, runtime.util)
    end
    if returned == false then
        -- Retain only an already verified report. A pre-battle manual load never arms another battle.
        if not slot.data.report then
            empty_load()
            return
        end
    else
        assert(returned == true and not slot.data.report, 'not the first return')
        local report = rule.decode(packet, ticket, cfg, runtime.util)
        local opening
        if transfer then
            opening = read_opening()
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
    receipt(returned and 'C2 return' or 'C2 load', text, slot.data.report.rows)
    local function account(sites)
        local summary =
            table.concat({ 'C2 shared', sites.command, #sites.works, #sites.inside, #sites.outside }, ' ')
        assert(link.Log('INFO', summary) == true, 'missing shared count')
        for i, site in ipairs(sites.works) do
            local tag = site.destroyed and 'ruin' or 'work'
            local line = table.concat({ 'C2 site', i, site.final.id, tag, string.format('%.17g', site.y) }, ' ')
            assert(link.Log('INFO', line) == true, 'missing projected site')
        end
        local function contacts(label, edges)
            for i, key in ipairs(edges) do
                assert(link.Log('INFO', label .. i .. ' ' .. key) == true, 'missing joint')
            end
        end
        contacts('C2 joint ', sites.inside)
        contacts('C2 boundary ', sites.outside)
    end
    local function check_strip()
        -- Reject before any onward request, retaining the complete old field.
        local strip, sites = rule.strip(slot.data.opening, slot.data.report, cfg, runtime.util)
        assert(#strip > 0, 'empty strip')
        for index, work in ipairs(strip) do
            local state = work.destroyed and 'ruin' or 'work'
            local line = 'C3 strip ' .. index .. '/' .. #strip .. ' ' .. state .. ' ' .. work.final.id
            assert(link.Log('INFO', line) == true, 'missing strip receipt')
        end
        if cfg.roster then
            account(assert(sites, 'no shared history'))
        end
    end
    local function totals(kept, prior, withdrawn)
        local destroyed, captured = 0, 0
        for _, work in ipairs(rule.census(slot.data.opening, cfg, runtime.util)) do
            local area = withdrawn[work.id]
            if area then
                destroyed = destroyed + 1
                if area == 'captured' then
                    captured = captured + 1
                end
                local record = 'C3 destroyed ' .. work.id .. ' ' .. work.tag .. ' ' .. area
                assert(link.Log('INFO', record) == true, 'missing withdrawal')
            end
        end
        local summary = string.format(
            'C3 left back=%d destroyed=%d captured=%d kept=%d F2=%d',
            #prior,
            destroyed,
            captured,
            kept,
            kept + #prior + destroyed
        )
        assert(link.Log('INFO', summary) == true, 'missing counts')
    end
    local function network(original)
        receipt('C2 network', original, slot.data.opening.rows)
        if onward then
            local inspect = cfg.controlHP == 800 and rule.landing or rule.march
            local sites, _, prior, withdrawn =
                inspect(paint, slot.data.opening, slot.data.report, ticket, cfg, runtime.util)
            if prior then
                totals(#sites.works, prior, withdrawn)
            end
            assert(link.Log('INFO', 'C3 rear ' .. #sites.works .. ' ' .. #sites.inside) == true, 'no rear')
            if cfg.recovery then
                assert(#ticket <= 30 and returned == true, 'not first settlement')
                V2_TESTSave.before, V2_TESTSave.after = rule.stamps(slot.data, ticket, cfg, runtime.util)
            end
            onward(link, ticket, original, text, paint)
        end
    end
    local function restart(original)
        if cfg.occupation then
            assert(returned == true and cfg.verdun, 'no live crossing')
            if cfg.remember then
                assert(#ticket <= 30, 'long ticket')
                V2_TESTSave.before, V2_TESTSave.after = rule.stamps(slot.data, ticket, cfg, runtime.util)
            end
            settlement.verdun(link, runtime, ticket, original, text)
            return true
        end
        local before, after = rule.stamps(slot.data, ticket, cfg, runtime.util)
        receipt(returned and 'C6 original' or 'C6 reload', original, slot.data.opening.rows)
        if returned then
            assert(link.Log('INFO', 'C6 saved pair ' .. ticket) == true, 'missing pair receipt')
            V2_TESTSave.before, V2_TESTSave.after = before, after
            return true
        end
        -- Never rely on KV surviving a restart. This load's copy of the
        -- save has already dropped both stamps, even if staging fails.
        assert(saved.before == before and saved.after == after, 'changed field')
        assert(link.Log('INFO', 'C6 matched ' .. ticket) == true, 'missing match receipt')
        if cfg.verdun then
            settlement.verdun(link, runtime, ticket, original, text)
            return true
        end
        return false
    end
    local function crossing()
        if not transfer or not (returned or cfg.restart) then
            return
        end
        local original = rule.encode(slot.data.opening, ticket, cfg, runtime.util)
        assert(not returned or original == first, 'changed opening')
        if cfg.verdun then
            account(rule.southward(slot.data.opening, slot.data.report, cfg, runtime.util))
        elseif not cfg.held then
            check_strip()
        end
        if cfg.roster and not cfg.verdun then
            network(original)
            return
        end
        if cfg.restart and restart(original) then
            return
        end
        if cfg.held then
            local target = rule.held(slot.data.opening, slot.data.report, cfg, runtime.util)
            assert(
                link.KV_Set('held.dig', target.line) == true and link.KV_Get('held.dig') == target.line,
                'lost dig'
            )
            assert(link.Log('INFO', 'C6 home ' .. target.line) == true, 'lost readback')
            return
        elseif cfg.connected then
            rule.line(slot.data.opening, slot.data.report, cfg, runtime.util)
            original = assert(joints, 'missing joints') .. '\n' .. original
        end
        onward(link, ticket, original, text)
    end
    crossing()
end

-- The engine can still be fixing up restored objects when Main runs. Never
-- import Settlement or inspect the bridge mailbox on that load stack. Engine
-- timers cannot reliably be started in Main_Load (stock testsave.lua:123).
function V2_TESTDispatch(link, onward, step)
    local ok, fault = pcall(step, link, onward)
    if not ok then
        V2_TESTWaiting = nil
        pcall(link.KV_Clear)
        if onward and type(fault) == 'string' then
            local reason = fault:match('(work %d+: [^:]+)$') or fault:match('([^:]+)$') or 'unknown'
            pcall(link.Log, 'INFO', 'C3 reason ' .. reason:sub(-140):gsub('[^%w _.:/-]', '?'))
        end
        pcall(link.Log, 'INFO', onward and 'C3 campaign failed' or 'C2 campaign failed')
    end
end

function V2_TESTAfterLoad(link, onward)
    local frames = PG_Import('Libs.FrameUpdate')
    local observing = V2_TESTSave and V2_TESTSave.reading
    if not observing then
        frames.Unregister_Function(V2_TESTFrame)
        assert(not frames.Get_Registered_Funcs()[V2_TESTFrame], 'still armed')
    end
    assert(PG.IsLoad and link.Log('INFO', 'C2 post-load frame') == true, 'lost frame')
    V2_TESTReceive(link, onward)
    if observing and V2_TESTSave then
        V2_TESTSave.reading = 0
    end
end

-- FrameUpdate saves registrations. Keep the same named function, not a
-- closure or second timer. Its timebase starts anew on each host load.
function V2_TESTFrame(now)
    local waiting = V2_TESTWaiting
    V2_TESTWaiting = nil
    if waiting and type(V2Engine) == 'table' then
        V2_TESTDispatch(V2Engine, waiting.onward, V2_TESTAfterLoad)
        return
    end
    local saved = V2_TESTSave
    if not (saved and saved.reading and type(now) == 'number' and now >= saved.reading) then
        return
    end
    local initial = saved.reading == 0
    saved.reading = now + 3
    if initial then
        return
    end
    local function snapshot()
        -- This reader has no server, bridge or frame access of its own.
        local german
        if saved.ticket:match('^R19_') then
            german = require('MapScripts.V2_TESTCentral')()
        end
        local line = require('MapScripts.V2_TESTWatch')(saved, german)
        assert(V2Engine.Log('INFO', line) == true, 'no balance reading')
    end
    if not pcall(snapshot) then
        pcall(V2Engine.Log, 'INFO', 'M3 watch failed')
    end
end

function V2_TESTArm(_, onward)
    local frames = PG_Import('Libs.FrameUpdate')
    local active = frames.Get_Registered_Funcs()[V2_TESTFrame]
    assert(not V2_TESTWaiting and (not active or V2_TESTSave and V2_TESTSave.reading), 'pending load')
    if not active then
        frames.Register_Function(V2_TESTFrame)
    end
    assert(frames.Get_Registered_Funcs()[V2_TESTFrame] == true, 'not armed')
    V2_TESTWaiting = { onward = onward }
end

function V2_TESTBegin(onward)
    V2_TESTOriginalMain()
    if type(V2Engine) == 'table' then
        V2_TESTDispatch(V2Engine, onward, PG.IsLoad and V2_TESTArm or V2_TESTReceive)
    end
end

function Main()
    V2_TESTBegin(nil)
end
