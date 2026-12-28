# Can I see where the trench will fit?

At Verdun the player saw a white preview and [lost the order without paying](held-ground.md). That proved the old refusal, not a useful preview. On Bellicourt a Basic trench should turn orange as it crosses into the protected sector, well before it reaches the flag.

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
