# Copy 2 Battle Scars Look Test (`scars-look`)

Isolated Copy 2 skirmish TEST kit (`V2-TEST-scars-look-<rev>.zip`) over the pinned Bellicourt skirmish (`V2_BELLICOURT_00`, Central Powers human vs Allied AI, zero campaign or save access, zero client DLL). Sealed offline via `python3 -m tools.finish --TEST scars-look`.

## Purpose
Settles the five open visual and engine questions from `flags/SCARS-PLAN.md` in **one ~10-minute Copy 2 skirmish run** before any save or client DLL code is built. All placed ground patches, wood props, fallen soldiers, and debris in this kit are **framed look-test candidates only** — neither recorded from live combat nor persisted across battles, and arming zero real campaign import or client loader:

1. **Q2 + Stock Ground Materials Look (Tali 27 Dec 13:01):** Spawns 18 silent self-destructing `SpellObject` ground patches during Pre-Battle Deployment using stock `ShadowBlobMaterials.xml` (`Shadowblob_Strategic_Map_Frontline_Craters`, `Shadowblob_Bump_Crater_Mud_00`, `Shadowblob_Bump_Crater_01`, `Shadowblob_Generic_Scortch_Mark`, `<FadeoutTime>0</FadeoutTime>`). Screenshots before and after clicking **Begin** verify whether Deployment patches render silently, survive Begin, and look convincingly churned without custom textures.
2. **Full Player-Camera Battlefield Scene (Claude 28 Dec 02:31):** Stages one cohesive scene centered at `(2800, 3400)` — clear open ground directly in front of the Central Powers line:
   - Shelled wood edge (3 living seasonal clusters transitioning into 5 stock destroyed/dead wood clusters over scorched earth),
   - Continuous churned shell belt (18 stock bump-mapped ground patches),
   - 6 sober fallen soldiers (1 small 3-man German cluster + 3 sparse fallen across the belt, using `Attachment` classification with `TrackPassability=False` — never `Decoration`),
   - Surround debris (1 German tank wreck, 2 shell-case piles, 2 broken telephone poles).
   Capture from the **normal play camera** and **once zoomed close** (for Tali's private review only — **never publish screenshots containing fallen soldiers**).
3. **Q1 + Q4 (Lasting Barrage Marks + Lua Signal Coverage):** Fire 1 stock artillery barrage onto the edge of the scene after Begin. Verify marks stay visible past `t + 180 s` (`<FadeoutTime>0</FadeoutTime>` override on `SURFACEFX_GENERIC_ARTILLERY_HIT_MD` and `SURFACEFX_ROLLING_BARRAGE_HIT`) and inspect `LogFile_0.txt` (`SCARS LOOK sig ...`) to confirm whether `ServerObjectCreationEvent` captures artillery `SpellObject`s.
4. **Q3 (Measured FPS Tiers):** After Begin (`+20 s`, `+50 s`, `+80 s`), batched silent patches populate the southern open field (`y = -9600..-3600`, clear of the northern showcase) to step cumulative permanent decals through **100 → 250 → 450**, logging exact timestamps alongside `Performance_0.txt` (`CL.RenderFrame` / `CL.GameRender`).
5. **Q5 (Seasonal Tree Check):** The 3 `V2_TEST_Scar_Tree_Live` `Attachment` clusters declare `Summer`/`Winter`/`Fall` `EnvironmentAssetNames`; a Winter skirmish launch verifies whether non-`Decoration` `Attachment` trees swap winter models.

## Safety & Pass Rules
- Skirmish-only and Bellicourt-only; refuses campaign or wrong instance cleanly without blocking the battle.
- Zero `Decoration` spawns from Lua; every coordinate stays inside playable bounds (`|x| <= 11580`, `|y| <= 12820`).
- Zero edits to `mod/` or player builds. Restore Copy 2 to verified `STOCK` after capture.
