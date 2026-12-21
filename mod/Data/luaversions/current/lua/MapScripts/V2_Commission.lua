-- Private Allied 1916 campaign only. Stock handles payment, availability and commissioning.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
V2_StockMain = Main

---@param action 'add'|'remove'
---@param region string
---@param effect string
---@return boolean?
function V2_Construction(action, region, effect)
    assert(effect == 'V2_Region_Effect_Depot_Constructing', 'wrong lock')
    if action == 'add' then
        return PGServer.Add_Strategic_Region_Effect(region, 'V2_Region_Effect_Depot_Constructing')
    end
    assert(action == 'remove', 'wrong action')
    return PGServer.Remove_Strategic_Region_Effect(region, 'V2_Region_Effect_Depot_Constructing')
end

---@return V2Runtime
function V2_LoadRuntime()
    local config = require('V2.Config')
    assert(not config.effects and not config.receipt, 'unexpected configuration')
    local hooks = require('V2.Hooks')
    hooks.bindings = {
        { 'ServerStrategicGameRoundAdvanced', 'round' },
        { 'ServerStrategicRegionOwnershipChanged', 'ownership' },
        { 'ServerStrategicObjectsBuilt', 'strategic_built' },
    }
    local data = require('V2.Mechanics.commissionData')
    config.enabled, config.effects, config.log_prefix, config.max_active = true, true, 'V2 depot ', #data.order
    return {
        config = config,
        hooks = hooks,
        log = require('V2.Log'),
        core = require('V2.Core'),
        store = require('V2.Store'),
        util = require('V2.Util'),
        apply = V2_Construction,
        modules = { { rule = require('V2.Mechanics.commission'), data = data } },
    }
end

---@param data V2SignalData
---@param params {kind:string}
function V2_Signal(data, params)
    if V2_Busy or not V2_State then
        return
    end
    V2_Busy = true
    local ok = pcall(function()
        local read, round = pcall(PGGame.Get_Campaign_Game_Round)
        V2_Runtime.hooks.receive(V2_Runtime, V2_State, read and round or nil, data, params)
    end)
    V2_Busy = false
    if not ok then
        print('V2 depot signal error')
    end
end

function V2_Initialize()
    assert(PGGame.Get_Instance_Name() == 'CAMPAIGN_STRATEGIC_ALLIES_01', 'wrong start')
    if V2_State and not PG.IsLoad then
        return
    end
    local saved = V2_State
    V2_State = nil
    if PG.IsLoad then
        V2_Runtime = V2_LoadRuntime()
    end
    V2_State = V2_Runtime.hooks.start(
        V2_Runtime,
        PGGame.Get_Campaign_Game_Round(),
        saved,
        PG.IsLoad,
        Register_Global_Signal,
        Unregister_Global_Signal,
        V2_Signal
    )
end

function Main()
    V2_Busy = true
    V2_StockMain()
    if not pcall(V2_Initialize) then
        V2_State = nil
        print('V2 depot disabled: initialization')
    end
    V2_Busy = false
end

V2_Runtime = V2_LoadRuntime()
