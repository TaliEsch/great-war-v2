# Copy 2 Live Test Plan (`P239a`) — Generic DLL Loader & `DLL MODS` Tab

**Status:** Menu-only 3-visit Copy 2 verification plan (`P239a`) using synthetic examples only. Offline kit builds happen only on Lead's call after squash; no staging or launch occurs before Claude clears the exact kit by SHA, and staging and launch each require separate handbacks.

---

## 1. Preconditions

- Copy 2 is verified clean `STOCK` and closed (`programs left: 0`).
- Sealed test kit cleared by Claude, containing:
  - Approved installer/loader bundle (`version.dll`, `tgwv2_run.marker`, `TGWV2Host.dll`, `TGWV2_LuaBridge.dll`, `bridge.spec`, `client_host.spec`, `client_bridge.spec`, and `workshop.spec` with `allow_steam_restart=0` pointing to a fixed private Copy 2 test `store_dir` and private test `workshop_root` — **never** any real Steam Workshop path).
  - Menu-only 11-file `V2_TEST` archive carrying the Mod Manager `DLL MODS` UI (compiled `Data/Text/V2_ModSettings.csv` from `V2_ModSettings.tsv`, `SetupEmptyUI.lua`, `UI/V2_UiCommon.lua`, `UI/V2_DllModsUI.lua`, `ModSettings/ModStore.lua`, etc.; Steam stays offline, nothing written outside the private folder and Copy 2).
  - Test `workshop_root` containing two pinned synthetic test mods:
    - `2001/tgwv2_dll.json` + `2001/TGWV2_ExampleHello.dll` (`example_hello`, logs `hello from example_hello` on `InstanceServerG64.exe` startup and registers the `ping` server Lua hook).
    - `2002/tgwv2_dll.json` + `2002/TGWV2_ExampleBroken.dll` (`example_broken`, **contained init refusal**: logs `example_broken refused startup` and returns `0` — no real crash and no extra crash relaunch; startup crash-latch recovery is verified offline in `workshop_test.exe` and `client-stale-latch`).
  - Clean initial private store (no `enabled_dlls.json`, no `mod_settings.json`, no `loader-report.txt`).
  - **Note on `TGWV2.Mod_Call`:** `TGWV2.Mod_Call` is server-only (`InstanceServerG64.exe`), so this menu-only run does not claim a battle Lua ping witness; end-to-end server `TGWV2.Mod_Call` round-trips are verified offline in Wine `tools/engine/test` (`step3-workshop-writes`).

---

## 2. Visual Comparison Evidence (Separate Originals Only)

At the **same window size, resolution, interface scale, and selection position**, capture separate unmodified screenshots (no side-by-side stitched composites):
1. `01-stock-mods.png` — unchanged stock **MODS** tab inside Mod Manager.
2. `02-dll-mods-default.png` — **DLL MODS** tab immediately after switching from **MODS** (shows Great War V2 built-in row checked as `Built-in (Always On)` and `Example Hello Add-On` / `Example Broken Add-On` unchecked as `Off`).
3. `03-warning-dialog.png` — native-code warning dialog after clicking `Example Hello Add-On` (plain words stating it runs the mod maker's own program code on the player's computer, with `Do not show this again`, `Confirm`, and `Cancel`; no abbreviations or file names).
4. `04-after-cancel.png` — **DLL MODS** tab after clicking **Cancel** (confirms `Example Hello Add-On` remains unticked / `Off`).

---

## 3. Single Series (`P239a`) — 3 Cold Starts & Closed Checkpoints

Each launch must produce a fresh client + server loader log pair even if a PID recurs, and checkpoints run strictly while Copy 2 is closed.

### Visit 1 — Activate `V2_TEST` Normally, Visual Comparison, Warning/Cancel, Enable Both Examples
- Launch Copy 2 cold with `V2_TEST` initially **off** (do not tick `Do not show this again`).
- **Checks & actions:**
  - Open Mod Manager, confirm all rows are off with no pending changes, select only the General `V2_TEST` menu mod, click **Confirm** once, and allow the one ordinary in-guard General activation reload (no separate relaunch).
  - Verify `V2_TEST` alone is Loaded and Great War V2's own features are armed immediately on launch (no tick, no warning, no restart).
  - Capture `01-stock-mods.png` on unchanged stock **MODS**, switch to **DLL MODS** at the same window size, capture `02-dll-mods-default.png`.
  - Clicking Great War V2's built-in row keeps it checked ON (`Built-in (Always On)`) and opens **no** warning dialog.
  - `loader-report.txt` has **no** load line for `example_hello` or `example_broken`.
  - Click `Example Hello Add-On` -> capture `03-warning-dialog.png` (readable native-code risk, unchecked `Do not show this again`, `Confirm`, `Cancel`) -> click **Cancel** -> capture `04-after-cancel.png` (remains unticked / `Off`).
  - Click `Example Hello Add-On` again -> click **Confirm** (`On after restart`); click `Example Broken Add-On` -> verify same warning -> click **Confirm** (`On after restart`). Do **not** tick suppression.
  - Click **APPLY AND RESTART** once -> plain manual-restart notice only (`allow_steam_restart=0`, no Steam) -> cleanly exit Copy 2.
