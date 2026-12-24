# Péronne · three Somme advances

## Interface
Read `peronne-dN.json` in order with the shared layout reader. Use the locked 1916 donor for D1 and the **preceding output**, not stock, for D2 and D3. Roads start on new ground. `dN-roads.json` gives branch, end and target; `dN-places.json` locates settlements. Only D1 uses `approaches.json` (road, end, taper length, tip width).

## Invariants
Region 40, Allied south to German north, +Y bearing 85°. Project IGN RGE ALTI and Carte d’État-Major 1820–1866 (© IGN, Licence Ouverte 2.0, 22 Dec 2026) from the common EPSG:2154 origin at four metres per cell. These sheets run through Hardécourt, Maurepas and Combles, not Morval. No modern road substitutes.

Stock `FAR_20X25_MAP_01`: SHARED and dated SOB bounds ±12,440 × ±15,736; CPD inside columns 30–652, rows 26–812. Both control files agree on HQs. The ten stock arrivals include one eastern magnet near midfield, **not** a safe pattern to reuse. New fields use ±12,440 × ±15,520 and four protected entrances each side. Shift the snapped north HQ (5,780, 12,420) by −22,400: its back margin is 15,520 − 9,980 = **5,540**. Back strips 1,040; side strips 1,360 leave 60/20 to the last legal trench ends.

### Before the editor · [ten checks](../../docs/designs/map-layout.md#checklist-before-the-map-editor)
1. Compare south-first terrain and movement against parent rows starting at 560. D1 takes 253 rows through the actual stock rim, rounding out to −6,640. Only the old unbuildable frame changes (height from row 227, colour from 232). D2/D3 take 247 rows to −6,880, no frame exception.
2. Inspect join profiles after common cleanup. No cut detected D1/D2; D3 raw relief contains three A1/LGV cut-and-fill runs, up to 4.74 m deep. Do not use raw heights there.
3. Retain the western spur and Hardécourt fork, the wooded valley below Maurepas and the eastern ride above Combles. New land ranges about 88–146, 72–150 and 90–147 m respectively.
4. All drawn bends below 50°. Project the last measured stock tangent in `shift.trail_joins` to each first knot: gravel 169 → R06 (500, no extra rut), trail 123 → R14 (150). Follow five D1 mouths into D2 and six D2 mouths into D3.
5. R11 lies outside play at X 12,680; R12 at −1,800 has no matching parent. Taper those two only. Stock 89 ends outside play in the southwest skirt.
6. Keep both ends of the R03 orchard loop and both R20 streets (D3 R20 and R31); check each listed branch tip against its target after smoothing.
7. Preserve the shared wear treatment. Painted detail and seasonal appearance require production review.
8. Run the layout checker on joined movement, not the source woodland mask. Test every arrival to every site and two midfield approaches per site (11 cells for armour and five for infantry, exits ≥1,280 apart). Recheck on the saved mesh.
9. Enumerate predecessor firing and communication sites and the HQ. Keep works whole or leave them whole at the back strip. The paper check does not prove saved links or damage.
10. Road overlays inspected against all three projected sheets. Independent picture review still required.

### Offline measurements
D1 and D2 use the joined movement and the revised sites. The last field awaits the joined check. Shares are whole / middle band in percent; blocking includes brush. Approach examples give tank / foot X at midfield.

| Field | Period woods | Blocking kept | Canopy / with floor (whole) | Build ratio | Front gap | Approach example | Works fit / left |
|---|---|---|---|---|---|---|---|
| Hardécourt | 10.76 / 13.71 | 5.78 / 9.78 | 10.21 / 14.75 | 1.0352 | 5,680–5,840 | B: 2,560 / 3,840 | 755 / 162 |
| Maurepas | 28.45 / 46.85 | 6.39 / 9.68 | 8.67 / 10.83 | 1.0802 | 5,680–5,800 | X: −3,720 / −9,760 | 844 / 155 |
| Combles | 13.44 / 15.06 | pending | pending | pending | 5,720–5,800 | pending | pending |

## Side effects
None. Layout inputs only. No saved map, registration or play evidence.
