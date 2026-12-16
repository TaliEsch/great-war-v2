# TEST panel → one JSON line

From the checkout root, only for your assigned [private TEST run](fast-return.md). First inspect the original **game-only** PNG in `../play-evidence/P<number>/`. Never submit desktop, personal, save-list or unrelated frames. The recorder doesn't capture, determine focus, authorize input or grade anything. Use the actual run, phase, frame stem and visible readings, **not** these examples:

```sh
umask 077
python3 -B -m tools.twwf.panel --TEST P12 map M04a
python3 -B -m tools.twwf.panel --TEST P12 pending M04c
python3 -B -m tools.twwf.panel --TEST P12 deployment M05a 'DF A R32 N0 Age17' instance=EXAMPLE_ID 'V2_TEST T18 Y1916 M5 local A/B 101/?'
python3 -B -m tools.twwf.panel --TEST P12 --manual map M07h owner19=allied gold=6000 campaign_supply=1900
```

Keep the original frame. To retain the row, append **only** `>> ../play-evidence/P12/state.jsonl` (same run, private physical directory, no links or pipes). Never use `>`: the shell opens files before the reader runs. No file output option. One record per run/frame/phase; no scan, history or prediction. `template` and `typed` list field sources. Omitted/unreadable values are `null`; type `?` for a reported unknown. Zero means a visible zero, not confirmation of native availability. A conflict stops output: recheck the frame and use `--manual` for typed-only transcription. No free text.

- `map`: `owner19`, `owner32` (`allied` or `central`), `date` (YYYY-MM), `gold`, `campaign_supply`, `will_allied`, `will_central`. Select each flag panel separately; do not carry the other flag forward.
- `pending`: ordered region IDs `origin`, `target` and `available` (Total available Supply, **not** campaign stock or a debit). Confirm names yourself; [region IDs](../designs/campaign-fronts.md).
- `deployment`: type the two quoted lines and raw `instance` exactly, or enter `leaf`, `region`, `count`, `age`, `instance`, `turn`, `year`, `month_raw`, `local_a`, `local_b` individually. Keep the raw month and A/B order; no date or side conversion. Use bare unsigned digits for numbers.

**Calibration only:** P9 K03i, K04l–n, K07n, K08d and P10 L04a–c, L07h. Local 1280×720 opaque PNG only. Exact threshold-mask fingerprints: known three-digit Will and comma-grouped four-digit balance glyphs, May/June 1916, French Verdun/German Thionville name + flag, Verdun » Thionville header and separately the 1,500 quote. Different values, UI motion, occlusion or layout may require transcription. Check rows against frames; matching a template is not proof of the next visit.
