# W104 · The missing village
- Deep Front needs recognisable crossroads after the line moves. Shared offline operation only; production supplies sites, all protected ground and complete road corridors.
- Reproduce under a heavy claim: `python3 -B -m unittest tools.maps.tests.test_scenery tools.maps.tests.test_hamlet`; full gate `tools/check`.
- Private inventory: `hamlet.stock(stock_dir, props_xml, bounds_xml)` on the 1916 collection with its dated and shared CPDs, Props_Test and MODELBOUNDS. Inspect the returned counts and groups.
- 13 sheets, 16,898 consistent header/name IDs. Some IDs repeat within a sheet. All 549 first-sheet trees disagreed before repair. Reassign both copies on fresh objects only; display names repeat.
- Seven intact houses, four barns, 28 wall pieces. Excluded wall fragments without a complete run, offset or ambiguous instances and unclear ground. Kept one two-house row and two singles (house, barn).
- Exact actor-only Decoration links, not destructible templates. Bounds include centre offset, both scales, all facings and one cell of safety. No donor movement obstruction found under the selected footprints; that does not prove runtime collision behaviour.
- Reject the entire row on protected ground, road, trunk, edge, prior footprint, lack of frontage or uneven foundations. Bilinear support must stay within five units; no fallback. Retain spacing, facing and all components except IDs and origin.
- Trial with first-sheet heights, trees and five junctions, synthetic five-cell N–S roads and 19×19 protected junctions: a house and a barn. Reopened all 551 nodes unchanged; retry added none. Not production eligibility.
- Offline only. Lead owns production masks, captured-strip continuity, visual review, editor and movement evidence. No field approval here.
