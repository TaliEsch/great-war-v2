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

local function packet(link)
    local function take(key)
        local text = link.KV_Get(key)
        assert(link.KV_Del(key) == true and type(text) == 'string', 'missing packet')
        return text
    end
    local ticket = take('c3.ticket')
    assert(#ticket <= 32 and ticket:match('^R32_[1-9]%d*$'), 'invalid ticket')
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    local rule, util = runtime.modules[1].rule, runtime.util
    local first = rule.decode(take('c3.first'), ticket, cfg, util)
    local last = rule.decode(take('c3.last'), ticket, cfg, util)
    return rule.landing(take('c3.paint'), first, last, ticket, cfg, util)
end

local function grid(link, read, phase)
    local hqs, count, objects, sockets = {}, {}, {}, 0
    local function visit(id, name, x, y, command)
        if command then
            hqs[command] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        else
            count[name] = (count[name] or 0) + 1
            if name:match('^TRENCH_CONNECTOR_') then
                sockets = sockets + 1
            end
        end
        local row = string.format('%d %s %.17g %.17g %s', id, name, x, y, command or '-')
        log(link, phase .. ' ' .. row)
        objects[id] = row
    end
    assert(read(-20000, 20000, true, visit) == 'none', 'incomplete or occupied')
    assert(hqs.P == '-7660,-8380' and hqs.G == '4820,10820', 'wrong field')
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
    return ok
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

return function(read)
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
