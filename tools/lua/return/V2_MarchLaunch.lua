-- Only the two mapped 1916 campaigns. Stock startup and the one-shot observer still own the frame.
require('MapScripts.V2_Return')

-- Share Standing's one read port. Never save the engine object or a closure
-- over March rules. The only values on the wire are round, region, nonce and depth.
function V2_FieldReader(link)
    link.region_state = V2Engine.Get_Region_State
end

function V2_FieldReply(request)
    if type(request) ~= 'string' or #request > 24 then
        return
    end
    local round, id, serial = request:match('^([1-9]%d*):([1-9]%d*):([1-9]%d*)$')
    if not serial or #round > 6 or #id > 3 or #serial > 9 then
        return
    end
    if tonumber(round) ~= PGGame.Get_Campaign_Game_Round() then
        return
    end
    local region = tonumber(id)
    local data = require('V2.Mechanics.depthData')
    local route = data.routes[region]
    if not route or not V2_ReturnRoute('campaign', PGGame.Get_Instance_Name()) then
        return
    end
    local link = {}
    V2_FieldReader(link)
    local state = link.region_state(region)
    if type(state) ~= 'table' or state.region ~= region or state.max_stars ~= route.maximum then
        return
    end
    if type(state.depth) ~= 'number' or state.cur_stars ~= route.maximum - state.depth + 1 then
        return
    end
    local depth = require('V2.Mechanics.depth')
    if depth.preview(data, region, state.depth, route.maximum) then
        PGGame.Client_Send_Network_Message(true, 'V2_FIELD_REPLY', request .. ':' .. state.depth)
    end
end

function V2_FieldMessage(message, request)
    if message == 'V2_FIELD_REQUEST' then
        pcall(V2_FieldReply, request)
    end
end

-- No upvalues. The observer cancels again on any error, including a lost log.
function V2_ReturnRoute(phase, link, state, env, seat)
    if phase == 'campaign' then
        local seats =
            { CAMPAIGN_STRATEGIC_ALLIES_01 = 'ALLIED', CAMPAIGN_STRATEGIC_CENTRAL_POWERS_01 = 'GERMAN' }
        return seats[link]
    elseif phase == 'modules' then
        local rules = require('MapScripts.V2_MarchRules')(link)
        local clear = V2Engine.Clear_Native_Recreate_Rules
        if clear then
            link.clear = clear
            link.rule = assert(V2Engine.Set_Native_Recreate_Rule, 'missing standing rules')
            V2_FieldReader(link)
            if
                PGGame
                and PGGame.Register_Network_Message_Handler
                and link.region_state
                and rules.depthData
                and rules.depthData.fixedBanks
            then
                pcall(PGGame.Register_Network_Message_Handler, V2_FieldMessage)
            end
            rules.resume = rules.standing.resume
        end
        return rules
    elseif phase == 'reset' then
        local reset = V2Engine.Clear_Native_Recreate_Rules
        if reset then
            assert(reset() == true, 'standing reset failed')
        end
        assert(V2Engine.Set_Native_Recreate(true) == true, 'native reset failed')
        return
    end
    assert(phase == 'commit', 'wrong phase')
    if not state.prior then
        return
    end
    link.recreate = V2Engine.Set_Native_Recreate
    link.suppressed = V2Engine.Get_Native_Recreate_Suppressed
    local aim, why = env.crossing.request(true, env, link, state, seat)
    local line
    if aim then
        line = table.concat({ 'DF request', aim.side, aim.region, aim.depth, aim.previous, aim.count }, ' ')
    else
        local reason = type(why) == 'string' and why:gsub('^.-:%d+: ', ''):gsub('%c', ' ') or 'no offer'
        line = 'DF stock: ' .. reason:sub(1, 150)
    end
    assert(link.Log('INFO', line) == true, 'missing request log')
end
