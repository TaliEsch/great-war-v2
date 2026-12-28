# Copy 2 Combined Late-War Bellicourt Look Test (`scars-look` / `P240a`)

Isolated Copy 2 skirmish-only TEST kit (`V2-TEST-scars-look-<rev>.zip`, exact 42-file closed allowlist) over the pinned Bellicourt skirmish (`V2_BELLICOURT_00`, late-war tech, human **Allies [WEST]** vs AI **Central Powers [EAST]**, zero campaign or save access, zero strategic AI, zero cheats bridge, zero Over the Top mod, zero client DLLs). Sealed offline via `python3 -m tools.finish --TEST scars-look`.

**Server only.** Use the eight server files with the checked-in `bridge.spec` and `carryover.spec` both at `log_only=1`. The host refuses mixed modes. Logging and registration of the before-cache callback are available without live writes. Check the actual receipts: registering a callback does not prove the skirmish triggered it.

## 28 December · stop on the loading screen

Do not launch this kit again. Drop the spell objects and timed placement. Use an existing late-war battlefield for the next comparison. Its damage setting and the units available are separate choices. The earlier instructions below describe intended observations, not results.

On `e513eb9d` the player activated the General mod alone and chose the Allies, Summer and the Infantry template. **Destruction Level** stayed at **Early War** after both arrows. Do not use that label as evidence of the technology available in battle. The start at 07:34:14 UTC led to an error dialog, not a deployment view. The last original is `04_battle_load.png` at 07:34:53. Tester2 logged STOP at 07:35:02, left the dialog alone and closed through the guard. Zero programs remained at 07:37:12. There is no ground, tank, AI or frame-rate observation.

The server loaded the bridge, both script hosts and the 18 tactical scripts. At 07:34:23.631, after the ready message, it logged the creation of `V2_TEST_SCAR_SPELL_BELT` (object 55). The last record starts network initialisation for that object (6366). The client stayed at 90% and retried contact. This identifies the last recorded operation, not the failing instruction. The campaign has neither this object nor the scene script. The shared tank changes affect nine existing tanks. None had spawned.

The build files and settings were restored, but one mod remained enabled in the isolated test profile. At 07:51 UTC Claude confirmed a one-time guarded repair. Only the Mods section changed, back to its previous zero count. Settings stayed identical. Both copies were closed and stock. Check the enabled count on withdrawal, not just the files.

## Next comparison · ordinary shell fire

Use **French Countryside, Late War** (`FAR_30X22_MAP_01`) once. Keep its own ground, units and orders. Only change the surface events the chosen barrage actually fires. No scripted placements, map edits, AI or tank changes.

Photograph the German groups and single British bodies, wrecks and shell cases, broken poles and dead trees, flat crater marks and sculpted craters. No British groups on this field. Keep pictures private and exclude anything showing explicit gore from the proposed set. At normal distance, halfway in and close, compare clear ground before an ordinary barrage, immediately after and at the same angle three minutes later. Before a normal exit, switch the mod off and confirm it is no longer loaded. On error stop instead, without another click.

The offline reading of build 17044257 is that zero fade time stops both fading and expiry. There is no general limit on the number of marks. Use zero only for this short comparison. Visibility in one battle is not persistence. Tali reviews the pictures before work on saving or drawing marks resumes.

## Retired scene · how to interpret the log

Keep the two failure stages separate. The [grid comparison](sector-preview.md) loaded this field under different conditions. The look kit adds XML at load. Only after the tactical preparation event does the [wrapper](../../tools/lua/V2_TESTScarsLook.lua) schedule its first scene, two seconds later. Its scene count follows the entire batch. A missing count alone cannot tell us whether creation started. Do not infer a missing asset, a failed AI or a healthy client from a server attachment.

## Purpose
Combines the Battle Scars visual/engine questions (`flags/SCARS-PLAN.md`), stock `#960` tank visual fixes (`V2_TankArmorSupport.xml`), and incidental stock late-war tactical AI specialist observations (`V2_BestAI_Tactical.lua` + `V2_AI_UnitTraits.lua` bound via `AIDefaultPersonalities.xml` `Balanced` with stock `BalancedStrategic` untouched) in **one cold Copy 2 launch** before any save or client DLL scar code is built. All placed scars, wood props, fallen soldiers, and debris are **framed look-test candidates only** — neither recorded from live combat nor persisted across battles:

