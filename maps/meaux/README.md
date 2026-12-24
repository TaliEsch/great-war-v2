# Meaux · Trocy to the Brie plateau

**Roll 3 · hold before Save As.** Region 91 starts Allied. Replace the stock random draw with a fixed new d0: `FAR_20X25_MAP_05_1916` supplies style only. Germans attack +Y (235°) from the north-east. They descend from Trocy to the Thérouanne, climb past Étrépilly, then face covered approaches to D 97 between Barcy and Chambry.

| Accepted Meaux revision 2 layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| meaux-d0.json `6f68b6eef9a8b342` | `V2_MEAUX_D0_TROCY_EN_MULTIEN_1916` | −8140,−12380 → −9100,11620 | 3 |
| meaux-d1.json `19c175a02388ca23` | `V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916` | −9100,−10780 → 7220,11620 | 2 |
| meaux-d2.json `6710f96dc66bc330` | `V2_MEAUX_D2_BARCY_CHAMBRY_1916` | 7220,−10780 → −5740,12420 | 3 |

## Batch commands

This records the private production trial, not an installed map or a dependency on unmerged code. From the checkout containing `mapformat.production`, use the read-only Round 4 environment (`R4`), region-facts CSV (`facts`), stored survey masks (`masks`), accepted `meaux-2` layouts (`L`) and a fresh private 0700 batch. Use absolute paths. Never replace a parent in place.

```bash
umask 077
export PYTHONPATH="$PWD:$R4" OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
py="$R4/.venv/bin/python"
field() {
    openchamber-heavy run build-ground -- "$py" -B -m tools.maps.mapformat.production \
        "$L/$1.json" "$facts" "$masks" "$batch/$1" "${@:2}"
}
field meaux-d0
field meaux-d1 --parent "$batch/meaux-d0/clean"
field meaux-d2 --parent "$batch/meaux-d1/clean"
```

For each `$f` (absolute batch field directory), verify `sha256sum -c SHA256SUMS.txt` inside `clean/`. Run these separately under `openchamber-heavy run review --` with the review checkout first on `PYTHONPATH`. Use the exact recorded `parent_ted_path` for `previous` and omit that check at d0. Keep diagnostics outside the field.

```bash
"$py" -B -m tools.maps.mapformat.bank_review "$f"
"$py" -B "$R4/check_generated_maps.py" "$f/clean" "$f/input/${f##*/}.json" "$facts" --json "$report"
"$py" -B "$pair_check" "$f/clean/"*.ted "$previous"
"$py" -B "$woods" --ted "$f/clean/"*.ted --cpd "$f/clean/"*_SHARED.cpd \
    --ctrl-sob "$f/clean/"*_CTRL.sob --shared-sob "$f/clean/"*_SHARED.sob --out "$summary" --csv "$csv"
```

`pair_check` = legacy `map-check.py`; `woods` = `measure_woods.py`. The supplied `report.json` pairs `ground_review.inspect` with Round 4 `check_candidate` using `input/styles.json` explicitly. Both series: rules `6ed259b86bf2`; all applicable Round 4 gates and oriented bank checks clear, **not** all legacy checks. Inspect `scene.knots` in TED order against `roads.json` and parent clips; exclude paired ruts when checking free ends. Overlay the curves on the registered IGN sheet (+Y up). Check CTRL centres against SHARED region bits and shifted works against actual CPD, not paper alone.

## Proposed road corrections after roll 3

The État-major sheet shows both arms of the diagonal across M02b west of Étrépilly. `d1-roads.json` carries M08 to the rim; `d2-roads.json` resumes it at (−4440,−6880), exactly 22400 below the d1 cut, then meets M04a. No projection onto the captured strip. M09 follows the tree-lined lane across M06 to D 97; the existing road continues to the D 38 junction. These are routes, not extra stock scenery. Check the resulting joins and flag access again.

## Before the editor · d0 / d1 / d2

TED SHA-256 prefixes: `875a23e78ea9` / `2ec2e1d75064` / `02de68df435b`. HQ ground heights south→north: 131→48 / 48→105 / 105→113 units. Front gaps 5760. Buildable ratios 1.006 / 1.011 / 1.075.

1. **Capture.** New d0. Both 838×683 joins copy `[591:807]` to `[31:247]` across 13 layers (−560 rows, −22400 units), unchanged woods/Pit. Retained 67 / 0 prop IDs and shifted XY. All six HQs in Home and 16 flags in numbered regions, including Allied_03 at d0 and d2 (rear lines 11510 and 11910).
2. **Join.** No ridge or colour step flagged. Legacy steep belt fails both (10.47 / 14.50% versus 0.5%); do not treat the calibrated terrain check as a waiver.
3. **Period.** IGN 5 m relief and État-major 1820–66: Trocy, Étrépilly, D 401 and the open ridge. No modern rail bank. Orchard and lane cover on the last plateau is added for play.
4. **Continuity.** At y=15520→−6880 exact XYZ and widths: d1 M01/M00e/M02a at x=6323.20/2172.83/8836.18 (320/240/240), d2 M03 at −1706.93 (240); all with 150 ruts. M04a/b at −1942.22/−983.85 (120). D1 paths 7/8 turn 52° at (11096,−5319): the period road bends north along the valley toward the fork; layout M01 marks the original 62° bend.
5. **Ends.** D0 paths follow layout order (no parent provenance list). Track 10 (−13640,8568) and d2 path 9 (13640,−1330) reach the outermost column. At d2 x=−1635 the two captured M04 arms meet each other at y=−7147, not two missing approaches. No taper.
6. **Junctions.** Trocy branches present. **Open:** diagonal crossing of d1 M02b near (−8961,5951) lacks both arms toward the west edge and d2 M04a. D2 lacks the tree-lined Chambry–Barcy lane crossing M06 toward D 97.
7. **Wear.** 173 / 153 / 166 visible painted craters. New/captured detail d1 15.0/10.0, d2 16.0/14.1. D2 new-land slope variation 0.631 (floor 0.54). D1 records seven exposed-flag cover features.
8. **Access.** Period wood→blocking %: 1.40→1.95 / 0.60→0.57 / 0.10→5.20. Tight/broad maxima 9.57/12.11% overall, 14.78/18.39% middle. Largest stand 7.69 ha. No dense road overlap, Pit or blocking water. All 24 magnets on reserve; infantry and tank grid routes to every site.
9. **Works.** Whole firing/communication works fitting out of candidates: d1 4362/5418, d2 4685/5729. Both inherited HQs fit; zero conflicts. Leave others whole on the prior field. No wire or emplacements carried.
10. **Overlay.** Compared all three actual TED road sheets with the period map. One 1916 field per depth; tree types match stock. Minimap headers checked; redraw after any change. Still owed: independent picture and overlay review, rain/summer/winter settings on reopen, saved mesh and play.
