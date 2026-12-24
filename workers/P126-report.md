# P126 · 22 Dec 2026 UTC · The May quote stayed open after OK

- One isolated offline run, 17044257, `7a6edc3ac42a` (16/16, 14 mod). Private P126 heavy/runner/phase/watch/replay logs; replay monotonic sends estimated separately.
- Clients 06:55:26 and 06:58:59; first focus recovered passively by +9 s, then steady. No warning seen or dismissed (`start-01`, `restart-01`).
- `auto-manager-end` empty Loaded; `start-02/03` one activation/restart; `restart-02/04` tooltip then V2_TEST upkeep · FRONTLINE UPKEEP alone Loaded. Sole server watch armed 07:02:38.
- `auto-campaign-5`, `campaign-load`, `setup-01/02/03`, `auto-briefing-2/end`: fresh Allied Soldier May 1916, 2 Allied research points total, 6,000 Gold / 2,000 Supply.
- `may-01` 07:06:00: readable 15 × 8 = 120 each, Thionville 128 vs Metz 120, attack 100. One OK (646,409), Input_Log_0:77–84 down/up 07:06:16.869–870.
- `may-02/03` 07:06:20/36 identical RGB even at full size: highlighted OK, same quote and bank. No reclick, End Turn, orders or spend. Closure, both payments, ownership and June unobserved.
- InstanceServerLog_Client0:18984/19599 starts; :20137–38 and LogFile_0 (L)7980/8206 → InstanceLog_16000 (I)324032–34 at 07:03:14.811. Stock strategic AI / upkeep binary opens I324864/325399.
- EventsLog_16000:319–20 German opening 2,000 Supply / 6,000 Gold; I324950/977 Allied→Allied only. I327120 one send 07:05:43.492; L15274–86 **two** display RPCs, pause requests and DialogBox opens (UI and client).
- I327173–78 one unpause, handler in upkeep and victory scripts; pings continue, time 149200 through I327221. Check duplicate display delivery before retest; neither stacking nor callback success established.
- InstanceServerErrorLog_Client0:1436–39 APFINFO 2+2, L669/673 two (first client overwritten, unknown); I324025–30 one pre-start ClickScript search, InstanceErrorLog_16000:5583 echo only.
- L7555 lobby failure, 10 HDR, 16 cursor, 8 map texture errors; Missing_Textures:133 close icon at 07:05:43.533. No assertion, Lua error or explicit event loss found; connection metrics 70785–70931 lost packets steady 2 in / 0 out.
- Uncertain dismissal: STOP 07:06:48.979, not normal exit. Runner 638–642/703–707 acknowledged, status 75, client gone 07:06:50, drain, peak 69.125°C, removal and restoration confirmed. Snapshot 06:55:18.570–07:07:56.187, 67/67 hashes including rotations.
