# provins-d2 · SHARED Save As

`provinsc/save` opens `V2_PROVINS_D2_TRACONNE_1916` from the dry source. [Procedure](../first-saves.md). TED `1474287c0938be30b53c3ca61071febf91ca972059571de9f21e2478a4b6d822`.

1. Use the accepted [provins-d1](../provinsb/README.md) clean files. Do not regenerate the parent.
2. Advance 480 rows south. Keep the 239 captured rows including the rim.
3. Move the captured headquarters to (-5260, 8420). The Allies remain south and the Germans north.
4. Retain the [surveyed roads and buildings](../provins/README.md) without adding tracks across the join.
5. Preserve the captured brush and 272 inherited props. Blocking woodland covers 0.00% of the middle band.
6. Keep La Traconne open at 130 units. Both bends that cross the join must meet the stream on the earlier field.
7. Keep the same water region in the strip. The dry check found no changed water cells or flooded road samples in play.
8. Recheck both headquarters, the four flags, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The main road crosses the stream on the right. The farm tracks lead to a shallow crossing under the nearer bank, then climb towards the open fields above Boôlot. No play claim.

## Reproduction

Follow the [production procedure](../production.md) with `--parent` pointing to the exact clean provins-d1 directory. Use the registered layout, yard fringe, survey mask `097e280278bd74158ada6d524d9e1dc59851b7868d73dce5ab134f5bd2fe508a` and projected styles `9e258dab463b5ad7ba3114dfca0200802548d0cab973b8cb25d269ce69116ca5`. Pass `--places ../provins/provins-d2-places.json` with stock bounds. Use survey 4 geodata.

## Ground review

The dry check connected 76 points including 66 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The maximum grounding error among the inherited props is 0.000164 units.

Private evidence, SHA-256:

- Required clean parent TED: `221d08cfde4eb0a38a7a18759ff6b08c462b81641e03d8565a193f3f6d1f2a66`
- Stock style reference: `766d4809d57a389d074e4df9afb154e249e1b7708d367bc9c4eaf91907da1dff`
- Relief beside stock: `1db434949d3a77c068f66f1a4ad7499625ec43612575dfba05a80508c5fb873b`
- Paint beside stock: `d98dcc651545d2a2dfd11b052c95531728168f0170879c848ccf6fc8cd0df80a`
- Paired sheet: `31a7ffc80b7aa2de477309966b78dc1a7833aead2bb227fdde1a697522fd7061`
- Strip, water, scenery and lanes: `c30beb0653e7691a5c34991669de4b526603d21d3e516177677f3b6fd9e6f2c7`

Claude approved the paired Provins and Luxembourg sheet on 1 January 2027. The comments about the Eisch valley and its two crossings refer to Luxembourg D3.
