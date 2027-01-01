# brussels-d3 · SHARED Save As

`brusselsd/save` opens `V2_BRUSSELS_D3_LOMBEEK_1916` from the dry source. [Procedure](../first-saves.md). TED `d98fc548b609d787405f61880a76c8e166faf4f532afebd7c9ebd86fc6058e0a`.

1. Use the accepted [brussels-d2](../brusselsc/README.md) clean files. Do not regenerate the parent.
2. Advance 560 rows north. Keep the 247 captured rows including the rim.
3. Move the captured headquarters to (4820, -9980). The Allies remain south and the Germans north.
4. Retain the [surveyed roads](../brussels/README.md) without adding tracks across the join.
5. Preserve the captured brush and 240 inherited props. Blocking woodland covers 0.00% of the middle band.
6. Keep the Bellebeek and Moeliebeek narrow and open at their junction. Leave out the unconfirmed ponds and minor drains.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The Witteweg drops into the Bellebeek valley at Lombeek. The church stands between two streams below the Tuitenberg ridge. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean brussels-d2 directory. Use the registered layout, yard fringe, survey mask `55f3b3a87dd45d5053fe967f4e6bc2a383182c415717f89d279d7fb6bd2070f1` and projected styles `f608afa89f3a77542d8ef3ce9cd7154a97a97b529ccf112f94c6626ff435871b`. Use stock bounds without a places file. Use the projected survey grid without a geodata argument.

## Ground review

The dry check connected 142 points including 132 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000213 units.

Private evidence, SHA-256:

- Required clean parent TED: `786ea3986e48027d21adac4457c223077b3b012ab759e2dee672416ddebe8480`
- Stock style reference: `23f6ec49949de2be757ce99ceb7fd889b9dd1df48606dddeb0ffbdab214e3c3e`
- Relief beside stock: `903fe7bbb5c1990048fda549d44792840e254101bab216901a4fd63f63a6f61f`
- Paint beside stock: `d3da0355144f2b6a4a46443b2260178d47db2b931097f5cbce6a9c7809e5cd89`
- Comparison sheet: `5c1d5bf67f7be033b14c2fb779ea6cdcad7720ccfa3292ba864892f7942b1ad3`
- Strip, water, scenery and lanes: `11b95df7559b436f1d78cc4ba1bc58ae69a01068e121beef2afe20362fd53c35`

Independent stock comparison by Claude, 1 January 2027, board 20311. Keep the surveyed ground.
