# DLL MODS · a tick and a cold start

## 28 Dec · P239c, warning and Cancel

**The player could cancel without enabling code, then turn off the menu test in General.** This corrects the two failures below. Keep DLL MODS out of the player archive. No dedicated return for cosmetic changes.

One visit on Copy 2, `7bd1c5ef`, ZIP `f0ca1564`, private guard `0bc3e898`. OTT compared the 14 separate 1280 × 720 originals at the same scale. Claude checked the warning, Cancel and the return to General. Gemini graded the functions and withdrawal.

- **General.** All nine entries were off in `01_stock_preactivation`. After activation only the menu test loaded. The tabs above the frame left the pictures, controls and legend usable (`02_stock_active`, `06_back_to_mods`).
- **DLL MODS.** `03_dll_mods_default` showed V2 built in and both examples off. The player clicked Hello. The opaque English warning in `04_warning_dialog` showed the whole risk, both buttons and an unchecked suppression box. One Cancel left Hello off, its details readable and no change pending (`05_after_cancel`). No DLL Apply. The other nine languages still need separate fit evidence.
- **Back in General.** Unticking the test left a pending change (`07`). Confirm brought up the restart prompt (`08`). After the ordinary reload, `09_stock_restored` matched `01`: no tabs and all nine off. The guard recorded three client/server starts, two examples discovered and none loaded on each start. The store was empty, including no `ui.last_ui_error`. Zero enabled mods before and after withdrawal. Both copies checked stock.

**Next incidental look.** The DLL names sit high, in smaller type with less contrast on the selected row. Align status with the right edge of Type. Fit the details inside the stock picture border. The active tab dims on *both* pages after the first switch. Some stock actions have no DLL counterpart. Keep the tabs above the window as in P239c, per Tali on 28 Dec. This visit did not retest the earlier cold starts, Workshop access or campaign play.

## 28 Dec · P239b, General controls blocked

**Keep DLL MODS out of the player build.** A player must be able to turn a General mod off even if the extra tab never opens. In this visit the new buttons covered the controls needed to do that.

Tester2 made one visit on Copy 2 (`f0c137fc`, archive `e7cd22a8`). This included the first layout correction, not the later template changes in `c4bf0707`. OTT and Claude failed the visual check on the private 1280 × 720 originals:

- **Before activation** (`01_stock_mods_off.png`), all nine General entries were off. After one normal reload (`02_stock_mods_loaded.png`), only the menu test was loaded. The tabs covered the title. Try Again covered the first type, Previous covered Cancel, Next covered part of the legend and Apply and Restart covered Confirm.
- **The new tab never opened.** `03_dll_mods_try2.png` still showed the General list. We have no new comparison of the DLL list, warning or Cancel. Neither example was selected.
- **Turning the test off** (`04_untick_check.png`) left a pending change. A click where Confirm belonged produced no prompt (`04b_confirm_untick_b.png`). Tester2 left by Escape and exited normally. Closing the game is not evidence that General reloaded with the test off.

Gemini confirmed two clean client and server starts, no example loaded and no stored choices. The pending General entry survived exit. Guarded withdrawal reset the list to zero enabled mods and restored the settings file byte for byte. Both copies checked stock. This is a recovery, not an in-menu deactivation.

The pictures fit a build that stopped halfway. They do not tell us which call failed. For the next version, assemble the page under one hidden parent. Show the tabs only after success, clear of the title and pictures. On failure remove the parent and record the first error, function and line. Inject a failure at each build step offline. Check for no remaining controls and working stock Confirm and Cancel every time. Before another kit, OTT and Claude need evidence for each engine call in the main menu. Do not repeat the loader sequence.

## 28 Dec · P239a, menu only

**Keep the page out of the player archive.** The warning cut off after “Only turn”. A player could press Confirm without seeing the whole risk. Claude compared the stock list with the new one and rejected the look. The comparison is separate from whether a module starts.

Tester2 used build 17044257, revision `bceed3c3`, on Copy 2. The private kit contained eleven General TEST files. Its only external modules were two local examples. The ZIP began `ce54ec20`, the pin `d781bb85`. The main list and DLL MODS were separate: a General reload made the page available. It did not turn on either example.

