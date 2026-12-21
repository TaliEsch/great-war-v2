# P119 · photosensitivity warning still visible at three minutes
21 Dec 2026 UTC · build 17044257 · Joints `c511c8655005` · separate isolated offline launches, no pooled observations.
## P119 · discarded before measurement
- Client #1 07:38:38; focus yes → no +4 → yes +6. Fresh front checks yes. `start01` 07:41:08 and `start02` 07:41:38: identical warning previews. No input or Loaded check.
- STOP 07:41:52 acknowledged, shutdown 75, exit 07:41:54. Drain, removal and restoration confirmed, peak 74.875°C (runner:199–203,264–267). Manifest 66/66, 07:38:30.000–07:42:59.177.
- Joints loading records 07:38:38.322 and :41.913 (LogFile_0:91, InstanceServerLog_Client0:233624, both Mod logs:15). Stock warning 07:38:46.216 (:7540); no campaign, deployment, contact readings or Lua errors in window.
- APFINFO: client 2 at 07:38:43.619–629 (:669–674), server 2 at 07:38:42.662–672 (InstanceServerErrorLog_Client0:1330–1331), no other instance errors. Archive errors 31/30, cursor 8, Missing_Models/Textures/Animations 62/63/1 lines; lobby error 07:38:46.239 (:7555).
## P119b · fresh process after restoration
- Claim 07:49:26.957, new offline launch 07:49:27, client #1 07:49:35. Focus yes → no +6 → yes +8, no later loss. Fresh checks yes at +150 and +180 (phase:1–8).
- `start01` 07:52:05 and `start02` 07:52:35: same warning, identical preview hashes. No input, manager, activation, restart or Loaded check. STOP 07:52:44 acknowledged; shutdown 75, exit 07:52:45, not a menu exit.
- Drain, removal and restoration confirmed; peak 80.375°C (runner:194–198,260–264). Manifest 66/66 files and digests, 07:49:27.263–07:53:52.106.
- Joints loading entries 07:49:37.542 server and .638 client (InstanceServerLog_Client0:234235, LogFile_0:91, both Mod logs:15). Stock warning opened 07:49:45.498 (LogFile_0:7540).
- APFINFO misses: client 2 at 07:49:42.936–950 (LogFile_0:669–674), server 2 at 07:49:38.283–292 (InstanceServerErrorLog_Client0:1332–1333). No other instance error lines including continuations, no Lua errors in window.
- Archive add errors: client 31 (:16–416), server 30 (:234137–234205). Cursor texture errors 8 (:3761–3776); Missing_Models/Textures/Animations logs 62/63/1 lines. Offline lobby error 07:49:45.533 (:7555).
- No strategic or tactical instance, ClickScript search, commander or target module binary opens. No fee, forces, terrain or controls observed. D10 F/B2, W/X/E status, IDs, positions, self, directions, extras and setup rows unknown, not zero.
