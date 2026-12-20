# P102 · Photosensitivity notice unchanged at +150 and +180 · 20 Dec 2026 UTC

- E92 agreement and lead release. `isolation`, `phase`, `runner:4–13`: one isolated offline 30 min claim, RESUMED, 17044257, railheads `03ec50dac5eb` SHA `60c9f4e65419…` (7/7, five mod files).
- `runner:18–24` client #1 07:39:54 front yes → no +2 → yes +4. Foreground checked before `c1-01` 07:42:24 (+150) and `c1-02` 07:42:54 (+180). Identical notice PNGs and matching `-full` RGB pixels.
- `phase:3–7`, `runner:187–192,252–256`: immediate operator STOP acknowledged, status 75, client exited 07:42:57 by guard, not normal exit. Drain confirmed, peak 57.375°C, TEST removed, restoration confirmed. Exact `engine.sha256` 66/66, 07:39:45.941–07:44:01.803.
- `ClientLauncher_0:16–22` one client and server 07:39:52–53. `Mod_Log_0` and `Mod_Log_Client0:1,8` found V2_TEST railheads; no `V2_Railheads.xml` resolution seen. No manager, activation, restart or Loaded check. No input (`Input_Log_0` empty).
- APFINFO pairs `InstanceServerErrorLog_Client0:938–939` 07:39:56 and `LogFile_0:668–673` 07:39:57. Server/client archive errors 30/31, two server option warnings, eight cursor errors, lobby code 3 once, missing textures/models/animations 63/62/1.
- No current strategy instance or instance errors, stock commander open, script error or failed assertion found. Controls, campaign, offer, arrivals and dispatch untested. Hold for fresh agreement.
