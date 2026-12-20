# Stale, Duplicate & Broken Documentation (master @ `8af956db`, 19 Dec)

> Snapshot 19 Dec 2026 (study `gq-doc-atlas`). The three broken links in active docs (Section 3A) were fixed when this landed; the rest are in history docs and are left for the cleanup pass.

Generated from a full audit of all **914** Markdown files in the repository (`check_links.py` + manual cross-check against `OWNER-DECISIONS.md`, `PLAN.md`, `PROGRESS.md`, `ARCHITECTURE.md`, `docs/SANITY.md`, and current `mod/` + `tools/` trees).
Every claim below is **[verified in code]** or **[from docs]** with exact `path:line` evidence.

---

## 1 · Docs contradicting a newer owner decision or current code

| Path | Evidence (line + newer source) | Suggested action |
|---|---|---|
| `docs/tests/lead.md` | `:257` says `"HEAT 92 ONLY supersedes all earlier thresholds above... stop at CPU Tctl ≥92°C... See [SANITY §11](../SANITY.md)"`. Contradicts `OWNER-DECISIONS.md#17-dec--short-loading-spikes` (`≥95°C` immediate or `≥92°C` continuous 10 s) and `docs/SANITY.md:11` (thermal safety is now §7; §11 is Gameplay first). | Add a 1-line `Archived 15–16 Dec` header pointing to `docs/SANITY.md` §7 and `OWNER-DECISIONS.md#17-dec--short-loading-spikes`. |
| `docs/tests/day2-play.md` | `:9` mandates `"Fresh screenshot before every input"` and `:37` says `"redacted game-only frames... Lead judges each claim independently"`. Contradicts `OWNER-DECISIONS.md#17-dec--dedicated-desktop` (no per-click screenshot), `OWNER-DECISIONS.md#evening-16-dec-2026--desktop-diagnosis-and-recovery` (full-desktop frames allowed), and `AGENTS.md:8` / `OWNER-DECISIONS.md#evening-16-dec-2026--evidence-and-recovery` (lead never grades; independent evaluator alone grades). | Mark archived (`Day 2 historical card; superseded by workers/README.md`). |
| `docs/tests/ai-entry.md` | `:9` requires `"actual markers, not DLLs, private logs"` and `:14` uses nested `Data/XML/AI/AIDefaultPersonalities.xml`. Contradicts `OWNER-DECISIONS.md#18-dec--m1-engine-evidence` (use engine `log/` first, not display markers), `docs/SANITY.md:16`, and `docs/tests/E56.md` / `ARCHITECTURE.md` (flat `Data/XML/AIDefaultPersonalities.xml` worked; nested path was ignored in P62). | Add 1-line `Retired after P62/E55; superseded by docs/tests/duty.md` banner at top. |
| `tools/lua/README.md` | `:27` links to `../../docs/designs/deep-front.md#first-playable-pair` (broken anchor; heading renamed to `#retired-geometry-experiment--not-the-separate-map-design` in `docs/designs/deep-front.md:53`) and describes the retired VALE→RIDGE scheduled shift as active. Contradicts `OWNER-DECISIONS.md#18-dec--individual-battlefields-and-captured-works` and `PLAN.md` (date method cut 17 Dec). | Fix anchor and mark the Thionville AI ground section `Retired`. |
| `docs/designs/orders.md` | `:96` states `"freeze 29 December, final 1 January 2027"`. Contradicts `OWNER-DECISIONS.md` (`Afternoon decisions · 16 Dec` & `Evening 16 Dec · quality and time budget`: no 29 Dec freeze or 1 Jan deadline; horizon at least mid-January 2027) and `PLAN.md` (no freeze or final deadline). | Add 1-line `Parked (Stage 8); dates superseded by PLAN.md` note at top or update `:96`. |
| `docs/designs/strategy.md` | `:4–5` states `"Awaiting owner approval of direction only"` and `"No mod, runtime, distribution or deployment authorised"`. Superseded by `BRIEF.md` Phase 4 (approved), `OWNER-DECISIONS.md` (16–19 Dec active mod development), and `PROGRESS.md` (4 verified mechanics). | Update `:4–5` status to `Historical 15 Dec strategy draft; superseded by PLAN.md and docs/designs/campaign-v2.md`. |
| `docs/01-modding-map.md` | `:14` prohibits feeding game XML/Lua/logs/screenshots to models; `:23` says `"Injection decision: no... stop at the exposed data and Lua API"`. Superseded by `OWNER-DECISIONS.md:17` (owner authorised reading XML/Lua/data for private single-player modding), `OWNER-DECISIONS.md#18-dec--m1-engine-evidence` (read-only `log/`), and `OWNER-DECISIONS.md#19-dec--deep-front-engine-condition` (conditional Deep Front DLL / shared guarded DLL host). | Add 1-line `Historical 15 Dec reconnaissance; permissions superseded by OWNER-DECISIONS.md` banner. |
| `BRIEF.md` | `:8` `"Do not build mods yet"`, `:65` `"Still no mod building"`, `:95` `"deadline 2026-12-22"`, `:124` `"up to 3 independent work packages"`, `:134` `"use the real game only as a short final smoke test"`. Superseded by `OWNER-DECISIONS.md#active-rules` (≤10 busy workers, no deadline, real-game verification = DONE in `docs/SANITY.md:5`). Has a brief line-3 notice, but stays at repo root where agents scan it. | Move to `docs/archive/BRIEF-initial.md` (or keep a 5-line redirect at root). |
| `docs/tests/waist-editor.md` | `:8` specifies legacy thermal cutoffs (`≥74°C` start, `≥85°C` running) and legacy `tools/woodland/editor/RECIPE.steps` path. Contradicts `OWNER-DECISIONS.md#17-dec--short-loading-spikes` (`95°C`/`92°C 10s`, no separate cooldown) and `tools/maps/README.md` (moved under `tools/maps/`). | Keep as historical W9 record; add 1-line archived note at top. |
| `docs/designs/bourlon.md`, `docs/designs/wood-deployment.md`, `docs/tests/bourlon*.md`, `docs/tests/relief-alt.md` | Multiple lines cite deleted pre-consolidation tool paths (`tools/bourlon/`, `tools/bourlon_editor/`, `tools/bourlon_finish/`, `tools/bourlon_objects/`, `tools/relief_alt/`, `tools/landscape/proof.py`), contradicting current `tools/maps/` layout (`OWNER-DECISIONS.md#17-dec--group-tools-by-subject`). | Mark as historical W11–W20 records (or move under `docs/archive/`), do not treat as runnable CLI guides. |

