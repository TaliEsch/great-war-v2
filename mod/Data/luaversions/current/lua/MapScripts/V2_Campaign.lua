-- Private 1916 Allied variant only. Keep stock Main and all its original branches.
require('MapScripts.FAR_STRATEGIC_EVENTS_FACTION_01')
TGWStrategicEventManager.CampaignInstances.V2_MEMORY_1916 =
    TGWStrategicEventManager.CampaignInstances.CAMPAIGN_STRATEGIC_ALLIES_01
V2_StockMain = Main

-- Global callbacks have no captured locals. Only V2_State is mechanic save data.
function V2_Apply(action,region,effect)
    if action=='add' then return PGServer.Add_Strategic_Region_Effect(region,effect) end
    if action=='remove' then return PGServer.Remove_Strategic_Region_Effect(region,effect) end
end

function V2_Signal(data,params)
    if V2_State and not V2_Busy then
        V2_Busy = true
        local ok = pcall(function()
            V2_Runtime.hooks.receive(V2_Runtime,V2_State,PGGame.Get_Campaign_Game_Round(),data,params)
        end)
        V2_Busy = false
        if not ok then print('V2 memory signal error') end
    end
end

function V2_Initialize()
    local rt = V2_Runtime
    if not rt.config.enabled or (V2_State and not PG.IsLoad) then return end
    assert(PGGame.Get_Instance_Name()=='V2_MEMORY_1916')
    V2_Busy = false
    V2_State = rt.hooks.start(rt,PGGame.Get_Campaign_Game_Round(),V2_State,PG.IsLoad,
        Register_Global_Signal,Unregister_Global_Signal,V2_Signal)
end

function Main()
    V2_StockMain()
    if not pcall(V2_Initialize) then
        V2_State = nil
        print('V2 memory disabled: initialization')
    end
end

-- Load once before the engine registers functions for save/load, not on each callback.
V2_Runtime = {
    config=require('V2.Config'), core=require('V2.Core'), store=require('V2.Store'),
    util=require('V2.Util'), log=require('V2.Log'), hooks=require('V2.Hooks'), apply=V2_Apply,
    modules={{rule=require('V2.Mechanics.front_memory'),data=require('V2.Mechanics.front_memoryData')}}
}
