-- P109c. Ask about one site at a time against the unchanged second field.
-- The captured command is an anchor, never a candidate for placement.
local beach = require('MapScripts.V2_TESTBeach')
local names = {
    B = 'FIRING_TRENCH_BASIC',
    A = 'FIRING_TRENCH_ADVANCED',
    C = 'COMMUNICATION_TRENCH_TRIANGLE_TEST',
    M = 'TRENCH_SPUR_MG_GERMAN',
    T = 'TRENCH_SPUR_MORTAR_GERMAN',
    O = 'TRENCH_SPUR_OBS_BALLOON_CP',
}

local function log(link, text)
    assert(link.Log('INFO', 'C3 grid ' .. text) == true, 'missing grid receipt')
end

local function validate(ticket, again, reverse)
    local pattern = reverse and '^R19_[1-9]%d*$' or '^R32_[1-9]%d*$'
    assert(#ticket <= 32 and (again and not reverse or ticket:match(pattern)), 'invalid ticket')
end

local function packet(link, restore)
    local function take(key)
        local text = link.KV_Get(key)
        assert(link.KV_Del(key) == true and type(text) == 'string', 'missing packet')
        return text
    end
    local ticket = take('c3.ticket')
    local again = ticket:match('^R32_[1-9]%d*_B$')
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    validate(ticket, again, cfg.verdun)
    local rule, util = runtime.modules[1].rule, runtime.util
    if again then
        assert(restore and cfg.recovery and not link.KV_Get('c3.paint'), 'unexpected revisit')
        cfg = rule.second(cfg, util)
    end
    local first = rule.decode(take('c3.first'), ticket, cfg, util)
    local last = rule.decode(take('c3.last'), ticket, cfg, util)
    if again then
        local sites, moves
        if cfg.ornes then
            local june = { opening = first, report = last }
            local third = rule.third(cfg, util)
            if link.KV_Get('m3.open') then
                local label = ticket:gsub('_B$', '_C')
                local july = {
                    opening = rule.decode(take('m3.open'), label, third, util),
                    report = rule.decode(take('m3.close'), label, third, util),
                }
                sites, moves = rule.retreat(june, july, cfg, util)
                for _, work in ipairs(rule.census(july.report, third, util)) do
                    if work.tag == 'H' and work.side == 'F1' and work.hp ~= work.maximum then
                        log(link, 'command damage not replayed ' .. work.line)
                    end
                end
            else
                assert(not link.KV_Get('m3.close'), 'incomplete July')
                sites, moves = rule.advance(june, cfg, util)
                cfg = third
            end
        else
            sites, moves = rule.recover(first, last, cfg, util)
        end
        return restore(runtime, cfg, sites, moves, ticket)
    end
    if cfg.verdun then
        assert(restore and not link.KV_Get('c3.paint'), 'invalid push')
        local sites, moves = rule.southward(first, last, cfg, util)
        return restore(runtime, cfg, sites, moves, ticket)
    end
    local paint = take('c3.paint')
    if restore then
        assert(cfg.controlHP == 401.5, 'not a rebuild')
        local sites, moves = rule.march(paint, first, last, ticket, cfg, util)
        return restore(runtime, cfg, sites, moves, ticket)
    end
    assert(cfg.controlHP == 800, 'wrong survey')
    return rule.landing(paint, first, last, ticket, cfg, util)
end

local function fixture(name)
    return name == 'REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT'
        or name:match('^CAPTURE_POINT_ALLIED_0[12]$')
        or name:match('^CAPTURE_POINT_GERMAN_0[12]$')
        or name:match('^INVISIBLE_FACTORY_OBJECT_')
        or name:match('^INVISIBLE_TACTICAL_MODIFIER_OBJECT_')
end

local function grid(link, read, phase, home, north)
    local hqs, count, objects, sockets = {}, {}, {}, 0
    local function visit(id, name, x, y, command)
        if command then
            hqs[command] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        else
            count[name] = (count[name] or 0) + 1
            if name:match('^TRENCH_CONNECTOR_') then
                sockets = sockets + 1
            elseif home then
                assert(fixture(name), 'unknown structure')
            end
        end
        local row = string.format('%d %s %.17g %.17g %s', id, name, x, y, command or '-')
        log(link, phase .. ' ' .. row)
        objects[id] = row
    end
    assert(read(-20000, 20000, true, visit) == 'none', 'incomplete or occupied')
    assert(hqs.P == (home or '-7660,-8380') and hqs.G == (north or '4820,10820'), 'wrong field')
    beach.empty(link, sockets, count, log, phase)
    return objects
end

local function check(link, id, site)
    local w = site.original
    local name = assert(names[w.tag:sub(1, 1)], 'unknown pose')
    if #w.tag > 1 then
        name = name .. '_' .. w.tag:sub(2)
    end
    log(link, string.format('site %d %s %d %.17g %.17g %.17g', w.id, name, id, w.x, site.y, w.angle))
    local ok, why, code = link.Check_Structure_Placement(name, id, w.x, site.y, w.angle)
    log(link, table.concat({ 'result', w.id, tostring(ok), tostring(why), tostring(code) }, ' '))
    assert(type(ok) == 'boolean' and type(why) == 'string' and type(code) == 'number', 'API failure')
    assert(
        code == math.floor(code)
            and code >= 0
            and code < 2 ^ 32
            and why ~= ''
            and ok == (code == 0)
            and ok == (why == 'Success'),
        'invalid result'
    )
    return ok, name, why, code
end

local function ask(link, id, sites)
    local passed, refused = 0, 0
    for _, site in ipairs(sites.works) do
        if site.original.id ~= sites.command then
            if check(link, id, site) then
                passed = passed + 1
            else
                refused = refused + 1
            end
        end
    end
    assert(passed + refused > 0, 'only HQ')
    return passed, refused
end

local function measure(link, read)
    local sites = packet(link)
    local before, a, b = beach.balances()
    assert(PGGame.Is_Object_Valid(a), 'stale player')
    local id = PGGame.Get_Object_ID(a)
    assert(id and id > 0 and id ~= 32767 and id == math.floor(id), 'unknown player')
    log(link, 'before supply=' .. before)
    local original = grid(link, read, 'before')
    local complete, passed, refused = pcall(ask, link, id, sites)
    local after, first, second = beach.balances()
    log(link, 'after supply=' .. after)
    local final = grid(link, read, 'after')
    assert(before == after and a == first and b == second, 'changed balances')
    for key, row in pairs(original) do
        assert(final[key] == row, 'lost structure')
        final[key] = nil
    end
    assert(not next(final), 'extra structure')
    assert(complete, 'query failure')
    log(link, 'unchanged pass=' .. passed .. ' blocked=' .. refused)
end

return function(read, recovery, may)
    if recovery then
        return recovery(read, packet, check, grid, may)
    end
    local fill, attempted = FillTrenchDataByInstance, false
    function FillTrenchDataByInstance()
        fill()
        if not attempted and type(V2Engine) == 'table' then
            attempted = true
            if not pcall(measure, V2Engine, read) then
                pcall(V2Engine.Log, 'INFO', 'C3 grid failed')
            end
        end
    end
end
