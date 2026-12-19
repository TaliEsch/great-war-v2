# P80 / P80b · no confirmed rainy site

- 19 Dec UTC, 17044257; isolated RESUMED, offline rain `504d052aee54` (`7de99e86fb25…`, 7/7). Latest and direct focus yes at each +150.
- P80 client 07:19:21: `start-01` notice, `auto-notice-1` one Space 07:21:57; `auto-notice-end`, `start-02/03` unchanged. STOP +180 07:22:21, operator shutdown 75, exit 07:22:23. No manager, activation, restart or campaign.
- P80b clients 07:25:50 / 07:29:17: `start-01`, `restart-01` main, no notice observed, no notice input. `auto-manager-end` Not Loaded; `start-02/03` rain only, one restart; `restart-02/03/04` manager label, General WATERLOGGED alone Loaded, back to main.
- `auto-campaign-5/end` fresh Allied 1916 Soldier in 22.10 s from main to loading (step 2 matched second observation, no handoff). `setup-01…03` Continue, Allied film Esc, bulletin. `auto-briefing-2/end` May, 6,000 Gold, 2,000 Supply, 1→2 RP. No objectives collected or turn advance.
- `map-01…30`: 18 named Allied panels, 16 empty effects; Arras Rolling Hills (`09`), Verdun Pride of France (`12`). Château-Thierry I locked by research (`02`); no rain tooltip or eligible pair confirmed. Edge hover did not pan; Ypres clipped, not a whole-map search.
- Fixture miss: no unlock, refusal, quote, purchase or recheck. Need a reachable, confirmed wet site. `exit-01…06` quit without saving, Exit Game tooltip, desktop confirmation; normal exit 07:44:42. 58 frame pairs.
- P80b `Mod_Log_Client0:20`, `Mod_Log_0:20` 07:29:19/20 resolved V2_Rain.xml; `Mod_Log_0:22–23` text, `LogFile_0:2349` Rainy Season type 07:29:25. `13578–13607` 07:33:02: 16 rain pawns, no town names; adjacent hubs do not establish ownership.
- `InstanceLog_16000:34797–34807` 07:32:56 one strategic ClickScript lookup group before start (`InstanceErrorLog_16000:2043` symbols only); `35553` 07:32:59 stock TGWStrategicAI binary, no competing commander. No Lua errors or failed assertions seen.
- Historic morale source warnings ×15 (`34847–35090` 07:32:56), packet splits ×2 (`35693,36362` 07:32:59/07:33:01). `LogFile_0:8072–8087` PostFx misses ×10; map texture errors ×12 (`10758–17495` 07:32:57–07:43:52). Map and inspected controls usable.
- `InstanceServerErrorLog_Client0` contained only APFINFO: P80 `818–819` 07:19:24; P80b `820–823` pairs 07:25:53/07:29:19. `LogFile_0` pairs `667,671` 07:19:28 / `669,673` 07:29:24; P80b first client overwritten, unknown.
- P80 / P80b retained clients: archive errors 31/31 (servers 30 each), cursor 8/16, missing texture/model/animation rows 63/62/1 and 144/143/1. Lobby error 3 `7404/7406` 07:19:31/07:29:26; P80 last slow render `7408`, no input logged.
- `runner.log`: P80 drain confirmed, P80b closed status 0; peak 66.25/74.75°C. Both removed, restored (settings retained), `engine.sha256` exact 66/66 each.
