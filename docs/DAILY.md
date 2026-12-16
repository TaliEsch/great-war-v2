# The Great War V2 0.8 · private daily

**Campaign experiment, not the owner trial.** English, single player. New campaigns only. Do not publish or share. Supply orders are intended to cost 1,000 Gold at a time instead of 500. Buy a larger lot now or keep funds for reinforcements. This global experiment does not change conversion rates or starting funds. The AI can request a different amount. No depot change. No new map binding, campaign scripts, AI edits, regional effects or memory observer. No multiplayer. The skirmishes are original interpretations, not historical reconstructions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 32 files under `V2/` in the list. Reject changes or extras.
2. A play-test worker (AGENTS) runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Check a fresh `../game-shot` before **each** input. Act only in game, in front. Enable only **The Great War V2 0.8** (General, Supply orders tile). Don't change other entries. Accept the game's restart; the runner follows it. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.
4. **Campaign → New → Allies, May 1916 → Soldier.** Global Purchases shows the coins-to-crates order at **1,000 Gold**. This is not a depot or a National Will purchase. The price can be visible before the yield. In the verified 0.8 start, buying once moved Gold from 6,000 to 5,000 and national Supply from 2,000 to 2,400. The tooltip showed **400 National Supply** only after the click. Closing and reopening the menu preserved the balances. A purchase is a real commitment, not a way to preview the rate.

This is one observed transaction, not a guaranteed yield on other starts. The 500 Gold comparison comes from the stock data; the control run did not reach the menu. No further run is authorized by this guide. For a separately approved test, capture the price, any advance quote, starting balances, first settled balances and the same counters after reopening. Stop on an ambiguous offer. Never infer an advance quote from a tooltip first shown after purchase.

## What to observe, not assume

For separate skirmish checks, select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
