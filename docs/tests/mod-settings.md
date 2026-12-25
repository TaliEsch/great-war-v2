# Mod Settings (PR 1) · In-game verification

Verify the integrated 6th **MODS** tab inside the stock Options screen (`UI_GameOptionsConsolidated`) and Client↔Server setting sync.

## Kit
Build with `python3 -B -m tools.finish --TEST modsettings`.
Contains the shipped Mod Settings runtime (`SetupEmptyUI.lua`, `ModSettings/Registry.lua`, `ModSettings/Server.lua`, `UI/V2_ModSettingsUI.lua`, `V2_ModSettings.tsv`) plus two TEST-only probes (`ProbeA` front-end spec and `ProbeB` skirmish server RPC probe).

## Checks
1. **Main Menu → Options → MODS tab:**
   - All 5 stock tabs (Gameplay, Video, Audio, Bindings, Credits) remain functional.
   - 6th `MODS` tab renders with stock tab styling, font, tints, and click sound.
   - `Probe A Settings` renders with stock slider (`Relief Timer (s)`) and dropdown (`Probe Mode`), plus `DLL MODS` section header.
   - Close with Esc / Cancel cleanly.
2. **Skirmish (`V2 TEST: Mod Settings`) → Pause → Options → MODS tab:**
   - Both `Probe A Settings` and `Probe B Server` appear sorted deterministically (`probe_a,probe_b`).
   - Toggle `Server Probe Flag` checkbox and confirm server receipt in `InstanceLog_16000.txt`.
3. **Campaign battle pause menu → Options → MODS tab:**
   - Confirm `MODS` tab opens cleanly from a campaign battle pause menu as well.
   - Capture screenshot of the `MODS` tab for Claude.
4. **Proving log lines & profile guard:**
   - `LogFile_0.txt`: `SETUPEMPTYUI.LUA` (`mode=rb` from mod path), `[ModSettings] hooked UI_GameOptionsConsolidated`, `[ModSettings] clamp mod=probe_a key=timer in=999 out=300`, `[ModSettings] open count=1 order=probe_a`, `[ModSettings] open count=2 order=probe_a,probe_b`, `[ModSettings] set mod=probe_b key=flag val=true`, `[ModSettings] close reason=dismiss`.
   - `InstanceLog_16000.txt`: `[ModSettings] srv register mod=probe_b`, `[ModSettings] srv set mod=probe_b key=flag val=true`.
   - `Player_settings_*.bin` and saves `sha256` unchanged.
