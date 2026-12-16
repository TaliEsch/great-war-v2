# The Great War V2 0.6 · private daily

**Internal test only, not the owner trial.** The tagged 0.6 build reached live play on both maps. Belleau passed as a setup-only skirmish. Bellicourt movement and Station capture were observed; the HQ fell before Y transit. See [evidence](tests/day2-results.md). English single-player skirmishes. No campaign changes, bonus objectives, stock-map variants, replacement AI or multiplayer. Do not publish or share. These are original interpretations, not reconstructions of historical missions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` against the contents in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 31 files under `V2/` in the list. Reject changes or extras.
2. A play-test worker (see AGENTS) runs the game with `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Don't copy files into the install or prefix by hand and don't change Steam settings. Stop on a Steam sign-in or auth prompt and report it.
3. Take a fresh `../game-shot` before **each** input and act only with the game in front. Enable only **The Great War V2 0.6** (Belleau and Bellicourt on one tile). Do not change other entries. Accept the game's restart prompt; real-game-run follows the restart. Stop on unexpected prompts, script errors, missing cards or wrong previews.
4. In **Skirmish → Map List**, verify the highlighted name and matching preview before proceeding. Capture deployment and live play separately. Close normally through the game; real-game-run finishes cleanup. Report any failure; do not attempt manual repair. These instructions supersede private-copy play instructions inside the original day-two ZIP, whose bytes remain pinned.

## What to observe, not assume

Select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
