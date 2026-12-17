# Read-only marker experiment · lead only

## Interface
Start in a clean checkout with physical 0700 `work`. Absolute paths: `SOURCE` = idle private editor work directory, `SAMPLE` = private `work/game` copy (17044257).
Use `umask 077`, the heavy scheduler, and only one game/editor, including during preparation.

```bash
python3 -EsB -m tools.maps.mapformat.prepare "$SOURCE"
python3 -B -m tools.maps.mapformat.reopen "$SAMPLE"
tools/maps/studio/launch marker-init quentin/init
tools/maps/studio/launch marker-view sample/marker
python3 -B -m tools.maps.mapformat.reopen "$SAMPLE" --verify marker-view
```

Then in the same room:
```bash
python3 -B -m tools.maps.mapformat.reopen "$SAMPLE" --variant combined
tools/maps/studio/launch quartet-view sample/marker combined
python3 -B -m tools.maps.mapformat.reopen "$SAMPLE" --variant combined --verify quartet-view
```

For the actual pathing prefix, repeat using `--variant shared` and `--verify shared-view`, with `tools/maps/studio/launch shared-view sample/shared shared` between them.
`work/sample-shared` has the quartet, unchanged SHARED SOB and both edited SHARED companions.

## Invariants
- `prepare` checks private runtime, Data and binary pins; creates a new prefix root, never copies a prefix.
- [Reopen](../../tools/maps/mapformat/reopen.py) checks all four exact Skirmish sample files and the
  [marker edit](../../tools/maps/mapformat/README.md). File names change for isolation. By default only two bytes
  of one SOB may change. No conversion of TED, CPD or GPD. No Save As or edits in this recipe.
- `combined` selects only `work/sample-combined`, with all four [pinned edits](../../workers/W72-report.md).
  No SHARED inputs there. Opening does not prove layer consumption, pathfinding or game loading.
- Inspect the `terrain`, `shared` and `grid` title captures for a visible field and any warning.
  A title proves neither marker placement nor game loading. Do not claim either from the overlay hash.

## Side effects
- Creates private copies, read-only Data aliases, an isolated editor profile and `work/runs/TAG` evidence.
- The editor sees only the pinned input set in Custom_Maps, mounted read-only. Verification checks
  the same input set after closure. No host game, live profile, Steam or Workshop access.

17 Dec · `quartet-view` four digests matched after closure, peak 86,625 m°C. Terrain and grid visible after opening CTRL, no warning in those captures.
17 Dec · `shared-view` at `53c617b`: CTRL and SHARED navigation both edited, original SHARED objects. All seven pins survived closure, peak 91,875 m°C. Terrain, SHARED and grid visible without a warning in those captures. No measurement of game use.
