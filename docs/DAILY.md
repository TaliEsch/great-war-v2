# The Great War V2 0.7 · private daily

**Campaign experiment, not the owner trial.** English, single player. New campaigns only. Do not publish or share. A first supply depot is meant to take one turn instead of appearing instantly. Choose where to invest in advance, or keep the funds and rely on established depots. This changes a shared campaign object for both sides. No new map binding, campaign scripts, AI edits, regional effects or memory observer. No multiplayer. The skirmishes are original interpretations, not historical reconstructions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 32 files under `V2/` in the list. Reject changes or extras.
2. A play-test worker (AGENTS) runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Check a fresh `../game-shot` before **each** input. Act only in game, in front. Enable only **The Great War V2 0.7** (General, Supply depots tile). Don't change other entries. Accept the game's restart; the runner follows it. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.
4. **Campaign → New → Allies, 1916**. Select an owned region without a depot, e.g. Amiens. Check **V2 Supply Depot I (1 turn)** before ordering. Record date, region, price, balance and local supply limit before purchase, immediately afterward, and after one turn. Reselect the same region. Look for a pending order then completion and a higher limit, with no second payment. Compare an untouched region and a prebuilt depot. Instant capacity, no completion, duplicate charge, damaged starts or a label alone do not pass. Stop after the comparison. The delay is an experiment, not guaranteed by the name.

## What to observe, not assume

For separate skirmish checks, select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
