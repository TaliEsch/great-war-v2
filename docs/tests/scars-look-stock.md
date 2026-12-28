# Stock Late-War Battle Scars Look (`--TEST scars-stock`)

**Decisions:** Claude 28 Dec 07:53 / 08:04 UTC; lead 28 Dec 08:03 / 08:08 / 10:33 / 10:37 UTC.
Isolated Copy 2 skirmish-only TEST kit (`V2-TEST-scars-stock-<rev>.zip`) for judging the makers'
own Late War battlefield visuals and proving that `FadeoutTime = 0` keeps real Heavy Artillery
Barrage crater surface marks at full opacity past `+180 s` in one unmodified stock battle.
Supersedes the retired Bellicourt `--TEST scars-look` kit (which is now forbidden from building
for play).

Zero custom `.TED` edits, zero custom `SpellObject`/`Attachment`/`Decoration` definitions, zero
Lua scripts, zero tank or tactical AI overrides, zero campaign or save access, and zero original
game files committed to git.

## Build
On clean reviewed master: `python3 -B -m tools.finish --TEST scars-stock`.
Four payload files are sealed (plus `REVISION.txt`, `INSTALL.md`, and `SHA256SUMS`):
- `TheGreatWar_Mod.xml` and `TheGreatWar_Mod.jpg` (Mod Manager identity `General`,
  `V2_TEST scars-stock`)
- `Data/XML/ModConfig.xml` registering only `<AdditionalSurfaceFXXMLFiles>` -> `V2_TESTScarsSurfaceFX.xml`
- `Data/XML/V2_TESTScarsSurfaceFX.xml` (generated at build time from verified stock XML): modifies
  strictly **1** event — `SURFACEFX_Alt_Generic_Artillrey` — copying the complete stock `DEFAULT`
  `<Value>` block (`FX_Artillery_MD_00.alo`, `FX_Artillery_MD_01.alo`, `ParticleMinEnergy=1`,
  `Shadowblob_Bump_Crater_01`, `Intensity=0.7`, `Size=250`, `SizeVariation=100`,
  `IsRandomlyRotated=true`, `IgnoreFOW=true`) and changing only `<FadeoutTime>60</FadeoutTime>`
  to `<FadeoutTime>0</FadeoutTime>`.

### Why Strictly One Surface Event
Stock `Artillery_Cast_Ability_Generators.xml` defines 8 artillery `SurfaceFXEventClass` events
across 5 generators (2 Heavy, +2 Light, +2 Rolling, +1 Air Burst, +1 Siege). This trial runs
**Clear Summer** (`TacticalMuddyGround` is inactive — only `Region_Event_Rainy_Season_Player_Effect`
applies it) and fires **one Heavy Artillery Barrage** (`UNIVERSAL_Artillery_Area_Barrage_Ability` ->
`Artillery_Area_Barrage_Explosion_Damage_Effect_Generator`), which exercises only `Entry9` ->
`Artillery_Default_Explosion_Visual_Effect` -> `SURFACEFX_Alt_Generic_Artillrey`.

### Engine Persistence & Player-Release Capacity Note
Offline verification on build 17044257 confirms `<FadeoutTime>0</FadeoutTime>` is parsed without
clamping, skips opacity fade, and skips expiration so the mark stays at full opacity for the whole
battle. Terrain blob storage has no global count cap (only an opt-in per-material 7-blob local
overlap limit that stock `Shadowblob_Bump_Crater_01` leaves disabled). Uncapped global storage is
acceptable for this single bounded look only, **not** for player release: the player implementation
must bound long-battle mark counts (e.g., enabling the stock overlap limit plus a long finite life
or a client total cap) and measure frame time under heavy shelling before release.

