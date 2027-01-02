-- Additive Strategic VictoryConditions relay for Mod Settings (`V2_ModSettingsStratRelay.lua`).
-- Imports unmodified stock `MapScripts.TGW_Strategic_Victory_Conditions` (adding zero new globals
-- for `SaveLoad/Functions.lua` `FunctionIndex` stability), binds `MapRelay` at script load (before
-- `PG_Load`) so fresh campaigns and post-battle `PG_Load` returns receive client `MODSETTINGS_*`
-- RPCs, and wraps stock `Main_Common` to ask `V2_BestAI_Strategic` to re-publish saved campaign
-- cheats into `v2.ai_cheats` KV on manual campaign loads (`PG.IsLoad == true`).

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

local orig_main_common = type(Main_Common) == 'function' and Main_Common or nil
if orig_main_common then
    function Main_Common(...)
        local res = orig_main_common(...)
        if type(PG) == 'table' and PG.IsLoad == true then
            MapRelay.request_ai_sync('strategic', find_strategic_ai_player, 'V2_ModSetting_Strat', RELAY_VSTATE)
        end
        return res
    end
end

MapRelay.attach('strategic', find_strategic_ai_player, 'V2_ModSetting_Strat', RELAY_VSTATE)