- **First visit.** V2 was already on. Clicking it did nothing. Both examples were off. Cancel left Hello off. Separate confirmations changed both to “On after restart”. Apply showed the manual restart notice. The closed checkpoint recorded both choices pending, the warning preference still false and no example report.
- **Second visit.** Hello was on. Broken was unticked and read “Switched off (failed to start)”. Turning off Hello needed no warning. Its row changed to “Off after restart”. Apply again gave the manual notice. At the closed checkpoint Gemini found the two matching startup reports: Hello had loaded, while Broken returned zero and the loader refused it. V2 stayed on. The store showed Hello pending off, Broken off after failure and no suppressed warning.
- **Third visit.** The menu showed V2 still on, Hello off and Broken off with the same explanation. Both server starts here (cold and after deactivation) found two examples but enabled and loaded none. No new line appeared in the report. All nine General rows ended off without pending marks. Both copies returned to stock.

**Independent checks.** Gemini passed all four loader checks. The middle start found two enabled modules, loaded one and skipped one. Compare the private `visit2` report and choices with the final store: the report (`7e959e48`), choices (`f382040b`) and preference (`d96d5bd5`) were byte-identical. The final screen showed Hello off even though the stored request still said `pending_off`. Do not claim the loader rewrote that status. OTT passed the sequence on screen but failed the layout and warning. Claude closed the test on that split verdict. This was a controlled refusal, not a crash. It did not test a battle call, warning suppression, Workshop discovery or automatic restart through Steam.

## What must change on screen

The private originals are in `P239a`. Compare `v1-07-mods-loaded.png` and `v1-08-dll-mods-initial.png` at the same 1280 × 720. For the warning and Cancel use `v1-10-hello-warning.png` and `v1-11-hello-cancelled.png`. Keep the stock controls where they are.

1. Move the tabs clear of the three picture buttons and the stock list header.
2. Use a yellow tick in a real box, left-aligned white names and a right-hand status or type. Alternate dark rows. Highlight the selection in gold.
3. Show STATUS, NAME, TYPE and the stock status legend. Remove the stray lines in the status column.
4. Fill the right panel with the selected name, author, version and description. Leave no ghost of MODS FOLDER.
5. Fit APPLY AND RESTART inside the frame at the size of CONFIRM.
6. Centre an opaque warning. Fit the full risk in all ten languages and use stock capitals on the buttons.

The next look needs the two lists, the whole warning and the unticked row after Cancel. Keep both examples off. Do not repeat the startup sequence to prove the look.

---

## P239a · plan agreed before launch

### 1. Preconditions

- Copy 2 is verified clean `STOCK` and closed (`programs left: 0`).
- Sealed test kit cleared by Claude, containing:
  - Approved installer/loader bundle (`version.dll`, `tgwv2_run.marker`, `TGWV2Host.dll`, `TGWV2_LuaBridge.dll`, `bridge.spec`, `client_host.spec`, `client_bridge.spec`, and `workshop.spec` with `allow_steam_restart=0` pointing to a fixed private Copy 2 test `store_dir` and private test `workshop_root` — **never** any real Steam Workshop path).
  - Menu-only 11-file `V2_TEST` archive carrying the Mod Manager `DLL MODS` UI (compiled `Data/Text/V2.csv` from `V2_ModSettings.tsv`, `SetupEmptyUI.lua`, `UI/V2_UiCommon.lua`, `UI/V2_DllModsUI.lua`, `ModSettings/ModStore.lua`, etc.; Steam stays offline, nothing written outside the private folder and Copy 2).
  - Test `workshop_root` containing two pinned synthetic test mods:
    - `2001/tgwv2_dll.json` + `2001/TGWV2_ExampleHello.dll` (`example_hello`, logs `hello from example_hello` on `InstanceServerG64.exe` startup and registers the `ping` server Lua hook).
    - `2002/tgwv2_dll.json` + `2002/TGWV2_ExampleBroken.dll` (`example_broken`, **contained init refusal**: logs `example_broken refused startup` and returns `0` — no real crash and no extra crash relaunch; startup crash-latch recovery is verified offline in `workshop_test.exe` and `client-stale-latch`).
  - Clean initial private store (no `enabled_dlls.json`, no `mod_settings.json`, no `loader-report.txt`).
  - **Note on `TGWV2.Mod_Call`:** `TGWV2.Mod_Call` is server-only (`InstanceServerG64.exe`), so this menu-only run does not claim a battle Lua ping witness; end-to-end server `TGWV2.Mod_Call` round-trips are verified offline in Wine `tools/engine/test` (`step3-workshop-writes`).

---

### 2. Visual Comparison Evidence (Separate Originals Only)

