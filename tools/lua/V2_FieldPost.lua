-- Integrated campaign only. Never retain an engine binding, a live region or a closure.
function V2_FieldSelection(request)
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
    return tonumber(id), request
end

function V2_FieldReply(payload)
    local region, request = V2_FieldSelection(payload)
    if not region then
        return
    end
    local data = require('V2.Mechanics.depthData')
    local route = data.routes[region]
    if not route or not V2_ReturnRoute('campaign', PGGame.Get_Instance_Name()) then
        return
    end
    local state = V2_ReturnRoute('field', region)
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

-- The preview is optional. Its absence must never interfere with campaign startup.
pcall(function()
    PGGame.Register_Network_Message_Handler(V2_FieldMessage)
end)