---

## 2 · Duplicates (same topic, two or more homes)

| Paths | Evidence (overlap + canonical owner) | Suggested action |
|---|---|---|
| `docs/DAILY.md`, `docs/SKIRMISH.md`, `docs/TRIAL.md`, `docs/RELIEF.md`, `INSTALL.md`, `docs/BELLICOURT.md`, `docs/INTEGRATION.md`, `docs/WOOD-TRIAL.md` | Eight separate build/preview cards covering overlapping skirmish/trial builds (`0.3`, `0.4`, `0.5`, `0.6`, `0.12`, `0.13`). Active canonical owners: **`docs/TRIAL.md`** (0.13 combined candidate), **`docs/RELIEF.md`** (0.12 Relief contract), **`docs/DAILY.md`** + **`docs/SKIRMISH.md`** (0.6 skirmish pair). `INSTALL.md` (0.3) and `docs/{BELLICOURT,INTEGRATION,WOOD-TRIAL}.md` (0.4–0.5) are archived prototypes still sitting at top-level `docs/` and repo root. | Move `INSTALL.md` and `docs/{BELLICOURT,INTEGRATION,WOOD-TRIAL}.md` to `docs/archive/previews/`. |
| `docs/designs/preparation.md` & `docs/tests/preparation.md` | Both cover the 0.8 Supply order (`P5`) and 0.7/0.10/0.11 depot experiments (`P7`, `E28`, `E29`) with overlapping rules and XML citations. Canonical split: **`docs/designs/preparation.md`** (design & cuts) vs **`docs/tests/preparation.md`** (P5/P7 run evidence). | Keep split explicit; add a 1-line cross-link clarifying `designs/` = spec and `tests/` = historical P5/P7 ledger. |
| `docs/designs/deep-front.md`, `docs/tests/deep-front.md`, `docs/research/front-memory.md` | Three substantial Deep Front docs all recount the 19→32 Verdun–Thionville selector, E10/E11/E27 evidence, and trench persistence rules. Canonical split: **`docs/designs/deep-front.md`** (architecture & 261-map plan), **`docs/tests/deep-front.md`** (selection failure & DLL-gate proof), **`docs/research/front-memory.md`** (stock promises & rebuild audit). | Keep distinct roles as indexed in `ATLAS.md`; retire the bottom half of `docs/designs/deep-front.md:53–61` ("Retired geometry experiment") to archive. |
| `docs/research/ai-opponent.md` & `docs/research/ai-study.md` | Both live in `docs/research/` and cover Better AI design questions, stock Lua hooks (`TGWAI`, `TGWStrategicAI`, `OffenseManager`, `DefenseManager`), and fair difficulty. `ai-opponent.md` (72 lines, 16 Dec) was the intake brief for W39; **`docs/research/ai-study.md`** (238 lines, updated 19 Dec) is the living study. | Mark `docs/research/ai-opponent.md` as historical intake brief; route agents to `docs/research/ai-study.md` first (or merge its unique fair-difficulty checklist into `ai-study.md`). |
| `maps/thionville/README.md` & `tools/maps/thionville/README.md` | Both document the retired VALE/RIDGE Thionville TEST workflow and coordinates under identical folder name `thionville`. Canonical data/editor home: **`maps/thionville/README.md`**; code contract: **`tools/maps/thionville/README.md`**. | Add a 1-line `Retired after 18 Dec separate-map decision; see maps/bezonvaux/README.md` note to both. |
| 14 design/test mirror pairs in `docs/designs/<x>.md` & `docs/tests/<x>.md` | Exact same filename stems across `bellicourt-{diagnostic,exports,landscape,layers,start}`, `bourlon{,2,-editor,-finish,-layer,-objects}`, `relief-{alt,screen}`, `waist-{editor,finish}`, `wood-deployment`, `map-analysis`, `paired-objectives`, `simulator`. All are W1–W20 historical field/screen pairs (42 files total across `designs/`, `research/`, `tests/`). | Leave intact as historical evidence; exclude from first-read paths via `ATLAS.md` History table (or group under `docs/archive/fields/`). |

