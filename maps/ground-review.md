# Check the ground before opening the editor

## Stock comparison · 1 January

The [Coordinator’s ruling](../OWNER-DECISIONS.md#active-rules) supersedes the style stops in the older procedure below, including those for new land. Keep every raw result and threshold. Compare the field with the same kind of stock ground. Record the reviewer, paired view and TED hashes, warnings and decision. A warning on relief, contrast, flat or quiet area, paint or rings does not by itself reject the field. For a visible defect make one automatic recipe correction and compare again. Hold an unresolved defect. Do not change stock controls or report an old failure as a numerical pass.

A track can end in a field or wood. Still stop for a visibly severed main road, an end at or just before a bridge, in water or inside a structure. Keep all checks on playable approaches, numbered sites, headquarters, flags, lanes, props, water, physical joins, file integrity, privacy and safety. Check actual room for deployment rather than inferring it from the fraction of flat ground.

Keep the original comparisons, including failures. One image may show multiple depths if each depth has its own comparison with stock. For a warning, record the independent reviewer (not the layout author), the two image hashes and the exact TED digest before registration. Use both a painted overview and a shaded height view from the finished TED. Match light, scale and vertical exaggeration across all panels. Label each field and hash and mark flags, headquarters and approaches. Inspect the inherited strip as well as the new ground. Name each miss, value and limit in the ledger. Map preparation does not grade a mechanic. A child can clear review independently but still needs the actual parent for the physical join.

## Numerical procedure through 31 December

Use the private Round 4 environment. Start with a fresh `finish` directory per field. Keep the name of the layout without `.json`, and leave the actual previous field at its recorded path.

```bash
s=$(realpath ../gq-proof-maps-4/work)
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 PYTHONPATH="$PWD:$s"
openchamber-heavy run inspect-ground -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.ground_review \
  ../gq-ground-detail/input/stock "$batch/layout" "$batch"/clean/* > "$batch/review.jsonl"
```

The probe takes its rim from a fixed 31-cell grid. For a 26-cell rim, reflect the five outermost cells beyond each edge (the same reflection used by the probe’s Gaussian bands). The original skirt stays in the sample, the seam moves from row 239 to 244 and the playable area stays unchanged. Test main-road partners across the seam only, not against their own fork or tyre tracks.

The first line gives the measured range and the production limits for each quantity. Stock fields have no real join. Use the original probes' control window (31 cells in, artificial join at row 247 on all 13 sheets). This is not the production window. For example, local slope variability in the control is 0.558–0.910; the permitted range is **0.51–1.50 on the whole field** and **0.54–1.50 on fresh rows**. The steep fraction is 15.46–33.39%, limits 14.5–38%. The old 0.5% cap on steep east-west steps rejected even the accepted maps.

For `s_loc_cv`, `limits` gives the whole-field range. Both `stock_limits` and `fresh_limits` are 0.540–1.500. Never apply an approval to the stock controls, the fresh rows or the join.

Keep the independent Round 4 report unchanged. Apply `ground_review.whole_field_checks` to its `details.landform_full.checks` and retain the resulting checks alongside the original. Require all of them to pass, plus the original new-land checks (`landform_247`) when present and every other gate. Never apply the whole-field rule to a new-land window, even on a short advance.

For production, test the actual join and rim. Read the field from the attacker's end. Check 12 quantities on the entire playable field and again on new land. At the join check eight more, including changes in fine detail and straight edges. Keep the old crosswise ridge test: rows 1,200 units apart should not repeat the same relief above 3 RMS at correlation 0.5 or higher. Verify captured layers again against the predecessor. A first field has no copied ground.

A nonzero exit stops the batch. Read every field line even on success. Explain sharp turns against the period sheet, unpaired mouths, free ends (including side exits) and low detail. Road coordinates use the actual map axes. Aligned interior cuts and mismatched widths fail. A numerical pass does not settle a LOOK or replace the other [layout checks](../docs/designs/map-layout.md#checklist-before-the-map-editor).

A gravel road and its wheel marks count as one road when checking tips. A tip needs a nearby knot **and** contact between the two painted widths. Review every free end against the original survey. A side exit stops 20 units inside the declared paper extent. Some layouts measure between the outer cell centres, others between the outer edges. Neither convention excuses an interior gap.

## Slope comparison · 31 December

The [Coordinator’s interpretation of Tali’s 23 December ruling](../OWNER-DECISIONS.md#active-rules) calls for believable terrain, not a reroll over a small difference. Check the **whole** field’s `s_loc_cv` against 0.510–1.500. A value from 0.510 up to but not including 0.540 reports `LOOK` and **stops both ground and bank checks** until a named reviewer compares the rendered terrain with the stock field. Look for quiet shelves alongside worked slopes. Hold uniform noise, artificial terraces or bad approaches for a shared recipe fix.

Keep the original report and the paired views. After approval, supply `--reviews FILE` to both commands. This private JSON object uses the exact map ID as key. Each entry contains the reviewer’s name (`reviewer`), the SHA-256 of the finished TED (`terrain`), the SHA-256 of the paired render (`comparison`) and `approved: true`. Check the render digest against the retained image before registration. The commands bind the record to the terrain and keep it under `approval` on the slope measurement. For Round 4 pass `identity=(map_id, ted_sha256)` and `reviews=ground_review.read_reviews(path)` to `whole_field_checks` and require the same result. Missing approval or changed terrain stops registration. Other visual checks remain due.

Comparison on the same measurements, before and after this rule (private report digest prefixes):

- **Stock:** all 13 whole fields still pass the original 0.540 floor, range 0.558–0.910 (`627a3b13`). The artificial crop tests joins, not new terrain.
- **Accepted offline:** Langres D0 and D1 remain above both floors at 0.558 and 0.588 (`f8bd189c`). The older [Cheppy and Dives saves](grove-saves.md#before-the-editor) illustrate why not to steepen a valley for a number. Their old reports stand.
- **Rejected:** Homburg D0 fails both floors at 0.479. D1 at 0.532 now needs a look but still fails on flat area (15.33% against 15.5% minimum). Its fresh rows fail at 0.536 and 15.05% (`2423fc60`, `8d38b552`). Neither field qualifies.
- **Review required:** Cochem D0 at 0.519 (`82580454`) moves from failure to a hold, not a pass. The first comparison shows the valley opening into quieter slopes beside the spine. A road correction still needs a new render and sign-off against the corrected bytes.

## Control, 24 December

A fresh road ending alone on or within one cell of the join fails, even if the end is a taper or a tiny track. Check paired mouths and width changes as well. A genuine exit at a side edge still needs a look.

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

## Check the paint at the same end

In the production batch each field has its own `input/` and `clean/`. In the same environment run:

```bash
openchamber-heavy run banks -- "$s/.venv/bin/python" -B -m tools.maps.mapformat.bank_review \
  "$batch"/*-d[0-9] > "$batch/banks.jsonl"
```

Keep the Round 4 report **as well**. It samples road contrast north of the join and always compares colour at row 247. For southward advances run its composition probe again, reflecting both the rasters and the road splines in memory. This is not a mirrored game asset. The additional check compares the two rows astride the actual join (239 on the short fields), using the same limits: a mean RGB step of at most 14 and a change of at most 20 percentage points in the share of white tint in the two 56-row bands. Check dry ground for pond paint from the first new row, not eight rows later. Preserve the original field, CPD and all full-field results. Resolve any conflicting report before proceeding.

### Crater steps beside a captured stock edge

Keep the Round 4 report. An advance clips the old field, so the rear-edge
filter reflects at a new row. For a direct stock advance also run
`python3 -B -m tools.maps.mapformat.crater_rows STOCK FIELD` in the same
environment. The 2.8 limit covers all steps except verified copies. Both
samples, 16 rows apart, need the entire 34-row filter halo on each side
(20 smoothing, 2 minimum, 12 density), clipped at the playable edge. Check
all columns. Compare with the same crop of the authenticated 1916 source,
not with the maximum on the uncut map. A changed height, a mixed window
or an unknown source cannot claim the stock exception. Retain both values.
