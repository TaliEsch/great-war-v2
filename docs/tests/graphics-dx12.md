# DX12 Graphics Comparison Trials

Factual record of private Copy 2 DX12 comparison runs for `TGWV2_ClientGraphics.dll` (loader-only,
zero mods, `EnabledModCount=0`, Copy 2 stock skirmish).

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
