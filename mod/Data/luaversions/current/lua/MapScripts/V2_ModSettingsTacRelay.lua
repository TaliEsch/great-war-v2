-- Additive Tactical MapScript relay for Mod Settings (`V2_ModSettingsTacRelay.lua`).
-- Composes standalone (importing stock `MapScripts.FAR_20x22_MAP_03` once) OR after existing V2
-- tactical wrappers (`V2_FirstField`, `V2_MarchOrders`, `V2_ApproachOrders`, `V2_Ground_Painted`)
-- without re-importing stock or replacing `Main_Common` or any prior callbacks. Binds `MapRelay`
-- at script load and forwards client `MODSETTINGS_*` RPCs to `V2_BestAI_Tactical`.

if type(MapData) ~= 'table' then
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

MapRelay.attach('tactical', find_tactical_ai_player, 'V2_ModSetting_Tac', RELAY_VSTATE)
