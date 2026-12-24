# Péronne · three Somme advances

## Interface
Read `peronne-dN.json` in order with the [shared field recipe](../production.md). Use the locked 1916 donor for D1 and the **preceding output**, not stock, for D2 and D3. Roads start on new ground. `--roads dN-roads.json` gives branch, end and target; `dN-places.json` locates settlements. Only D1 uses `--fades approaches.json` (road, end, taper length, tip width).

## Invariants
Region 40, Allied south to German north, +Y bearing 85°. Project IGN RGE ALTI and Carte d’État-Major 1820–1866 (© IGN, Licence Ouverte 2.0, 22 Dec 2026) from the common EPSG:2154 origin at four metres per cell. These sheets run through Hardécourt, Maurepas and Combles, not Morval. Use modern names and cut checks (© OpenStreetMap contributors, ODbL), not modern road alignments.

Stock `FAR_20X25_MAP_01`: SHARED and dated SOB bounds ±12,440 × ±15,736; CPD inside columns 30–652, rows 26–812. Both control files agree on HQs. The ten stock arrivals include one eastern magnet near midfield, **not** a safe pattern to reuse. New fields use ±12,440 × ±15,520 and four protected entrances each side. Shift the snapped north HQ (5,780, 12,420) by −22,400: its back margin is 15,520 − 9,980 = **5,540**. Back strips 1,040; side strips 1,360 leave 60/20 to the last legal trench ends.

### Before the editor · [ten checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor)
1. Compare south-first terrain and movement against parent rows starting at 560. D1 takes 253 rows through the actual stock rim, rounding out to −6,640. Only the old unbuildable frame changes (height from row 227, colour from 232). D2/D3 take 247 rows to −6,880; all 13 playable terrain layers match. D3 drops Dense but retains Brush on 3,563 cells in the new rear arrival strip. No movement changes on shared buildable ground.
2. No repeated ridge detected on the joined profiles. No cut detected D1/D2; D3 raw relief contains three A1/LGV cut-and-fill runs, up to 4.74 m deep. The common cleanup treated 49,929 cells there.
3. Retain the western spur and Hardécourt fork, the wooded valley below Maurepas and the eastern ride above Combles. New land ranges about 88–146, 72–150 and 90–147 m respectively.
4. All drawn bends below 50°. Project the last measured stock tangent in `shift.trail_joins` to each first knot: gravel 169 → R06 (500, inherit the stock surface), trail 123 → R14 (150). Follow five D1 mouths into D2 and six D2 mouths into D3.
5. R11 lies outside play at X 12,680; R12 at −1,800 has no matching parent. Taper those two only. Stock 89 ends outside play in the southwest skirt. All other reviewed free ends are rim exits.
6. Keep both ends of the R03 orchard loop and both R20 streets (D3 R20 and R31); all 51 declared branch tips touch their target road widths after smoothing.
7. New/captured detail: 16.5/13.3, 15.8/14.6 and 16.4/14.4. Painted detail and seasonal appearance require production review.
8. Run the layout checker on joined movement, not the source woodland mask. Test every arrival to every site and two midfield approaches per site (11 cells for armour and five for infantry, exits ≥1,280 apart). Recheck on the saved mesh.
9. Enumerate predecessor firing and communication sites and the HQ. Keep works whole or leave them whole at the back strip. The paper check does not prove saved links or damage.
10. Road overlays inspected against all three projected sheets. Independent picture review still required.

### Offline measurements · [ground review](../ground-review.md)
TED SHA-256 prefixes in depth order: `fd457343f381`, `511ecdb4111e`, `353cc200c207`.
All six HQs and 14 flags match their control markers and declared regions; all 24 arrival magnets sit on reserve in friendly territory. All 20 objectives have both approaches and are reachable from all eight entrances on their respective fields. The movement check uses joined CPDs, not saved paths. Shares are whole / middle band in percent; blocking includes brush. Approach examples give tank / foot X at midfield.

| Field | Period woods | Blocking kept | Canopy / with floor (whole) | Build ratio | Front gap | Approach example | Works fit / left |
|---|---|---|---|---|---|---|---|
| Hardécourt | 10.76 / 13.71 | 5.84 / 9.96 | 10.27 / 14.74 | 1.0370 | 5,680–5,840 | B: 2,560 / 3,840 | 755 / 162 |
| Maurepas | 28.45 / 46.85 | 6.39 / 9.68 | 8.75 / 10.93 | 1.0802 | 5,680–5,800 | X: −3,720 / −9,760 | 844 / 155 |
| Combles | 13.44 / 15.06 | 4.91 / 4.60 | 7.04 / 9.02 | 1.0232 | 5,720–5,800 | S: 7,080 / 9,600 | 768 / 116 |

## Side effects
None. Layout inputs only. No saved map, registration or play evidence.
