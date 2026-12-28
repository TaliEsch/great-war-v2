# Winter Fog Strategic Weather Trial (`--TEST winter-fog`)

**Decision:** Tali, 28 Dec. Isolated private TEST kit enabling winter Heavy Fog draws (Dec–Feb) so
winter weather is no longer always a blizzard, using stock `TGWStrategicAI.WEATHER_CHANCE_WINTER_FOG`
(`0.25`, matching Spring/Fall fog) while leaving winter storms (`STRATEGIC_REGION_EFFECT_HEAVY_STORMS`)
unused. Tactical AI, non-winter months (Mar–Nov), and tutorial weather suppression stay stock. Not
included in `player_front` or `V2_BestAI_Strategic.lua`.

## P245a · offline control

`ee3a2d13`, plain seven-file test. The extracted rule ran against build 17044257. [P88](../../workers/P88.md) supplied a December 1914 front: Verdun (19) attacking Thionville (32). The replay supplied the weather, not P88. Both regions received Heavy Fog. The January update removed both effects and put a Blizzard on Thionville only. This checks a shared weather draw and its removal, not a live weather report or an independent roll for every region.

## P245a · December 1914 to February 1915

The Allies started a fresh campaign on 28 December. Gemini verified the loaded winter rule, stock tactical AI, zero runtime Lua errors and a clean exit. Claude counted the same 11 fog and 49 snow markers as Gemini. The client drew 4 fog and 19 snow markers in December, 2 and 21 in January, then 5 and 9 in February. No rain markers. The Heavy Rain bulletin concerned artillery, not weather. Adjacent regions can share a draw, so these are not 60 independent rolls.

**What the player could see.** In December, Lille, Thionville and Longwy showed snow tooltips, and Verdun had a snow icon. January showed snow at Péronne. The icons at Lille, Thionville and Verdun cleared. No selected region showed Heavy Fog. No fog battle started. Neither the named-region check nor the balloon restriction is proved.

**Where to look next.** Gemini matched all 103 non-capital hubs by owner on the full refreshes. January’s two fog markers line up with Oudenaarde and Ghent. February’s five line up with Montdidier, Chantilly, Beauvais, Amiens and Formerie. The player did not select those regions in those months. December refreshed only 23 affected hubs, so the same method cannot identify its four regions. Mist on the map alone does not identify an effect.

No repeat. On an ordinary winter visit with this rule, use a complete refresh to pick a likely region, then read its actual tooltip. Check balloon availability only if the attack and the equipment are available.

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
