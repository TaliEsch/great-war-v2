# Péronne · three Somme advances

## Interface
Use the [shared field recipe](../production.md#surveyed-french-valleys) with `slug=peronne`. Run its `copse` step once across D1–3. Use the same `field` helper, `f`, `masks` and fresh private `batch` for each call. `dN-roads.json` gives branch, end and target; `dN-places.json` gives anchors for the scenery pass (`stock` and `src` as in the shared recipe). The D1 taper list `approaches.json` is empty.

```bash
p="$PWD/maps/peronne"
field "$p/peronne-d1.json" peronne-d1 --geodata "$f/geodata" --roads "$p/d1-roads.json" --places "$p/d1-places.json" "$stock" "$src/xml/Objects/Props/Props_Test.xml" "$src/misc/MODELBOUNDS.XML" --fades "$p/approaches.json"
field "$p/peronne-d2.json" peronne-d2 --geodata "$f/geodata" --roads "$p/d2-roads.json" --places "$p/d2-places.json" "$stock" "$src/xml/Objects/Props/Props_Test.xml" "$src/misc/MODELBOUNDS.XML" --parent "$batch/peronne-d1/clean"
field "$p/peronne-d3.json" peronne-d3 --geodata "$f/geodata" --roads "$p/d3-roads.json" --places "$p/d3-places.json" "$stock" "$src/xml/Objects/Props/Props_Test.xml" "$src/misc/MODELBOUNDS.XML" --parent "$batch/peronne-d2/clean"
```

For [ground review](../ground-review.md), run `ground_review.calibration` on the stock set with `probes = ground_review._probes()`. For each `name` call `ground_review.inspect(batch / name / "clean", layouts / (name + ".json"), probes)` with `layouts` pointing here. The CLI instead expects folders named after the layout, not `clean`.

## Invariants
Region 40, Allied south to German north, +Y bearing 85°. Project IGN RGE ALTI and Carte d’État-Major 1820–1866 (© IGN, Licence Ouverte 2.0, 22 Dec 2026) from the common EPSG:2154 origin at four metres per cell. These sheets run through Hardécourt, Maurepas and Combles, not Morval. Use modern names and cut checks (© OpenStreetMap contributors, ODbL), not modern road alignments.

Stock `FAR_20X25_MAP_01`: SHARED and dated SOB bounds ±12,440 × ±15,736; CPD inside columns 30–652, rows 26–812. Both control files agree on HQs. The ten stock arrivals include one eastern magnet near midfield, **not** a safe pattern to reuse. New fields use ±12,440 × ±15,520 and four protected entrances each side. Shift the snapped north HQ (5,780, 12,420) by −22,400: its back margin is 15,520 − 9,980 = **5,540**. Back strips 1,040; side strips 1,360 leave 60/20 to the last legal trench ends.

D1 puts Allied B at (4,200, −4,320) on the shoulder above the climb. At the original flag the scenery left no safe paid start for this sector. On the clean field, B can use (1,940, −3,580). For the opposite second sector use (5,780, 4,420), not (7,700, 4,420): the latter conflicts with the stricter scenery clearance on export. Check both armies again on the saved mesh.

### Before the editor · [eleven checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor)
1. Compare south-first terrain and movement against parent rows starting at 560. D1 uses `shift.previous_playable_max_y` from the 1916 stock field: 419 + ceil(15,736 / 40) − 560 = 253 rows including skirt, to Y −6,640. Only the old unbuildable frame changes (height from row 227, colour from 232). D2/D3 take 247 rows to −6,880; all 13 playable terrain layers match. D3 drops Dense but retains Brush on 3,684 cells in the new rear arrival strip. No movement changes on shared buildable ground.
2. No repeated ridge detected on the joined profiles. No cut detected D1/D2; D3 raw relief contains three A1/LGV cut-and-fill runs, up to 4.74 m deep. The common cleanup treated 49,929 cells there.
3. Retain the western spur and Hardécourt fork, the wooded valley below Maurepas and the eastern ride above Combles. New land ranges about 88–146, 72–150 and 90–147 m respectively.
4. All drawn bends below 50°. `shift.trail_joins` records the shifted stock ends, last chord vectors and inherited widths. Extend the two unpaired tips along those chords to the seam. The null overlay is provenance for stock gravel 169 only, not a rendering option. The inherited and new XYZ match at X −5,615.49 (R06) and 3,306.94 (R14), Y −6,640. On new ground R06 has standard gravel (500 easing to 400) plus a 150 rut. Trail 123 → R14 eases from 150 to 120. Follow five D1 mouths into D2 and six D2 mouths into D3.
5. R11 stays outside play and leaves the east rim at (13,640, −3,160). The period valley fork falls on ground replaced by stock. Bring R12 west after R15 to join R06 south of flag A, near (−5,773, −6,183), without changing the captured road. Stock 89 ends outside play in the southwest skirt. All other reviewed free ends are rim exits.
6. Keep both ends of the R03 orchard loop and both R20 streets (D3 R20 and R31); all 52 declared branch tips fall within their target road widths after smoothing, including both ends of R12.
7. New/captured detail: 16.0/13.2, 15.2/14.1 and 16.2/13.4. Painted detail and seasonal appearance require production review.
8. Run the layout checker on joined movement, not the source woodland mask. Test every arrival to every site and two midfield approaches per site (11 cells for armour and five for infantry, exits ≥1,280 apart). Recheck on the saved mesh.
9. Enumerate predecessor firing and communication sites and the HQ. Keep works whole or leave them whole at the back strip. The paper check does not prove saved links or damage.
10. Road overlays inspected against all three projected sheets. Independent picture review still required.
11. All three survey strips are dry. No mapped stream or shared water cell crosses either join. Do not invent a continuation from a shaded hollow.

### Offline measurements · [ground review](../ground-review.md)
The first editor trial restored the stock ±15,736 rear from TED group 1/259 despite the shorter SOB. Generate both corners at ±15,520 before staging; never crop an editor export. A second trial held those corners, but the editor changed the movement wall. Both trials remain quarantined. On the fresh template set the rear **before** painting movement. Columns 30–652 stay put; only rows 31–807 are inside. D1 now matches the second trial’s CPD byte for byte. D2 and D3 lose the same 6,230 outside cells, including 594 wooded cells on D3. No change inside the playable rectangle. Still require a fresh save and bounds and navigation checks.

Measurements below predate the D1 road correction. Layout-only rebuild with stock-edge support (`b83ccc34`, before scenery): seam rows 253 / 247 / 247; TED SHA-256 prefixes `edc259a88b0c`, `c1ee04517bb2`, `c90c5d07a972`.
All six HQs and 14 flags match their control markers and declared regions; all 24 arrival magnets sit on reserve in friendly territory. All 20 objectives have both approaches and are reachable from all eight entrances on their respective fields. The movement check uses joined CPDs, not saved paths. Period and blocking shares are whole / middle band in percent; blocking includes brush. Middle-band canopy / canopy with floor: 13.60 / 17.08%, 13.10 / 16.83%, 8.52 / 11.26%. Largest blocking stands in depth order: 8.90, 13.92 and 11.06 ha. Approach examples give tank / foot X at midfield.

| Field | Period woods | Blocking kept | Canopy / with floor (whole) | Build ratio | Front gap | Approach example | Works fit / left |
|---|---|---|---|---|---|---|---|
| Hardécourt | 10.76 / 13.71 | 5.91 / 9.97 | 10.36 / 14.94 | 1.0394 | 5,680–5,840 | B: 2,560 / 3,840 | 755 / 162 |
| Maurepas | 28.45 / 46.85 | 6.22 / 8.99 | 8.88 / 11.18 | 1.0729 | 5,680–5,800 | X: −3,720 / −9,760 | 844 / 155 |
| Combles | 13.44 / 15.06 | 5.41 / 6.16 | 7.52 / 9.56 | 1.0237 | 5,720–5,800 | C: 5,520 / 6,800 | 774 / 116 |

## Side effects
None. Layout inputs only. No saved map, registration or play evidence.