## Play (Disposable Copy 2 — One Cold Skirmish Launch, NO Campaign, NO Saves)
1. Enable **V2_TEST scars-stock** alone in Mod Manager and restart once; verify sole Loaded.
2. Start a local Skirmish on unmodified stock **`FAR_30X22_MAP_01`** (**RIVER AND FIELDS**,
   **Late War** -> `FAR_30X22_MAP_01_1918.TED`), **Allies** (`Faction1`), **Clear Summer** (not
   Rain), Tech Level 2.
   - `FAR_30X22_MAP_01_1918.TED` (`993 x 745`, `40 u/cell`, `X in [-19860, 19860]`,
     `Y in [-14900, 14900]`) is **North-vs-South** with No Man's Land running East-West along
     `Y ~ 0` and clean rears near `Y ~ +-8000`.
   - Landmarks on the player's own bank are revealed immediately during **Deployment** (before
     `Begin`, zero enemy fire). For any forward or No Man's Land landmark under Fog of War, raise a
     stock **Observation Balloon** trench spur on a friendly forward trench (natively unlocked at
     Tech Level 2) and/or use a stock **Recon/Fighter** air pass or advance an **Infantry** company
     after `Begin`.
3. Capture **uncropped** originals at **normal command height, halfway zoom, and close zoom**
   (cursor clear, no unit selection box where possible). **Priority for Tali (capture FIRST at
   normal play height in Deployment before Begin or firing — both sides of each contrast inside one
   single frame, pairing close originals where available):**
   - **Contrast 1 — Churned ground directly NEXT TO clean ground (single normal frame):**
     - **South bank (`Y < 0`):** primary `(4400, -6600)` (north half `37%` cratered + `645 u`
       sculpted bowls directly above clean south `wt_fields_00` `<2%` crater; landmarks:
       `P_TELEPHONE_POLE_01` line at `(5297, -6406)` / `(4301, -5385)` and `d_crater_07_light` at
       `(4235, -6738)`); East-South alternative `(8400, -4600)` beside barn `P_FARMS_BARM_00`
       `(9724, -4208)` and artillery loop `(8643, -5844)`.
     - **North bank (`Y > 0`):** primary `(-7200, 6000)` (south half `33%` cratered directly below
       `80%` clean `wt_fields_00_dry` `0%` crater; landmarks: farm cart `P_FARMS_CART_00` at
       `(-6620, 5696)` and artillery loop `(-6397, 6644)`); North-Center alternative `(-3600, 8800)`
       beside ruined farmhouse `P_FARMS_HOUSE_04_RUIN_B` `(-3038, 9242)`.
   - **Contrast 2 — Damaged/dead wood directly NEXT TO living whole wood (single normal frame):**
     - **South bank (`Y < 0`):** primary `(-7184, -7366)` (`8` living trees west of `9` dead trees,
       `899 u` apart; landmark: wrecked artillery `P_WRECK_UK_ARTILLERY_00` at `(-6656, -7791)`);
       South-Center alternative `(854, -7202)` (`12` living west of `7` dead) beside ruined
       farmhouse `P_FARMS_HOUSE_04_RUIN_B` `(1955, -7310)`.
     - **North bank (`Y > 0`):** primary `(-8808, 5200)` (`3` living trees SE of `2` dead trees,
       `644 u` apart; landmarks: `P_GERMAN_CORPSES_GROUP_00` `(-9433, 5352)` and French tank wreck
       `P_WRECK_FR_TANK_00` `(-8863, 3810)`); forward alternative if revealed `(6034, 2756)` (`8`
       living north of `6` dead, `671 u` apart, due north of `P_WRECK_UK_TANK_00` `(5906, 1085)`).
   - Then capture isolated items `(a)`–`(d)`:
   - **(a) Bodies (German body groups + single British bodies; British body groups explicitly `not assessed`):**
     - `P_GERMAN_CORPSES_GROUP_00` (5 placed): South `(-2710, -5861)`, `(-1655, -4886)`; North
       `(-9433, 5352)`, `(10744, 3651)`.
     - Single `PR_CORPSE_UK_01..04` (57 placed): South `(-1907, -5851)`, `(-1387, -4931)`,
       `(-6318, -7012)`, `(-10318, -7483)`; North `(-7357, 6478)`, `(-7959, 6567)`, `(-3217, 6506)`.
     - **Privacy & gore rule:** keep every screenshot containing bodies strictly private (never
       commit or post publicly). Flag any piece showing explicit gore, open wounds, or torn bodies
       so it is excluded from our approved asset list.
   - **(b) Tank wrecks & shell cases:**
     - Tank wrecks: `P_WRECK_FR_TANK_00` South `(4045, -4087)`, `(5292, -4708)` or North
       `(-8863, 3810)`; `P_WRECK_UK_TANK_00..02` `(-3337, -875)`, `(-3806, 498)`, `(5906, 1085)`;
       `P_WRECK_GE_TANK_00` `(3395, -909)`.
     - Shell cases (`ARTY SHELL CASE PILE 00..02`, 17 placed): West forward artillery pits
       `(-11931..-9869, 1202..1594)` alongside `P_WRECK_UK_ARTILLERY_00`
       `(-12868..-10785, 1684..1796)`.
   - **(c) Broken poles & dead woods:**
     - Broken poles (`P_TELEPHONE_POLE_01_BROKEN_B/C`): South `(-4119, -2426)`, `(-1985, -2877)`,
       `(1116, -3302)`, `(2716, -4329)`; West `(-9245, 33)`, `(-8449, -569)`.
     - Dead woods (`P_TREE_DEAD_GROUP_04/14` + `P_TREE_DEAD_03/04/09`): South `(-830, -4278)`,
       `(1009, -5645)`, `(-1866, -2319)`; West `(-8858, -1261)`.
   - **(d) Stock crater decals & real sculpted crater bowls:**
     - Tag-16 `d_crater_*` decals (22 placed): South `(-10323, -9951)` (size `725`, `d_crater_09`),
       `(5000, -8723)` (`400`), `(6316, -4530)` (`300`, `d_crater_06`); North `(3212, 8612)` (`450`).
     - Real 1918 sculpted heightmap bowls (`1,000-1,593 u` depressed vs 1914): South `(-4700, -4820)`,
       `(-620, -2740)`, `(6380, -2820)`; West-North `(-11420, 3180)`, `(-12500, 1540)`; Center
       `(-3180, 820)`.
   - **(e) Clean ground -> ONE Heavy Artillery Barrage -> `+180 s` (same fixed camera):**
     - Clean flat dry `wt_fields_00` parcels (`0%` crater texture, `0` height diff vs 1914): South
       rear `(8000, -8000)` or `(6000, -9000)`; North rear `(4000, 6000)` or `(-7000, 7000)`.
     - During Deployment, place 1 stock **Heavy Artillery** battery (natively carried by default
       Allied Infantry/Artillery templates — not Light or Siege Artillery; `CurrencyTactical=8` vs
       `8,000-24,000` Skirmish supply, `MinRange=2500`, `MaxRange=20000`, `ArcRange=140 deg`,
       `ExpirationSeconds=20`) at least `3,000 u` behind the chosen clean field facing forward, with
       no friendly troops in the impact area.
     - After `Begin`, fix the camera over the clean parcel (cursor clear) and capture **before**
       firing. Cast **one Heavy Artillery Barrage** (`UNIVERSAL_Artillery_Area_Barrage_Ability` —
       Heavy Barrage, not Rolling Barrage or Air Burst) onto
       that parcel, capture **right after** the 20 s barrage finishes (`~+25 s`), and keep the exact
       same camera through **`>= +180 s`** after the last shell impact (3x stock 60 s fadeout) to
       capture the persistence shot.
