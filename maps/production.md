# From paper layout to a private field

For the first Verdun battlefield and the advances that follow it. Use the accepted Round 4 study read-only. Put a **new** directory per depth under a private, physical 0700 parent. Generate in order. Do not rename the outputs: review opens the actual preceding field at its recorded path. All artwork, masks, diagnostics and intermediate layouts stay private.

**Check control positions first.** For a field already saved, the [corrected centres](hq-approaches.md) take precedence over the original paper sites. Use the current `land.json` to check the parent. Do not redraw an inherited strip.

```bash
umask 077
s=$(realpath ../gq-proof-maps-4/work)
export PYTHONPATH="$PWD:$s" OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
facts=$(realpath ../gq-region-facts/work/region-facts.csv)
layouts=$(realpath ../gq-layout-verdun-d0/work/layout)
# Set batch and masks to absolute private paths before running.
field() {
    openchamber-heavy run build-ground -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.production \
        "$1" "$facts" "$masks" "$batch/$2" "${@:3}"
}
field "$layouts/verdun-d0.json" verdun-d0
field "$layouts/verdun-d1.json" verdun-d1 --parent "$batch/verdun-d0/clean"
```

## Worked ground at a join

Use [grading.worked_fade](../tools/maps/mapformat/grading.py) for **unsaved advances**, starting with the eight second fields signed on 1 January (board 18424 and 18438). For those fields leave the opening TED unchanged and set `next_north=False` on the child. For a **new series** advancing north, set `next_north=True` at every depth that will supply another field, including depth zero (Abbeville trial, 18443). The last field keeps the ordinary rim. Never apply this recipe to a saved field.

Set the layout key `next_north` to a JSON boolean. Omit it to reproduce older fields without this recipe. `production` checks the source digest of the accepted projection function, then binds the new weight to the single fine-fold mask in a local function. It refuses unknown revisions and never writes to the projection. No layout data becomes code.

On a child, multiply the original site and rim weights by a fade from zero at fresh row 1 to full strength at row 9 (first fresh row is 0). On a northbound parent, ignore the values of the four-sided rim mask. Use the same Round 4 setback of 2 to 12 cells on the sides and rear, but keep full strength to the last playable row on the north and fade over the next eight. Sites, roads, woods, water and the geology mask retain their protections.

For the rectangular January fields the playable mask is the rectangle inside `RIM`. Only `edge.shape` is used for a northbound parent, not the values. Do not apply the same construction to an irregular border.

To repeat one of the eight January D1 fields in `fbfd528e`, use the **survey revision** and unmodified projection digest recorded in its Save As README. Keep those settlement rules, masks, D0 `clean/` and survey inputs together. In a private export of that revision apply only the two production changes from that squash alone. Use the D1 layout from that commit. With `recipe` pointing at the export, `survey` at its accepted projection and the same `field` function as above:

```bash
d1_commit=fbfd528ebcb3fd35b97eec78fb33e728222ac1ac
git diff "$d1_commit^" "$d1_commit" -- tools/maps/mapformat/{grading,production}.py | git -C "$recipe" apply -
export PYTHONPATH="$recipe:$survey"
# In the export, supply the original survey options for roads, joins, water and places.
(cd "$recipe" && field "$layout" "$region-d1" --parent "$prior/clean" "${options[@]}")
```

Compare the resulting TED digest to the Save As README. Check all inherited rasters byte for byte and repeat road, water, paid-start and access checks against the **actual saved parent** before the child's editor run. Report the quiet strip even when the finished view gets approval.

## Inputs

- Use the accepted layout from `gq-layout-*/work/layout`. For Verdun d2–3 use `verdun-2`. The new d0 study supplies d0–1. `chateau`, `metz` and `meaux-2` supply their respective series. When the previous map is stock, use the layout's declared stock family and the dated 1916 donor; omit `--parent`. Otherwise name the preceding `clean/`, even if the old paper sheet omitted its predecessor. A missing predecessor must never silently start a fresh field.
- To continue from an editor export, use `--baked "$layers" maps/ornes/next.json` instead of `--parent` for `gq-layout-meaux/work/layout/thionville-d3.json`. `$layers` is the absolute private [improved export](played-land.md). Check the original paper hashes and the replacement's six files. Copy the overlap from the latter, not the paper survey. Recheck roads and command alignment before acceptance.
- Use the stored Round 4 masks first. For the remaining layouts use the matching survey's private paper-grid export. Keep `blocking_wood` (movement bits 4 or 32), `brush_ctx` (context byte), `open_trees` (boolean), `water_pit` (bit 64) and `source` (survey identifier) in `<map_id>.npz`, south first, no resizing. Use the original tree layer, not the generated artwork. No survey or style changes per field.
- Add `--roads maps/<region>/dN-roads.json` for a surveyed junction recipe. `add` gives full road records in game units. `trim` replaces a specified count of raw points from one end with an anchor. `meet` names branch, end and trunk. Fit to the smoothed trunk before cutting the overlap, never to a wheel mark. Reject cycles, moves on captured ground and gaps over two knot intervals (600 units). Keep `input/approaches.json` with the review.
- Only an explicitly measured free end can taper. For Metz d1 use `--fades maps/metz/approaches.json --join maps/metz/d1-join.json` together. A mark on an old layout is **not** authority to fade a missing road. Compare [the mouths and single ends](../workers/W103-report.md) with the period sheet.

