# Winter Fog Strategic Weather Trial (`--TEST winter-fog`)

**Decision:** Tali, 28 Dec. Isolated private TEST kit enabling winter Heavy Fog draws (Dec–Feb) so
winter weather is no longer always a blizzard, using stock `TGWStrategicAI.WEATHER_CHANCE_WINTER_FOG`
(`0.25`, matching Spring/Fall fog) while leaving winter storms (`STRATEGIC_REGION_EFFECT_HEAVY_STORMS`)
unused. Tactical AI, non-winter months (Mar–Nov), and tutorial weather suppression stay stock. Not
included in `player_front` or `V2_BestAI_Strategic.lua`.

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST winter-fog`.
Seals seven files only: manager metadata, tile art, empty `ModConfig.xml`, `AIDefaultPersonalities.xml`
(binding only `BalancedStrategic` to `lua\AI\V2_TESTWinterFog.lua` while keeping `Balanced` on stock
`lua\AI\TGWAI.lua`), `V2_TESTWinterFog.lua`, and `V2/Mechanics/winter_fog{,Data}.lua`.

## Play (Disposable Copy — NO real saves)
1. Enable **V2_TEST winter-fog** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a fresh **1914 Campaign** (December 1914, `month = 12`) and inspect frontline and rear
   weather pawns across December–February turns (or restart Turn 1 if the initial draw rolls all
   Blizzards).
3. Enter a tactical battle on a December–February frontline region carrying **Heavy Fog**
   (`Strategic_Region_Effect_Heavy_Fog`).
4. End the turn and advance to the following winter turn, then check a spring/summer turn or a
   tutorial start separately.
5. On a normal run, deactivate **V2_TEST winter-fog** in Mod Manager, restart once to confirm all
   mods Not Loaded, and exit cleanly (on any STOP/error, never click extra UI — follow guarded
   shutdown).

## Pass Criteria
- `V2_TESTWinterFog.lua` loads cleanly with `0` Lua errors in `InstanceLog_16000.txt` /
  `Mod_Log_16000.txt`.
- During Dec–Feb, regions receive a mix of **Blizzard** and **Heavy Fog** (~25% fog, ~75% blizzard)
  and **zero** combat-blocking **Heavy Storms**.
- Fighting a battle in a winter **Heavy Fog** region applies fog sight reduction and aircraft
  lockout (`TacticalFOWRevealRangeDecrease` + `TacticalHeavyFogLockout`) with winter terrain visuals.
- On the next turn, the prior turn's Heavy Fog clears cleanly via stock `UpdateWeather()` removal.
- Tutorial skips weather as in stock, and non-winter months keep stock rain/fog/storm draws.
