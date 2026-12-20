# E90 · [P100 evaluation](../docs/tests/E90.md) · 20 Dec 2026 UTC

- **FAIL:** one gun moved and spent; regional 880→760 but 720→720. No promotion or ledger edit. Checked originals against [report](P100-report.md) `3d3bbe8ec47b` and [contract](P100-contract.md).
- `isolation`, `phase:1–14`, `runner:4–19,210–212`: sole running claim, own PID/session, RESUMED, offline 30 min, agreed 17044257 seal `fcf6017221ae` / `f25daf4912e1…`, 7/7 hashes, five mod files.
- Both clients front immediately, first full frames +150 s at menus, no notice observed. Foreground checks logged. Checked manager, none Loaded, one activation restart; tooltip then General V2_TEST siege alone Loaded (`c1-01–03`, `auto-manager-end`, `c2-01–04`).
- `auto-campaign-5/end`, `load-01–03`, `auto-briefing-2/end`: new Allied Soldier 1916, 77 s quiet, Continue then film Esc, opening RP 1→2 (`MBL_Log_16000:149–157`). No pan. All 15/12/10/7 min margins held.
- Both `Mod_Log_0/Client0:20` resolve V2_Siege.xml. `LogFile_0:7817,8065`, `InstanceServerLog_Client0:174101`, `InstanceLog_16000:15072–82,15828`: Allied strategy 05:37:16, one matching pre-start ClickScript search, stock TGWStrategicAI.lua binary 05:37:19. No competing commander, other script error, assertion or lost events found.
- `InstanceErrorLog_16000:2082` symbol echo only. APFINFO pairs `InstanceServerErrorLog_Client0:928–931` 05:29:55/05:33:26, `LogFile_0:669,673` 05:33:30. First client log overwritten, unknown.
- Each server: 30 archive errors, two unknown options. Instance: 15 morale warnings, three split packets. Final client: 31 archive, one lobby error 3, 16 cursor, ten PostFx, 12 texture errors; 144/143/1 missing texture/model/animation entries. Controls responsive.
- `exit-01–05`, `runner:1053,1110–21`: quit without saving, Exit Game tooltip, desktop confirmation, normal exit 05:48:48, drained status 0, peak 67.75°C, removed and restored. 55 frame pairs, exact 66/66 engine manifest, window 05:29:44.676–05:49:51.683.
