# Soissons · from the Ailette to Aizy

## Interface

`soissons-dN.json` is the layout for each depth and every look. `dN-places.json` locates settlement centres, not building footprints. `dN-roads.json` ties branch ends to trunks after smoothing. `dN-water.json` replaces the stream list and records inland heads. Coordinates are game units: +Y is the German advance at 195°, +X points 285°. Map north is not geographic north.

- D1: hold the two Pargny crossings or turn the valley on the dry Chavignon road. The Allied HQ is behind Pargny, not on the exposed ridge.
- D2: follow the captured climbs to the Chemin des Dames. Cross the open farm shoulder or use the wooded lip above Jouy.
- D3: the long plateau bend offers room for armour; the two villages cover the low approach. Their small brooks stay open.

## Invariants

Soissons 23 starts Allied. Use `FAR_20X25_MAP_03` V1 Linked, German control for this attack; the reverse control exchanges flags, not sites. The SOB bounds govern, not the extra CPD row. Shift 560 rows, retain 216 playable plus 31 skirt rows. Road data begins at y = −6880; always copy the actual predecessor below it. R04/R05 are separate 185-wide wheel tracks, not two gravel lanes. Never extend the new channels onto stock land.

Paper estimates below use the continuous period mask, common road and site clearances, inherited movement and a clear deployment ring (1040 back, 1120 sides, trench gaps 80/40). Figures precede final grading and rendering; retest after clipping. In depth order:

- Real woodland 18.49/15.55/13.32%; regional blocking selection 9.94/9.67/11.50%; paper blocking after clearances 6.09/3.47/5.69%, or 6.08/4.21/9.23% in the middle. Largest paper stand 21.3 ha. Do not count blue meadows as woods.
- HQ spans 27,160/22,400/23,442; front gaps 5600–5920/5680–5880/5680–5920. Build ratios about 1.083/1.019/1.073. The ungraded survey favours the defender by 50.5/19.1/−7.9 m in mean elevation. Move the D1 north HQ and its D2 south copy two trench spaces east together. Both sit about 2,427 units from the Pargny brook, with over 1,480 units clear even at the ends of the command strip. Keep its source.

## Before the editor

1. Capture: fixed HQ and shifted road mouths checked; compare every emitted layer to its predecessor.
2. Relief: exclude the modern N2 cuts. Review the two D2 valley detections against the sheet before treating them as quarries; check seam slopes after grading.
3. Period: © IGN Carte de l’État-major 1820–1866 and RGE ALTI, Géoplateforme WMS, EPSG:2154, 22 Dec 2026, Licence Ouverte 2.0. Use each grid’s origin, bearing and corridor offset at 10 units/m. Modern cross-check: © OpenStreetMap contributors, ODbL, same date.
4. Roads: no input bend reaches 50°. Match surface, tangent and width at 2/5/6 mouths. D2 R21 and D3 R43 are independent side exits.
5. Ends: on D1 the valley road R02 bends into the high road R01. R18 reaches the Pargny road R03 at the low fork. Its eastern arm R49 turns back through the dry gap between woods rather than entering captured land. R11 still serves the meadow-edge farm.
6. Junctions: R16 meets the cross lane R48 below Chavignon’s gardens. R48 runs from the fourth knot of R05 to the side exit. Recheck that anchor after stock alignment, which happens after branch fitting. Keep both mill forks, the ridge diagonal and the Jouy garden return.
7. Wear: common production pass only; inspect beside captured ground.
8. Movement: paper tests cover every entrance and separate foot/armour routes. Recheck both 1040-wide R03 gaps at (−11600,1810) and (−11280,2480), the dry R13 approach and the eight arrival lanes on the saved mesh. No other breaks in either channel.
9. Works: paper lattice checks leave back-strip works whole on the previous map. Retest firing, communication and HQ footprints on final movement; no wire or emplacements.
10. Overlay: inspected all three on the rotated IGN sheet. Keep the overlays and overview sheets with private evidence for independent review.
11. Water: checked the roads and streams together on the IGN sheets against the clean candidate. The two blocking channels return through the D1 meadow. The three brooks stay passable.

### Water joins

- D1: the real Ailette and canal continue into what the stock map makes dry woodland. Join them instead at (−5040,−5110) in the État-major wet meadows. This is a game compromise, not a historical confluence. Leave room to turn the flank behind the bend and keep both R03 crossings.
- D1 → D2: the Près Béras rises in the wet hollow above Pargny (État-major; OSM way 1089823468 starts slightly downhill). Copy the head and bends at Y−22400, through R06 and out the back. No new mouth at the D2 join.
- D2 → D3: follow the Jouy valley in from the side (OSM way 1259341896; RGE ALTI). Copy all ten knots at Y−22400, including (11080,15520) → (11080,−6880), width 80. The Aizy meadow brook joins at (3720,2320). Downstream, stay in the valley across R40 near (4353,12768) and out at (4640,15520); the old line climbed the bank. This shallow crossing needs no bridge.

## Side effects

Data only. No game assets, save edits, generated meshes or claim of play verification.
