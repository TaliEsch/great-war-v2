-- Private campaign kit. No hooks or game bindings; each call is a fresh runtime.
return function(link)
    local rt = {
        config = require('V2.Config'),
        core = require('V2.Core'),
        store = require('V2.Store'),
        util = require('V2.Util'),
        log = require('V2.Log'),
    }
    assert(rt.config.enabled == true and rt.config.effects == false and rt.config.receipt == false, 'wrong kit')
    return {
        rt = rt,
        util = rt.util,
        log = function(text)
            return link.Log('INFO', text)
        end,
        depth = require('V2.Mechanics.depth'),
        depthData = require('V2.Mechanics.depthData'),
        history = require('V2.Mechanics.history'),
        historyData = require('V2.Mechanics.historyData'),
        carry = require('V2.Mechanics.carry'),
        carryData = require('V2.Mechanics.carryData'),
        book = require('V2.History'),
        frontier = require('V2.Frontier'),
        recover = require('V2.Recover'),
        push = require('V2.Push'),
        settlement = require('V2.Settlement'),
        crossing = require('V2.Crossing'),
    }
end
