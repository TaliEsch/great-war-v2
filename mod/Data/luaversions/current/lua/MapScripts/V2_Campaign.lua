-- Private 1916 Allied variant only. Keep stock Main and all its original branches.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
-- Extend this entry's instance registry before startup. Never replace an existing ID.
local instances = TGWStrategicEventManager.CampaignInstances
assert(
    instances.V2_MEMORY_1916 == nil and instances.CAMPAIGN_STRATEGIC_ALLIES_01 == 3,
    'unexpected campaign registry'
)
instances.V2_MEMORY_1916 = instances.CAMPAIGN_STRATEGIC_ALLIES_01
V2_StockMain = Main

-- Global callbacks have no captured locals. Only V2_State is mechanic save data.
---@param data V2SignalData
---@param params {kind:string}
function V2_Signal(data, params)
    if not V2_Busy and V2_State and V2_Runtime.config.enabled == true then
        V2_Busy = true
        local ok = pcall(function()
            local read, round = pcall(PGGame.Get_Campaign_Game_Round)
            V2_Runtime.hooks.receive(V2_Runtime, V2_State, read and round or nil, data, params)
        end)
        V2_Busy = false
        if not ok then
            print('V2 memory signal error')
        end
    end
end

-- Private receipt kit only. Stock expects a callable handler even for OK.
function V2_DismissReceipt() end

---@param source integer
---@param dest integer
function V2_ShowReceipt(source, dest)
    Misc.DialogBox_Display_Popup(
        'V2_front_memory_report',
        'TEXT_V2_REPORT_' .. source .. '_' .. dest,
        V2_DismissReceipt
    )
end

-- The engine restores sandbox globals, including tables inside V2_Runtime.
-- Restricted require re-evaluates the current files. Never trust restored policy.
---@return V2Runtime
function V2_LoadRuntime()
    return {
        config = require('V2.Config'),
        core = require('V2.Core'),
        store = require('V2.Store'),
        util = require('V2.Util'),
        log = require('V2.Log'),
        hooks = require('V2.Hooks'),
        modules = {
            {
                rule = require('V2.Mechanics.front_memory'),
                data = require('V2.Mechanics.front_memoryData'),
            },
        },
    }
end

function V2_Initialize()
    local saved = V2_State
    V2_State = nil
    if PG.IsLoad then
        V2_Runtime = V2_LoadRuntime()
    end
    local rt = V2_Runtime
    assert(rt.config.effects == false and rt.apply == nil, 'observer cannot write effects')
    if rt.config.enabled ~= true then
        return
    end
    if saved and not PG.IsLoad then
        V2_State = saved
        return
    end
    if rt.config.receipt then
        rt.show_receipt = V2_ShowReceipt
    end
    assert(PGGame.Get_Instance_Name() == 'V2_MEMORY_1916', 'wrong campaign instance')
    V2_State = rt.hooks.start(
        rt,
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
        print('V2 memory disabled: initialization')
    end
    V2_Busy = false
end

-- Register functions before play, not on each callback.
V2_Runtime = V2_LoadRuntime()
