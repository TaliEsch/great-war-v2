-- Additive Strategic VictoryConditions relay for Mod Settings (`V2_ModSettingsStratRelay.lua`).
-- Wraps unmodified stock `MapScripts.TGW_Strategic_Victory_Conditions` (separate from
-- `FAR_STRATEGIC_EVENTS_FACTION_01` and March adapters) and forwards client `MODSETTINGS_*`
-- RPCs from this `"Server"` VM to `V2_BestAI_Strategic` via `PGServer.Send_AI_Function_Call`.

if type(VictoryData) ~= 'table' or type(Main_Common) ~= 'function' then
    require('MapScripts.TGW_Strategic_Victory_Conditions')
end

local MapRelay = require('ModSettings.MapRelay')
local RELAY_VSTATE = {}

local function find_strategic_ai_player()
    if type(VictoryData) ~= 'table' then
        return nil
    end
    if VictoryData.GermanPlayerIsAI == true and VictoryData.GermanPlayer ~= nil then
        return VictoryData.GermanPlayer
    end
    if VictoryData.AlliedPlayerIsAI == true and VictoryData.AlliedPlayer ~= nil then
        return VictoryData.AlliedPlayer
    end
    return nil
end

Main_Common = MapRelay.wrap_main_common(
    Main_Common,
    'strategic',
    find_strategic_ai_player,
    'V2_BestAI_Strat_OnModSetting',
    RELAY_VSTATE
)
