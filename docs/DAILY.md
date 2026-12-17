# The Great War V2 0.11 · private daily

**Campaign experiment, not the owner trial.** English, single player. New campaigns only. Do not publish or share. Can a player pay for a depot site before gaining any regional pipeline capacity? This build asks for a separate level-zero site. It does not change working depots, starting regions, prices or discounts. It promises no wait or future delivery. Never load an existing save or use multiplayer. The skirmishes are original interpretations, not historical reconstructions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 32 files under `V2/` in the list. Reject changes or extras.
2. **This guide does not authorize a launch.** Require a dispatched play-test worker, prior agreement with an independent evaluator, evidence access and explicit lead release. Only that worker runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Follow the dispatched safety and capture rules. Act only in game, in front. Enable only **The Great War V2 0.11** (General, V2 Depot Site tile). Don't change other entries. Record any activation, restart and Loaded status separately. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.

## Campaign · May only, at most one order

- Start a new Allied Nations 1916 campaign on Soldier, no tutorial. Confirm May, 6,000 Gold and 2,000 national Supply. Record British Villers-Bretonneux (working Depot I, 400 pipeline / 900 local stock, II for 700) and empty Allied Montdidier and Amiens (both 0/0, nothing pending).
- **Hover first.** Both empty regions must offer only **V2 Depot Site** at **600 Gold**, clearly distinct from a working depot. Capture the name, description, price and any restrictions. If a control differs, a quote is ambiguous or Depot I is directly available, **do not buy**. The stock 200 Gold reduction lists tiers I–V, not the site; the displayed price still needs checking.
- Only if all checks match, click once at **Amiens**. Confirm only an identical order. Record immediate and settled readings, then reselect through the controls. Look for a distinct site, 5,400 Gold, national Supply still 2,000, Amiens still 0/0, unchanged controls and a next offer of stock Depot I for 400. Hover only on that offer. A stale panel is not proof.
- **No retry, upgrade, other order, End Turn or save.** Even a paid site with no capacity would not establish a forced wait, final price or delivery. This is not a second purchase test.

## Separate skirmish checks

Select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