- **Closed checkpoint 1:**
  - `enabled_dlls.json` records `tgwv2_core` (`enabled=true`, `status="loaded"`), `example_hello` (`enabled=true`, `status="pending_on"`), and `example_broken` (`enabled=true`, `status="pending_on"`).
  - `mod_settings.json` matches exact `{"mods":{},"schema":1,"ui":{"do_not_show_dll_warning":false}}`.

### Visit 2 — Hello Loaded, Broken Safely Refused, Untick Hello
- Launch Copy 2 cold (`V2_TEST` alone Loaded).
- **Checks & actions:**
  - Game starts normally to Main Menu with **no** real crash and **no** extra relaunch (contained refusal, not a crash).
  - `InstanceServerG64.exe` logs `event=workshop_loader dry_run=0` with `example_hello` loaded and `example_broken` refused.
  - `loader-report.txt` records `mod_log mod=example_hello msg=hello from example_hello` alongside `example_broken refused startup` and `mod=example_broken status=init_failed`.
  - **DLL MODS** shows `Example Hello Add-On` checked / `On`, `Example Broken Add-On` unchecked / `Switched off (failed to start)` (capture `05-broken-disabled.png`), and Great War V2 built-in row `Built-in (Always On)`.
  - Untick `Example Hello Add-On` once (no warning) -> status shows `Off after restart` (do not re-enable Broken) -> click **APPLY AND RESTART** once (manual notice only) -> cleanly exit Copy 2.
- **Closed checkpoint 2:**
  - `enabled_dlls.json` records `tgwv2_core` (`enabled=true`, `status="loaded"`), `example_hello` (`enabled=false`, `status="pending_off"`), and `example_broken` (`enabled=false`, `status="init_failed"`) — **both examples `enabled=false`**.
  - `mod_settings.json` remains exact `{"mods":{},"schema":1,"ui":{"do_not_show_dll_warning":false}}`.

### Visit 3 — Both Off, Clean Deactivation & Stock Restoration
- Launch Copy 2 cold (`V2_TEST` alone Loaded; do **not** click Apply on DLL MODS).
- **Checks & actions:**
  - **DLL MODS** shows `Example Hello Add-On` unchecked / `Off` (capture `06-after-untick.png`), `Example Broken Add-On` unchecked / `Switched off (failed to start)`, and Great War V2 built-in row `Built-in (Always On)`.
  - `InstanceServerG64.exe` loads neither example (`enabled=0`, `loaded=0`); `loader-report.txt` is appended (never replaced), so Visit 2 lines remain and **zero** new Visit 3 example load lines are added.
  - Switch to stock **MODS**, untick only `V2_TEST`, click **Confirm** once to allow the ordinary in-guard deactivation reload (do **not** relaunch), and exit Copy 2 cleanly.
- **Final cleanup:**
  - Verify `programs left: 0` and clean `STOCK` restoration with no leftover files outside the private folder.
  - Any unexpected error or exit stops the run immediately (no retry without clearance).

---

## 4. Observations That Cannot Coexist in One Normal Run

To keep live Copy 2 verification honest, safe, and free of real downloads or induced failures, the following pairs cannot be observed simultaneously in a single normal run and are verified across sequential clean restarts or offline synthetic suites instead:

1. **Both toggle states (`Off` and `On`) for the same add-on without a restart:** Third-party DLLs load strictly at process startup (`enabled_dlls.json` is applied on next launch). Observing `Off` -> `On after restart` -> `On` -> `Off after restart` -> `Off` requires the three clean cold starts in Section 3.
2. **Healthy `Built-in (Always On)` vs `core_crash_stopped` recovery UI (`Try Again Next Launch`):** A healthy run with no induced crash keeps Great War V2's core armed (`Built-in (Always On)`). The `core_crash_stopped` banner and reset button appear only when `client_disabled.json` is set after a real core crash; that path is verified offline in `workshop_test.exe`, `client-stale-latch` (including `Core_Reset_Crash_Stop` + relaunch), and `test_dll_mods.lua` rather than by inducing a live crash on Copy 2.
3. **Contained startup refusal (`init_failed`) vs hard crash-latch recovery (`boot_pending.json`):** Visit 2 proves recoverable failure presentation and safe-off state cleanly via `TGWV2_ExampleBroken.dll` returning `0` on init (zero crash, zero extra crash relaunch). Hard startup-crash recovery via stale `boot_pending.json` is verified offline in `workshop_test.exe`.
4. **Menu-only Copy 2 run vs server `TGWV2.Mod_Call` Lua invocation:** `TGWV2.Mod_Call` is server-only (`InstanceServerG64.exe`) and is exercised end-to-end offline in Wine `tools/engine/test` (`step3-workshop-writes`) without needing a battle launch in `P239a`.
5. **Sealed Copy 2 kit safe-restart notice vs live Steam `ShellExecuteW` relaunch:** Test kits intentionally refuse Steam auto-relaunch (`allow_steam_restart=0` / test marker) and show the plain manual-restart notice (`Your changes are saved. Quit and start the game again to apply them.`), so Copy 2 never triggers real Steam; live Steam relaunch eligibility is gated and tested offline.
6. **Private test `workshop_root` vs live Steam Workshop downloads:** Copy 2 tests use only local synthetic `2001`/`2002` test add-ons in a private folder and never download real Workshop items.
