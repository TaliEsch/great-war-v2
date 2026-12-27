# Bezonvaux · Thionville Slice 2 only

## Brook at the Ornes join · campaign candidate only

The old water region stopped at the boundary of the next field. Keep the [played export](../played-land.md) as a control. The new [brook recipe](brook.json) pins the four original survey layers and the four dry outputs separately. It changes **only** `Region_Water_00` in the shared objects. No reprofiling or new obstacle.

Trace `way/946115395` from the [Ornes source](../ornes/advance.json) at width 80 with `ford.shallow`, using the field’s own northing. Exclude the rim and outside ground. Union the result with the existing water, then take rows 591–806 into Ornes rows 31–246. Reopen both rasters: 952 additional passable cells per field, X 5800, 5840 and 5880 wet on **both** sides of Y −6880 in Ornes. Keep the surveyed bends, not just those three cells. The road and terrain checks for the [original route](salient.md) still apply. Repeat the [work and entrance checks](../ornes/README.md#period-woods-on-the-campaign-route) on the saved pair before any substitution.

### Checks on the separate campaign copy

1. The original terrain is byte identical. Keep all 13 captured layers.
2. No change to the height profile at either join.
3. Keep the [period street](salient.md#ground-before-positions) through the village, not the memorial walk.
4. The three gravel roads and four wheel tracks keep their surfaces, bends and widths.
5. Keep the existing ends of the tracks. Do not cut a road at the new stream.
6. Keep every junction in the village and on the approaches.
7. Use the same fine relief and seasonal scenery as the [played field](../played-land.md).
8. Keep the movement raster, stands, six sites and eight entrances. Check both main meshes again after saving.
9. Preserve space for the played works, not wire or emplacements. Compare the 52 recorded footprints on the pair.
10. The period overlay shows the brook crossing into the Ornes valley. Only water changes, not the road network.
11. Use the full 80-unit trace above. Check the same three wet cells across the cut as well as the 216 shared rows.

## Interface
**Campaign:** [M1 field and two alternatives](salient.md) use the 560-row step.  [1916 ground recipe](join.md#campaign-candidate--1916-art-no-placement-approval) supplies intermediate terrain and CPD heights. [Advance](../meuse/README.md) uses a longer step, original deployment sites and its own Save As. Never use the skirmish steps below on campaign art. [South](south.json) supplies just the two French AI offers for [the German attack](../../docs/tests/verdun.md), never a template or a terrain edit.

**Archived crossing:** Lead only, heavy scheduler, no concurrent game/editor. Bash from a fresh physical checkout with ignored `work` **absent**. `SOURCE` = idle [private editor room](../sample/README.md), `D` = absolute read-only map study work root. Use physical paths. Stop at any error, warning, linked map input, unexpected entry or mismatch. Never run study code.

```bash
set -euo pipefail; umask 077; export OPENBLAS_NUM_THREADS=1
pins=$PWD/maps/bezonvaux/inputs.sha256; n=V2_THIONVILLE_EXT_SLICE2
s=$D/output/staging/thionville_skirmish/Data/Art/Maps
(cd "$D" && sha256sum -c --strict "$pins")
mkdir -m700 work
python3 -EsB -m tools.maps.mapformat.prepare "$SOURCE"
tools/maps/studio/launch join-init quentin/init
# Pause for the init evidence check below; never stage through a prefix alias.
p=$PWD/work/lead-editor; mkdir "$p"
mv work/{game,home,inputs,prefix,proton,x} "$p/"
d=$p/prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps
test "$(realpath -m "$d")" = "$d"; mkdir -p "$d"; entries=$(ls -A "$d"); test -z "$entries"
install -m600 "$s/$n.ted" "$d/"
a=$d/${n}_SRC_SHARED; b=$d/${n}_SHARED
install -m600 "$s/ServerObjects/${n}_SHARED.sob" "$a.sob"
for e in cpd gpd; do install -m600 "$s/Passability/${n}_SHARED.$e" "$a.$e"; done
sha256sum "$d/$n.ted" "$a".{sob,cpd,gpd} > "$p/before.sha256"
```

## Invariants
- Keep the entire nominal campaign overlap identical on all 13 layers. No skirmish template in C. Confirm the actual build area before accepting the overlap.
- Check stock and overlap against the [witness](join.md) before launch. Require `mapio.readback(work, 'quentin', 'join-init', 'init', verify_images=True)` with absolute Path and clean ready frame before moving the six roots into the crossing room; namespace paths stay fixed. Confirm only four independent files and match `before.sha256` to pins by suffix. `_SRC_SHARED` is filename only; leave embedded names intact. No CTRL, TGA or portal in the editor.
- Once: `tools/maps/studio/launch join-save bezonvaux/save`. Only [SOB Save As](editor/save.steps), no TED save or paint. Require `mapio.readback(p, 'bezonvaux', 'join-save', 'save', verify_images=True)` (Path), safe `mapio.temperatures` on console lines and unambiguous terrain/shared/complete frames. `sha256sum -c "$p/before.sha256"`; recheck study pins. Only `$b.{sob,cpd,gpd}` new, plus optionally one identical timestamped output SOB under Backup as in [relief](../elevation/README.md).
- Use [mapformat](../../tools/maps/mapformat/README.md) `sob`, `cpd`, `gpd` on originals and outputs. Require `cmp "$a.cpd" "$b.cpd"`; `registration "$b.sob" "$b.cpd" "$d/$n.ted"` plane 36 zero unequal, no ambiguous claims; `zones "$b.sob" "$b.cpd"` ten magnets in reserve, one owner each, 73,164 reserve cells.
- `mesh-diff "$a.gpd" "$b.gpd"`: same 13 mesh IDs and metadata; require geometry changes, not just links. `occupancy "$b.cpd" "$b.gpd" --before "$s/Passability/${n}_CTRL.cpd" "$s/Passability/${n}_CTRL.gpd"`: expect 73,164 changed centres, exclusion of reserve centres on 0/13/14/16/18/19 ([prior](../../workers/W72-report.md#navigation-coverage--native-save-as-not-play)). Stop for review on disagreement. Never substitute dry navigation.
- Compare saved and staged SHARED `sob.Objects(path, path.read_bytes())`: same `.slots`, `.cells`, `.doc` except hash and possible Y bounds reset. Inspect XML for internal SOB/TED names, object IDs, parents, factions, XYZ, orientation and prop records; reject unexplained XML changes. Only if Y reset to ±15540 with X still ±13660, take `saved.bounds(((-13660,-15520),(13660,15520)))` in memory. Otherwise require exact original bounds. Reparse and compare again. Keep raw save untouched.

## Side effects
Campaign calculations return bytes in memory only. Keep any copies in fresh private scratch, separate from all crossing assets.
[Save review](../../docs/tests/route.md#save-as-review) · [route.json](route.json) pins eight files, one straight trench per flag (±1 adds a bend, 0 leaves the east Allied start clear), eastern flag check and tracking radius for the [private crossing](../../workers/P63-contract.md). Do not repeat Save As.
Private room, run evidence and one new triplet only. Lead records final sizes and SHA-256, verifies extracted bytes. One private base skirmish: use pinned TED, TGA and CTRL triplet at staged paths; replace only SHARED with corrected SOB and native CPD/GPD. Bind CTRL server, SHARED art and SHARED passability prefix. No staged XML, alternates, carryover templates, campaign edits or stock overrides. No play claim.

## Saved field · 27 December

`grove-meuse`. [Six layer hashes](revised.json). Mesh 15: 461,640 cells in the main open component.
The editor kept all 39 shared objects in place (maximum vertical change 0.009969 units).
The editor kept the source bounds. See [movement checks](../grove-saves.md) before using this field.

SHARED SOB before Save As: `6251812a0a1d4008381f1d06602f7f0feed3dc7d109528b408c45a23077927ce`.
Raw saved SHARED SOB: `384588fa070edb1ba268a552573dbcf9bd114e30fe13f6f99863f4aa55e67373`.