---

## 3 · Broken relative links (scripted scan)

Reproduce with:
```bash
# from the private study folder ../gq-doc-atlas/work (not in this repo)
.venv/bin/python -m tools.check_links --repo-root ../../twwf-extended --include-outside
```
Result on master @ `8af956db`: **914** Markdown files scanned → **27 broken relative links** (**14** missing target files, **13** missing heading anchors) + **1** intentional outside-repo reference (`OWNER-DECISIONS.md:164 -> ../RUNNER-SAFETY.md`, host-private file outside the git tree).

### 3A · Living / active docs & module READMEs (fix first)

| Path:line | Broken link | Kind | Newer target / fix |
|---|---|---|---|
| `tools/lua/README.md:27` | `../../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Heading renamed to `#retired-geometry-experiment--not-the-separate-map-design` (`docs/designs/deep-front.md:53`). Update anchor and mark section retired. |
| `docs/research/ai-study.md:103` | `../../ARCHITECTURE.md#developer-tools-toolstwwf` | `broken_anchor` | Heading renamed to `#developer-tools-by-subject` (`ARCHITECTURE.md:178`). Update anchor. |
| `docs/tests/E3.md:8` | `fast-return.md#recorded-route-not-a-macro` | `broken_anchor` | Heading renamed to `#checked-route-to-battle` (`docs/tests/fast-return.md:15`). Update anchor or note rename. |

### 3B · Pre-consolidation map / design / test docs (broken after `tools/maps/` refactor)

