-- Additive Tactical MapScript relay for Mod Settings (`V2_ModSettingsTacRelay.lua`).
-- Composes standalone (importing stock `MapScripts.FAR_20x22_MAP_03` once) OR after existing V2
-- tactical wrappers (`V2_FirstField`, `V2_MarchOrders`, `V2_ApproachOrders`, `V2_Ground_Painted`)
-- without re-importing stock or clobbering their callbacks. Forwards client `MODSETTINGS_*` RPCs
-- from this `"Server"` VM to `V2_BestAI_Tactical` via `PGServer.Send_AI_Function_Call`.

if type(MapData) ~= 'table' or type(Main_Common) ~= 'function' then
    require('MapScripts.FAR_20x22_MAP_03')
end

local MapRelay = require('ModSettings.MapRelay')
local RELAY_VSTATE = {}

local function find_tactical_ai_player()
    if type(MapData) ~= 'table' or type(MapData.SideBInfo) ~= 'table' then
        return nil
    end
    return MapData.SideBInfo.PlayerRef
end

Main_Common = MapRelay.wrap_main_common(
    Main_Common,
    'tactical',
    find_tactical_ai_player,
    'V2_BestAI_Tac_OnModSetting',
    RELAY_VSTATE
)
