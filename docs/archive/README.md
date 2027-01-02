# Documentation Archive (`docs/archive/`)

Historical records moved out of active agent paths. **Do not read these first** — start at [ATLAS.md](../../ATLAS.md) for current truth, and follow archive files only when linked for provenance.

## Layout & retention rules

| Location | Contents | Policy |
|---|---|---|
| `docs/archive/initial/` | Initial 15 Dec briefs & pre-mod design strategy (`BRIEF.md`, `02-design-strategy.md`). | Superseded by [OWNER-DECISIONS.md](../../OWNER-DECISIONS.md) and [PLAN.md](../../PLAN.md). |
| `docs/archive/previews/` | Retired 0.3–0.5 skirmish/integration preview cards (`INSTALL-0.3.md`, `BELLICOURT-0.4.md`, `INTEGRATION-0.5.md`). | Superseded by [docs/OWNER-TRIAL.md](../OWNER-TRIAL.md), [docs/TRIAL.md](../TRIAL.md), and [docs/DAILY.md](../DAILY.md). |
| `docs/archive/designs/` | Retired early designs with zero active references (`strategy.md`, `champagne.md`). | Superseded by [docs/designs/campaign-v2.md](../designs/campaign-v2.md). |
| `docs/archive/egm/` | Retired EGM brainstorm & goldfish review rounds (strategy & Champagne rounds moved in Batch 1; Douaumont & Orders queued for Batch 2). | Retired workflow (`OWNER-DECISIONS.md` 16 Dec: no iterative goldfish drafts). |
| `docs/archive/architecture-2026.md` | Full pre-tidy 2026 architecture, retired probes and per-run notes (verbatim). | Historical record linked from [ARCHITECTURE.md](../../ARCHITECTURE.md). |
| `docs/archive/PLAN-2027-01-02.md` | Full pre-tidy 2 January 2027 plan snapshot (verbatim). | Historical record linked from [PLAN.md](../../PLAN.md). |
| `docs/archive/PLAN-dec28.md` | Snapshot before separating current work from completed trials on 28 Dec. | Historical evidence only. [Current plan](../../PLAN.md) governs. |
| `docs/archive/PLAN-archive.md`, `AGENTS-before-lean.md` | Finished plan sections and the long AGENTS list, moved 24 Dec. | Superseded by [PLAN.md](../../PLAN.md), [AGENTS.md](../../AGENTS.md) and [task cards](../rules). |
| `docs/archive/PROGRESS-archive.md`, `PROGRESS-dec27.md`, `PROGRESS-2027-01-02.md`, `owner-history.md`, `owner-decisions-2026.md` | Earlier progress, daily builds and superseded/archived owner rulings (verbatim). | Historical audit trail linked from [PROGRESS.md](../../PROGRESS.md) and [OWNER-DECISIONS.md](../../OWNER-DECISIONS.md). |

## What intentionally stays outside `docs/archive/`

- **Evaluator cards (`docs/tests/E*.md`, 81 files):** Immutable test evidence. They stay in `docs/tests/` because `tools/twwf/ledger.py` enforces `^docs/tests/[A-Za-z0-9_-]+\.md` on `features.json` evidence links and standing ledgers link directly to them. Never delete test evidence.
- **Package-bound TEST guides (`docs/tests/<feature>.md`, `docs/WOOD-TRIAL.md`):** Referenced directly by `tools/twwf/package.py`, `tools/maps/fields/kit.py`, and unit tests. Retired cards stay in place with a top-line status banner until code constants are updated by the lead.
- **Worker briefs & reports (`workers/*.md`, 603 files):** Standing lead boundary (`workers/README.md` + `twwf-start-worker.sh`). Read only when linked from `PLAN.md`, `PROGRESS.md`, or `HANDOFF.md`.
