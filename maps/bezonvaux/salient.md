# A foothold at Bezonvaux · second battle, May 1916

**Draft 1 chosen for the M1 field, no bake or gameplay claim.** The [layout rule](../../docs/designs/map-layout.md) at design time hashes to `56b2d1a59fa059a2643c5d37b494e6ffe60001175057625bc2cf7f18d888266f`. The [withdrawal rule](../../docs/tests/landing.md#p109k--withdrawal) changes only which works return, not any of the six files. Current specification SHA-256 `147383666340b7a39dac0a4bc874bb87b964bcb60f87a441a1cdb378ed1ad22a`. Use [salient.json](salient.json), not the [previous site experiment](../meuse/README.md). Verdun → Thionville only. This does not change the opening or authorize a substitution in normal campaigns.

## Ground before positions

Follow the [join sources and credits](join.md). Extend the five [original inputs](../meuse/README.md) with the stock `FAR_20X25_MAP_02_SHARED.CPD` as `opening.cpd`, IGN RGE ALTI `ign_rge_alti_raw.tif` as `survey.tif` and the OpenStreetMap contributors’ `osm_features.json` as `paths.json` from the Thionville chain. All eight pinned by SHA-256. Keep game files, study data and pictures private. The shift is **560 rows / 22,400 units**, never 520. The copied band ends at Y −6880. All 13 TED planes match rows `[591,807)` → `[31,247)`. New relief follows the survey, spreading the height offset from the inherited boundary without flattening a route or a site. North has the higher lip on 94% of the front (median difference +77; 5th/95th −8/+101). No attempt to equalize sight lines.

Three gravel roads continue at 400 wide, taper to 360 and meet the new network at 6°, 20° and 8°. Four wheel tracks continue to Y −5280. The 1820–1866 IGN staff map (`036a9c67…`) shows a street through the settlement, not today's memorial walk (way 114975222). Replace the loop by an approximate street into the road, omit 65 and round the poorly attested bends on 47, 54 and 62. No turn ≥50° on the new paths. Save ruins for the village scenery pass. The stream is not evidence of a large river, pit or pond; no invented barrier. Keep the seasonal settings; other war years wait for proof of this one.

The opening CPD **does** have woods. Inside the strips’ inner edges, all 119,130 inherited movement sites are unchanged (13,423 marked). As agreed 22 Dec 12:59 UTC, only in the edge reserves remove Dense on 6,540 cells; retain 6,312 Brush cells and contexts there **only if** the editor preserves them. No new blocked entrance. The inherited Home + 01 projections from P109b/e/g put zero passability-footprint cells or tips in marked ground; closest row to the seam is 52 rows back. A half-decal estimate touches four Dense cells near X 1880–1920, outside the measured footprint. Do not erase or shift anything if the live check refuses a site.

Dense woods have a smaller Brush core for concealment. Context 9 screens the west and forces armour around the ridge. 10 splits the east approach beside the road. 11 and 12 shelter short infantry advances either side of the central spur. 13 covers the eastern flank below the flag. 14 breaks up the western bypass. 15 shelters the German rear approach without blocking a gate. Marked area 11.15% overall, 6.88% within ±5000 of midfield. Four continuous `MapSpawnZone` strips (76,060 cells): 1040 back, 1120 sides. At X ±12540 the grid ends −12460/+12500 leave 80/40 without losing a legal trench. Still test infantry round the end and **all eight** arrivals in battle.

## Three positions

Common to all: S (−7660, −9980), height 11, is the command just captured; staying there keeps its original joints. S is 5540 from the back, each N 3100. The front bends round the west slope and the east road, 5640–5960 apart. Two rear and two forward flank entrances per side, ≥800 behind the line. After reserves and marked ground: 157,638 Allied vs 152,641 German cells (1.033:1). All three admit four deployment files and two separated CPD corridors per objective to midfield, 11 and 5 cells wide. These are clearance tests, **not** navigation or a tank trial.

Coordinates in game units. Z rounded. March columns are straight distances from the two commands, not estimated walking times.

|Plan / point|X, Y|Z|From S / N|Reason|
|---|---|---:|---:|---|
|1 N|4820, 12420|80|25642 / 0|The eastern rise shields the road fork beside the old village.|
|1 A|−10180, −4980|99|5599 / 22973|The high western shoulder guards the outside gravel approach.|
|1 B|5620, −4150|47|14503 / 16589|The eastern road gives armour a forward objective below the crest.|
|1 X|−4100, 5980|110|16352 / 11002|The edge of the large wood controls its open east bypass.|
|1 Y|8260, 7320|156|23510 / 6152|The high spur covers the approach beyond the eastern copse.|
|2 N|−940, 12420|115|23386 / 0|The central reverse slope shortens the link to the west without entering the woods.|
|2 A|−8220, −5680|60|4336 / 19509|The lower saddle covers the gap between the two western roads.|
|2 B|5900, −4540|45|14611 / 18287|The road shoulder guards the climb out of the inherited ground.|
|2 X|−2180, 7420|135|18243 / 5151|The spur commands the route around the central groves.|
|2 Y|9860, 5170|114|23162 / 13008|The far wood edge challenges infantry using the east flank.|
|3 N|6740, 12420|74|26629 / 0|The sheltered east approach keeps the village road open behind the rise.|
|3 A|−5580, −4850|66|5536 / 21214|The inside road bend rewards holding the short western climb.|
|3 B|7970, −5810|52|16177 / 18271|The outer shoulder watches the open ground beside the road.|
|3 X|−3460, 8700|91|19146 / 10857|The back of the west wood blocks a sweep towards the village.|
|3 Y|6020, 6800|136|21650 / 5666|The road through the eastern high ground is the shorter German reinforcement route.|

Choose 1: the attacker must cover the exposed east road (750 back) and the defender can choose between the close spur and the longer wood flank (front flag 4300 back). In 2 both commands are closer to their easiest flags. In 3 the long diagonal leaves the outer Allied flag too far from quick help.

## Reproduce in private scratch

Call `tools.maps.mapformat.advance.draft(raw, parts)` as for [Meuse](../meuse/README.md), then `advance.layouts(spec, layers, 960)` and `plan.overview(spec, layers, caption)` for each of the three north-up pictures. Use `spec = json.loads(raw)` for 1. For 2 and 3 overlay one object below at the top level, serialize as JSON and make fresh layers. Same terrain, fronts and entrances. The reviewed views are `plan-1.png` to `plan-3.png` in the private `salient22` run.

```json
{"sites":{"A":[-8220,-5680],"B":[5900,-4540],"X":[-2180,7420],"Y":[9860,5170],"N":[-940,12420]},"split":{"AB":-90,"XY":-580}}

```

```json
{"sites":{"A":[-5580,-4850],"B":[7970,-5810],"X":[-3460,8700],"Y":[6020,6800],"N":[6740,12420]},"split":{"AB":160,"XY":-780}}

```

Draft 1 inputs to one recorded editor Save As (not the exported kit):

```text
CTRL.cpd 1277014 de3302fc2317e8afbc441e2b6a64f204b5001d8ef3721f8aa6b5da19220f1b59
CTRL.sob 10043214 2c02def3fbbd079106c9f216e49383d39bcbd9a542f6c48ebe60a1c8bab5ea1c
SHARED.cpd 1285725 aebc7cad438a3177bcb99c8a6379fa668325354ea6e3d86cb654251ab56fc075
SHARED.sob 10175848 288ef9755987cd9b9f80cedde13bf9d28caad779f2d8930d65fe3d0cb5a5a07a
next.ted 4007811 d05c7aa6acf621d0959db1c6423f8af426f4aef22e9c608b52435ddbd86f4714
```

## Editor readback

22 Dec, draft 1 at `682e88f6`. One isolated Save As. [Published hashes](network.json) cover the private six files, not the draft. The editor kept the TED and SHARED CPD byte for byte. All 13 inherited layers, elevations, 400-unit road mouths, four wood strips and 76,060 reserve cells survived. The three roads continue separately. One 51° turn near (−4200,9560) in the wider survey is accepted. No second edit.

The saved SHARED scene kept the claims and all 39 object identities, names and parent links. Maximum centre deviation 0.000391, Z 0.009527. The captured command stayed at (−7660,−9980). Nine facings rounded. As in the previous editor control, the editor changed 23 destroyables from environment to enemy and sea level 0 to −9. All template exports match. The preview uses saved ground, woods and road traces.

All six sites lie on all 13 navigation meshes. Seven pass both conservative approaches at every site. With native mesh coverage added to movement clearance, 13–18 miss this screen at X and 13 and 18 also miss at Y. Meshes 1, 2, 15, 17 and 20 cover all eight entrance centres. The other eight cover none. Stock Thionville shows the same split: 10/10 entrances on those five meshes, 0/10 on 0, 3, 13, 14, 16, 18, 19, 21. Both results hold one cell either side, including diagonals. No change for M2. This check cannot assign a mesh to a unit or establish that units traverse it.
