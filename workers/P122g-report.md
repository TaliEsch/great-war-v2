# P122g · activation left too little time to start the campaign

- 22 Dec UTC, private P122g, build 17044257, commission `3ca4df8e6484` (17/17), sole offline 50 min from 01:46:39.290.
- Both +150 waits: settled menus, no visible warning or photosensitivity input. Passive focus recovered at +8/+10 s, stayed yes.
- `start-01`, checked `auto-manager-end`: not Loaded. `start-02/03`: activated once and accepted restart; client two 01:50:30.
- `restart-01–03`: explicit Mod Manager hover, General V2_TEST commission DEPOT WORKS alone Loaded.
- `restart-04` 01:53:44.796 (phase 25): 425.507 s elapsed, only 42:54.493 left against 43:00 required before setup.
- No server arm or campaign. No town, order, turn, spy dismissal or depot timing measured. No retry or pooled evidence.
- `exit-01/02`: Exit Game hover and desktop confirmation; client exited 01:54:33. Runner 505–510 closed normally, drained, removed, restored; peak 69°C.
- Snapshot through 01:55:37.982, 67/67 hashes. Mod_Log_Client0 and Mod_Log_0:34–35 both XMLs at 01:50:33/34; no campaign instance or Commission binary open.
- InstanceServerErrorLog_Client0:1416–19 APFINFO ×2 each start (01:46:50/01:50:33); LogFile_0:669/673 ×2 at 01:50:39. First client log overwritten, unknown.
- Server/client megafile misses 60/31; client missing textures/models/animations 65/64/1, cursor errors 8, offline lobby error 3 once (7557, 01:50:41). No visible menu fault or current Lua error/assertion found.
- Hold for independent review. The activation path consumed the setup allowance before the player could test the wait.
