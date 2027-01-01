# montmorency-d1 · SHARED Save As

`montmorencyb/save` opens `V2_MONTMORENCY_D1_EPINAY_1916` from the dry source. [Procedure](../first-saves.md). TED `f507419248e49101cd3c96c360aa26d086719ac44f1ca4eb132177488d289947`.

1. Keep the first battlefield, `FAR_20X22_MAP_04`. Load its 1916 ground as the parent, not a regenerated opening.
2. Advance 480 rows south. Keep the 240 captured rows including the rim.
3. Move the captured headquarters to (9140, 8420). Preserve the stock army sides.
4. Keep the [surveyed lanes and settlements](../montmorency/README.md). No extra roads on the captured strip.
5. Leave the captured brush in place. Preserve the height of each inherited prop relative to the terrain.
6. Keep the water and road approaches open as surveyed. No occupied water cells changed. Three road samples below the water plane (−60) failed the dry threshold. Reserve cells (row, column) (710, 502), (710, 503), (709, 503) retain stock heights from rows 230, 230, 229 and open movement. No water object or pit there. Inherited exception (19795).
7. Keep living cover. Blocking woodland occupies 5.13% of the middle band.
8. Recheck the four flags, both headquarters, paid starts and entrances on both principal meshes after saving.
9. Carry whole firing and communication trenches and headquarters only. No captured wire.
10. The bends at Épinay lead up to the farm on the shoulder; straight rides radiate from the château park beyond the wood. No play claim.

## Reproduction

Use the [production procedure](../production.md) with the registered layout, yard fringe, the survey mask `042dda86a2009fc453272e9f9231076e5efcda04e4a0af31540467fcad7d0a51` and projected styles `55216a71def8c94bc6e66f4b9e30de5a018d68a591c186cefb41b38f66cb1fd2`. Use stock bounds without a places file. Use survey 4 geodata. Supply stock ground and scenery, not a custom parent directory.

## Ground review

Claude compared both relief and paint against stock on 1 January (19807). The wide smooth band at the Kreuznach join and straight colour step at the Montmorency join are accepted visual differences. The dry check connected 128 points including 118 trench samples. The main objectives share a corridor on the eleven-cell clearance check. The largest offset error among 344 inherited passive objects is 0.000142 units.

Private evidence, SHA-256:

- Stock terrain: `675791ba099c009a851e747104386bd668f2a04b966bfa4773cd26cb285e193e`
- Relief beside stock: `a74f0884561ca9abf833a2e0fcccdcf11d18ba3c7a96a4e28196620a0e9566c8`
- Paint beside stock: `5692321904b7356bfedd78551ca51f4a5da0d2f5b2eeb24df16377764e5fd010`
- Reviewed sheet: `a5ed7d086bcb21ab6bf227716b3b7ac79cf4d25865f54e4821aab0d37701fef9`
- Parent receipt: `6fcba9248db88e856fe43535436ff1c9edca39049f6590d12b065901cabaf2a9`
- Strip, water, scenery and lanes: `3db370554740181427184e4c3104ecf2b6262bf99c328c1669e30ca842ebe1c6`