1. **Match 1 — Clear Summer, Scars Scene BEFORE Firing (Primary — Never Drop or Delay):**
   - On `Faction1` (Allies WEST human), `V2_TESTScarsLook.lua` mirrors the showcase onto the Allied WEST bank centered at `(-2800, 3400)` (`1,980 u` east of Allied trenches at `X = -4780`, check sight before judging the scene, especially east of the deployment line): 18 silent stock-material `SpellObject` ground patches (`Shadowblob_Strategic_Map_Frontline_Craters`, `Shadowblob_Bump_Crater_Mud_00`, `Shadowblob_Bump_Crater_01`, `Shadowblob_Generic_Scortch_Mark`, `<FadeoutTime>0</FadeoutTime>`), shelled wood edge (3 living seasonal `EnvironmentAssetNames` `Attachment` clusters + 5 destroyed/dead wood props), 6 sober fallen soldiers (3-man cluster + 3 sparse, `Attachment` with `TrackPassability=False` — never `Decoration`), and surround debris (tank wreck, shell cases, broken poles).
   - Capture BOTH **normal play camera** and **close zoom** before any shots are fired (strictly private — **never publish screenshots containing fallen soldiers**). If fog obscures the scene, record it and try ordinary friendly sight without firing. Check the same patch immediately after **Begin**, before firing.
2. **Match 1 — Clear Summer, Stock `#960` Tank Visuals (`V2_TankArmorSupport.xml`):**
   - Deploy `COMPANY_Tank_American_FT` (`#960` narrow-track + weather fix) and `COMPANY_Tank_French_FT` (stock control) at separate sites along the same front (keep sight circles clear of friendly overlap and record each site for winter), plus `COMPANY_Tank_British_M4_F` (Female Mk IV panel icon) and a British Mk IV beside the FT for track-width comparison.
3. **Match 1 — Clear Summer, Q1 + Q4 Barrage Marks + Incidental Stock AI Traits:**
   - Place one normal Allied Heavy Artillery battery (`Trench_Artillery_Company_British_00`, zero new units) in Allied WEST rear near `(-7600, 3400)` facing east (`4,800 u` from `(-2800, 4400)`). After Begin and after scars shots are secured, cast one Heavy Barrage (`UNIVERSAL_Artillery_Area_Barrage_Ability`, `3.0 s` to first impact, `20 s` duration) onto the showcase wood edge near `(-2800, 4400)`. Label an actual strike only with matching log and screenshot evidence; verify marks stay visible past `t + 180 s` (`<FadeoutTime>0</FadeoutTime>` on all 6 stock artillery `SurfaceFXEventClass` events) and inspect `SCARS LOOK sig ...` (bound only at Begin with per-type capping) for Q4 `ServerObjectCreationEvent` coverage.
   - Record UTC timestamps and screenshots for whichever of the 3 stock Central Powers AI behaviors occur naturally (`tank_target_split`, `storm_lead_assault`/`pioneer_lead_wire`, `flak_overwatch`); zero extra waits or restarts to force spawns. Leave `fire_support_overwatch` and `sniper_overwatch` unclaimed.
4. **Match 1 — Q3 Isolated Decal Tier Measurements:**
   - At `+20 s / +50 s / +80 s` after Begin, batched silent patches populate the southern open field (`y = -9600..-3600`, `300 u` grid with `150 u` stagger, clear of trenches and showcase) to step permanent decals through **100 → 250 → 450** alongside `Performance_0.txt`. Keep the framed scene and `100/250/450` tier measurements strictly separate from any real-battle FPS verdict.
5. **Match 2 — Optional Winter Blizzard Sight & Q5 Seasonal Tree Check (Same Cold Launch Only; Drop First If Short on Time):**
   - Return to Main Menu (zero second launch), start **Winter** (`map_weather_index=3`, not Rain) Bellicourt Skirmish as human Allies (WEST). Deploy `COMPANY_Tank_American_FT` and `COMPANY_Tank_French_FT` at their respective summer sites (no overlapping friendly sight circles) to compare blizzard sight-circle parity qualitatively (screenshots do not prove an exact percent), and verify `V2_TEST_Scar_Tree_Live` `EnvironmentAssetNames` Winter swap on the showcase wood edge.

## Safety & Pass Rules
- Skirmish-only and Bellicourt-only; refuses campaign, wrong instance, or missing sides cleanly without binding combat observers or blocking the battle.
- Reuses exact `TACTICAL_AI_FILES` + `V2/{Core,Store,Util}.lua` rehearsed directly from the extracted archive root (proving zero silent fallback), stock `BalancedStrategic` untouched, zero `Decoration` spawns, zero edits to `mod/`. Restore Copy 2 to verified `STOCK` after capture.
