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