4. On a normal finish, return to Main Menu, deactivate **V2_TEST scars-stock** in Mod Manager, allow
   the normal restart to confirm all mods Not Loaded (`EnabledModCount=0`), and exit cleanly. On any
   STOP, error dialog, or unexpected exit, flush `STOP` immediately with **zero** further UI clicks.

## Pass Criteria
- `V2_TESTScarsSurfaceFX.xml` loads with `0` XML/schema errors in `Mod_Log_Client0.txt` /
  `InstanceErrorLog_16000.txt`.
- Uncropped normal / halfway / close originals cover `(a)` through `(d)` on `FAR_30X22_MAP_01` Late
  War (with British body groups explicitly reported `not assessed`, body shots kept strictly private,
  and any explicit gore flagged and excluded).
- Same-camera `(e)` sequence proves clean dry ground before the Heavy Barrage, fresh
  `Shadowblob_Bump_Crater_01` marks immediately after the barrage, and the same marks still visible
  at full opacity at `>= +180 s` after the final impact.

## Result — P240b (28 Dec 2026)
- **Setup & hygiene (`PASS`):** Disposable Copy 2 (`1280x720` fullscreen, all six detail settings
  Ultra High, FSR 1.0 off, GTX 1660 SUPER, DX11; original PNGs kept strictly private). Sealed
  4-file `V2_TEST scars-stock` archive (`ecac1fc2`, ZIP `1989f75d`, neutral server-8 `91c3265a`
  with `log_only=1` and no client extension) activated alone via ordinary Mod Manager reload,
  launched unmodified `RIVER AND FIELDS` (`FAR_30X22_MAP_01_1918`), Allies, Late War, Clear Summer
  (`0` XML/schema/asset errors across `Mod_Log_Client0.txt`, `InstanceServerErrorLog_Client0.txt`,
  `InstanceErrorLog_16000.txt`, and `LogFileErrors_0.txt`), deactivated cleanly via ordinary
  reload (`EnabledModCount=0`), and restored both copies to verified `STOCK`.
