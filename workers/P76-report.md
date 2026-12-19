# P76 · German reserves at Thionville · 19 Dec 2026 UTC
[Contract](P76-contract.md) agreed with E66 for each separate lead release. Build 17044257, General V2_TEST approach 0.1 `7a5117da591f` / `c043fccf3efc`, 39 hashes checked. Each `phase:1–2`, `runner:4–6`: isolated 30-minute offline claim. No notice input.
- **P76** 00:05:39 release. `runner:16,197–199` clients 00:06:19/00:09:37; `s01,r01` menus +150 each, earlier unknown. `m01–04` off → one activation and restart → alone Loaded.
- `c02` campaign selection 00:12:42.240, monotonic 294151.449. Only 89 s to the 22-minute Engage gate, too little for setup, load and checks. No campaign. `x01–03`, `runner:424,484–495` normal exit 00:13:44, status 0, peak 68.750°C. Restart overwrote first client main log; no manager binary open.
- **P76b** 00:17:33 release. `s01` menu +150, earlier unknown; `m01` alone Loaded, no restart. `c04–10`, `auto-briefing-2/end` fresh Allied Soldier May 1916, Will 580:580, Gold 6000 Supply 2000 RP 1→2. Belgian Liberation and Poison Death.
- `auto-front-1` map with no panel. `replay:16–19` first screen mismatch 00:25:22.660, cause unknown, no front click. I treated the refusal as an abort rather than taking over manually. `phase:48`, `runner:408–413,473–483` immediate STOP acknowledged, status 75, client exit 00:25:24, drain, peak 72.625°C.
- `InstanceLog_16000:234207–217,235046` strategic ClickScript search then Allied start 00:22:08.553, stock TGWStrategicAI binary 00:22:11.469 only. Incoming loss counter 1, event impact unknown.
- **P76c** 00:29:00 release, manual front planned. `runner:16` client 00:29:39; `s01–02` unchanged photosensitivity notice +150.020/+180.018 (identical RGB at both sizes). No input, Loaded unknown, no activation or restart.
- `phase:3–9`, `runner:184–189` immediate STOP acknowledged, status 75, client exit 00:32:41.
- `runner:250–260` drain, peak 66.125°C. Approach files resolved but no manager binary open. Notice persistence unexplained.
- **P76d** 00:35:57 release, [checked notice exception](P65-contract.md) unused. `runner:16` client 00:36:38; `s01` menu +150, earlier unknown. `m02` alone Loaded first client. No activation, restart or replay.
- `c02–04` Allied May 1916 Soldier settings. `phase:32–35` Begin Campaign click completed 00:40:48.038, then shell request timed out. No later frame. Immediate STOP, `runner:245–249` acknowledged, status 75, exit 00:40:52.
- `LogFile_0:7978,8149` Allied 1916 load requested; `InstanceLog_16000:239061–77` network setup only, no manager binary. `runner:311–321` drain, peak 69.000°C.

Removal, restoration with settings retained and exact 66-file engine hashes checked separately for each. Private `state.txt` per run covers windows, startup misses and diagnostics. No Engage, tactical entry, movement or decision evidence. Check shell reliability before any new release.
