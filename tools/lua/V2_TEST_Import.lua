-- Only the June rehearsal kit reads the earlier two-visit envelope. Replay
-- its strict manual-load check in isolation: never publish a legacy request
-- or consume the live campaign's return signal while decoding the save.
local function isolated(link)
    local values = {}
    return {
        Get_Info = link.Get_Info,
        Is_Tactical_Return = function()
            return false
        end,
        KV_Get = function(key)
            return values[key]
        end,
        KV_Set = function(key, text)
            values[key] = text
            return true
        end,
        KV_Del = function(key)
            local present = values[key] ~= nil
            values[key] = nil
            return present
        end,
    }
end

return function(env, link, saved)
    assert(saved.version == 2 and saved.ticket == 'DF_12_3', 'not the June rehearsal')
    local box = isolated(link)
    local checked = assert(env.settlement.frame(env, box, saved, true))
    local field, pair, may = env.settlement.offer(env, box, checked)
    assert(checked.prior.field == '32:2:18:1' and checked.older['32:1'].field == '32:1:17:0', 'wrong visits')
    assert(may and may.missing and not next(may.missing), 'incomplete landing')
    local book = env.ground.open(env)
    book.record(may.field, may.pair)
    book.record(field, pair)
    local state = book.save()
    assert(state.serial == 2 and env.log('DF TEST imported May 32:1 June 32:2') == true, 'incomplete import')
    return state
end
