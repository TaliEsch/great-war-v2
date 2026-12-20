-- C2: a single pre-pruning census. Never keep a reference beyond the visitor call.
local function census(link, read, rule, cfg)
    local rows, controls = {}, {}
    local function anchor(_, _, x, y, label)
        if label then
            assert(not controls[label], 'duplicate command')
            controls[label] = math.floor(x + 0.5) .. ',' .. math.floor(y + 0.5)
        end
    end
    local function record(id, tag, x, y, angle, side, flags)
        assert(#rows < cfg.limit, 'too many firing trenches')
        local hp, maximum = link.Get_Object_Health(id)
        local occupied = link.Get_Trench_Occupied(id)
        rows[#rows + 1] = rule.row(id, tag, side, flags, occupied, x, y, angle, hp, maximum)
    end
    -- Compare both rounded centres with P110, not flag ownership after the battle.
    local result = read(-20000, 20000, true, anchor, record)
    assert(
        result:sub(1, 1) ~= '?' and controls.P == '8180,-12380' and controls.G == '-7660,12420',
        'bad anchors'
    )
    return rows
end

local function collect(link, read, runtime, cfg, ticket)
    local rule = runtime.modules[1].rule
    local rows = census(link, read, rule, cfg)
    local report = {
        instance = cfg.instance,
        region = cfg.region,
        depth = cfg.depth,
        age = cfg.age,
        previous = cfg.previous,
        count = #rows,
        rows = rows,
    }
    local text = rule.encode(report, ticket, cfg, runtime.util)
    assert(link.KV_Set('c2.out', text) == true and link.KV_Get('c2.out') == text, 'handoff failed')
    assert(link.Log('INFO', 'C2 field ' .. text:match('^[^\n]+')) == true, 'missing header')
    for i, row in ipairs(rows) do
        assert(link.Log('INFO', 'C2 work ' .. i .. ' ' .. row) == true, 'missing work')
    end
end

local function arm(link, read, sides)
    local runtime, _, cfg = require('MapScripts.V2_TESTSettlement').start(require, 'carry')
    -- Finish already checked fresh campaign, human attack, exact field, region, age and count.
    assert(sides() ~= nil and Get_Instance_Name():upper() == cfg.instance, 'wrong front')
    local ticket = link.KV_Get('c2.in')
    assert(type(ticket) == 'string' and ticket:match('^R32_[1-9]%d*$') and #ticket <= 32, 'no pending battle')
    assert(link.KV_Del('c2.in') == true, 'pending battle already consumed')
    local spent = false
    local function observe()
        if spent then
            return
        end
        spent = true
        if not pcall(collect, link, read, runtime, cfg, ticket) then
            pcall(link.KV_Del, 'c2.out')
            pcall(link.Log, 'INFO', 'C2 field failed')
        end
    end
    assert(link.On_Before_Cache_Tactical(observe) == true, 'no settlement')
    link.Log('INFO', 'C2 armed ' .. ticket)
end

-- Preserve the same surrender offer as E62, even if the census cannot run.
return function(offer, read)
    return function(a, b, sides)
        if type(V2Engine) == 'table' and not pcall(arm, V2Engine, read, sides) then
            pcall(V2Engine.Log, 'INFO', 'C2 arm failed')
        end
        return offer(a, b, sides)
    end
end
