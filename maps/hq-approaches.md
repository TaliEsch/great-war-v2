# Leave room to defend headquarters

On the [return to Bois des Caures](../docs/tests/held-ground.md), a flag stood only 3,604 units from the Allied headquarters. An enemy who held it could start four companies inside a circle of radius 2,200. That left little ground to defend. For new fields, leave **at least 5,000 units from each flag to both headquarters**. Measure in the map plane from the capture point, not its offset spawner.

## Eleven moves on ten fields

These are final control positions, in game X, Y. Apply them after loading the original surveys. Keep each headquarters and the left-to-right order of each army’s flags. Distances are to the nearer headquarters, rounded for display. The check uses unrounded values.

| Field | Site | Was | Now | Nearest HQ | Ground held |
| --- | --- | --- | --- | ---: | --- |
| [chateau-thierry-d2](chateauthierryc/land.json) | Allied 02 | 4200, 7400 | 2040, 5480 | 6,198 | Hold the open northern approach above Belleau, west of the command post. |
| [chateau-thierry-d2](chateauthierryc/land.json) | German 01 | -8800, -4200 | -1800, -5320 | 8,360 | Hold the open saddle between the woods. The disc crosses into the next German sector, not Allied land. |
| [compiegne-d1](compiegneb/land.json) | Allied 01 | -5940, 8620 | -7600, 6780 | 5,376 | Keep the clearing between the wood road and the valley lane. Scattered trees lie inside the ring. |
| [compiegne-d2](compiegnec/land.json) | Allied 03 | 5200, 7080 | 5640, 6820 | 5,053 | Keep the lower houses at the eastern spur junction. The wood edge stays within the circle. |
| [metz-d1](metzb/land.json) | German 02 | 7800, 8900 | 5880, 6460 | 5,192 | Guard the plateau approach from Vionville on the open side of the ridge. |
| [metz-d2](metzc/land.json) | German 02 | -3100, 8800 | -1040, 7580 | 6,569 | Watch the road up from Gorze across the open Rezonville fields. |
| [soissons-d1](soissonsb/land.json) | Allied 01 | -7720, 9400 | -9760, 6020 | 7,558 | Keep the Pargny crossing road on the dry approach, clear of the raised bank. |
| [thionville-d3](thionvilled/land.json) | German 02 | 1600, 8200 | 2440, 7780 | 5,233 | Cover the D 65 below the escarpment. The outer ring takes in an open tree. |
| [verdun-d1](verdunb/land.json) | Allied 01 | -6600, -8080 | -8520, -5740 | 6,468 | Cover the D 125 towards Haumont at the edge of the Bois des Caures. |
| [verdun-d2](verdunc/land.json) | Allied 01 | -6520, -8600 | -6040, -5420 | 6,195 | Hold the road from Beaumont towards Ornes before the D 905 junction. |
| [villers-bretonneux-d1](villersbretonneuxb/land.json) | Allied 02 | 8600, 7200 | 4080, 5540 | 5,912 | Control the road below the village as it leads up towards the orchard. |

## Reproduce the controls

Use the [saved fields](production.md) and their original survey inputs. Reproduce the old control byte for byte before moving a flag. The paper layouts, previous-map hashes and dry woodland receipts describe that earlier ground. Do not use the old coordinates as today’s orders or repaint the terrain from the new positions.

Move the capture point and its spawner together. Sample the height at the new centre and keep all other object data, including IDs. Compare both army claims, all firing-line sites, the eight entrances and saved movement meshes 15 and 17. A wood edge or scattered tree may lie inside the circle. The flag itself needs open, dry ground that infantry can reach from either side.

Only the `_CTRL.sob` hash changes in each linked `land.json`. Keep the other five layers. The moved flags do not require another editor save. This is a check of the saved field, not evidence of a new battle.
