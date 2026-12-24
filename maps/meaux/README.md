# Meaux · Trocy to the Brie plateau

**Roll 4 · pre-editor.** Region 91 starts Allied. Replace the stock random draw with a fixed new d0: `FAR_20X25_MAP_05_1916` supplies style only. Germans attack +Y (235°) from the north-east. They descend from Trocy to the Thérouanne, climb past Étrépilly, then face covered approaches to D 97 between Barcy and Chambry.

| Accepted Meaux revision 2 layout (SHA-256 prefix) | Leaf | South → north HQ (x,y) | Flags per side |
|---|---|---|---|
| meaux-d0.json `6f68b6eef9a8b342` | `V2_MEAUX_D0_TROCY_EN_MULTIEN_1916` | −8140,−12380 → −9100,11620 | 3 |
| meaux-d1.json `19c175a02388ca23` | `V2_MEAUX_D1_ETREPILLY_THEROUANNE_1916` | −9100,−10780 → 7220,11620 | 2 |
| meaux-d2.json `6710f96dc66bc330` | `V2_MEAUX_D2_BARCY_CHAMBRY_1916` | 7220,−10780 → −5740,12420 | 3 |

## Interface
Use `field` from the [common field recipe](../production.md), `layouts` set to the accepted `meaux-2` layouts and stored Round 4 masks. `dN-roads.json` supplies period junctions. `dN-places.json` gives search origins for safe scenery placement, not building footprints.

```bash
field "$layouts/meaux-d0.json" meaux-d0
field "$layouts/meaux-d1.json" meaux-d1 --parent "$batch/meaux-d0/clean" --roads maps/meaux/d1-roads.json
field "$layouts/meaux-d2.json" meaux-d2 --parent "$batch/meaux-d1/clean" --roads maps/meaux/d2-roads.json
```

## Invariants
[Ground review](../ground-review.md), d0 / d1 / d2. TED SHA-256 prefixes `875a23e78ea9` / `a13ace91fd39` / `762a1026ba53`. HQ ground heights south→north: 131→48, 48→100, 100→110. Front gaps 5760. Buildable ratios 1.006 / 1.011 / 1.067.

1. **Capture.** New d0. Both 838×683 joins copy `[591:807]` to `[31:247]` across 13 layers (−560 rows, −22400 units), unchanged woods/Pit. Retained 67 / 0 prop IDs and shifted XY. All six HQs in Home and 16 flags in numbered regions, including Allied_03 at d0 and d2 (rear lines 11510 and 11910).
2. **Join.** No oriented ridge or colour step flagged. The older steep belt limit rejects both joins.
3. **Period.** IGN 5 m relief and État-major 1820–66: Trocy, Étrépilly, D 401 and the open ridge. No modern rail bank. Orchard and lane cover on the last plateau is added for play. Use the south edge of Chambry and west street of Barcy, not their off-field or marginal centres.
4. **Continuity.** At y=15520→−6880 exact XYZ and widths: d1 M01/M00e/M02a at x=6323.20/2172.83/8836.18 (320/240/240), d2 M03 at −1706.93 (240); all with 150 ruts. M04a/b and M08 at −1942.22/−983.85/−4440 (120). D1 paths 7/8 turn 52° at (11096,−5319): D 401 bends north along the valley toward the fork; M01 records the period bend before smoothing.
5. **Ends.** D0 paths follow layout order (no parent list). D0 paths 6/10/11/13, d1 paths 7/13/19 and d2 path 10 all reach x=±13640. The two captured M04 arms meet each other at (−1635,−7147) on d2, not two missing approaches. No taper.
6. **Junctions.** Trocy branches retained. D1 M08 restores both arms of the crossing west of Étrépilly at M02b; continue to M04a on d2. M09 follows the tree-lined Chambry–Barcy lane across M06 to D 97; D 97 continues to D 38.
7. **Wear.** 173 / 143 / 130 visible painted craters. New/captured detail d1 15.0/10.0, d2 16.5/13.2. D2 new-land slope variation 0.628 (floor 0.54).
8. **Access.** Period wood→blocking %: 1.40→1.95 / 0.60→0.57 / 0.10→4.99. Largest stand 7.69 ha; tight/broad tree maxima 9.40/12.06% overall, 14.27/17.68% middle. No dense road overlap or blocking water. All 24 magnets on reserve; infantry and tank grid routes to every site.
9. **Works.** Whole firing/communication works fitting out of candidates: d1 4362/5418, d2 4685/5729. Both inherited HQs fit; zero conflicts. Leave others whole on the prior field. No wire or emplacements carried.
10. **Overlay.** Compared all three TED road overlays with the period sheet. Tree types match stock. Redraw minimaps after changes. Independent overlay and picture review, rain/summer/winter settings on reopen, saved mesh and play remain open.

## Side effects
None. Offline layout data only, not an editor save.
