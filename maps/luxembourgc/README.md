# luxembourg-d2 · SHARED Save As

`luxembourgc/save` opens `V2_LUXEMBOURG_D2_HAEREBESCH_1916` from the dry source. [Procedure](../first-saves.md). TED `03056b6dea9d4553ee4654d04178d80f4fd89b8e6995effabc5eca439807f555`.

1. Use the accepted [luxembourg-d1](../luxembourgb/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (3380, -10780). The Allies remain south and the Germans north.
4. Retain the [surveyed roads and settlement](../luxembourg/README.md) without adding tracks across the join.
5. Preserve the captured brush and 19 inherited props. Blocking woodland covers 20.96% of the middle band.
6. Keep the diagonal through Härebësch and the stream crossing below Nospelt. The wooded slopes are not trench platforms.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. Take the clay ridge and the long diagonal through the rides, or try the route round the east shoulder and the stream crossing below Nospelt. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean luxembourg-d1 directory. Use the registered layout, yard fringe, survey mask `0d68c8c4c33bd3fbc2404a1b621248e06a05a428b957f3f0e290149968164a27` and projected styles `5450e30d4f84891c30e33dac678c0a613f034062fa6d8a277e02902121038803`. Pass `--places ../luxembourg/luxembourg-d2-places.json` with stock bounds. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 146 points including 136 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000008 units.

Private evidence, SHA-256:

- Required clean parent TED: `41809f0d710c2f8bd31a3fcdeb22dd0c4260adb899bba97e9043fe013abc1afc`
- Stock style reference: `bebc7dd64db07adb3a87468b5d19b46f9ba7267895d83562ca9034c0f7731027`
- Relief beside stock: `e35166f12be9208495279aefaebbd7c169682021e0ca406842bd77feef961e7d`
- Paint beside stock: `67c246654eaaedd41640c44a68ee6c2c7d5c5dbe98d36e1487efd82888da4f7f`
- Paired sheet: `7012a3cf3277eb0bc55825bd07fe940636d6e725c51284326e51f44db7464c9d`
- Strip, water, scenery and lanes: `ad8c31e751a5e47dfa10c881bd209a49b79a94b19d4b1ae4667e97111746d49c`

Independent review by Claude, 1 January 2027, 18:08 UTC: both fields read as real country beside stock. The joins are not visible, the lanes are clear and the ploughed fields at Calais fit the landscape.
