# Deep Front map layout rule (Tali, 22 Dec 2026)

Applies to every **Depth 1 or deeper** map, for either side attacking. Worked example: Ornes, not yet reviewed or played. "Attacker" is the side that won the previous field; "back edge" is its own edge.
**Depth 0 maps are exempt** from the captured-ground points (1, 2 and 6), because nothing carries into them. They still get even entrances.

1. **Shift: three steps.** On a 20x25 field (31,040 units of play), move 560 rows (22,400 units). On other sizes, use the whole grid step nearest 72% of the playing depth, then check point 2.
2. **HQs.** The attacker takes over the captured HQ, about 2,300 to 4,000 units from its back edge. The two HQs stand about as far apart as on stock maps (23,000 to 27,000 on 20x25). Move the defender's HQ if needed, never the captured one.
3. **Entrances: 5 v 5, same pattern.** Three on each side's back edge, one on each side edge just behind that side's flag.
4. **Flags.** Two each. The attacker's flags sit closer to no man's land than the defender's. Every march stays inside the range measured on stock maps.
5. **Ground.** Buildable ground near 1.10:1 or closer, and 5,480 to 6,080 units between the front lines. Uneven height is fine and must be reported.
6. **Captured trenches.** Ground beyond the back edge is left off the map. A work across that edge, or touching a back-entrance no-build pocket, is left behind whole with its links. Never slice one, and never move or shorten one to fit. Pockets are small and separate, not a full strip. They may go if a game test shows entrances work with a trench on them.
7. **Real ground.** New terrain comes from real elevation and period map sources, and shared ground is copied exactly.
8. **Picture.** Every candidate comes with an overview showing entrances, buildable ground, no-build areas, HQs, flags, front lines and captured ground.

If a map cannot meet a point, say which one and why, and stop for a decision. Do not quietly use a smaller shift. Nothing here is proven in the game yet: Ornes is the first test.

## Generator procedure (Tali, 22 Dec 2026)

**Two kinds of map.** A *depth map* is part captured ground (copied exactly) and part new ground. A *new tile* (Depth 0) is all new ground. The freedom below applies to new ground on both.

1. **Terrain first.** Take real height, rivers, woods, roads and villages for the region (France: IGN height data and the 1820–1866 staff map; elsewhere the sources in the map study). Remove anything built after the war. Never reshape the land to make a site fit.
2. **Then place HQs, flags and entrances to suit that land.** The generator chooses freely on new ground. Coordinates in earlier sketches are starting points, not targets. The captured HQ is the one fixed site.
3. **HQs:** 2,300 to 4,000 units from the back edge. Prefer sheltered ground out of sight of the enemy line, such as behind a rise, a wood or a village, with a road close by. Not on an exposed crest, in a river bottom or boxed in. All sides open to movement.
4. **Flags:** put each on something worth fighting for: a crossroads, village edge, wood edge, bridge, spur or hill. One towards each flank, and give the two a different character, such as high and open against low and covered. Not on ground with a single approach.
5. **No man's land** follows the land, not a ruled line, inside the gap in point 5 of the layout rule.
6. **Limits stay firm.** Marches, relief, cover and approaches must stay inside the measured stock ranges. If good ground and a limit conflict, keep the limit and try the next site.
7. **Compare at least three layouts** per map. Give the numbers and one plain sentence for why each HQ and flag sits where it does.

## Seasons and war years

- **Seasons need no extra map.** The game sets snow, rain and tree season when the battle starts, from the campaign month: winter Dec–Feb, summer trees Mar–Aug, autumn Sep–Nov. Each map must use seasonal tree models and carry the rain, summer and winter picture settings. Never bake snow or autumn into the ground.
- **War years do need extra terrain.** Stock has three looks: to the end of 1914, 1915–1916 and from 1917, selected by `AlternatesByDate`. Craters change real ground height, so textures alone cannot do it.
- **Keep the extra files small.** Make one master map. A war-year version replaces only the terrain file. HQs, flags, entrances, trench ground, movement data and, where scenery allows, the object layer and minimap are shared. Untested until one version is loaded in game.
- **Same layout in every year.** Keep new craters off HQs, flags, entrances, roads and captured-trench sites. Shared ground between two depths must match within the same war year.
- **Order:** 1915–1916 look first, since that is what current tests use. Add the other two once a map is proven.
