# W66 · Thionville ownership, offline only

`package.original` on an independent Belleau copy; `mapio.inspect` joined both SOB layers to the [survey](../maps/belleau/design.json). SHARED contains 683×838 little-endian 64-bit words, neutral or one bit 20–25 in ABXYSN order; no independent no-build flag observed.
Rows run north: cell centres `(−13640 + 40c, −16740 + 40r)`. All 16 anchors matched, versus 0 with Y reversed and 8 with X reversed. The original Allied claims end at row 392 (north edge −1040), matching the survey.

[Painter](../maps/thionville/territory.py) changes only SHARED region Raw. Reparsed both W62 draft paints and checked every cell, all 16 anchors each, four ±40 diagonals and (+75,+75). All 99,520 shared centres changed side; (−1900,1220), cell (294,449), and tips ±960 changed Allied_01 → German_Home.
Half-open X includes −12440 but not +12440, so the cell footprint spans [−12460,12420). [Synthetic tests](../tools/twwf/tests/test_territory.py) cover boundaries, unrelated bits, repainting and ambiguous inputs.
Next: check final geometry after native export, especially the east edge. Engine edge ties, construction, access and persistence remain unproven.