- **Deployment stock-ground originals before firing:**
  - **Both priority normal-height contrasts (`PASS`):** `04e_south_mid_fallen.png` frames churned
    cratered ground directly next to clean green grass **and** dead/stripped tree trunks directly
    next to whole leafy trees in one normal-height frame, alongside sculpted crater bowls (plus a
    deep water-filled sculpted bowl beside an intact farm in `04d_south_west_gun.png`). Zero
    explicit gore observed or flagged.
  - **Remaining items & zooms (`OPEN`):** Fallen soldiers (`(a)`, British body groups not
    assessed), tank wrecks/shell cases, broken poles, and all halfway/close zooms were not
    captured (`KP_Add` produced no zoom change).
- **Single Heavy Artillery Barrage & persistence:**
  - **Event & fresh marks (`PASS`):** One `COMPANY_ARTY_BRITISH_HEAVY` cast of `PRECISION BARRAGE`
    (`UNIVERSAL_Artillery_Area_Barrage_Ability`, cost `8`, Clear Summer
    `SURFACEFX_Alt_Generic_Artillrey`) landed `33` shells (`13:57:10.240–13:57:28.838 UTC`) on an
    empty dry wheatfield (`06a_clean_before.png`), leaving crisp `Shadowblob_Bump_Crater_01` marks
    in `07a_fresh_after.png` (`+44.5 s` wall-clock after final shell / `+63.1 s` after first shell).
  - **Stock 60 s fadeout abolished (`+141.2 s` wall-clock past final shell):** On the unchanged
    camera view (`07b_plus65s.png`, `13:59:50.062 UTC`, `+141.2 s` after final shell / `+159.8 s`
    after first shell, with unpaused battle progress confirmed by HQ capture, battery loss, and
    cloud-shadow drift), every crater mark from `07a` remained sharp and visually undiminished.
  - **Strict `>= 180` unpaused battle-seconds (`OPEN`, no repeat):** Match ended in `ROUT!`
    (`07c_plus157s.png`, `14:01:21.901 UTC`) before `180 s` elapsed and the HUD battle clock stayed
    at `18:53` on the contested capture point; no `>= 180 s` claim is inferred from wall time.
- **Look note:** Compared to the sculpted churned terrain of `04e`, the flat dynamic
  `Shadowblob_Bump_Crater_01` marks read as dark, round, stamped circles on flat wheatfield. The
  owner saw both private originals again and chose picture 1 at 15:18 UTC on 28 Dec.
- **[Decision](../../OWNER-DECISIONS.md#active-rules):** Build the churned patches and broken woods
  where the fighting was, with single holes only at the edges. This permits the save and client
  work, not a claim that these marks already persist. The fallen, wrecks and crosses need separate
  pictures and approval before work starts.