| Path:line | Broken link | Kind | Newer target / fix |
|---|---|---|---|
| `docs/designs/bourlon.md:61` | `../../tools/bourlon/test_field.py` | `broken_file` | Pre-W33 path removed when tools moved to `tools/maps/`. Mark historical or remove link. |
| `docs/designs/map-analysis.md:26` | `../../workers/README.md#shared-map-interchange-v1-file-not-shared-code` | `broken_anchor` | Section removed when `workers/README.md` was trimmed on 17 Dec. Remove anchor or point to `tools/maps/mapgate.py`. |
| `docs/designs/wood-deployment.md:48` | `../../tools/bourlon_editor/field.py` | `broken_file` | Pre-W33 path; superseded by `tools/maps/mapformat/` + `maps/bourlon/`. |
| `docs/tests/bellicourt-layers.md:89` | `../../tools/maps/studio/watch.py` | `broken_file` | Removed during W33 consolidation; thermal/editor monitor now in `tools/maps/isolate.py` & `tools/twwf/thermal.py`. |
| `docs/tests/bourlon-editor.md:8` | `../../tools/bourlon_editor/prepare` | `broken_file` | Pre-W33 path; superseded by `tools/maps/mapformat/prepare.py`. |
| `docs/tests/bourlon-finish.md:10` | `../../tools/bourlon_finish/prepare` | `broken_file` | Pre-W33 path; superseded by `tools/maps/`. |
| `docs/tests/bourlon-finish.md:10` | `../../tools/bourlon_finish/gate.py` | `broken_file` | Pre-W33 path; superseded by `tools/maps/mapgate.py`. |
| `docs/tests/bourlon-finish.md:17` | `../../tools/bourlon_finish/bundle.py` | `broken_file` | Pre-W33 path; superseded by `tools/twwf/package.py`. |
| `docs/tests/bourlon-finish.md:18` | `../../tools/bourlon_finish/seal.py` | `broken_file` | Pre-W33 path; superseded by `tools/twwf/package.py`. |
| `docs/tests/bourlon-objects.md:3` | `../../tools/bourlon_objects/` | `broken_file` | Pre-W33 path; superseded by `tools/maps/mapformat/sob.py`. |
| `docs/tests/bourlon2.md:14` | `../../tools/maps/bourlon2/screen.py` | `broken_file` | Consolidated into `tools/maps/screen.py`. |
| `docs/tests/simulator.md:22` | `../../workers/README.md#shared-map-interchange-v1-file-not-shared-code` | `broken_anchor` | Section removed from `workers/README.md`. Remove anchor or cite `tools/sim/tests/offset.json`. |
| `docs/archive/PROGRESS-archive.md:48` | `../../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical archive link; heading renamed to `#retired-geometry-experiment--not-the-separate-map-design`. Leave archived or fix anchor. |

### 3C · Historical worker briefs & reports (`workers/`, low priority / history)

| Path:line | Broken link | Kind | Newer target / fix |
|---|---|---|---|
| `workers/P30-contract.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical contract; heading renamed (`docs/designs/deep-front.md:53`). Leave as history. |
| `workers/P34-contract.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical contract; same renamed heading. Leave as history. |
| `workers/W11-report.md:3` | `../tools/relief_alt/` | `broken_file` | Historical report; retired tool directory removed. Leave as history. |
| `workers/W14-report.md:21` | `../tools/maps/cambrai/bourlon.py` | `broken_file` | Historical report; refactored into `tools/maps/mapformat/`. Leave as history. |
| `workers/W14-report.md:21` | `../tools/bourlon/field.py` | `broken_file` | Historical report; pre-W33 path. Leave as history. |
| `workers/W20-report.md:3` | `../tools/bourlon_objects/` | `broken_file` | Historical report; pre-W33 path. Leave as history. |
| `workers/W27.md:7` | `README.md#w24w32--campaign-priority-including-its-battles--16-dec` | `broken_anchor` | Historical brief; section trimmed from `workers/README.md`. Leave as history. |
| `workers/W73-report.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical report; renamed heading. Leave as history. |
| `workers/W75.md:5` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical brief; renamed heading. Leave as history. |
| `workers/W80.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical brief; renamed heading. Leave as history. |
| `workers/W81.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Historical brief; renamed heading. Leave as history. |

*(Informational, non-broken: `OWNER-DECISIONS.md:164` links to `../RUNNER-SAFETY.md`, which intentionally lives one level above the git checkout on the host machine.)*
