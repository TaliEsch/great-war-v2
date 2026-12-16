# The Great War V2 0.9 · private daily

**Campaign experiment, not the owner trial.** English, single player. New campaigns only. Do not publish or share. This diagnostic changes a **global** battle-age multiplier and instruments two existing tactical variants. Unrelated campaign fronts can age differently. No custom terrain, AI, depot, larger Supply order or strategic observer. Do not use a campaign save. This is not a pilot region. No multiplayer. The skirmishes are original interpretations, not historical reconstructions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 36 files under `V2/` in the list. Reject changes or extras.
2. A play-test worker (AGENTS) runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Check a fresh `../game-shot` before **each** input. Act only in game, in front. Enable only **The Great War V2 0.9** (General, Deep Front tile). Don't change other entries. Accept the game's restart; the runner follows it. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.
4. **Campaign → New → Allies, May 1916 → Trainee.** One authorized test: engage Verdun » Thionville manually, return to campaign, engage the same front a second time. Confirm direction and same owners on both visits. No other orders. See [witness criteria](tests/deep-front.md). Capture both deployments including the `DF` tag, `R` region, `N` prior battles, `Age` and raw instance name before any orders. Missing, clipped or contradictory data is inconclusive. Close without saving.

## What to observe, not assume

For separate skirmish checks, select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