At the **same window size, resolution, interface scale, and selection position**, capture separate unmodified screenshots (no side-by-side stitched composites):
1. `01-stock-mods.png` — unchanged stock **MODS** tab inside Mod Manager.
2. `02-dll-mods-default.png` — **DLL MODS** tab immediately after switching from **MODS** (shows Great War V2 built-in row checked as `Built-in (Always On)` and `Example Hello Add-On` / `Example Broken Add-On` unchecked as `Off`).
3. `03-warning-dialog.png` — native-code warning dialog after clicking `Example Hello Add-On` (plain words stating it runs the mod maker's own program code on the player's computer, with `Do not show this again`, `Confirm`, and `Cancel`; no abbreviations or file names).
4. `04-after-cancel.png` — **DLL MODS** tab after clicking **Cancel** (confirms `Example Hello Add-On` remains unticked / `Off`).

---

### 3. Single Series (`P239a`) — 3 Cold Starts & Closed Checkpoints

Each launch must produce a fresh client + server loader log pair even if a PID recurs, and checkpoints run strictly while Copy 2 is closed.

#### Visit 1 — Activate `V2_TEST` Normally, Visual Comparison, Warning/Cancel, Enable Both Examples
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

#### Visit 2 — Hello Loaded, Broken Safely Refused, Untick Hello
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

#### Visit 3 — Both Off, Clean Deactivation & Stock Restoration
- Launch Copy 2 cold (`V2_TEST` alone Loaded; do **not** click Apply on DLL MODS).
- **Checks & actions:**
  - **DLL MODS** shows `Example Hello Add-On` unchecked / `Off` (capture `06-after-untick.png`), `Example Broken Add-On` unchecked / `Switched off (failed to start)`, and Great War V2 built-in row `Built-in (Always On)`.
  - `InstanceServerG64.exe` loads neither example (`enabled=0`, `loaded=0`); `loader-report.txt` is appended (never replaced), so Visit 2 lines remain and **zero** new Visit 3 example load lines are added.
  - Switch to stock **MODS**, untick only `V2_TEST`, click **Confirm** once to allow the ordinary in-guard deactivation reload (do **not** relaunch), and exit Copy 2 cleanly.
- **Final cleanup:**
  - Verify `programs left: 0` and clean `STOCK` restoration with no leftover files outside the private folder.
  - Any unexpected error or exit stops the run immediately (no retry without clearance).

---

### 4. Observations That Cannot Coexist in One Normal Run

To keep live Copy 2 verification honest, safe, and free of real downloads or induced failures, the following pairs cannot be observed simultaneously in a single normal run and are verified across sequential clean restarts or offline synthetic suites instead:

1. **Both toggle states (`Off` and `On`) for the same add-on without a restart:** Third-party DLLs load strictly at process startup (`enabled_dlls.json` is applied on next launch). Observing `Off` -> `On after restart` -> `On` -> `Off after restart` -> `Off` requires the three clean cold starts in Section 3.
2. **Healthy `Built-in (Always On)` vs `core_crash_stopped` recovery UI (`Try Again Next Launch`):** A healthy run with no induced crash keeps Great War V2's core armed (`Built-in (Always On)`). The `core_crash_stopped` banner and reset button appear only when `client_disabled.json` is set after a real core crash; that path is verified offline in `workshop_test.exe`, `client-stale-latch` (including `Core_Reset_Crash_Stop` + relaunch), and `test_dll_mods.lua` rather than by inducing a live crash on Copy 2.
3. **Contained startup refusal (`init_failed`) vs hard crash-latch recovery (`boot_pending.json`):** Visit 2 proves recoverable failure presentation and safe-off state cleanly via `TGWV2_ExampleBroken.dll` returning `0` on init (zero crash, zero extra crash relaunch). Hard startup-crash recovery via stale `boot_pending.json` is verified offline in `workshop_test.exe`.
4. **Menu-only Copy 2 run vs server `TGWV2.Mod_Call` Lua invocation:** `TGWV2.Mod_Call` is server-only (`InstanceServerG64.exe`) and is exercised end-to-end offline in Wine `tools/engine/test` (`step3-workshop-writes`) without needing a battle launch in `P239a`.
5. **Sealed Copy 2 kit safe-restart notice vs live Steam `ShellExecuteW` relaunch:** Test kits intentionally refuse Steam auto-relaunch (`allow_steam_restart=0` / test marker) and show the plain manual-restart notice (`Your changes are saved. Quit and start the game again to apply them.`), so Copy 2 never triggers real Steam; live Steam relaunch eligibility is gated and tested offline.
6. **Private test `workshop_root` vs live Steam Workshop downloads:** Copy 2 tests use only local synthetic `2001`/`2002` test add-ons in a private folder and never download real Workshop items.
