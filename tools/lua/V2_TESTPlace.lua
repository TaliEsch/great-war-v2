-- C3 is deliberately one unoccupied, full-health Basic. Never compensate for a debit,
-- retry a placement, or treat the returned handle as evidence of its final position.
local function log(link, text)
    assert(link.Log('INFO', 'C3 ' .. text) == true, 'missing reading')
end

local function preview(link)
    local ticket = link.KV_Get('c3.ticket')
    assert(type(ticket) == 'string' and #ticket <= 32 and ticket:match('^R32_[1-9]%d*$'), 'missing ticket')
    assert(link.KV_Del('c3.ticket') == true, 'consumed')
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    local rule = runtime.modules[1].rule
    local function read(key)
        local text = link.KV_Get(key)
        assert(link.KV_Del(key) == true, 'lost report')
        return rule.decode(text, ticket, cfg, runtime.util)
    end
    local target = rule.witness(read('c3.first'), read('c3.last'), cfg, runtime.util)
    log(link, 'source ' .. ticket .. ' ' .. target.line)
    return target, rule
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
    local funds = amount(a)
    return funds .. '/' .. amount(b), a, tonumber(funds)
end

local function scan(link, read, target, phase, rule)
    local seen, names, connectors = {}, {}, 0
    local west, east = 0, 0
    local found
    local function visit(_, name, x, y, hq)
        if hq then
            seen[hq] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        else
            names[name] = (names[name] or 0) + 1
            if name:match('^TRENCH_CONNECTOR_') then
                connectors = connectors + 1
                -- The isolated straight Basic must have one end on each side, not two at one end.
                if math.abs(y - target.y) <= 1 then
                    if math.abs(x - target.x + 960) <= 1 then
                        west = west + 1
                    end
                    if math.abs(x - target.x - 960) <= 1 then
                        east = east + 1
                    end
                end
                log(link, phase .. ' ' .. name .. string.format(' %.17g %.17g', x, y))
            end
            -- Refuse even an unfamiliar building close enough to obstruct either end.
            if phase == 'early' then
                assert((x - target.x) ^ 2 + (y - target.y) ^ 2 > 1800 ^ 2, 'obstruction')
            end
        end
    end
    local function observe(id, tag, x, y, angle, side, flags)
        if phase == 'early' then
            error('old firing trench')
        end
        if (x - target.x) ^ 2 + (y - target.y) ^ 2 < 100 ^ 2 then
            assert(not found, 'two candidates')
            local hp, maximum = link.Get_Object_Health(id)
            found = rule.row(id, tag, side, flags, link.Get_Trench_Occupied(id), x, y, angle, hp, maximum)
        end
    end
    local result = read(-20000, 20000, true, visit, observe)
    assert(result:sub(1, 1) ~= '?' and seen.P == '-7660,-8380' and seen.G == '4820,10820', 'invalid layout')
    log(link, phase .. ' hq=2 sockets=' .. connectors .. ' work=' .. (found or 'none'))
    if phase == 'early' then
        for name, count in pairs(names) do
            log(link, 'early type ' .. name .. ' ' .. count)
            if name:find('TRENCH', 1, true) or name:find('WIRE', 1, true) or name:find('FORT_GUN', 1, true) then
                assert(name == 'TRENCH_CONNECTOR_01_02' or name == 'TRENCH_CONNECTOR_01_05', 'old work')
            end
        end
        assert(names.TRENCH_CONNECTOR_01_02 == 2 and names.TRENCH_CONNECTOR_01_05 == 2, 'not four HQ ends')
    end
    return found, connectors == 6 and west == 1 and east == 1
end

local function place(link, read, wound)
    local target, rule = preview(link)
    assert((target.hp < 800) == (wound ~= nil), 'wrong damage control')
    local before, a = balances()
    scan(link, read, target, 'early', rule)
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
    local observedY = target.y
    local function verify(phase, flags, hp)
        local actual, sockets = scan(link, read, target, phase, rule)
        local after = balances()
        log(link, phase .. ' supply=' .. after)
        assert(type(id) == 'number' and id > 0 and id ~= 32767 and (not why or why == ''), 'request rejected')
        -- In P108i the fixed-point centre landed one Y step south of the request.
        -- Only that measured pair is allowed, and all later samples must match it exactly.
        if phase == 'pristine' and target.y == -7580.0078125 then
            local prior = rule.row(id, 'B', 'F1', '001', false, target.x, -7580.015625, target.angle, 800, 800)
            if prior == actual then
                observedY = -7580.015625
                log(link, 'pristine P108i Y=-7580.015625')
            end
        end
        local expected = rule.row(id, 'B', 'F1', flags, false, target.x, observedY, target.angle, hp, 800)
        assert(actual == expected and after == before and sockets, 'not an exact transfer')
        log(link, phase .. ' exact')
    end
    if wound then
        -- Never touch a nudge, a charged placement or a different object.
        verify('pristine', '001', 800)
        wound('restore', id, target.hp)
    end
    local function survey()
        verify('order', target.flags, target.hp)
        local pair, player, funds = balances()
        assert(pair == before and player == a and funds, 'stale order')
        return funds, a, id, target, observedY
    end
    return function(phase)
        verify(phase, target.flags, target.hp)
        return survey
    end
end

return function(read, wound, prompt)
    local fill, objective = FillTrenchDataByInstance, SetObjectiveText
    local attempted, inspect = false, nil
    local function measure(phase)
        if not inspect then
            return
        end
        local ok, survey = pcall(inspect, phase)
        if ok then
            return survey
        end
        pcall(V2Engine.Log, 'INFO', 'C3 ' .. phase .. ' mismatch')
    end
    function FillTrenchDataByInstance()
        fill()
        if attempted or type(V2Engine) ~= 'table' then
            return
        end
        attempted = true
        local ok, check = pcall(place, V2Engine, read, wound)
        if not ok then
            pcall(V2Engine.Log, 'INFO', 'C3 placement failed')
            return
        end
        inspect = check
        if not measure('immediate') then
            prompt = nil
        end
    end
    local function after(...)
        if inspect then
            local survey = measure('deploy')
            inspect = nil
            if survey and prompt then
                pcall(prompt, survey)
            end
        end
        return ...
    end
    function SetObjectiveText(...)
        return after(objective(...))
    end
end
