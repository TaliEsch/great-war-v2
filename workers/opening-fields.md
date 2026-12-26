# Linked fields starting on new ground

The same road that brings the Germans to a village must take them out of it on the next battlefield. Give both armies useful covered approaches and sound command sites. Layout data and short notes only. No tooling development, downloads, game, editor, package, terrain build or new study.

Read `docs/rules/{maps,new-package,merge}.md`, `docs/designs/map-layout.md` (eleven checks and stock limits), `docs/NAMING.md`, `maps/production.md` (inputs), `maps/meaux/README.md` and `../MAP-PRODUCTION-PLAN.md` lines 69–96 and 114–126. Use read-only inputs:

- `../gq-region-facts/work/region-facts.csv` locks your first field and bearing. A former random draw means **build D0**. Unless your brief reverses them, German south, Allied north. Unless the assignment gives a wider frame, raster 838×683, playable 776×621. Advance +22400. Each later field inherits `[591:807]` as `[31:247]` (subtract 560 rows). Never inherit a stock field, pooled shape or provisional donor. Use `../gq-layout-meaux-2/work/layout/meaux-d{0,1,2}.json` for the schema and chain, not sites or art.
- Use the survey and geography index in your assignment. Defaults for W119 and W120: `../gq-land-survey-2/work/survey/SLUG-d{1,2}.json` and `../production-24/firstfields/geodata`. Read the footprint and bearing. Project D0 back one shift from D1. Check that the manifest, IGN relief and period sheet cover every field. The old OSM extract is for modern exclusions only and may not cover the approach. State any gaps. One period sheet is enough; keep the main roads, villages and large woods recognisable. Keep all arms at each retained fork and match the actual water line and width through both joins. A brook may rise at its source. Do not straighten to the seam.
- Read `../gq-proof-maps-4/work/layout_io.py`, `../gq-layout-meaux-2/work/src/embankment_check.py` as needed. Use the proof study's private venv with `-B`, one maths thread, nice 19 and `openchamber-heavy`. No shared writes. Private physical `../production-24/ID` only for scratch (0700, umask 077, 350 MB max, keep 150 GB free). No heavy work during load or serial editor windows; ask lead for timing.

Send D0 orientation, style compatibility and period overlay first. Then D1 and, on three-star fronts only, D2. Check both deployments, HQs, entrances, exits, banks, legal flags, the real and kept wood shares and all eleven points as observable on paper. Keep private overlay sheets and survey masks for lead. No credit for later terrain, navigation or play. Raise missing common operations with an example; no per-field Python, hand fixes or lowered gates.

Commit original layout JSON with local game coordinates, reasons, sources and reproducible notes only under `maps/SLUG/` plus `workers/ID-report.md`. No stock records, third-party datasets, art, binaries or private paths. Hold PR until lead reviews the overlays and clears submission. Then follow the merge card.

## Regional cards · W123–127

Read `../MAP-CARD-DECISIONS.md` **and** the matching `SLUG.md` in `../gq-map-cards-SET/work/cards/`. Use set `c` for Hazebrouck and Dunkirk, `b` for Colmar, `a` for Longwy and Épinal. Hold for the complete card if absent. The decisions settle the open questions. Follow the survey bearing for every depth where it differs from the regional index. Check the overview JPG against the first and last deployments. Use its JSON to check raw source hashes and the study’s forest verdicts. Work from survey coordinates, not pixels in the overview. Stick to the ordinary limits even in the Vosges. A closed way through the unthinned forest is a warning to inspect the selected corridor, not permission to erase trees by hand. Show the actual paths and retained outline before committing. No separate play requests.

## Belgian sheets

For W123–124 only: `../gq-land-survey-14/work/survey/SLUG-d0.json` and its `geodata/manifest.json` supply the first field and modern exclusions. Verify the 216 playable rows shared with survey 5 against both sources. The regional woodland verdict still controls: check both masks on the join before selecting the corridor.

For production coordinates read `../production-24/striking/metric1/sheets/SLUG_stock_chain/manifest.json`. Use its `alignment` in the layout. The files in the survey slots are **not IGN**: Digitaal Vlaanderen DHMVI relief and the Vandermaelen map (1846–54), Modellicentie Gratis Hergebruik v1.0, resampled from Lambert 72 to Lambert 93. Check the original file hashes in `../production-24/striking/geodata/manifest.json`. Report any remaining gaps. For survey 5 features convert samples **back** to EPSG:31370 before calling the unmodified study routines. Use the same corridor for all three windows. Return the ordinary masks under `masks/` in your private scratch.

## Later batches · surveys 10–12

The woodland outlines show size and position, not edges. Check them against the period sheet before using them. Correct both sides of a shared strip together: restore Bois de Fouchons at Épinal, check the missing and extra woods at Cochem, and keep wet meadows clear at Longwy, Lunéville, Bar-le-Duc and Morhange. At Fumay the gorge is almost all forest. Show routes through open woodland and around steep faces before siting either HQ.

At Longwy, Bastogne, Haguenau, Fontainebleau, Malmedy, Montmirail, Sarrebrücken, Bar-le-Duc and Kaiserslautern, the first valley falls below the later survey's zero. Have the lead set a common datum with at least ten units under the lowest valley for the **whole corridor** before building any of it. Never clip a valley or raise just one field. At Rethel the short frame advances **480 rows (19200 units)** and shares 203 rows, not 216.