### A road cut at the old line

Use `--join maps/<region>/dN-join.json` for the measured approaches at Metz d1, Verdun d1 and Thionville d3. Keep the survey for terrain, trees, farm sites and passability. Build the final splines before writing the TED. A road may change the soil and its tint within eleven cells of the changed centre lines only. Keep captured paint except within the verified stock wall. Reject blocked approaches and recheck the next field against this one.

- `match`: `[road, start|end, parent spline index, null]`. Bring the road to the actual clipped end of the same kind. Reject an ambiguous visit. At a fork the last value can instead be `[number of knots replaced, [[x,y], …]]` to take a measured branch away from the common tangent.
- `extend`: a short inherited trail record as below, plus `side` (`start` or `end`) on the receiving road. Require that exact connection. Only its own taper is replaced.
- Retain `input/join.json`, the original layout and the soil survey. Compare before and after road crops with the map sheet. No edits to generated files.

## Output and review

`input/` records layout and settings. `roads.json` records the rear lines, seam questions and the source of each rendered road. If a default rear line puts a flag in Home, put it halfway between the rearmost flag and HQ on new land only. Leave at least two cells to each. Stop if there is no room.

Count the end margin in rows. A side margin can be half a cell narrower: using that value on the long axis would cut an extra row off a road at the join.

Unless a measured approach changes the paving, shape and paint from the same paths. On new land ease the transition from the captured ground, leaving quieter flats between hills. Remove repeated artificial furrows without altering the waterline. Big shell holes are fixed relief and matching paint, **never** a Lua action. Keep the old grid's true orientation and every occupied layer. Preserve tree IDs on the captured strip. `clean/` contains the finished layers, stamp, hashes and generation record. Verify `sha256sum -c SHA256SUMS.txt` there.

