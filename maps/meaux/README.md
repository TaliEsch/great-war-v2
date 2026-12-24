# Meaux · Trocy to the Brie plateau

**Interim, not for Save As.** Region 91 starts Allied, with a random stock assignment. Make a new d0: `FAR_20X25_MAP_05_1916` supplies style only. Germans attack +Y (235°) from the north-east. They descend from Trocy to the Thérouanne, climb past Étrépilly, then face covered approaches to D 97 between Barcy and Chambry.

| Accepted Meaux revision 2 layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| meaux-d0.json `6f68b6eef9a8b342` | `V2_MEAUX_D0_TROCY_EN_MULTIEN_1916` | −8140,−12380 → −9100,11620 | 3 |
| meaux-d1.json `19c175a02388ca23` | `V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916` | −9100,−10780 → 7220,11620 | 2 |
| meaux-d2.json `6710f96dc66bc330` | `V2_MEAUX_D2_BARCY_CHAMBRY_1916` | 7220,−10780 → −5740,12420 | 3 |

## Batch commands

Run privately with `openchamber-heavy`, one depth at a time, from the checkout with shared finish `c1d22392`. Use the Round 4 environment (`R4`, `PY`), checks interpreter (`CHECKS`), layout JSON, stored wood mask, region-facts CSV and stock directory. Use separate fresh raw and clean destinations. Brackets denote conditional arguments, not literal shell syntax.

```text
$PY -B $R4/generate.py LAYOUT FACTS RAW [--parent-dir FINISHED_PREDECESSOR]
$CHECKS -B -m tools.maps.mapformat.finish RAW LAYOUT STOCK CLEAN [--parent ABSOLUTE_PARENT_TED]
$PY -B $R4/check_generated_maps.py CLEAN LAYOUT FACTS --json REPORT
$PY -B map-check.py CLEAN_TED ABSOLUTE_PARENT_TED
$PY -B measure_woods.py --ted CLEAN_TED --cpd SHARED_CPD --ctrl-sob CTRL_SOB --shared-sob SHARED_SOB --out WOODS_JSON --csv WOODS_CSV
```

Meaux d0 has no parent: omit both optional arguments and the pair check. Then d1 and d2 use only the preceding **finished** map; `--parent` must match `parent_ted_path`. Check `SHA256SUMS.txt` after finish. Rules `6ed259b86bf2`. Recheck CTRL centres against SHARED cells and shifted legal works against actual movement data, not layout alone.

## Before the editor · d0 / d1 / d2

1. **Capture.** d0 entirely new. Both 838×683 joins copy `[591:807]` to `[31:247]` across all 13 terrain layers (−560 rows, −22400 units); woods/Pit unchanged. Retained 67 / 0 props by type and shifted XY. All 6 HQs in Home, 14/16 flags correct. **Open:** Allied_03 lies in Allied_Home at d0 (8200,11400) and d2 (8800,11400).
2. **Join.** Round 4 accepts both joins. Legacy ridge checks clear; steep belts 10.21 / 11.44% fail. Await recalibration and reserve correction.
3. **Period.** IGN État-major anchors Trocy, Étrépilly, D 401 and the open ridge. Exclude the modern railway embankment. Orchard and lane cover on the last plateau is a gameplay addition.
4. **Continuity.** At y=15520→−6880 gravel x (width): d1 2174.5→2174.8 (240), 6323.0→6323.4 (320), 8833.5→8834.7 (240); d2 −1710.5→−1710.1 (240). All 150 ruts and both 120 tracks continue. The 52° turn at (11096,−5319) follows the valley bend toward the fork east of Étrépilly.
5. **Ends.** d2 path 7 at (13640,−1330) reaches the outermost cell. Captured routes drawn twice: d1 track indices 0/3 and d2 gravel 0/2.
6. **Junctions.** Missing diagonal crossing arms west of Étrépilly near (−9200,5700) and tree-lined Chambry–Barcy link across north d2. Hold for review.
7. **Wear.** Round 4 finds 173 / 158 / 145 visible craters. New/captured roughness d1 14.7/9.9, d2 15.5/12.7. **Open:** d2 landform `247+:s_loc_cv` 0.536 below 0.54. Keep one 1916 look, seasonal trees and rain/summer/winter settings.
8. **Movement.** Period wood → measured blocking %: 1.40→1.95 / 0.60→0.57 / 0.10→5.20. Largest stand 7.69 ha; no road overlap, Pit or blocking water. Infantry and tanks reach every site from every entrance. Buildable ratios 1.006 / 1.011 / 1.075.
9. **Works.** Whole firing/communication works fitting out of candidates d1 4362/5418, d2 4685/5729; others stay behind whole. Both inherited HQs fit; no conflicts. No wire or emplacements transferred.
10. **Overlay.** Inspected all three TED road sheets against the period map. Redraw minimaps after any terrain or road change. No saved mesh, final picture or play claim.
