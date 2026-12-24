# Check the ground before opening the editor

Use the private Round 4 environment. Start with a fresh `finish` directory per field. Keep the name of the layout without `.json`, and leave the actual previous field at its recorded path.

```bash
s=$(realpath ../gq-proof-maps-4/work)
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 PYTHONPATH="$PWD:$s"
openchamber-heavy run inspect-ground -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.ground_review \
  ../gq-ground-detail/input/stock "$batch/layout" "$batch"/clean/* > "$batch/review.jsonl"
```

The probe takes its rim from a fixed 31-cell grid. For a 26-cell rim, reflect the five outermost cells beyond each edge (the same reflection used by the probe’s Gaussian bands). The original skirt stays in the sample, the seam moves from row 239 to 244 and the playable area stays unchanged. Test main-road partners across the seam only, not against their own fork or tyre tracks.

The first line gives the measured range and the Round 4 limits for each quantity. Stock fields have no real join. Use the original probes' control window (31 cells in, artificial join at row 247 on all 13 sheets). This is not the production window. For example, local slope variability in the control is 0.558–0.910; the permitted range is 0.54–1.50. The steep fraction is 15.46–33.39%, limits 14.5–38%. The old 0.5% cap on steep east-west steps rejected even the accepted maps.

For production, test the actual join and rim. Read the field from the attacker's end. Check 12 quantities on the entire playable field and again on new land. At the join check eight more, including changes in fine detail and straight edges. Keep the old crosswise ridge test: rows 1,200 units apart should not repeat the same relief above 3 RMS at correlation 0.5 or higher. Verify captured layers again against the predecessor. A first field has no copied ground.

A nonzero exit stops the batch. Read every field line even on success. Explain sharp turns against the period sheet, unpaired mouths, free ends (including side exits) and low detail. Road coordinates use the actual map axes. Aligned interior cuts and mismatched widths fail. A numerical pass does not settle a LOOK or replace the other [layout checks](../docs/designs/map-layout.md#checklist-before-the-map-editor).

A gravel road and its wheel marks count as one road when checking tips. A tip needs a nearby knot **and** contact between the two painted widths. Review every free end against the original survey. A side exit stops 20 units inside the declared paper extent. Some layouts measure between the outer cell centres, others between the outer edges. Neither convention excuses an interior gap.

## Control, 24 December

Before changing generation, run `review` and `_windows` on the unchanged private Round 4 candidate heights and paths with the recorded direction and seam. These are old visual controls, not production inputs. All four passed the numerical checks. Retain these visual questions:

- G5 Verdun d0 `5f3e5b41067b`: east exit (14860, 12114).
- G6 Meaux d1 `253ce160f621`: two 52° turns at the same bend (11096, −5319).
- G7 Metz d1 `2b2a136f8904`: east exit (13640, −3247). Metz d2 `cc808ebbe0a1`: no such exception.

Control replay only, with the same `s` and environment as above. This tests the old art without changing a byte or treating the old stamp as a production stamp:

```bash
openchamber-heavy run compare-looks -- "$s/.venv/bin/python" -B - "$s/candidate" <<'PY'
import json, sys
from pathlib import Path
from tools.maps.mapformat import ground_review as review
probes = review._probes()
for source in sorted(Path(sys.argv[1]).glob('*/generation_meta.json')):
    meta = json.loads(source.read_bytes())
    data = (source.parent / (meta['leaf']+'.ted')).read_bytes()
    report = review.surface(data, meta, 31, probes)
    print(meta['leaf'], report['sha256'], report['ends'], report['turns'])
    assert not report['failed']
PY
```
