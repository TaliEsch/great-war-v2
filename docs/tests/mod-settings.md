# Mod Settings Page In-Game Test (`modsettings`)

Proves the PR 1 Mod Settings framework (`ModSettings.Registry`, `ModSettings.Server`, `SetupEmptyUI.lua`, and the 5th `MODS` tab injected inside stock `UI_GameOptionsConsolidated`) in a single ordinary run with **no DLL** and **no writes to the player profile or saves**.

## What this test cannot show

The two probes are gameplay settings. **Warm** and **Neutral daylight** belong to the local graphics client, not to the server. With no live switch the page must omit the Graphics section. Opening the page must not write a preference, send a gameplay change or reset an existing choice. The [summer comparison](graphics-dx12.md) used a timer. It did not test the menu. To check persistence, see the next cold deployment before opening Options, then compare the selection with the rendered view.

## Build the TEST kit

```bash
python3 -m tools.finish --TEST modsettings
```

The kit (`V2-TEST-modsettings-<rev>.zip`) contains only the Mod Settings framework plus two TEST-only probes (`ProbeA` in `ModSettings/Specs/Index.lua` and `ProbeB` on skirmish map `V2_TEST_MODSETTINGS`). Neither probe ships in normal builds.

## Run Steps (one sitting, NO manual save)

1. Launch with `real-game-run --mod <kit.zip> 20`.
2. In **Mod Manager**, enable **only** `V2_TEST modsettings`, apply, and let the game restart cleanly.
3. **Main Menu → Options**:
   - Verify the 4 stock tabs (`GENERAL`, `VIDEO`, `AUDIO`, `CONTROLS`) and the dedicated 5th **`MODS`** tab sit side-by-side in the top tab bar with **zero overlap**.
   - Click **`MODS`** → take a screenshot confirming `Probe A Settings` (`Relief Timer (s)` slider, `Probe Mode` dropdown) renders cleanly at stock row spacing with no clipping (DLL mod management lives in its own `DLL MODS` tab inside the Mod Manager).
   - Drag/adjust the **`Relief Timer (s)`** slider and change the **`Probe Mode`** dropdown to confirm both controls respond cleanly.
   - Click **`CONTROLS`** and **`GENERAL`** to confirm both stock tabs restore cleanly.
   - Press **Esc** to close Options (verify clean close with no crash).
4. **Main Menu → Skirmish → `V2 TEST: Mod Settings`**:
   - Start the skirmish and wait until the tactical field loads.
   - Open **Pause → Options → `MODS`** → take a screenshot confirming **both** `Probe A Settings` and `Probe B Server` appear sorted deterministically.
   - Toggle `Server Probe Flag` ON, then close Options with Esc.
5. Exit cleanly to desktop (no save).

## Pass Criteria

- `Mod_Log_0.txt` / `LogFile_0.txt` confirm mod `SETUPEMPTYUI.LUA`, `V2_MODSETTINGSUI.LUA`, `REGISTRY.LUA`, and `INDEX.LUA` loaded with zero Lua errors and zero native crashes (`rc=0`).
- Screenshots confirm 5 non-overlapping tabs (`GENERAL | VIDEO | AUDIO | CONTROLS | MODS`), readable stock-spaced rows with zero vertical clipping, `Probe A Settings` on the Main Menu, and `Probe A Settings` + `Probe B Server` on Skirmish Pause.
- `InstanceLog_16000.txt` logs `[ModSettings] srv register mod=probe_b` and `[ModSettings] srv set mod=probe_b key=flag val=true`.
- `Player_settings_*.bin` and saves remain byte-unchanged (`restoration confirmed`).
