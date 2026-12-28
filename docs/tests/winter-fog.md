# Winter Fog Strategic Weather Trial (`--TEST winter-fog`)

**Decision:** Tali, 28 Dec. Isolated private TEST kit enabling winter Heavy Fog draws (Dec–Feb) so
winter weather is no longer always a blizzard, using stock `TGWStrategicAI.WEATHER_CHANCE_WINTER_FOG`
(`0.25`, matching Spring/Fall fog) while leaving winter storms (`STRATEGIC_REGION_EFFECT_HEAVY_STORMS`)
unused. Tactical AI, non-winter months (Mar–Nov), and tutorial weather suppression stay stock. Not
included in `player_front` or `V2_BestAI_Strategic.lua`.

## P245a · offline control

`ee3a2d13`, plain seven-file test. The extracted rule ran against build 17044257. [P88](../../workers/P88.md) supplied a December 1914 front: Verdun (19) attacking Thionville (32). The replay supplied the weather, not P88. Both regions received Heavy Fog. The January update removed both effects and put a Blizzard on Thionville only. This checks a shared weather draw and its removal, not a live weather report or an independent roll for every region.

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST winter-fog`.
Seals seven files only: manager metadata, tile art, empty `ModConfig.xml`, `AIDefaultPersonalities.xml`
(binding only `BalancedStrategic` to `lua\AI\V2_TESTWinterFog.lua` while keeping `Balanced` on stock
`lua\AI\TGWAI.lua`), `V2_TESTWinterFog.lua`, and `V2/Mechanics/winter_fog{,Data}.lua`.

The TEST entry owns the named weather callback. No hooks or extra tables go into strategic AI state. The offline replay checks a fresh script environment and restores the saved callback by its global function index, then checks December draws. This is not an in-game reload result.

## Play (Plain ZIP-Only Copy — NO real saves, settings, or engine extension)
1. Enable **V2_TEST winter-fog** alone in Mod Manager and restart once if needed; verify sole Loaded.
2. Start **one natural fresh 1914 campaign** (December 1914, `month = 12`, no tutorial). Inspect
   visible frontline regions and a rear example if visible, distinguishing an explicit **Heavy Fog**
   modifier from Blizzard, snow backdrop, snowing weather, or decorative clouds.
3. Advance naturally through **February 1915 at most** if no eligible frontline Heavy Fog target is
   present yet. Do **not** reroll or restart if the draw rolls all Blizzards, do **not** run a
   separate spring/summer or tutorial start in-game, and do **not** spend, research, or force an
   opportunity.
4. If one legal attack on a Heavy Fog enemy front comes up naturally, fight one ordinary short
   battle (recording visible weather, sight modifier, and weather-based lockout tooltip such as
   Observation Balloon or aircraft if available, without waiting for a win) and return normally.
   Scoped confirmation on the campaign map is useful even if no attack is reachable.
5. Exit using the approved runner close procedure only (ordinary deactivation only where required;
   never change real settings; on any STOP/error follow guarded shutdown).

## Pass Criteria (Live vs Offline Kept Separate)
- **Clean load & zero errors:** `V2_TESTWinterFog.lua` loads cleanly with `0` runtime Lua errors in
  the actual visit logs (`InstanceLog_16000.txt` / `Mod_Log_16000.txt`), followed by clean closure
  and stock restoration.
- **Strategic Heavy Fog observation:** At least one named playable region explicitly carries
  **Heavy Fog** in Dec–Feb on uncropped originals (report Blizzard, storms, and turn-to-turn region
  changes separately; do **not** treat the offline ~25% distribution as a live pass threshold on a
  few visible regions, and do **not** retry for randomness).
- **Optional battle observation (only if an eligible attack occurs):** Report actual observed
  winter appearance, legible sight modifier, and explicit weather-based lockout (separating weather
  lockout from missing research, resources, or units) separately from stock-code expectations
  (`TacticalFOWRevealRangeDecrease` + `TacticalHeavyFogLockout`); never infer reduced range from
  haze or lockout from a grey button. Mark unobserved if no legal attack is available.
- **Offline proofs (separate from live play):** `tools/lua/test_winter_fog.lua` verifies the ~25%
  Heavy Fog / ~75% Blizzard Dec–Feb distribution, zero winter storms, Mar–Nov stock passthrough,
  tutorial suppression, and stock `UpdateWeather()` removal order.
