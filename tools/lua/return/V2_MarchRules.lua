-- Every VM loads exactly the pure kit. Never run a tactical installer in the
-- campaign. A failed stock chunk can return a string instead of throwing.
return function(link)
    local missing, count = {}, 0
    local function check(name, value, key, expected)
        count = count + 1
        local member = type(value) == 'table' and value[key]
        if not (expected == nil and type(member) == 'function' or expected ~= nil and member == expected) then
            missing[#missing + 1] = name
        end
        return value
    end
    local rt = {
        config = check('Config', require('V2.Config'), 'schema', 3),
        core = check('Core', require('V2.Core'), 'dispatch'),
        store = check('Store', require('V2.Store'), 'start'),
        util = check('Util', require('V2.Util'), 'integer'),
        log = check('Log', require('V2.Log'), 'result'),
    }
    local env = {
        rt = rt,
        util = rt.util,
        log = function(text)
            return link.Log('INFO', text)
        end,
        depth = check('depth', require('V2.Mechanics.depth'), 'id', 'depth'),
        depthData = check('depthData', require('V2.Mechanics.depthData'), 'source', 'STRATEGIC_REGION_19'),
        history = check('history', require('V2.Mechanics.history'), 'id', 'history'),
        historyData = check('historyData', require('V2.Mechanics.historyData'), 'limit', 8),
        carry = check('carry', require('V2.Mechanics.carry'), 'id', 'carry'),
        carryData = check(
            'carryData',
            require('V2.Mechanics.carryData'),
            'instance',
            'FAR_20X25_MAP_02_000_ALLIED_1916'
        ),
        ground = check('GroundBook', require('V2.V2_Front_GroundBook'), 'plan'),
        standing = check('Standing', require('V2.V2_Front_Standing'), 'resume'),
        reliefLine = check('ReliefLine', require('V2.V2_Front_ReliefLine'), 'plan'),
        book = check('FieldLedger', require('V2.FieldLedger'), 'advance'),
        frontier = check('Frontier', require('V2.Frontier'), 'cross'),
        recover = check('Recover', require('V2.Recover'), 'line'),
        push = check('Push', require('V2.Push'), 'check'),
        settlement = check('Settlement', require('V2.Settlement'), 'offer'),
        crossing = check('Crossing', require('V2.Crossing'), 'arrive'),
        survey = check('Survey', require('V2.Survey'), 'locate'),
        roster = check('Roster', require('V2.Roster'), 'trim'),
        landing = check('Landing', require('V2.Landing'), 'module', 'Landing'),
        deployment = check('Deployment', require('V2.Deployment'), 'module', 'Deployment'),
        orders = check('TurnOrders', require('V2.TurnOrders'), 'module', 'TurnOrders'),
        turn = check('Turn', require('V2.Turn'), 'strength'),
        parapet = check('parapet', require('V2.Mechanics.parapet'), 'id', 'parapet'),
        reverse = check('reverseData', require('V2.Mechanics.reverseData'), 'card', 'V2_REVERSE_PARAPET'),
        held_ground = check('held_ground', require('V2.Mechanics.held_ground'), 'id', 'held_ground'),
        held_groundData = check('held_groundData', require('V2.Mechanics.held_groundData'), 'version', 1),
        held_ground_rt = check('V2_HeldGround', require('V2.V2_HeldGround'), 'module', 'V2_HeldGround'),
    }
    local valid = #missing == 0
    local summary = valid and 'ok' or 'wrong ' .. table.concat(missing, ',')
    assert(
        env.log('DF modules ' .. (count - #missing) .. '/' .. count .. ' ' .. summary) == true,
        'modules log refused'
    )
    assert(valid, 'wrong modules')
    assert(rt.config.enabled == true and rt.config.effects == false and rt.config.receipt == false, 'wrong kit')
    return env
end
