# P28 · Belleau opponent differed before the price edit · 17 Dec 2026 UTC

- S01, auto-manager: one offline [wallet](P22.md) run, build 17044257. Photosensitivity cleared without input; second notice not captured. No save warning seen. All off → enabled only wallet → one restart → only `V2_TEST wallet` Skirmish Map Loaded, TEST ONLY BELLEAU / WALLET tile.
- S02d–f: new `V2 | Setup only: Belleau`, British Allies vs Central Powers, Soldier, Early War, Summer, 20:00. Player Empty, 10,000 loadout + 2,000 reserves.
- `auto-infantry-end`: Player Infantry, 4,700 + 2,000, 2/5 technologies, 17 occupied company cards.
- S03a–b: first Enemy view showed **Siege/Air, 2,500 + 2,000**, 4/5 technologies, 18 occupied cards. Tooltip partly obscured tech icons. Counts and prices in private `state.txt`.
- Stopped under the [contract](P28-contract.md): not [E16’s Infantry, 4,750 + 2,000](../docs/tests/E16.md). No opponent edit or battle. Neither the cause of the different preset nor its effect on tactical funds is known.
- S04a–c: backed out and exited without saving. `runner.log:560,619–621`: client exited 12:51:50 UTC, closed without timeout, V2_TEST removed, restoration confirmed with settings retained.
- E18 to check S01b onward, replay frames, `phase.log`, `state.txt` and `runner.log` independently. A future comparison needs a confirmed Enemy preset before changing one price.
