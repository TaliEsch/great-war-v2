# The Great War V2 0.10 · private daily

**Campaign experiment, not the owner trial.** English, single player. New campaigns only. Do not publish or share. This build asks for a two-turn delay between paying for Supply Depot I and gaining regional pipeline capacity. The definition is shared across regions; Amiens is the test site. No price, level II, national Supply order, battle-age or clock change. Never use a campaign save or multiplayer. The skirmishes are original interpretations, not historical reconstructions.

## Internal build and play-test

Lead build command (clean master with pinned private kits, under a heavy claim): `python3 -B -m tools.daily`. Optional `--install` checks the sealed ZIP in a new **uninitialized** private `work/private/daily-*/` compatibility root. This is an offline installation test only. Do not start a client there. Use the ZIP, not `mod/`, either solo kit, or a hand-edited folder.

1. Match the ZIP and revision to the tagged daily build record. Check `SHA256SUMS` in private scratch storage. Expect `INSTALL.md`, `REVISION.txt` and 32 files under `V2/` in the list. Reject changes or extras.
2. **This guide does not authorize a launch.** Require a dispatched play-test worker, prior agreement with an independent evaluator, evidence access and explicit lead release. Only that worker runs `../real-game-run --mod <tagged-daily.zip> [minutes]`; it installs the mod for the run and tidies up afterwards. Never copy files into the install or prefix by hand or change Steam settings. Stop on Steam sign-in or auth and report it.
3. Follow the dispatched safety and capture rules. Act only in game, in front. Enable only **The Great War V2 0.10** (General, Supply depots tile). Don't change other entries. Record any activation, restart and Loaded status separately. Stop on unexpected prompts, script errors, missing cards or wrong mod. Close normally without saving. Never open an existing campaign.

## Campaign · one order at Amiens

- Start Allied Nations, Soldier, May 1916. Record empty Montdidier and prebuilt Villers-Bretonneux as untouched controls. At empty Amiens, hover **before buying**. Capture the name and price together. Expect **V2 Depot I (2 turns)**. A legible stock Supply Depot I still permits timing the order, but record the missing custom name separately. Buy only a clearly identified level I at 400 or 600 Gold.
- Place one order at Amiens. Record the debit and reselect Amiens via Montdidier in May. Even if delivery is immediate, inspect all three regions again in June and July. No second purchase or upgrade. Compare tier, pending status, pipeline capacity and local stock with both controls. Record Gold and national Supply separately, including other gains and losses.
- Look for payment in May and the first capacity increase in July. The tooltip, a debit or a change of month alone proves no delay. Record an immediate increase too. This does not test tactical access to supply.

## Separate skirmish checks

Select by name, not flag. Keep runs short. Record actual timer, side, supply, optional placements, AI movement, reserve arrivals and the point count before and after capture. Compare opposite seats at the same settings. Keep frames and logs private. A request is not a placement. The clock reaching zero does not prove a win.

- **V2 | Setup only: Belleau** — Allies south, Central Powers north. Expect two points plus HQ each (3:3). Optional layout requests eight basic trenches per side. Green paint gives no forest cover. Check whether arrivals leave the southern reserve band and can skirt the corners.
- **V2 | Bellicourt: Three approaches** — Allies west with the station (2/5); Central Powers east with village and southern crossing (3/5). Optional layout requests six pieces per side. Check the crossing, eastern recess and reinforcement exits. No playable tunnel or guaranteed cover from paint.
