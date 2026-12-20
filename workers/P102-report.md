# P102 · Photosensitivity notice unchanged at +150 and +180 · 20 Dec 2026 UTC

- E92 agreement and lead release. `isolation`, `phase`, `runner:4–13`: one isolated offline 30 min claim, RESUMED, 17044257, railheads `03ec50dac5eb` SHA `60c9f4e65419…` (7/7, five mod files).
- `runner:18–24` client #1 07:39:54 front yes → no +2 → yes +4. Foreground checked before `c1-01` 07:42:24 (+150) and `c1-02` 07:42:54 (+180). Identical notice PNGs and matching `-full` RGB pixels.
- `phase:3–7`, `runner:187–192,252–256`: immediate operator STOP acknowledged, status 75, client exited 07:42:57 by guard, not normal exit. Drain confirmed, peak 57.375°C, TEST removed, restoration confirmed. Exact `engine.sha256` 66/66, 07:39:45.941–07:44:01.803.
- `ClientLauncher_0:16–22` one client and server 07:39:52–53. `Mod_Log_0` and `Mod_Log_Client0:1,8` found V2_TEST railheads; no `V2_Railheads.xml` resolution seen. No manager, activation, restart or Loaded check. No input (`Input_Log_0` empty).
- APFINFO pairs `InstanceServerErrorLog_Client0:938–939` 07:39:56 and `LogFile_0:668–673` 07:39:57. Server/client archive errors 30/31, two server option warnings, eight cursor errors, lobby code 3 once, missing textures/models/animations 63/62/1.
- No current strategy instance or instance errors, stock commander open, script error or failed assertion found. Controls, campaign, offer, arrivals and dispatch untested. Hold for fresh agreement.

## P102b · Restart reached the menu, not the Loaded check

- Fresh E92 agreement, release and isolated offline claim, same seal (`isolation`, `runner:4–19,207–218`). Clients 07:49:04 and 07:52:31; #2 front no :37 → yes :39. Both +150 menus clear, no notice seen (`c1-01`, `c2-01`).
- `phase:4–21`: checked `auto-manager-end` General V2_TEST railheads RAILHEADS unloaded; `c1-02/03` enabled only it and accepted one restart. After `c2-02` hover, missing optional preview command triggered immediate STOP 07:55:15. Use direct viewer only; keep fail-closed trap.
- `runner:360–365,425–435`: acknowledged, guard exit 75 not normal, client exited 07:55:16. Drain, 61.875°C peak, TEST removal and restoration confirmed. Exact `engine.sha256` 66/66 07:48:56.656–07:56:21.302. `ClientLauncher_0:16–20,41–48` both starts; #2 `Mod_Log_Client0` and `Mod_Log_0:20` found `V2_Railheads.xml` 07:52:33–34. #1 client log overwritten, diagnostics unknown.
- APFINFO pairs `InstanceServerErrorLog_Client0:940–943` 07:49:07/07:52:34 and `LogFile_0:669–674` 07:52:38. Archive errors 30/30/31, two option warnings per server, final client eight cursor errors, one lobby code 3, missing textures/models/animations 63/62/1. No current strategy instance, commander open, instance error, script error or failed assertion found. Loaded status, campaign and dispatch unverified. Hold.
