-- Additive Strategic VictoryConditions relay for Mod Settings (`V2_ModSettingsStratRelay.lua`).
-- Imports unmodified stock `MapScripts.TGW_Strategic_Victory_Conditions` (leaving `Main_Common`
-- and all stock globals 100% untouched for `PG_Save`/`PG_Load`) and binds `MapRelay` at script
-- load (before `PG_Load`) so both fresh campaigns and post-battle `PG_Load` returns receive
-- client `MODSETTINGS_*` RPCs and forward updates to `V2_BestAI_Strategic` via `Send_AI_Function_Call`.

if type(VictoryData) ~= 'table' then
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

MapRelay.attach('strategic', find_strategic_ai_player, 'V2_ModSetting_Strat', RELAY_VSTATE)
