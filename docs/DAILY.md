# The Great War V2 0.6 · two private skirmishes

**Internal trial candidate, not a release.** English, single player. The two battlefields are original interpretations. No campaign changes, depot sites, prototype bonuses or TEST controls. Never open an existing save or use multiplayer. Do not publish or share.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 31 files under `V2/` in the list. Reject changes or extras. The older Day 2 build has the same manager label: use the exact archive digest and revision, not the label alone.
2. **This guide does not authorize a launch.** Require a dispatched play-test worker, prior agreement with an independent evaluator, evidence access and explicit lead release. Only that worker runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Follow the dispatched safety and capture rules. Act only in game, in front. Enable only **The Great War V2 0.6** (Skirmish, Belleau and Bellicourt tile). Don't change other entries. Record any activation, restart and Loaded status separately. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.

## Skirmish

Choose by name, not flag. Check the side and orientation on the preview and again before deploying. The optional layouts request basic trenches. Check the ground before using them: a Supply deduction alone does not show what was placed.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. No playable tunnel or guaranteed cover from paint.
