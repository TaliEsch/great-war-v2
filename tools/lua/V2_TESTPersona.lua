-- Only an agreed, actual persona can select a known witness. Preserve the
-- study's protected calls; a Lua error in either invalidates activation.
local function persona(gd, params)
    local names = {
        IRON_BASTION = 'bastion',
        ELASTIC_COUNTERPUNCHER = 'elastic',
        OPERATIONAL_OPPORTUNIST = 'opportunist',
        SIEGE_BREAKER = 'siege',
    }
    if gd.V2PersonaId == params.persona_id and params.free_vision == false and params.fog_honest == true then
        return names[gd.V2PersonaId]
    end
    return nil
end

return function(strategy, ctx, params, reload, gd, emit)
    local mode = reload and 'reload' or gd.OffensiveMode == true and 'attack' or 'defend'
    local installed = pcall(strategy.install, ctx, params)
    local ready = installed and pcall(reload and strategy.rehydrate or strategy.on_init, ctx, params)
    local name = ready and persona(gd, params) or 'fault'
    emit('AI.V2_TEST_' .. mode .. '_' .. name)
    return name ~= 'fault'
end
