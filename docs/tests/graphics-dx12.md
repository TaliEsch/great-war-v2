# DX12 Graphics Comparison Trials

Private Copy 2 skirmishes with `TGWV2_ClientGraphics.dll`. P243a–c ran without mods.
[P243d](#p243d-2026-12-29) used the Mods tab to change the light during deployment.

## P243a (2026-12-28)

- **Revision / Pin:** `#1015` squash `5914bc9f29acbe433195e12bc7769ee3a9ce04ca`, 11-file
  `CLIENT_GRAPHICS_PAIR_PIN_ORDER` (`pin` `cf31c1aacffffd80d76049b585b71296445b7b0e74643a7b2d5c73017c0...`).
- **Capture settings (Copy 2 test tier):** `1280x720` fullscreen, all six detail settings
  `ULTRA HIGH`, FSR 1.0 off, NVIDIA GTX 1660 SUPER, DirectX 12 (`CommandLine.txt` managed by
  guarded Copy 2 staging). Stock local skirmish `RIVER AND FIELDS`, Allies, Late War, Summer,
  Clear, stationary deployment view before Begin.
- **Independent forensic grade (Gemini, 2026-12-28 16:27 UTC):**
  - **Grade A — Lifecycle, DX12, Hooks & Hygiene: PASS (with 1 telemetry defect).**
    `alDx12Driver::Init` succeeded on NVIDIA GPU 0 (`1280x720`, `Set_Shader_LOD: 3`, `6` `.PGSO12`
    globs, `0` `.PGSO` loads). `TGWV2_ClientGraphics.dll` armed cleanly (`armed=1 hooks=7
    log_only=0`), logged `gfx_dx12_init dxr11=0 timer=1 shaders=2 af_stock=1`, discovered live
    render-target formats `normal_rt_fmt=28` (`DXGI_FORMAT_R8G8B8A8_UNORM`) and `hdr_rt_fmt=10`
    (`DXGI_FORMAT_R16G16B16A16_FLOAT`), cleared the 3-frame battle latch (`gfx_latch_cleared
    frames=3`), ran `8,400+` frames with zero faults or device loss (`gpu_us` ~`3.7–4.2 ms` menu,
    ~`12.7–13.1 ms` deployment at ~`30 FPS`), exited normally (`CLOSED 0` at `16:22:37 UTC`), and
    withdrew byte-identically to stock (`display_compare.py`: `358 fields; IDENTICAL`).
    *Telemetry defect:* `gfx_dx12_init` and `gfx_rt_formats` logged `width=348782592 height=1280`
    because `detour_h01_init` was shifted left by one argument register (`H01` receives
    `(arg1, arg2, width, height, ...)`). Nothing in Drop 1 ON read `width`/`height`.
  - **Grade B — Toggle & Frame State: FAIL (no ON state — all 4 frames OFF).**
    All `70` `gfx_perf` lines (`frames 120..8400`) remained `state=0 pso_swaps=0 wb_applied=0
    af_16x=0` with zero toggle events. `Input_Log_0.txt` proved both `VK_SCROLL` (`0x91`) taps
    arrived as `1 ms` pulses (`16:21:22.941–.942` and `16:21:29.641–.642`), missed by once-per-frame
    (~`33 ms`) `GetAsyncKeyState(0x91)` polling.
  - **Grade C — Originals & Pixel Diff: OPEN (no ON/OFF pair; nothing sent to owner).**
    World-crop diffs across `N0->N1` (`world_mean=3.70`), `N1->N2` (`3.58`), and `N2->N3` (`4.31`)
    reflected ordinary foliage/flag animation only.
- **Follow-up fix:** Fix `detour_h01_init` to read `(r8d=width, r9d=height)` and add an opt-in
  monotonic `GetTickCount64()` timed cycle (`trial_cycle_ms=0` default in committed
  `client_graphics.spec`, fail-closed if combined with `trial_toggle_vk != 0` or `log_only=1`),
  emitting tagged `elapsed_ms`/`phase`/`stalled` receipts on every transition and next present.

## P243b (2026-12-28)

- **Revision / Pin:** `#1020` / `#1021` squash `1de0376cc85a61d80845ac70a9b8e47c8c67e5e7`,
  11-file `CLIENT_GRAPHICS_PAIR_PIN_ORDER` (`pin` `8301d12f5e4168b604e5d53b65bd228c0e2bbeb9f5d97b11230989d6b9f34e53`).
- **Capture settings (Copy 2 test tier):** `1280x720` fullscreen, all six detail settings
  `ULTRA HIGH`, FSR 1.0 off, NVIDIA GTX 1660 SUPER, DirectX 12 (`CommandLine.txt` managed by
  guarded Copy 2 staging). Stock local skirmish `RIVER AND FIELDS` (`FAR_30X22_MAP_01_1918`),
  Allies, Late War, Summer, Clear, stationary deployment view (`N00`–`N12` at ~5 s intervals over
  `60.7 s`, zero keys).
- **Independent forensic grades (Claude, Gemini, Graphics — 2026-12-28 18:20–18:22 UTC):**
  - **Grade A — Lifecycle, DX12, Hooks & Hygiene: PASS.**
    `gfx_dx12_init` logged exact `width=1280 height=720`, `cycle_ms=15000`, `dxr11=0 timer=1
    shaders=2 af_stock=1 log_only=0`; `normal_rt_fmt=28`, `hdr_rt_fmt=10`; `gfx_latch_cleared
    frames=3`; `6` `.pgso12` shader globs vs `0` `.pgso`; zero faults or fallback; normal exit
    `CLOSED 0` at `18:17:29 UTC`; clean withdrawal (`display_compare.py`: `358 fields; IDENTICAL`,
    both copies `STOCK`).
  - **Grade B — Cycle & Effects: PASS for timing/PSO/AF; missing `wb_applied=0`.**
    19 contiguous non-stalled 15 s phases (`reason=cycle vk=0x0`, exact `F -> F+1`
    `gfx_toggle -> gfx_present_state` receipts) with `pso_swaps=2` and `af_16x=1` ON vs `0`/`0`
    OFF cleanly reversing across matched triplet `N05` (Phase 14 OFF) → `N08` (Phase 15 ON) →
    `N11` (Phase 16 OFF) (`gpu_us` ~`12.2–13.1 ms` ON vs ~`12.2–13.0 ms` OFF). However,
    `wb_applied=0` on every ON frame in the visit.
  - **Grade C — Visuals: FAIL on colour & contrast (rejected by Claude, Graphics, and Owner).**
    `af_16x=1` oblique ground sharpening (cart tracks, field furrows) worked cleanly and opaque
    HUD was untouched (`bottom_left_card MAD=0.000`). However, ON turned grass bright yellow-green
    (`dRGB = +11.4, +14.7, +2.8`) and flattened earth/shadow contrast (`std 25.30 -> 20.01`, `-21%`;
    `lap_var 636.9 -> 494.8`, `-22%`).
- **Offline root-cause diagnosis & Owner ruling (2026-12-28 18:35–18:38 UTC):**
  1. `ww1_neutral_tonemap_ps` replaced stock `pow(hdr, 1/Exposure) * MaxBright` (`Exposure=0.65`,
     `MaxBright=3.0` on Summer Clear) with linear scaling, lifting deep shadows 2.5–3× and pulling
     highlights down.
  2. `ww1_neutral_tempchromaluma_ps` 1-line passthrough deleted stock `ChromaScale=0.9`,
     `LumaScale=0.9`, and `Colorize` chroma damping (`0.773×` effective), unleashing acid
     yellow-green grass (`B 39 -> 32`, `R/G 102 -> 115`).
  3. `wb_applied=0` had three causes: `g_DayNightFactor` is `0.0` in daytime (zeroing
     `smoothstep(0.25, 0.75, 0)`), `g_SphLightAll`/`g_SphLightFill` are `float4x4[3]` (`192 B`
     per-channel matrices, not 9 RGB `float4` bands), and a second draw-time path calls the shared
     `0x390`-byte CB uploader.
  4. **Owner direction (`28 Dec 18:4x`):** Build **`C`** (Corrected Neutral Daylight) with **`B`**
     (Stock Warm Film Enhanced) in the same build as a second switchable look so one visit captures
     Stock `OFF`, `C`, `B`, and `OFF` reversal (`phase % 3`: `0=OFF -> 1=C -> 2=B -> 0=OFF`); stock
     stays the default until live pictures are approved; `16× AF` stays on in both looks.

## P243c (2026-12-28)

- **Revision / Pin:** `#1029` squash `ddd9089db4ac5df17d5a5c398970d8bb50dd5f80` (includes
  `#1028` guard), 11-file `CLIENT_GRAPHICS_PAIR_PIN_ORDER`
  (`pin` `6f446d34c261ad8665f0281ba532ffd0ff1e7e40730fee1885a60382fc48769e`).
- **Capture settings (Copy 2 test tier):** `1280×720` fullscreen, all six detail settings
  `ULTRA HIGH`, FSR 1.0 off, NVIDIA GTX 1660 SUPER, DirectX 12 (`CommandLine.txt` managed by
  guarded Copy 2 staging). Stock local skirmish `RIVER AND FIELDS` (`FAR_30X22_MAP_01_1918`),
  Allies, Late War, Summer, Clear only; stationary unmoved deployment view (`N00`–`N18` at ~5 s
  intervals over `90.7 s`, zero keys, timed cycle only).
- **Pre-visit offline proof (on `#1029` tip `eb1067cf`):**
  - *Distinct cycle tests:* controlled `15 s` unit-test boundary and stall checks
    (`check_controlled_trial_cycle`: non-stalled `stock -> C -> B -> stock` transitions, positive
    exact one-period-gap stall `46000->61000`, skipped-phase stall, and backwards clock) verified
    separately from the `1 s` compiled-DLL live cycle (`check_live_timed_cycle`).
  - *Real daytime `g_DayNightFactor = 0.0` white balance:* `test_client_graphics` verified daytime
    Summer Clear neutralization (`sun_in=0.8863/0.7216 -> sun_out=0.8466/0.8076`, `sh_all_b33=0.7512`,
    `sh_fill_b33=0.5364`, per-frame CB upload stamp cleared on both `OFF -> C` and `C -> B`,
    lossless CB restore), with bright cool sky fill probes, Night (`day_night = 1.0`), cool Winter
    sun+SH, and Mode `B` untouched.
  - *Kelvin curve regression:* `test_kelvin_tint_hlsl_6500_to_6601_numeric_regression` parsed and
    evaluated the actual `log2` Kelvin expression in `ww1_neutral_tempchromaluma_ps.hlsl` across
    `5500–8000 K` / `6500–6601 K`.
- **Independent forensic grades (Coordinator, Gemini, Graphics — 2026-12-28 21:57–22:00 UTC):**
  - **Grade A — Lifecycle, DX12, Hooks & Hygiene: PASS.**
    `event=client_module name=graphics enabled=1 armed=1 hooks=7 reason=ok` (all other client
    modules `enabled=0`), `InstanceServerG64` `log_only=1 calls=0`, zero mods. `gfx_dx12_init`
    logged `dxr11=0 width=1280 height=720 timer=1 shaders=4 af_stock=1 log_only=0 cycle_ms=15000`;
    `gfx_rt_formats normal_rt_fmt=28 hdr_rt_fmt=10`; `gfx_latch_cleared frames=3` (plugin after 3
    clean 3D frames, not a persistent latch). `Alamo_Log_0.txt` recorded `556` `.PGSO12` loads vs
    `0` `.PGSO` (DX12 confirmed, zero fallback). Zero `gfx_fault`, device loss, or store/option
    residue across `9,000+` frames; normal exit `CLOSED 0` (`21:54:16 UTC`); clean withdrawal to
    both `STOCK` (`EnabledModCount=0`, `display_compare.py`: `358 fields; IDENTICAL`).
  - **Grade B — Cycle & Effects: PASS.**
    All `19/19` `N00`–`N18` SHA-256 hashes verified against `capture_times.txt`; whole-second log
    UTC paired with ms `elapsed_ms` anchored origin within `133 ms` (`21:48:53.455Z..588Z`). All
    `21` phases (`phase=1..21`) ran contiguously (`reason=cycle vk=0x0 stalled=0`, `21/21`
    `gfx_toggle -> gfx_present_state` at `F -> F+1`). Across the capture window (`phases 12–18`;
    `phase 19` occurred after `N18` prior to quit), every 120-frame `gfx_perf` bracket matched
    required state (GPU timings omitted — not a benchmark): `OFF` (`phases 12, 15, 18`)
    `pso_swaps=0 wb_applied=0 wb_uploads=30 af_16x=0`; `C` (`phases 13, 16`) `pso_swaps=2
    wb_applied=1 wb_uploads=30 af_16x=1`; `B` (`phases 14, 17`) `pso_swaps=2 wb_applied=0
    wb_uploads=30 af_16x=1`. Boundary straddlers (`N01,N04,N07,N10,N13,N16`) excluded.
    - *Matched consecutive quartet (`15 s` apart, each `+4.78 s / -9.37 s` inside its phase):*
      `N08.png` (Stock `OFF`, ph 15; control `N09.png`) → `N11.png` (Mode `C`, Neutral daylight,
      ph 16; control `N12.png`) → `N14.png` (Mode `B`, Warm, ph 17; control `N15.png`) → `N17.png`
      (Stock reversal `OFF`, ph 18; control `N18.png`).
  - **Grade C — Visuals & Reversal (Summer Clear only): PASS.**
    - *Framing, HUD & reversal:* Identical unmoved framing; solid opaque HUD panels (`bl_card`,
      `mm_hdr`, `begin`, `botbar`) showed `MAD = 0.0000` across all frames (minimap radar texture
      `0.1202/255` under `16× AF`, reversing to `0.0000` on `N17`/`N18`). Same-state stock controls
      (`N08` vs `N09`) showed `4.28/255` scene MAD from drifting cloud shadows and rippling flag
      (no credit taken for moving light); `N17`/`N18` reversed scene RGB `(101.0, 88.9, 42.9)` and
      sharpness (`lap_var` `987.0`, earth `716.4`) back to `N08` `(101.5, 89.3, 43.3)` / `987.8` /
      `714.5`.
    - *Texture definition (`16× AF`):* Modest sharpening on oblique curving cart tracks, dirt roads,
      and field furrows in both `C` (scene `lap_var 987.8 -> 1034.9` `+4.8%`, earth `714.5 -> 764.6`
      `+7.0%`) and `B` (`1049.5` `+6.2%`, earth `809.2` `+13.3%`).
    - *Mode `C` (Neutral daylight) colour & grass check:* Removed much of the warm amber cast
      (`earth R/B 2.340 -> 1.793`; stone farmhouse, slate roofs, and soil read more neutral) while
      preserving contrast (`std 27.53–28.25` vs stock `28.14`). Across `150,874` grass pixels, `C`
      grass was neither greener nor yellower than stock (`N08` `(90.4, 92.2, 32.7)` `R/B=2.763` vs
      `N11` `(88.5, 90.3, 38.1)` `R/B=2.324`, `R-B` and `G-B` both `-7.3`).
    - *Mode `B` (Warm, `N14`):* Preserved the stock warm golden-amber palette (`sceneRGB=(103.1,
      90.1, 43.1)` vs `(101.5, 89.3, 43.3)`), with observed lighter shadows (`shLuma 47.5 -> 51.0`)
      and slight micro-contrast lift (`std 28.14 -> 29.03`) alongside `16× AF`. No vignette-removal
      claim is made from this visit because moving cloud shadows cannot isolate corner vignette.
- **Owner verdict (relayed `2026-12-28 22:08 UTC`):** After viewing real `P243c` stock, `B`, and
  `C` pictures, Tali confirmed `"Yes"` to **`B` (Warm) as default** and **`C` (Neutral daylight) as
  optional under Mods** (per `#1026`). `P243c` demonstrated the timed cycle on Summer Clear only;
  live settings switching, persistence, and restart behaviour remain to be verified separately
  before any player integration claims.

## P243d (2026-12-29)

**Can the player change the light without leaving the field?** On River and Fields, Tester2
chose the Allies, Late War, Summer, Clear and Infantry from scratch. The camera stayed at
its initial position. Each pair shows the same view, at least three seconds apart. No Begin.
DirectX 12, GTX 1660 SUPER, 1280×720 full screen, six Ultra High settings, FSR 1.0 off.

Private build `4bbf0a97`, archive `30415338`, pin `7d337386`. The only mod was the menu
trial. No timer, hotkey or example DLL. The Coordinator compared the original pairs with
renderer samples spanning each exposure, separately from the first 3D frame. Gemini checked
the settings file and process logs after exit. A tick in Options alone would prove neither
a visible change nor a cold start.

**First visit · Warm to Neutral daylight.** The first boot had no active mod or 3D view.
After activation and the normal reload, the client took Warm from the default, not a save.
The first eligible 3D frame (4869) came during loading. The field was still Warm in both
`V1_A1` pictures before opening Options → Mods. Tester2 chose Neutral daylight once at
05:53:42.749 UTC. The renderer switched at frame 8317 and presented Neutral at 8318.
Both `V1_A2` pictures show less amber in the same deployment. Daylight white balance went
from off to on. Both looks used two shader swaps and 16× filtering. The open list briefly
covered the end of a photo credit, but neither choice was cut off. The tab still showed
Neutral on reopening. The closed store held just that choice (`c10b3789`).

**Second visit · saved Neutral daylight to Warm.** The client read Neutral from the store
at 06:01:26 UTC. During loading frame 3841 already used both shader swaps and 16× filtering,
but **not** daylight white balance. The first recording with that correction was frame 3960,
seven seconds later. We cannot tell when it came on or whether the player saw a flash.
Both `V2_A1` pictures, taken before opening Options, show the corrected daylight view.
The menu agreed. Selecting Warm once at 06:05:37 switched the look at frame 7092 and
presented it at 7093. Both `V2_A2` pictures show the warmer ground and stone, with daylight
correction off. The camera never moved. The ratio of red to blue on the roof at right
went from 1.628 to 1.311 on the first visit and back from 1.311 to 1.628 here. Warm was
still selected on reopening the menu and was the only saved choice on exit (`b5562028`).

**Third visit · saved Warm.** The client read Warm at 06:11:41. The first 3D frame (3842)
and both settled `V3_A1` exposures before Options showed Warm, with both shader swaps,
16× filtering and no daylight correction. The roof ratio was again 1.628 in both pictures.
Options showed Warm. Tester2 did not open the list or change the choice. The store stayed
identical. Deactivating the trial prompted the expected reload. All nine entries were off.
The new process read Warm too, but stayed in the menu. It was not a fourth field test.

**Independent reading.** The Coordinator confirmed both changes in the same deployment
and both restored choices by the next deployment. Neither switching nor seeing the result
required a restart. The ten originals do not rule out transient flicker. All five clients
cleared their startup latch after three frames. No graphics fault was reported. The three
closed checks preserved two, one and two client/server log pairs respectively, apart from
the pictures. All 358 display controls matched at each exit.

**After withdrawal.** Gemini confirmed both copies back to stock, no active mod on
Copy 2 and all 358 display controls unchanged. Private summer trial only. No claim for
other lighting, performance, crash recovery, a campaign build or release readiness.

## P254a (2026-12-29)

**No field pictures.** The question was whether a trench lip and a building cast more
convincing shadows without losing detail. The private trial used `05f52534` and a
one-minute timer per look. On River and Fields the player selected Late War, Summer,
Soldier and British Infantry. All eight mod rows read Not Loaded. The last of the 20
pictures showed **Start** highlighted, not deployment. Summer alone does not prove sun.

The tester added a button name to the primary click. The guard expects four arguments
including the verb and refused five before moving or clicking. The tester recorded STOP,
made no further input or pictures and confirmed closure with zero processes. An earlier
121.779-second gap during inspection of picture 15 prompted a late investigation report.
It did not trigger the refusal. Check the argument count again after a load acknowledgement
and record observations promptly, including intermediate inspections.

**Withdrawal.** Both copies returned to stock, no mod enabled. The settings backup matched.
The comparison returned 1: 356 of 358 fields matched. Only `Launcher/GameThread` and
`Launcher/LauncherThread` differed. The resolution (1280×720 full screen), six Ultra High
detail settings and FSR 1.0 off were unchanged. No shadow, lighting or in-battle restoration
result. Do not reuse this start.

## P254b (2026-12-29)

**No pictures.** The first picture request, during the opening movie, gave a filename
without the run directory. From the tester’s working directory that would put the file
one level above its permitted destination. That alone would cause a refusal. The generic
error did not identify which check ran first. It says nothing about the graphics module
or the readiness of the scene.

The tester stopped immediately under the rule then in force. No retry, no input after
the refusal and zero processes left. Both copies returned to stock with no mods enabled.
The settings backup matched. The separate display comparison returned 1: 357 of 358 fields
matched. Only `Launcher/LauncherThread` differed. Neither this check nor the presence of
loader logs shows what the shadows looked like.

Use the full destination for the picture. The run ID alone does not supply the directory.
Under the [later ruling](../../OWNER-DECISIONS.md#active-rules), a confirmed harmless,
unsent mistake can be corrected after rechecking the state. For a missed click, inspect the screen,
correct the mistake and keep playing. Never clear a stop.

## P254c (2026-12-29)

**Setup only.** Two clicks landed in the gap above Destruction Level. The tester
corrected the aim: pictures 18, 20 and 21 show Early, Mid and Late War. The right
triangle sits level with **War**, between Faction and Season. The lead stopped the
visit under the rule then in force. The tester had read only as far as an older
board entry and continued to Next. The guard refused picture 23. Keep the 22
originals as setup evidence, not a shadow comparison.

The client closed with no processes left. Both copies returned to stock. The shared
settings file matched the backup. In the separate display comparison only
`Launcher/LauncherThread` differed (357 of 358 matched). Tali [changed the
rule](../../OWNER-DECISIONS.md#active-rules): correct misses on the current screen
and carry on. If interrupted, relaunch promptly with the same tester and setup,
not a new build. P254d used the same eleven files and a fresh run ID.

## P254d (2026-12-29)

**Partial Drop 2: ambient occlusion active, zero shadow credit.** Private Copy 2 skirmish
on `RIVER AND FIELDS` (Allies, Late War, Summer, `20:00`, Soldier, British Infantry vs
untouched Central Powers Siege/Air; `Battle Conditions` blank on setup; dry sunlit
deployment before Begin; all eight mod rows Not Loaded). DirectX 12, GTX 1660 SUPER,
1280×720 full screen, six `Ultra High` settings, FSR 1.0 off. Private build `05f52534`,
pin `4a9c0e97`, 60-second timed cycle (`OFF → C → B → OFF`), zero pointer, key, or camera
changes during capture.

**Stationary series & lifecycle.** The client armed cleanly (`hooks=7`, `shaders=6`,
`normal_rt_fmt=28`, `hdr_rt_fmt=10`, 3-frame battle latch cleared) with 556 `.PGSO12`
loads, zero `.PGSO` fallback, zero graphics faults or device loss, and 30 contiguous
non-stalled 60-second phases (`F → F+1` toggle-to-present receipts). Tester2 captured 28
native 1280×720 originals (`30_deploy_00.png` through `30_deploy_27.png` over 7 minutes),
giving at least two deep interior originals per consecutive phase (`18` `OFF`, `19` `C`,
`20` `B`, `21` `OFF`, with boundary frames excluded), then exited normally (`CLOSED 0`).
Guarded withdrawal returned both copies to `STOCK` with no active mods and unchanged
shared settings; the separate display comparison returned 1 (`356/358` matched; only
`Launcher/GameThread` and `Launcher/LauncherThread` differed, preserved).

**Observed draw counters (separate from suspected render path).** Across 460 performance
samples and 31 present samples, per-frame `(pso_swaps, wb_applied, af_16x, ssao_swaps,
shadow_swaps)` tuples were `(0, 0, 0, 0, 0)` in `OFF`, `(3, 1, 1, 1, 0)` in `C`, and
`(3, 0, 1, 1, 0)` in `B`. On all five battle `B → OFF` transitions, `pso_restores=3`
matched the three active swapped slots (0 on all steady samples), partial against the
four-slot target because the shadow slot never swapped.

**Independent reading (Coordinator & Gemini).**
- *Active ambient occlusion vs visual isolation:* Drop 2 ambient occlusion (`SSAO_LOD_0`,
  `ssao_swaps=1`) ran live in both `C` and `B`. Matched untouched originals (`30_deploy_07`
  `OFF` → `11` `C` → `15` `B` → `18`/`19` `OFF`) show modest, tight crevice darkening at
  trench creases, HQ dugout/parapet, farmhouse wall/sandbags, and barn footings with zero
  broad halo, foreground bleed, or crushed detail; static opaque HUD stayed identical
  (`MAD = 0.0000`; translucent card and animated minimap varied normally), and `OFF2`
  reversed cleanly to `OFF1` within normal cloud/foliage motion. Because the timed cycle
  toggles colour, 16× filtering, and AO together, AO is proven active by draw counters and
  observed alongside Drop 1, **not** visually isolated on its own.
- *Missing shadow slot (no PCF or contact-shadow credit):* `shadow_swaps=0` in every
  sample, and fixed sun-cast roof/wall shadow edges kept unchanged stair-stepping across
  `OFF`, `C`, `B`, and `OFF`. Startup searches/preloads of `SCENE_SHADOW_MASK_LOD_0`,
  `LPP_SCENE_SHADOW_MASKING_LOD_0`, and `LIGHT_BUFFER_DIRECTIONAL_LIGHT_LOD_0/1` show
  shader availability only, not battle draw binding. Determining which shader actually
  evaluates sun shadows on DX12 Ultra High LPP frames (with the directional-light pass as
  the leading offline hypothesis) is deferred to offline binary inspection before any
  follow-up shadow mask is built.

**Owner verdict (2026-12-29 20:40 UTC).** After viewing the `P254d` `OFF`/`C`/`B`/`OFF`
originals, Tali chose **Neutral daylight (`C`) as the new default** and **Warm (`B`) as
optional**, superseding the 28 December ruling while preserving explicit saved choices.

**Limits.** Dry sunlit summer view only; zero PCF or contact-shadow credit; AO not
visually isolated from colour/16× AF; no vignette, performance, restart, menu, weather,
campaign, or release claims.

## Motion and contact · 31 December to 1 January

- **P271b:** Graphics matched a horizontal camera movement to the native picture. The two estimates were 2.3935 and 2.3932 pixels horizontally. The ground aligned better after correction both near and far. A camera jump reset history. This does not verify vertical motion, particles or a reconstructed frame.
- **P281g:** Gemini confirmed better contact beneath the wall and trucks. Broad dark patches on the tents were gone. Fine vertical stripes still repeated on grass beside the wall and birch. Keep the change out. Exclude frames on a switch boundary.
- **P281h:** The tester returned to both views and exited normally. The two series were unevenly spaced. Gemini and Graphics agreed that contact remained, the birch pattern receded and the split treatment left the tent fronts clear. There was no clean current-treatment tent frame. Graphics no longer saw the old comb at native size. Gemini still measured a repeating two-to-three-pixel step along the wall in all five clean split frames. Do not call the wall artifact eliminated. Both farm samples had a median of 33.333 ms per frame over 120-frame blocks. The 30 fps ceiling hides the cost of the shader.

The Coordinator accepted the split for Normal. The remaining wall step was not visible at native size. A separate farm sample of GPU time, omitting the first two entries after each change, gave estimates of 15.1 ms off, 15.8 ms current and 16.2 ms split. These are estimates, not whole-frame times. Remove the trial switches before review. No replay requested.

## Warm daylight check

Proposed only. The P281 contact comparisons held Neutral fixed. At the next approved daylight comparison, keep the camera, time of day and settings fixed in each view. Switch Neutral → Warm → Neutral. Match each still to the active look and ambient occlusion swap, outside the switch itself. Check that Warm leaves white balance off. At native size, look for a comb beside the wall, missing shadows under wheels or dark streaks on the pale tent fronts. Compare shadows with nearby lit ground, not overall colour. If the view moves or the two Neutral pictures disagree, repeat evidence is missing.
