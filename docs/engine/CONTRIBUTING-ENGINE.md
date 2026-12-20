# Contributing to `docs/engine/`

Record verified Petroglyph engine behaviour (build `17044257`) in one AI-readable atlas. Facts only — **never** paste game code, binaries, raw private logs, or disassembly dumps.

## How to add or supersede a fact
1. Choose one of the 15 normalized `subsystem` values in `facts.schema.json` and the next sequential ID (`eng-<prefix>-NNN`).
2. Append **one** compact JSON line to `docs/engine/facts.jsonl` with all required fields: `id`, `subsystem`, `claim`, `build` (`"17044257"`), `evidence`, `confidence`, `source` (study slug), `source_kind` (`play-test`|`probe`|`study`|`crosscheck`), `corroborated_by`, `legacy_ids`, `date` (`YYYY-MM-DD`), and `supersedes` (`null` or earlier `id`).
3. **Confidence rules (be honest):**
   - `confirmed-in-logs`: verified in real in-game play-test logs (`E*.md`, `P68b`/`P78`).
   - `confirmed-in-binary`: verified statically against build `17044257` binaries, map formats, or ground-truth ModTools/repo code (not live proof).
   - `likely`: static/offline-harness/doc inference awaiting live confirmation.
   - `unverified`: untested runtime assumption, or a historical claim refuted and superseded by a later fact.
4. **Evidence rules:** cite repo-relative `path:line` or `path:start-end` first. Prefix binary RVAs, ModTools paths, private logs, and prior study files with `external:` (e.g. `external:prior/gq-engine-data-layouts/LAYOUTS.md`).
5. **Superseding (never silently drop wrong facts):** keep the refuted record with `"confidence": "unverified"`, append a replacement record with `"supersedes": "<old-id>"` in the same subsystem, and never fork two active replacements from one target.
6. Update `docs/engine/INDEX.md` (active bullets, subsystem counts, and supersede ledger) or regenerate it with the study's `tools/merge_engine_kb.py`.

## Verify before opening a PR
The validator and merge tool are not in this repository yet; they live in the verified study `../gq-engine-kb-merge/work/tools/` (run from that folder) until the lead adopts them under `tools/docs/`.

```bash
python3 -m tools.validate_engine_facts \
  --facts <repo>/docs/engine/facts.jsonl \
  --schema <repo>/docs/engine/facts.schema.json \
  --repo-root <repo> \
  --check-conflicts
```
Validator and conflict detector must pass with `0` errors.
