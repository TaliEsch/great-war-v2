# Rain in Showers Weather Trial (`--TEST rain-showers`)

**Decision:** Tali, 28 Dec. Isolated private TEST kit substituting only the `<Patterns>` phase list
on `Rain_Constant` in `Data/XML/WeatherScenarios.xml` (derived at build time from pinned stock
`WeatherScenarios.xml`, never committing stock XML) with stock `Rain_Random`'s 7-phase passing-front
cycle (`CLEAR 10s -> RAIN 5s/90s/10s -> CLEAR 50s -> RAIN 10s -> CLEAR 40s`, `EmitterName =
FX_Weather_Rain_00.alo`, `RandomizePatternSelection = false`) while clamping `LightningIntensity`
to `0.0` across all phases to prevent flashing hazards. All other scenarios (`Default_Always_Clear`,
`Rain_Random`, `Rain_Constant_NoFog`, `Snow_Constant`, `Snow_Flurries_Constant`) stay byte-identical
to stock. Not included in `player_front` or base `ModConfig.xml`.

**Scope note:** This changes visual rain cadence only; map-script wet-weather gameplay states
(aircraft lockout, movement speed, artillery modifiers in `FAR_20x22_MAP_03.lua`) stay governed by
the battle script and are not claimed to toggle dynamically during dry lulls.

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST rain-showers`.
Seals four files only: manager metadata, tile art, empty `ModConfig.xml`, and
`Data/XML/WeatherScenarios.xml`.

## Play (Disposable Copy — Skirmish, NO real saves)
1. Enable **V2_TEST rain-showers** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a local **Spring** (Rain) Skirmish on a plain stock map that binds `Rain_Constant`
   (e.g., `FAR_20x22_MAP_03` / standard Hill skirmish).
3. Observe the sky and rain particles over the first **3–4 minutes** without skipping time, and
   compare against stock steady rain.
4. On a normal run, deactivate **V2_TEST rain-showers** in Mod Manager, restart once to confirm all
   mods Not Loaded, and exit cleanly (on any STOP/error, never click extra UI — follow guarded
   shutdown).

## Pass Criteria
- `WeatherScenarios.xml` loads cleanly with `0` XML or schema errors in `Mod_Log_Client0.txt` /
  `InstanceErrorLog_16000.txt`.
- Rain builds in, runs steadily for ~1.5 min, eases out into a clear dry lull (~50 s), resumes for
  a brief passing shower (~10 s), and clears again — with **zero** lightning flashes.
- Clear and Winter/Snow skirmishes behave identically to stock.
