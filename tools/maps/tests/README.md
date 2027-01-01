# Map controls
## Interface
- `test_frames.py` compares the live campaign Lua frame for each surveyed leaf with its playable rectangle, region and depth. Five earlier regions without published layout JSON retain their original frames.
- `test_defence.py` checks numbered starts in both army orientations, footprint and prop clearance, impossible assignments, invalid layers and paired Lua offers on synthetic fields.
- `test_copse.py` bounds corridor-wide paper woods, depth alignment and sampling pitch.
- `test_command_grade.py` checks synthetic binary control layers (including V1), XML spawners and both layout formats, the exact 7×7 measurement, independent caps, flag clearance to both HQs before generation and after export, invalid input refusal and batch exit status.
- `test_crater_rows` includes one changed height at each extreme of a reflected window and a one-row straddle.
- `test_cpd.py` checks the shorter movement wall and unchanged side cells. `test_ford.py` checks the dry crossing and wet banks after encoding. `test_junctions.py` checks surveyed approaches. `test_production.py` checks end selection, the pinned fine-fold adapter, inherited trees and paths, period masks, privacy, TED rear bounds, rear zones and farm exclusions. `test_grading.py` covers yard-edge softening and snapshot boundaries, protected surfaces, worked folds on both sides of a join, mirrored advances, meadow lighting, cut wood floors and shadows stopping at the first obstruction and the edge of a wood.
- `test_hamlet.py` checks synthetic visual links and scale, both movement grids, whole-row transfer, bilinear height, protected margins, repeat placement, trunks and foundation support.
- `test_scenery.py` round-trips both UID copies and rejects ambiguous or incomplete component layouts.
- `test_crossings.py` checks both ends of the captured strip, reversed wheel marks, fades, surveyed forks, repeated crossings, loose ends and cuts near a knot.
- `test_streams.py` covers bends in both directions, inland sources, stock grids and shallow mouths. `test_bank_review.py` checks pond paint, jumps in colour and mirrored road positions. `test_ground_review.py` checks authenticated fields, stock ranges, batch failure, road cuts, seam partners, ridge repetition and both orientations.
- `test_scene.py` checks the strip boundary, splines and prop elevations. `test_finish.py` covers template decals, inherited masks in both directions, stock walls and input hashes. `test_advance.py` checks layer assembly, ownership, control sockets, reserved side approaches and paid layout offers.
- `test_route.py` checks one four-claim TEST recipe, typed starts, XML and text, exact copies, transposed room/ownership lookups, offer gaps and a synthetic TEST-only seal.
- `tools/check` discovers the map suites, including [format tests](../mapformat/README.md), under a heavy claim.
- Run one suite as `python3 -B -m unittest tools.maps.tests.test_windows` from the repository root.
- `test_isolate.py` checks pinned recipes and SHARED digest pins, mounts, links, admission order and coordinator teardown. It covers independent edits, changed-input refusal, author and pinned reopen evidence, shared control steps and drag timeout headroom.
- `test_editor_imports.py` checks both preview selector imports and compares legacy script and module CLIs in fresh Python processes.
- `test_variant.py` uses temporary synthetic XML for `tools.maps.selector` and `variant.forecast` (string or Path). Check monthly starts, conditioned pool output and CLI refusal on missing XML.
- `test_masks.Stepped` rejects holes, touching or missing strips, stray marks, wrong colours and retry probes sampling a previous strip.
- `test_territory.py` checks cell ownership, axis order, declarations and masked writes.
- [CPD](test_cpd.py) checks movement edits, integrity and [calibration](../mapformat/calibration.py). Set `TWWF_SKIRMISH_SAMPLE=work/game` for the stock hash check.
- `test_windows.py`, `test_thionville.py`, `test_reserve.py`, `test_author.py` and `test_layout.py` cover geometry, height, approach, lost bounds, CPD and lattice constraints. `test_edge.py` also replays the combined leaf with private stock and Lua 5.1.
- [Occupancy](test_occupancy.py) checks native navigation coverage against a synthetic frame and [optional exports](../../../workers/W72-report.md).
- [Elevation](test_elevation.py) checks CPD axis order and VALE control pins. `TWWF_SLICE_MAPS` + `TWWF_W20_CHECKPOINT` enable the [private comparison](../../../workers/W72-report.md#dry-elevations).
- [Relief](test_relief.py) enforces a fresh authenticated overlay and distinguishes link-only saves from flag and raster changes.
- [Transfer](test_transfer.py) checks shifted masks and triangles without coverage sampling. `TWWF_SLICE_MAPS` enables the native pair. [TED](test_ted.py) checks independent height writes, exact shared rows, runout, overflow and palette refusal. [Elevation](test_elevation.py) also rejects changed ground inputs and checks each updated CPD independently.
- `test_render.py` checks both graphs, rounding, guide and tint, invalid rasters, unsafe names, links, overwrites and source attestation drift. [Replay](../../../workers/W83-report.md) compares separate public source archives in private scratch. Its separate `exact` mode compares all field survey, projected deployment site and card bytes without exceptions. Field tests cover both class policies, drift, linked scratch and dirty maps.
- [Contours](test_contours.py) checks synchronous rounding, selective versus uniform smoothing, column limits, aligned troughs and held-out byte classes; the same private inputs as Elevation enable the native pair.
- Field-specific suites stay with the corresponding studio, historical and field tools.
## Invariants
- [Carriage](test_carriage.py) checks the extracted private sample, labels, membership and SHARED pathing pair.
- [Quartet](test_quartet.py) checks CPD float steps and GPD zero signs; set `TWWF_SKIRMISH_SAMPLE=work/game` for six CTRL variants, two extended SHARED variants, triangle registration and recompression.
- Compare age-only, native and probe at both visits with direct bases and aliases. Reject mixed XML, malformed rows, inherited dates, broken aliases, pairs, edges and non-strategic objects; never assign an unknown pool member. Check unsigned ASCII, signed 32-bit bounds and 200-character labels independently of bucket exhaustion.
- Only local runs inspect private samples. A recipe pass or unmodified byte round-trip does not establish movement.
- Use synthetic fixtures or authenticated private samples. Reject aliases and missing evidence before interpreting masks.
- Confirm malformed controls fail before applying them. Never launch the editor, game or desktop from a unit test.
## Side effects
- Temporary fixtures, fake prefixes and subprocesses only. No user state, real saves or service changes.
- Keep all private outputs outside the tracked source. No gameplay or verification credit.
