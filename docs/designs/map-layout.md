# Deep Front map layout rule (Tali, 22 Dec 2026)

Applies to every **Depth 1 or deeper** map, for either side attacking. Worked example: [Ornes](../../maps/ornes/README.md). A layout check does not prove it plays. "Attacker" is the side that won the previous field; "back edge" is its own edge.
**Depth 0 maps are exempt** from the captured-ground points (1, 2 and 6), because nothing carries into them. Every other point applies to them too.

1. **Shift: three steps, on every map.** On a 20x25 field (31,040 units of play), move 560 rows (22,400 units). On other sizes, use the whole grid step nearest 72% of the playing depth.
2. **HQs.** The attacker takes over the captured HQ, about 2,300 to 4,000 units from its back edge. Bezonvaux lands at 5,540, the far end of the stock range, which is accepted. The two HQs stand 21,600 to 30,100 units apart, as on stock maps. Move the defender's HQ if needed, never the captured one.
3. **Entrances: 4 v 4, same pattern (Tali, 22 Dec).** Two on each side's back edge, and one on each side edge **in front of** that flank's flag: nearer no man's land than the flag, but inside its own side's ground. If a flank has two flags, use the front one. If it has none, line the entrance up with that side's nearest flag. **No entrance may ever stand in no man's land or enemy ground.** Keep it at least 800 units behind its own front line. If that leaves no room in front of the flag, put the entrance level with it, or behind it. **Never move a flag to make room for an entrance.** Drop a side entrance only as a last resort, and then drop the other side's matching one too. Every entrance needs a `MapSpawnZone`. The editor manual says it keeps other units out and protects arriving troops from being targeted, so never remove it. Stock maps have at least five per side, so 4 v 4 needs a game test.
4. **Flags.** Two or three per side: the generator chooses to suit the land, with the same number for both sides. Every flag must be at least **5,000 units** from both HQs, measured centre to centre on the map. A carried flag gives its holder a 2,200-unit deployment circle. Leave room for the fight beyond it. Follow [the stock limits](#stock-limits-for-hqs-and-flags). On depth maps the attacker's front flag sits closer to no man's land than the defender's.
5. **Ground.** Buildable ground near 1.10:1 or closer, and 5,480 to 6,080 units between the front lines. Uneven height is fine and must be reported.
6. **Captured trenches.** The falling-back side's emplacements are destroyed and never carried (Tali, 22 Dec). Ground beyond the back edge is left off the map. Any work across that edge, or touching the back strip, is left behind whole with its links; losing it from the deeper map is fine (Tali, 22 Dec). Never slice, move or shorten one to fit. **Left behind never means deleted:** the earlier map keeps its own record, and on return each work left behind must be back with the same place, type, facing, owner and damage. Shared works return in their latest condition. Fail the map chain if any is missing.
7. **Real ground.** New terrain comes from real elevation and period map sources, and shared ground is copied exactly.
8. **Picture.** Every candidate comes with an overview showing entrances, buildable ground, no-build areas, HQs, flags, front lines and captured ground.
9. **Full no-build strip on all four edges, as on stock maps (Tali, 22 Dec).** That includes the back edge on captured ground, about 1,040 units deep. Set the inner edge of the two side strips from this map's trench grid, so at most 80 units remain between the end of the outermost legal trench and the strip. Infantry need about 120. The side strips may not cost a legal trench site. On Ornes that means about 1,140 units wide, up from 800. First battle test: infantry must not get round the end of a full trench line.

If a map cannot meet a point, say which one and why, and stop for a decision. Do not quietly use a smaller shift. Bezonvaux tests captured works. Ornes tests reinforcement and fighting.

## Generator procedure (Tali, 22 Dec 2026)

**Two kinds of map.** A *depth map* is part captured ground (copied exactly) and part new ground. A *new tile* (Depth 0) is all new ground. The freedom below applies to new ground on both.

1. **Terrain first.** Take real height, rivers, woods, roads and villages for the region (France: IGN height data and the 1820–1866 staff map; elsewhere the sources in the map study). Remove anything built after the war. Never reshape the land to make a site fit.
2. **Then place HQs, flags and entrances to suit that land.** The generator chooses freely on new ground. Coordinates in earlier sketches are starting points, not targets. The captured HQ is the one fixed site.
3. **HQs:** follow the stock limits below; the defender's may be well off centre. Prefer sheltered ground out of sight of the enemy line, such as behind a rise, a wood or a village, with a road close by. Not on an exposed crest, in a river bottom or boxed in.
4. **Flags:** put each on something worth fighting for: a crossroads, village edge, wood edge, bridge, spur or hill. Do not line them up. Stagger them in depth and give each a different job. A village street may run through a capture circle. Check the actual buildings, approaches from both sides and room to capture rather than clearing the circle.
5. **No man's land** follows the land, not a ruled line, inside the gap in point 5 of the layout rule.
6. **Limits stay firm.** Choose freely inside the stock limits. If good ground and a limit conflict, keep the limit and try the next site.
7. **One good layout** per map. Draw a second only if the first fails a check (22 Dec). Give the numbers and one plain sentence for why each HQ and flag sits where it does.

## Checklist before the Map Editor

Lessons from Bezonvaux and Ornes (Tali and Claude, 22 Dec). Every later map must meet all eleven before its Save As, with one line per item in its README. They bind mass production too.

1. **Captured ground** is an exact copy in every terrain layer.
2. **No false ridges or steep belt** where new ground starts.
3. **One period map is enough** (Tali, 23 Dec). Keep the main roads, villages and big woods recognisable, without metre limits or rework for small differences. Play wins over history. Keep natural shapes, exact joins, stock field and attack side. Use comparable stock villages and roads across the whole field. Match how houses and roadside scenery cluster, face the street, stand back from it and fit around trenches and flags. Explain differences needed for local geography or access.
4. **Natural roads.** Each turn of 50 degrees or more is shown on a period map or rounded. Surface, line and width carry on across the join.
5. **No road stops dead** in open ground or on a shared straight line. It joins another road, leaves the map or has a stated reason, such as a farm track.
6. **Whole junctions.** Where a kept road passes a period crossroads or fork, include every arm that the period map shows.
7. **Ground is not too smooth** beside captured ground. New ground gets the same kind of wear: small bumps, old shell holes, banks and ditches, fixed for every visit. Due after the there-and-back milestone and before mass production.
8. **Blocking water and woods look blocking**, stay off roads, sites, fronts, entrances and captured ground, and leave every flag and HQ reachable from every entrance.
9. **Only firing trenches, communication trenches and HQs need to fit** on captured ground. Emplacements and wire never cross.
10. **Overlay sheet.** Lay the new roads over the period map and look at it before the save. This found the missing arms on Ornes; numbers alone did not.
11. **Water joins up** (Tali, 25 Dec). A river or stream carries on across every join with captured or base-game ground, at the same line and width, and no stream stops dead in open ground: it leaves the map, joins other water or ends at a stated source such as a spring, pond or marsh. Check it with the roads on the overlay sheet and in the join check.

A fault found on one map is checked on all the others, and becomes a new line here.

## Match the base game's land and look (Tali, 23 Dec)

Tali: "Stock match is our goal." The first in-play look at Bezonvaux and Ornes failed on colour, road kinks and even, featureless ground, although every average matched. **Build these in from the start.** A map that fails one goes back to its generator, never to hand repair. They apply to every new field, Depth 0 included. Copied ground is never touched.

1. **Regions.** One fixed first battlefield per region, never shared by two regions. Regions with the most depth levels choose from the stock fields first. We make new ones when those run out. Prove the holder, the attack side and any battlefield the stock files name before drawing.
2. **Ground.** Built from real stock ground pieces, with one stock map as the style parent of each new map. It is not painted from numbers: a first "stock match" recipe from averages was rejected on 23 Dec, because the picture was camouflage and not a designed map. Mostly calm olive grass in close tones, with few, quiet fields. Judge the finished colour, meaning texture, material brightness and vertex tint together, never material numbers. Bright orange or yellow stays below 0.4% of the ground. Shelled grass has no crop colour. A look is accepted only by eye, in a shuffled line-up with stock maps, never on averages.
3. **Edges.** Wrap fields in dark soil; stock lets about 3% of field edges touch grass. No hard-blend material. Fade tints over 4 to 8 cells, never in steps from field to field, and keep a soft, uneven border between grass, mud, field and wood. Streams are mud with grassy banks, not red rubble. At the join, the border repaint may cover every painted row that cannot be built on. Drop inherited parent decals on repainted ground, so no black spot is left behind.
4. **Roads and tracks.** Paint grass and dark soil under them, not bright gravel or clay. Every road or track has tyre tracks (the stock wheel-rut overlay, paired with every gravel road), and no dotted footpaths appear anywhere on our land. Carry the overlay, colour and width across every join and out to the map rim. No kinks: long, even curves no tighter than stock uses for that road type, run through the bend check on every map.
5. **Landforms.** Stock land has banks, terraces, sunken lanes, mounds, gullies, quarry holes, large craters and shell belts, with quiet flat ground between. Place them by rule: cover on the approaches, something near each flag, room for trenches. Even dimpling everywhere fails. On 13 stock maps 16 to 33% of the ground is steeper than 0.15 and heights vary by 25 to 54 units over 100 to 800 m.
6. **Woods** have ragged natural edges and clearings. No blobs or polygons.
7. **Look at it.** Beside stock maps at the same scale: hill shading without paint, finished colours, and the game's camera angle. Ask whether a player would take it for a base game map. Averages alone never pass.
8. **Shell craters.** Every new map has a few large, recognisable craters and pockets of medium ones, in the map's own height and paint together, as all 13 stock maps do. They are thickest between the lines, keep off roads, HQs, flags, entrances and captured ground, and stay in the same places on every visit. They need not be exact.
9. **Small map picture.** A separate image file. Redraw it from the final land after every height or road change, as a fixed step for every map. An old picture was still showing in the game's small map at G3.

Each point needs a script that passes stock maps and fails the rejected version, run on every map before its Save As. Add any new fault and its check here before the next map is made.

## Stock limits for HQs and flags

Measured 22 Dec from the HQ, flag and entrance files of all 13 stock campaign layouts (16 with variants). Distances are in game units.

| | Stock range |
|---|---|
| HQ to its back edge | 1,540 to 5,540, usually 2,300 to 4,000 |
| HQ across the map | from the middle to 9,700 off centre |
| HQ to HQ | 21,600 to 30,100 |
| HQs across the map from each other | opposite flanks, one central, or both on the same flank (maps 04 and 05 clearly) |
| Flags per side | 2 or 3 |
| Front flag | from the centre line itself (about 400 away) to 7,600 back, once 9,200 |
| Deep flag | up to 12,400 from the centre line, level with the HQ or behind it |
| Closest flag to either HQ | 5,145 at the least, 8,245 median across 31 campaign control layers |
| Flag to side edge | at least 3,300 |
| Entrances | 5 per side (6 on Vimy); ours are 4 by choice |

- **Pattern:** often a rough half turn, never a strict mirror. The two sides' flags need not match in depth. Give each side a similar overall task, not identical positions.
- **Good stock ideas to use:** both HQs on one flank with the flags on the other; HQs in opposite corners for a long diagonal battle; one flag almost on the centre line and one deep; a deep flag beside a back corner.
- **Use the whole range.** Neighbouring maps must not share one template.
- Uneven flag counts and a flag deep in enemy ground each appear in only one or two stock variants. Do not use them without Tali's agreement.
- A flag near the centre line must still stand in its own side's ground: bend the front line round it, and keep point 5's gap.
- On captured ground a deep flag must not touch a captured work.
- Marches, from two maps only: own HQ to flag 0.27 to 0.61 of the map depth, enemy HQ to flag 0.55 to 1.09.

## Woods, water and blocked ground

Stock maps mark **0 to 17%** of the playing area as something other than clear ground; nine of the 13 layouts use 5% or more. They put much of it **in the middle, where the fighting is**: up to 28% of the ground within 5,000 units of the centre line. The two sides can differ, at most 11% against 2%. Marked ground comes as close as 200 units to a flag and 770 to an HQ. The original sketches had none. The replacement [Bezonvaux](../../maps/bezonvaux/salient.md) and Ornes mark their real woods. New maps should use real features:

- **Large real woods → Dense Forest.** No trenches or tanks inside, and infantry hide there. Paint Brush first, a different context value per wood, then trim the Brush edge so tanks beside it do not hide.
- **Rivers, ponds, quarries, large pits → Pit.** Nobody crosses, but everyone can see and shoot over it. Leave real bridges and fords open.
- **Avoid** Steep, Cliff and Impassable inside the playing area. The manual warns that Steep and Impassable cause pathing trouble.
- **Limits:** 0 to 17% of the playing area, up to 28% in the middle band. Water stays at least 200 units from a flag and 800 from an HQ; blocking woods 900 and 1,900. Every flag and HQ keeps at least two separate ways in at midfield, one open to tanks. The first stretch from the site can be shared. None on an entrance zone or captured work. Count buildable ground after subtracting it, and keep point 5's balance.
- Use blocked ground to create choices: a covered infantry approach, a tank gap, a river that splits the front. Say what each patch is for.
- **Woods never exceed the stock maps** (Tali, 23 December). Measured on the 13 stock campaign layouts, as shares of the playing area:

  | Woods | Whole map | Within 5,000 units of the centre line |
  |---|---|---|
  | Blocking (Dense Forest and Brush) | 13.5% | 25% |
  | All, open trees included, tree canopy only | 22% | 30% |
  | All, with forest floor | 31% | 35% |

  No single blocking wood above about 27 hectares. Where the real land has more, keep woods that cover an approach or split a flank, then the heart of named woods, then edges. Open the middle first, as real clearings, not an even thinning. Choose the woods once for the whole region, before cutting it into maps, so every join still matches. Note the real and the kept share on the picture sheet. Bezonvaux and Ornes come into line in the ground detail pass.
- On captured ground copy the earlier map's woods and water exactly. Do not move sites to make a wooded variant.

## Seasons and war years

- **Seasons need no extra map.** The game sets snow, rain and tree season when the battle starts, from the campaign month: winter Dec–Feb, summer trees Mar–Aug, autumn Sep–Nov. Each map must use seasonal tree models and carry the rain, summer and winter picture settings. Never bake snow or autumn into the ground.
- **Add war-year terrain only where the front actually stood.** Stock has three looks: to the end of 1914, 1915–1916 and from 1917, selected by `AlternatesByDate`. Craters change real ground height, so textures alone cannot do it.
- **Keep the extra files small.** Make one master map. A war-year version replaces only the terrain file. HQs, flags, entrances, trench ground, movement data and, where scenery allows, the object layer and minimap are shared. Untested until one version is loaded in game.
- **Same layout in every year.** Keep new craters off HQs, flags, entrances, roads and captured-trench sites. Shared ground between two depths must match within the same war year.
- **Order:** 1915–1916 look first, since that is what current tests use. Once a map is proven, add only the looks warranted by the history of that ground.
