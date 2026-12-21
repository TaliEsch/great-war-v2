-- One empty Basic or a verified straight run of three. Never compensate for a debit,
-- retry a placement, or treat the returned handle as evidence of its final position.
local function log(link, text)
    assert(link.Log('INFO', 'C3 ' .. text) == true, 'missing reading')
end

local function preview(link, links)
    local ticket = link.KV_Get('c3.ticket')
    assert(type(ticket) == 'string' and #ticket <= 32 and ticket:match('^R32_[1-9]%d*$'), 'missing ticket')
    assert(link.KV_Del('c3.ticket') == true, 'consumed')
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    local rule = runtime.modules[1].rule
    assert(cfg.connected == (links ~= nil), 'wrong link reader')
    local keycode
    local function read(key)
        local text = link.KV_Get(key)
        assert(link.KV_Del(key) == true, 'lost report')
        if links and key == 'c3.first' then
            keycode, text = text:match('^([01]:[01]/[01]:[01])\n(.*)$')
            assert(keycode and keycode:sub(1, 1) ~= keycode:sub(5, 5), 'missing contacts')
        end
        return rule.decode(text, ticket, cfg, runtime.util)
    end
    local opening, closing = read('c3.first'), read('c3.last')
    local sites = links and rule.line(opening, closing, cfg, runtime.util)
        or { rule.witness(opening, closing, cfg, runtime.util) }
    for _, site in ipairs(sites) do
        log(link, 'source ' .. ticket .. ' ' .. site.line)
    end
    local function joined(phase)
        if links then
            local actual, outside = links(phase, runtime, sites)
            local expected = phase == 'centre' and '' or phase == 'west' and keycode:sub(1, 3) or keycode
            assert(actual == expected and outside == '', 'different joints')
        end
    end
    return sites, rule, cfg.restart or cfg.connected, joined
end

local function players()
    assert(not PG.IsLoad and Get_Is_Campaign() == true and Get_Is_Human_Attacker() == true, 'not fresh')
    assert(Get_Instance_Name():upper() == 'V2_THIONVILLE_EXT_SLICE2_ALLIED_1916', 'wrong field')
    assert(
        PGServer.Get_Current_Defender_Strategic_Region() == 32
            and PGServer.Get_Current_Front_Battle_Count() == 1
            and PGServer.Get_Current_Front_Age() == 18,
        'wrong visit'
    )
    local a, b = MapData.SideAInfo.PlayerRef, MapData.SideBInfo.PlayerRef
    assert(a and b and a ~= b and Is_Player_Human(a) == true and Is_Player_Human(b) == false, 'bad players')
    assert(
        PGGame.Get_Player_Faction(a) == 'Faction1' and PGGame.Get_Player_Faction(b) == 'Faction2',
        'bad sides'
    )
    return a, b
end

local function balances()
    local a, b = players()
    local function amount(side)
        local n = PGGame.Get_Player_Supply(side)
        assert(type(n) == 'number' and n >= 0 and n <= 999999 and n == math.floor(n), 'unknown supply')
        return tostring(n)
    end
    return amount(a) .. '/' .. amount(b), a, b
end

local function sockets(baseline, ends, connectors, count)
    if not baseline then
        return connectors == 5 + count
    end
    -- P108l: more northern trenches by tick ten. Keep all original ends
    -- exactly (ID, type and centre) and allow additions only beyond Y=0.
    for id, entry in pairs(baseline) do
        local live = ends[id]
        if not live or live.name ~= entry.name or live.x ~= entry.x or live.y ~= entry.y then
            return false
        end
    end
    for id, entry in pairs(ends) do
        if not baseline[id] and entry.y <= 0 then
            return false
        end
    end
    return true
end

local function cap(ends, target, offset)
    local count = 0
    for _, item in pairs(ends) do
        if math.abs(item.y - target.y) <= 1 and math.abs(item.x - target.x - offset) <= 1 then
            count = count + 1
        end
    end
    return count == 1
end

local function empty(link, connectors, names)
    log(link, 'early hq=2 sockets=' .. connectors .. ' work=none')
    for name, total in pairs(names) do
        log(link, 'early type ' .. name .. ' ' .. total)
        if name:find('TRENCH', 1, true) or name:find('WIRE', 1, true) or name:find('FORT_GUN', 1, true) then
            assert(name == 'TRENCH_CONNECTOR_01_02' or name == 'TRENCH_CONNECTOR_01_05', 'old work')
        end
    end
    assert(names.TRENCH_CONNECTOR_01_02 == 2 and names.TRENCH_CONNECTOR_01_05 == 2, 'not four HQ ends')
end

local function record(link, rule, id, tag, x, y, angle, side, flags)
    local hp, maximum = link.Get_Object_Health(id)
    return rule.row(id, tag, side, flags, link.Get_Trench_Occupied(id), x, y, angle, hp, maximum)
end

local function scan(link, read, sites, phase, rule, baseline)
    local seen, names, connectors = {}, {}, 0
    local ends, found = {}, {}
    local function visit(id, name, x, y, hq)
        if hq then
            seen[hq] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        else
            names[name] = (names[name] or 0) + 1
            if name:match('^TRENCH_CONNECTOR_') then
                connectors = connectors + 1
                ends[id] = { name = name, x = x, y = y }
                log(link, phase .. ' ' .. name .. string.format(' %.17g %.17g id=%d', x, y, id))
            end
            -- Refuse even an unfamiliar building close enough to obstruct either end.
            if phase == 'early' then
                for _, target in ipairs(sites) do
                    assert((x - target.x) ^ 2 + (y - target.y) ^ 2 > 1800 ^ 2, 'obstruction')
                end
            end
        end
    end
    local function observe(id, tag, x, y, angle, side, flags)
        if phase == 'early' then
            error('old firing trench')
        end
        for i, target in ipairs(sites) do
            if (x - target.x) ^ 2 + (y - target.y) ^ 2 < 100 ^ 2 then
                assert(target.placed and not found[i], 'unexpected candidate')
                found[i] = record(link, rule, id, tag, x, y, angle, side, flags)
                return
            end
        end
        assert(baseline and y > 0, 'unexpected work')
    end
    local result = read(-20000, 20000, true, visit, observe)
    assert(result:sub(1, 1) ~= '?' and seen.P == '-7660,-8380' and seen.G == '4820,10820', 'invalid layout')
    local count, exact = 0, true
    for i, target in ipairs(sites) do
        if target.placed then
            count = count + 1
            exact = exact and cap(ends, target, -960) and cap(ends, target, 960)
            log(link, phase .. ' hq=2 sockets=' .. connectors .. ' work=' .. (found[i] or 'none'))
        end
    end
    if phase == 'early' then
        empty(link, connectors, names)
    end
    return found, exact and sockets(baseline, ends, connectors, count), ends
end

local function unchanged(before, after, settled)
    return after == before or settled and after:match('^%d+/') == before:match('^%d+/')
end

local function build(link, a, target, before)
    log(link, string.format('attempt %.17g %.17g %.17g supply=%s', target.x, target.y, target.angle, before))
    local ref, why = PGServer.Request_Create_Structure(
        a,
        'FIRING_TRENCH_BASIC',
        target.x,
        target.y,
        target.angle,
        false,
        true
    )
    local id = ref and PGGame.Is_Object_Valid(ref) == true and PGGame.Get_Object_ID(ref)
    local reason = type(why) == 'string' and why:sub(1, 64):gsub('[^%w _.-]', '?') or '-'
    log(link, 'reply id=' .. tostring(id) .. ' supply=' .. balances() .. ' reason=' .. reason)
    target.id, target.placed = id, true
    target.accepted = type(id) == 'number' and id > 0 and id ~= 32767 and (not why or why == '')
    return ref
end

local function check(rule, link, target, actual, damaged)
    assert(target.accepted, 'request rejected')
    if not target.observedY then
        target.observedY = target.y
        -- Only P108i's exact pair, and only on this work's first readback.
        if
            target.y == -7580.0078125
            and actual
                == rule.row(target.id, 'B', 'F1', '001', false, target.x, -7580.015625, target.angle, 800, 800)
        then
            target.observedY = -7580.015625
            log(link, 'pristine P108i Y=-7580.015625 id=' .. target.id)
        end
    end
    local flags, hp = damaged and target.flags or '001', damaged and target.hp or 800
    local expected =
        rule.row(target.id, 'B', 'F1', flags, false, target.x, target.observedY, target.angle, hp, 800)
    assert(actual == expected, 'changed work')
end

-- No callbacks or retained handles. Do not ask for another work unless
-- every prior work and every exposed socket agrees with the original line.
local function construct(link, read, sites, rule, joined, before, a)
    local refs = {}
    local function observe(...)
        return record(link, rule, ...)
    end
    for n, index in ipairs({ 2, 1, 3 }) do
        local phase = ({ 'centre', 'west', 'pristine' })[n]
        refs[index] = assert(build(link, a, sites[index], before), 'refused')
        for i, site in ipairs(sites) do
            if site.placed then
                local row = read(nil, nil, false, nil, observe, refs[i])
                log(link, phase .. ' direct work=' .. row)
                check(rule, link, site, row, false)
            end
        end
        assert(balances() == before, 'placement charged')
        joined(phase)
        log(link, phase .. ' exact')
    end
end

local function place(link, read, wound, links, allowance)
    local sites, rule, late, joined = preview(link, links)
    assert(not allowance or wound and not late, 'wrong allowance mode')
    local target = sites[links and 2 or 1]
    assert((target.hp < 800) == (wound ~= nil), 'wrong damage control')
    local before, a = balances()
    scan(link, read, sites, 'early', rule)
    local baseline
    local function verify(phase, damaged)
        local settled = (late or allowance) and phase == 'settled'
        local actual, connected, ends =
            scan(link, read, sites, phase, rule, settled and assert(baseline, 'missing baseline'))
        local after = balances()
        log(link, phase .. ' supply=' .. after)
        for i, site in ipairs(sites) do
            if site.placed then
                check(rule, link, site, actual[i], damaged)
            end
        end
        assert(connected and unchanged(before, after, settled), 'not an exact transfer')
        joined(phase)
        baseline = ends
        log(link, phase .. ' exact')
    end
    if links then
        construct(link, read, sites, rule, joined, before, a)
    else
        build(link, a, target, before)
        if wound then
            -- Never touch a nudge, a charged placement or a different object.
            verify('pristine', false)
        end
    end
    return function(phase)
        if phase == 'restore' then
            verify('ready', false)
            wound('restore', target.id, target.hp)
            verify('immediate', true)
            if allowance then
                before = allowance(balances, function(text)
                    log(link, text)
                end)
            end
            return
        end
        verify(phase, true)
    end
end

return function(read, wound, deploy, links, allowance)
    local fill, objective = FillTrenchDataByInstance, SetObjectiveText
    local attempted, inspect = false, nil
    local function measure(phase)
        if not inspect then
            return false
        end
        if not pcall(inspect, phase) then
            pcall(V2Engine.Log, 'INFO', 'C3 ' .. phase .. ' mismatch')
            return false
        end
        return true
    end
    local ready = wound and deploy(measure)
    function FillTrenchDataByInstance()
        fill()
        if attempted or type(V2Engine) ~= 'table' then
            return
        end
        attempted = true
        local ok, inspectPlacement = pcall(place, V2Engine, read, wound, links, allowance)
        if not ok then
            pcall(V2Engine.Log, 'INFO', 'C3 placement failed')
            return
        end
        inspect = inspectPlacement
        if not ready then
            measure('immediate')
        end
    end
    local function after(...)
        if ready then
            ready()
        elseif inspect then
            measure('deploy')
            inspect = nil
        end
        return ...
    end
    function SetObjectiveText(...)
        return after(objective(...))
    end
end
