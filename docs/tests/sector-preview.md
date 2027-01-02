# Can I see where the trench will fit?

At Verdun the player saw a white preview and [lost the order without paying](held-ground.md). That proved the old refusal, not a useful preview. On Bellicourt the grid should turn orange and the Basic trench red as it crosses into the protected sector, well before it reaches the flag.

## One comparison at deployment

P238a uses `2f808731` and the [Bellicourt test](../../tools/twwf/bellicourt_grid_test.py), not the campaign package. The terrain, controls, templates and map script match the earlier archive byte for byte. Only the [test listener](../../tools/lua/V2_TESTBellicourtGrid.lua) chooses the sector. Its choice does not prove a flag survived a campaign return.

Use the German bank of **Bellicourt: Three approaches**. Keep the six default trench sections. The test marks Village X without changing ownership, resources or terrain. Crossing Y stays unmarked. Confirm the [interface bridge](bridge.md) and the live placement checks, not just the module list.

Record the default layout before trying to build. Match all six new player-owned sections to the German template and the 12 Supply it costs. Start the comparison from the balance **after** that purchase. Enemy construction is not part of the bill. Only then mark X and read the three placement checks.

Look between the middle trench bend and the bend towards Station A. They are at (4340, −1180) and (4340, 8420). On the German view, north is down. Use a horizontal Basic firing trench (the probe faces 269.98°) for every comparison. Each extends 960 units either side of centre.

- **One third along**, (4340, 2020), the entire span lies in Village X, bit 23. Even the near end is more than 3,460 units from the flag at (320, 400). The old 2,200 circle cannot explain a refusal.
- **Two thirds along**, (4340, 5220), it lies in the home sector, bit 27. This is the paid comparison.
- **Across the upper bend**, (7700, −8380), bit 24 belongs to Crossing Y. It must still allow the ordinary preview. Do not buy here.

First compare the painted grid **and** the trench itself with stock forbidden ground. Keep the tool, zoom, price and balance in view. All three sites must be legal under the original placement rule. The server’s separate check must reject only X. A check is not a purchase.

Before spending, compare the snapped previews in order: X, home, Y and the same X again. Use the live coordinates and sectors, not a guess from the picture. Without a match, skip both clicks. Otherwise try X once. Look for no trench, debit or refund. Only after a clean refusal, buy once at home. Match the new trench to the exact price paid. A click stopped at the preview does not prove a server order was intercepted.

Leave before Begin. Restore the mod list. This checks one kind of construction, not sales, upgrades or a campaign return.

## 28 December · previews without a purchase

OTT passed the visual comparison from the original pictures and phase record. All nine entries were off before and after the test. Only the Bellicourt test was active during it.

The default trenches took Supply from 6,750 to 6,738. The player selected a horizontal Basic trench for 2. Frame 17 shows the game's own refusal on no man's land. Frames 18 and 21 show the same orange grid and red trench at the two attempts over X. In between, the home and Y previews were white on a blue grid (19 and 20). The balance stayed at 6,738 through all four hovers. A hover costs nothing.

Gemini passed the engine checks. All six default sections matched. The base game allowed all three test sites. The server’s extra check rejected only X, by sector. The live grid, chain and validation paths each removed bit 23 from `0x9800000`, leaving `0x9000000`. The two launches with the test off had no Held Ground client events.

The client recorded the exact home and Y positions. Neither red preview produced an X coordinate. The grid can exclude a sector before the later position check runs. That explains why a picture can show the refusal without a matching coordinate record. It does **not** establish the exact rejected cell. The client had already started closing at 00:55:29 UTC when the live comparison checked whether it was safe to spend.

The comparison stopped before authorising a purchase. Neither the refused click nor the paid control was tried. This is **not** evidence of a sector-only server refusal. [P233e](held-ground.md) caught a real build order, but only inside the old circle.

The follow-up required a real campaign return. Pick otherwise legal ground wholly in the marked sector, beyond all carried circles. Try one Basic trench. Compare the snapped position, Supply, works and server orders before and after. A red preview and no order reaching the server can establish client prevention only. Do not force an order or repeat this skirmish.

## Bois des Caures · one order on a return

**P241a stopped at Load Game, 28 December.** Tester1 loaded only The Great War V2 0.29 (`dd800294`). The German May save from [P233d](held-ground.md) requires `V2_TEST held-ground 0.1`. The tooltip identified both names. Load Game stayed grey. Tester1 left the override unchecked and exited. No battle, order or new save. The file passing the runner’s checks does not mean the game accepts the loaded mod.

**P241b · ordinary Load on 28 December, `79e4806a`.** The [continuation](../../tools/twwf/held_ground_test.py) keeps the Held Ground TEST name and version. It ships the current campaign, not the old setup. Before sealing, [match the manager](../../tools/runner/save_identity.py) to the exact archive named by the checkpoint receipt. The runner alone checks and admits the save. Do not tick the mismatch override.

For a compatible return, use ordinary deployment with no gifted works or change of ownership by the test. Match the attack from Metz to Verdun at three stars. Read the [heading and limit](../archive/architecture-2026.md#selector-history) separately. At Begin the timer must take over. Keep the active campaign and the earlier Bellicourt skirmish distinct.

The old survey fixes open ground at (−4780, −8380). Match the terrain and scale, not the relocated flag. A1 now stands at (−8520, −5740) and G1 at (−7200, 3800). A horizontal Basic spans 960 units each way. The nearer end is about 3,834 units from A1. Check the full footprint against the southern sector boundary at −9380, allowing for registration and snapping. Position error of 600 units or more leaves the comparison open.

Check that the German placement mask loses A1’s bit 20. Correlate the actual click with the preview, balances and orders. A blocked click without a server order needs a paid comparison elsewhere on clear ground. No debit, refund or new work at the blocked site. Do not infer a server refusal from the absence of an order.

### What happened in P241b

Claude, Flags and Gemini read Tester1’s originals. The German save loaded with just the matching TEST active and the override off. Metz attacked three-star Verdun. The game selected Bois des Caures (19:2). A was German, X Allied. The two carried flags had zero initial score. The client removed A1’s sector from the German build mask and retained the rear. Both circles and both sector checks cleared at Begin.

- **Refused before purchase.** The whole A1 sector was orange. The Basic trench on open ground beyond both circles was red. The click at 11:23 UTC left Supply at 1,013 + 337 and built nothing. No placement reached the server. This confirms client prevention, not a hit on the server veto. See originals 25 and 26.
- **Paid comparison.** One Basic in the German rear at (7700, 12420) took Supply to 1,011 + 337. The server recorded one new trench, 2366. The trench and the two owners survived into live play, from 29:57 to 28:31. See 31, 35 and 37. The runner closed cleanly and both copies returned to stock.
- **Missing heading.** Original 23 shows the Held limit and capture goal, not “Attacking Verdun: Bois des Caures”. The stock list accepts a third address for its timer. That does not prove a third line painted during deployment. Check the heading alongside the limit during normal campaign play, not in another sector test.
