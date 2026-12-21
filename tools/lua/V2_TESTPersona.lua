-- A receipt module returns its distinct _ack module's value. Mere resolution
-- of the first name (P121) is not evidence of code reaching this point.
local names = {
    IRON_BASTION = 'bastion',
    ELASTIC_COUNTERPUNCHER = 'elastic',
    OPERATIONAL_OPPORTUNIST = 'opportunist',
    SIEGE_BREAKER = 'siege',
}
local M = {}

local function receipt(emit, role, outcome)
    local ok, ack = pcall(emit, 'AI.V2_TEST_' .. role .. '_' .. outcome)
    return ok and ack == true
end

local function fair(gd)
    return gd.Currency_CampaignMinimumSupplement == 0
        and gd.Currency_SpurPurchaseMinimumSupplement == 0
        and gd.Currency_TrenchPurchaseMinimumSupplement == 0
        and gd.Currency_CommunicationsTrenchPurchaseMinimumSupplement == 0
end

function M.delegate(stock, imports, emit)
    if stock and imports then
        return receipt(emit, 'delegate', 'ok')
    end
    receipt(emit, 'delegate', stock and 'fallback' or 'fault')
    return false
end

function M.fortify(gd, id, emit)
    local name = names[id]
    if
        name
        and id == gd.V2PersonaId
        and fair(gd)
        and type(gd.V2FortifyDoctrine) == 'string'
        and gd.V2FortifyDoctrine ~= ''
    then
        return receipt(emit, 'fortify', name)
    end
    receipt(emit, 'fortify', 'fault')
    return false
end

function M.stock_fortify(host, emit, attempted, ...)
    -- The stock planner would spend again. A failed spawn may have side effects.
    if attempted then
        receipt(emit, 'fortify', 'fault')
        return nil
    end
    local ok, result = pcall(host.orig_purchase_trenches, ...)
    receipt(emit, 'fortify', ok and 'fallback' or 'fault')
    if ok then
        return result
    end
end

local function honest(profile)
    return type(profile) == 'table' and profile.free_vision == false and profile.fog_honest == true
end

local function deliver(host, ctx, params, reload, gd)
    local attack = gd.OffensiveMode == true
    local expected = attack and 'v2_persona_attack' or 'v2_persona_defense'
    local strategy = host.active_strategy
    if strategy.id ~= expected or not honest(params) then
        return nil
    end
    gd.V2PersonaId = nil
    if strategy.install(ctx, params) == false then
        return nil
    end
    local start = strategy[reload and 'rehydrate' or 'on_init']
    if start(ctx, params) == false then
        return nil
    end
    local actual = host.profile()
    if
        gd.V2PersonaId == params.persona_id
        and actual.chosen_id == params.persona_id
        and honest(actual.merged)
        and fair(gd)
    then
        return names[gd.V2PersonaId]
    end
    return nil
end

local function rollback(host, ctx)
    host.disabled = true
    local strategy = host.active_strategy
    local clean = true
    if type(strategy) == 'table' and type(strategy.uninstall) == 'function' then
        clean = pcall(strategy.uninstall, ctx)
    end
    local ok = pcall(host.restore_stock_methods, host)
    host.active_strategy = nil
    return clean and ok
end

function M.activate(host, ctx, params, reload, gd, emit)
    local role = reload and 'reload' or gd.OffensiveMode == true and 'attack' or 'defend'
    host.activating = true
    local ok, name = pcall(deliver, host, ctx, params, reload, gd)
    local delivered = ok and name and receipt(emit, role, name)
    host.activating = nil
    if delivered then
        return true
    end
    local restored = rollback(host, ctx)
    restored = pcall(host.zero_supplement_cheats, gd) and restored
    gd.V2PersonaId = nil
    receipt(emit, role, restored and 'fallback' or 'fault')
    return false
end

return M
