# Deep Front map layout rule (Tali, 22 Dec 2026)

Applies to every **Depth 1 or deeper** map, for either side attacking. Worked example: Ornes, not yet reviewed or played. "Attacker" is the side that won the previous field; "back edge" is its own edge.
**Depth 0 maps are exempt** from the captured-ground points (1, 2 and 6), because nothing carries into them. They still get even entrances.

1. **Shift: normally three steps.** On a 20x25 field (31,040 units of play), move 560 rows (22,400 units). Point 2 decides: if that leaves the captured HQ more than 4,000 units from its back edge, move four steps (600 rows). Ornes needs three; Bezonvaux needs four, because its captured HQ starts further back. On other sizes, use the whole grid step nearest 72% of the playing depth and apply the same test.
2. **HQs.** The attacker takes over the captured HQ, about 2,300 to 4,000 units from its back edge. The two HQs stand about as far apart as on stock maps (23,000 to 27,000 on 20x25). Move the defender's HQ if needed, never the captured one.
3. **Entrances: 5 v 5, same pattern.** Three on each side's back edge, one on each side edge just behind that side's front flag. Every entrance needs a `MapSpawnZone`, about 1,043 units deep. The editor manual says it keeps other units out and protects arriving troops from being targeted, so never remove it.
4. **Flags.** Two or three each, following [the stock limits](#stock-limits-for-hqs-and-flags). On depth maps the attacker's front flag sits closer to no man's land than the defender's.
5. **Ground.** Buildable ground near 1.10:1 or closer, and 5,480 to 6,080 units between the front lines. Uneven height is fine and must be reported.
6. **Captured trenches.** Ground beyond the back edge is left off the map. A work across that edge, or touching a back entrance zone, is left behind whole with its links. Never slice one, and never move or shorten one to fit. On captured ground use three separate entrance zones, not a full strip.
7. **Real ground.** New terrain comes from real elevation and period map sources, and shared ground is copied exactly.
8. **Picture.** Every candidate comes with an overview showing entrances, buildable ground, no-build areas, HQs, flags, front lines and captured ground.

If a map cannot meet a point, say which one and why, and stop for a decision. Do not quietly use a smaller shift. Nothing here is proven in the game yet: Ornes is the first test.

## Generator procedure (Tali, 22 Dec 2026)

**Two kinds of map.** A *depth map* is part captured ground (copied exactly) and part new ground. A *new tile* (Depth 0) is all new ground. The freedom below applies to new ground on both.

1. **Terrain first.** Take real height, rivers, woods, roads and villages for the region (France: IGN height data and the 1820–1866 staff map; elsewhere the sources in the map study). Remove anything built after the war. Never reshape the land to make a site fit.
2. **Then place HQs, flags and entrances to suit that land.** The generator chooses freely on new ground. Coordinates in earlier sketches are starting points, not targets. The captured HQ is the one fixed site.
3. **HQs:** follow the stock limits below. Prefer sheltered ground out of sight of the enemy line, such as behind a rise, a wood or a village, with a road close by. Not on an exposed crest, in a river bottom or boxed in.
4. **Flags:** put each on something worth fighting for: a crossroads, village edge, wood edge, bridge, spur or hill. Do not line them up. Stagger them in depth and give each a different job.
5. **No man's land** follows the land, not a ruled line, inside the gap in point 5 of the layout rule.
6. **Limits stay firm.** Choose freely inside the stock limits. If good ground and a limit conflict, keep the limit and try the next site.
7. **Compare at least three layouts** per map. Give the numbers and one plain sentence for why each HQ and flag sits where it does.

## Stock limits for HQs and flags

Measured 22 Dec on the two stock maps whose layouts are open: the skirmish test map (2 flags each) and Vimy (3 each). **Provisional:** widen them only from the survey of the other campaign maps.

| | Stock range |
|---|---|
| HQ to its back edge | 2,340 to 3,960 units |
| HQ across the map | anywhere from the middle to 8,600 off centre; both HQs may be on the same side |
| Front flag | one per side near the middle, 3,580 to 3,630 from the centre line and 1,660 to 2,440 behind its own front |
| Middle flag (Vimy) | 6,770 to 6,790 from the centre line, about 4,050 behind its front, out on a flank |
| Deep flag | 9,980 to 11,620 from the centre line, as far back as the HQ, on the other side of the map from it |
| Flag to side edge | at least 4,280 |
| March from own HQ | 0.27 to 0.61 of the map depth |
| March from enemy HQ | 0.55 to 1.09 of the map depth |
| Open approaches | 2 to 8 of 8 |

- **Pattern:** a half turn, not a mirror. Each flag has an enemy counterpart with the same job, often on the opposite flank. A front flag draws the fight early, a deep one rewards a breakthrough.
- **Use the whole range.** Neighbouring maps must not share one template. An off-centre HQ or a deep flag is welcome where the land supports it.
- A deep attacker flag on captured ground must not touch a captured work. Three flags on a campaign map need one game test first.

## Woods, water and blocked ground

On the skirmish test map 16% of the playing area is marked as something other than clear ground, in patches up to about 15,500 cells. Vimy has none. **Bezonvaux and the Ornes draft also have none, so their woods are only scenery.** New maps should use real features:

- **Large real woods → Dense Forest.** No trenches or tanks inside, and infantry hide there. Paint Brush first, a different context value per wood, then trim the Brush edge so tanks beside it do not hide.
- **Rivers, ponds, quarries, large pits → Pit.** Nobody crosses, but everyone can see and shoot over it. Leave real bridges and fords open.
- **Avoid** Steep, Cliff and Impassable inside the playing area. The manual warns that Steep and Impassable cause pathing trouble.
- **Limits:** 0 to 16% of the playing area. Every flag and HQ keeps at least two separate routes, one of them open to tanks. No blocked ground on an HQ, flag, entrance zone or captured work. Count buildable ground after subtracting it, and keep point 5's balance.
- Use blocked ground to create choices: a covered infantry approach, a tank gap, a river that splits the front. Say what each patch is for.
- On captured ground copy the earlier map's woods and water exactly.

## Seasons and war years

- **Seasons need no extra map.** The game sets snow, rain and tree season when the battle starts, from the campaign month: winter Dec–Feb, summer trees Mar–Aug, autumn Sep–Nov. Each map must use seasonal tree models and carry the rain, summer and winter picture settings. Never bake snow or autumn into the ground.
- **War years do need extra terrain.** Stock has three looks: to the end of 1914, 1915–1916 and from 1917, selected by `AlternatesByDate`. Craters change real ground height, so textures alone cannot do it.
- **Keep the extra files small.** Make one master map. A war-year version replaces only the terrain file. HQs, flags, entrances, trench ground, movement data and, where scenery allows, the object layer and minimap are shared. Untested until one version is loaded in game.
- **Same layout in every year.** Keep new craters off HQs, flags, entrances, roads and captured-trench sites. Shared ground between two depths must match within the same war year.
- **Order:** 1915–1916 look first, since that is what current tests use. Add the other two once a map is proven.