This is **not a bake**. Reject partial outputs. Before editor review check the [ten layout rules](../docs/designs/map-layout.md#checklist-before-the-map-editor), calibrated ground and joins, the full Round 4 gameplay and visual checks, each road question, seasonal trees and all looks. Claude checks the overlay. Check the saved movement mesh after baking. No manual repairs.

### Yard edges on fresh ground

Set `"yard_fringe": true` in every new unsealed layout. Leave it out when reproducing signed ground, including the January W7 fields. P294a showed a straight cut east of the Losange HQ: the yard stamp had painted right up to its rectangular edge. This is a material boundary, not a road, height step or placed object.

`yard.painter` checks the projection digest and records the turf immediately before the yards, then the soil and colour immediately after them. Only surviving soil over that turf is eligible. Exclude protected ground (including roads, water, trees and the captured strip), later colour or slot changes and all non-yard paint. For each horizontal or vertical run of at least six tiles against grass, return up to three tiles to turf with `grading.tufts`. Stop at the first ineligible tile. Combine all four directions before writing once, without a new random draw. Check `paint_stats.yard_fringe` for runs, restored tiles and remaining cuts; inspect any remaining cut on the paint overlay rather than repeating the pass.

To check the recipe on the original Losange survey, use its pinned projection and old settlement rules in a private export as for the D1 repeat above. Apply just the changes to `production.py`, `grading.py` and `yard.py` from this recipe to the original production code. First reproduce the unmodified layout, then set only `yard_fringe` on a private copy. The comparison restored 50 material cells, 16 on the east edge of the HQ yard. Every other TED payload matched. Neither output replaces the saved field.

### Farms and road landmarks

Pass `--places maps/verdun/d0-places.json "$stock" "$src/xml/Objects/Props/Props_Test.xml" "$src/misc/MODELBOUNDS.XML"` to the `production` command, using the private stock terrain folder and ModTools `src`. Places are paper junctions (`name`, `xy`, `source`), never forced placements. Only actual tree names qualify for scattering: a street sign isn't a tree.

Model the whole field on comparable stock roads and settlements. Prefer intact groups. Record the original donor and the most similar example on the same road surface when available. Compare the unchanged facing, road bearing, offset from the verge and spacing to neighbours. For a measured street add `"roads": ["R04b"]`, or name both arms of a junction. Only those roads qualify. Try every group at the paper point first. If none fits, try the actual nearby crossing and one measured stock spacing along each continuing arm. Do not jump to another road, split a pair or fill gaps with unrelated buildings.

Protect captured land, both trench lines, full road widths, command and arrival pads, woods and streams. A side reserve is not a wall. Keep the entire padded footprint in play, the actual entry lanes clear and the capture child accessible from both sides. Check the combined effect of new obstructions. Never change the terrain, movement or orders for a house. On already signed fields preserve the paid windows and validate every dependent copy before replacing any land.

Read `settlements` for trials by window, rejections, identities and comparisons. An outlying farm is not a village cluster. Show the named stock road beside before/after views at the same scale; compare density, spacing, angles, road setbacks and the relationship to trenches and flags. Recheck saved positions and routes after the bake.

### Surveyed French valleys

Use `--geodata` with the absolute survey index directory instead of relying on the first seven stock-corridor aliases. Check the manifest, CRS, hashes, size and bounds for the DEM, staff sheet and roads before generating any field. For a region with a stock opening and three advances, use the read-only studies from the same checkout:

```bash
f=$(realpath ../gq-land-survey-2/work)
export PYTHONPATH="$PWD:$s:$f/src"
masks="$batch/$slug-woods"
openchamber-heavy run paper-woods -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.copse \
    "$f/geodata" "$masks" "$f/survey/$slug"-d{1,2,3}.json
# For example, with the helper above and a sourced paper layout:
field "$layouts/$slug-d1.json" "$slug-d1" --geodata "$f/geodata"
```

Choose woods on one continuous historical image before slicing at 560-row intervals. Check the overlay for false positives such as text, slopes and built-up areas. Dense woods favour the sides. Only classified forest may become open fringe. The renderer still protects routes and sites, caps each field and takes captured woodland from the previous battlefield. No archive carries the source rasters.

On these corridors the ground beyond the old line receives a stronger grade. Where a reserve lane would cut a straight face into dense wood, vary the edge at least twelve cells inland of each side lane without planting more trees. On the untinted fields, take swathes of grass and the far meadow light from the style parent. Ease the pale turf away from the old bank. Leave roads, woods, water and scars alone. Review the actual join and both rears: neither a ruler-straight treeline nor a flat sky-bright field is acceptable.

### Stock rear edges and short trails

The first slide across an unusually deep stock field keeps the last partial cell. Put the measured `previous_playable_max_y`, `copy_rows` and `captured_seam_y` in `shift`. Check the bound against the shared SOB, not the next field's template. A 15736-unit rear with 838 rows and a 560-row slide gives 253 rows, not 247. The survey after that uses its own normal edge. When shortening a donor, set the new rear in TED 1/259, both SOBs and the CPD template together. Keep the two boundary rows inside. A change to the CPD on Save As still stops the batch. See [Péronne](peronne/README.md#offline-measurements--ground-review).

A track ending just inside this strip can continue along its final chord. For each such `shift.trail_joins` entry give the receiving road `id`, translated `end_xy`, last outward `delta_xy`, `width_u` and `surface` (default `track`). Require an exact, unpaired end, at most two chord lengths, and only that named continuation. Do not move its old knots. Sample the new contact's height after grading.

When a stock region uses a different shared grid, declare its `region.stock_variant` (such as `V1`). The five-byte shared file supplies movement and context, not a template for writing. Without a dated template, match a nine-byte stock container by its **whole outside mask**, clear its interior records and replace the elevation before applying the surveyed and retained surfaces. The recorded `movement_template` identifies this donor. No stock file is modified.


### Rivers and crossings

`streams[]` marked `movement: "Pit"` have a positive `width_u`, a centreline `pts_xy` and `crossings[]` naming the `road`, `xy` and clear `width_u`. The visible wet bed blocks movement except at a crossing. A paper bridge must reach the finished curve and the actual water. Leave room for both shoulders. Existing trenches, sites and arrivals take precedence. Open brooks are not rivers. Check the exported movement bytes as well as the picture: clear cells across the whole approach and Pit upstream and downstream. Soissons d1 has two crossings of R03.

Use `--water maps/<region>/dN-water.json` for a revised survey. Supply `streams` in layout order: keep existing names, crossings, movement and surveyed widths; add a width to an unmeasured open channel or append an omitted open brook. Connect branches at a shared knot. For each real inland tip list `{xy, kind, evidence}` in `sources` (spring, pond or marsh; cite the sheet or terrain). Otherwise reach the edge. Copy every inherited bend shifted by the advance, including a captured source.

Keep the prior field with its sibling `input/` for `bank_review`. It compares both banks, the whole captured survey and every shared water cell, not only low terrain. Stock contributes its region grid. A pinned export without a survey instead requires measured open widths at the join: carry them onto fresh ground without blocking movement. Review period overlays as well; a grid cannot identify a spring.

### Polder survey

For [Dunkirk](dunkirk/README.md), use the field's `survey_raster` instead of a French sheet. Place the conditioned heights, credit and woodland masks in one period pack. Check the [grid, window and two digests](../tools/maps/mapformat/README.md) before grading. Start with `initial_shallows` so the open drains as well as the marshes reach the shared water region. Produce D0, D1 and D2 in order, passing the preceding `clean` directory as `--parent`. Compare all six files per field, including the TED pins in the Save As notes.

Treat stream order as part of the signed survey. If a line changes, remeasure the wholly captured `held_pools` and submerged `nested_pools` against the parent and regenerate the zero-based lists before signing again. Check both the union and each arm: the old reserve may now be playable but no held arm should extend onto fresh ground.
