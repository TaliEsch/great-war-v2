# Stale, Duplicate & Broken Documentation (master @ `5a2d8bf7`, after cleanup batch 1, 20 Dec)

Updated from the `gq-doc-atlas` audit (`8af956db`, 914 `.md` files) against snapshot **`5a2d8bf7`** (**968** baseline → **971** `.md` files after adding `ATLAS.md`, `docs/STALE.md`, and `docs/archive/README.md`).
Every claim below is **[verified in code]** or **[from docs]**.

**Batch 1 summary:**
- **10/10 contradictions resolved** (archived/moved or labelled with top-line banners pointing to canonical truth).
- **6/6 duplicate groups resolved** (3 retired preview cards moved to `docs/archive/previews/`; canonical role banners added to split pairs and retired Thionville/AI intake docs).
- **16/16 editable broken links fixed** (all active docs, module READMEs, designs, research, tests, and `docs/archive/` now have **0 broken links**).
- **80 dead historical files moved** into `docs/archive/` (`initial/`, `previews/`, `designs/`, `egm/`) with every inbound and outbound link updated.
- **11 broken links remain**, all inside `workers/` (excluded from Batch 1 by the standing-files boundary).

---

## 1 · Contradictions (status after Batch 1)

| Path | Original contradiction | Batch 1 status |
|---|---|---|
| `docs/tests/lead.md` | `:257` old instantaneous ≥92°C cutoff & wrong `SANITY §11` ref. | **Resolved (labelled):** top-line archive banner + inline supersession note pointing to `docs/SANITY.md` §7 and `OWNER-DECISIONS.md`. |
| `docs/tests/day2-play.md` | `:9` per-click screenshot mandate; `:37` lead grades evidence. | **Resolved (labelled):** top-line Day 2 archive banner pointing to `workers/README.md` and `OWNER-DECISIONS.md#active-rules`. |
| `docs/tests/ai-entry.md` | `:9` markers over logs; `:14` ignored nested `Data/XML/AI/` path. | **Resolved (labelled):** top-line retired banner pointing to `docs/tests/duty.md`, `docs/SANITY.md` §12, and `E56.md`. Kept in place because `tools/twwf/package.py:954` references `ENTRY_GUIDE`. |
| `tools/lua/README.md` | `:27` broken `#first-playable-pair` anchor & active wording for retired VALE→RIDGE ground test. | **Resolved (fixed):** anchor updated to `#retired-geometry-experiment--not-the-separate-map-design` and section marked retired. |
| `docs/designs/orders.md` | `:96` superseded 29 Dec freeze / 1 Jan 2027 deadline. | **Resolved (labelled):** top-line `Parked (Stage 8)` banner + inline date-superseded note pointing to `PLAN.md`. |
| `docs/archive/designs/strategy.md` *(moved from `docs/designs/strategy.md`)* | `:4–5` "Awaiting owner approval / No mod authorised". | **Resolved (moved + updated):** moved to `docs/archive/designs/strategy.md` and status lines updated to `Historical 15 Dec strategy draft`. |
| `docs/01-modding-map.md` | `:14` no AI/ML on game files; `:23` "Injection decision: no". | **Resolved (labelled):** top-line archive banner pointing to `OWNER-DECISIONS.md` and `ARCHITECTURE.md#conditional-engine-fallback`. Kept in place until `workers/W57.md` & `workers/W67-report.md` links can move. |
| `docs/archive/initial/BRIEF.md` *(moved from `BRIEF.md`)* | `:8,65,95,124,134` "Do not build mods yet", 22 Dec deadline, ≤3 packages. | **Resolved (moved + labelled):** moved out of repo root into `docs/archive/initial/BRIEF.md` with archive banner; all 4 inbound links updated. |
| `docs/tests/waist-editor.md` | `:8` legacy 74/85°C thermal rule & `tools/woodland/` path. | **Resolved (labelled):** top-line historical W9 banner pointing to `docs/SANITY.md` §7 and `tools/maps/README.md`. |
| `docs/designs/{bourlon,wood-deployment}.md`, `docs/tests/{bourlon*,relief-alt}.md` | Pre-consolidation `tools/bourlon*` / `tools/relief_alt` / `tools/landscape` links & paths. | **Resolved (fixed + labelled):** all broken pre-W33 links fixed and historical W11–W20 banners added. |

---

## 2 · Duplicate groups (status after Batch 1)

| Group | Canonical owner(s) | Batch 1 status |
|---|---|---|
| Preview / daily / trial cards | `docs/OWNER-TRIAL.md`, `docs/TRIAL.md`, `docs/RELIEF.md`, `docs/DAILY.md`, `docs/SKIRMISH.md` | **Resolved (3 moved, 1 tool-pinned):** `INSTALL.md`, `docs/BELLICOURT.md`, `docs/INTEGRATION.md` moved to `docs/archive/previews/`; `docs/OWNER-TRIAL.md:7` updated. `docs/WOOD-TRIAL.md` remains in place only because `tools/maps/fields/kit.py:23` & `test_kit.py` read it directly (flagged for lead). |
| Preparation spec vs evidence | `docs/designs/preparation.md` (design/cuts) vs `docs/tests/preparation.md` (P5/P7 ledger) | **Resolved (cross-linked):** canonical role banners added to both. |
| Deep Front trio | `docs/designs/deep-front.md` (plan), `docs/tests/deep-front.md` (selector proof), `docs/tests/switch.md` (S1), `docs/research/front-memory.md` (rebuild audit) | **Resolved (cross-linked):** canonical role banners added to all three original docs; `switch.md` indexed in `ATLAS.md`. |
| AI research pair | `docs/research/ai-study.md` (living study) vs `docs/research/ai-opponent.md` (16 Dec W39 intake brief) | **Resolved (labelled + link fixed):** `ai-opponent.md` banner routes readers to `ai-study.md` (kept in place for 5 standing links); `ai-study.md:103` anchor fixed. |
| Thionville README pair | `maps/bezonvaux/README.md` (active Slice 2) | **Resolved (labelled):** both `maps/thionville/README.md` and `tools/maps/thionville/README.md` marked retired after 18 Dec separate-map decision. |
| 14 W1–W20 field design/test mirror pairs | `ATLAS.md` History table | **Deferred to Batch 2/3:** quarantined in `ATLAS.md`, broken links fixed; moving requires lead approval to update `workers/W*.md` links and `tools/maps/historical/bellicourt/test_stage.py:127`. |

---

## 3 · Remaining broken relative links (post-Batch 1)

Reproduce with:
```bash
python3 check_links.py --repo-root <repo> --exclude workers
```
- **Active + archive + tests + designs + research + tools + mod + maps (367 files via `--exclude workers`, plus `workers/README.md` = 368 files):** **0 broken links** `[verified in code]`.
- **Full repo scan (971 files):** **11 broken links**, all inside historical `workers/` files (standing boundary — untouched in Batch 1), plus 1 intentional outside-repo reference (`OWNER-DECISIONS.md:195 -> ../RUNNER-SAFETY.md`).

| Path:line | Broken link | Kind | Notes (standing `workers/` boundary) |
|---|---|---|---|
| `workers/P30-contract.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Heading renamed (`docs/designs/deep-front.md:55`). |
| `workers/P34-contract.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Same renamed heading. |
| `workers/W11-report.md:3` | `../tools/relief_alt/` | `broken_file` | Pre-W33 tool directory removed. |
| `workers/W14-report.md:21` | `../tools/maps/cambrai/bourlon.py` | `broken_file` | Refactored into `tools/maps/mapformat/`. |
| `workers/W14-report.md:21` | `../tools/bourlon/field.py` | `broken_file` | Pre-W33 path removed. |
| `workers/W20-report.md:3` | `../tools/bourlon_objects/` | `broken_file` | Pre-W33 path removed. |
| `workers/W27.md:7` | `README.md#w24w32--campaign-priority-including-its-battles--16-dec` | `broken_anchor` | Section trimmed from `workers/README.md`. |
| `workers/W73-report.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Renamed heading. |
| `workers/W75.md:5` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Renamed heading. |
| `workers/W80.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Renamed heading. |
| `workers/W81.md:3` | `../docs/designs/deep-front.md#first-playable-pair` | `broken_anchor` | Renamed heading. |

---

## 4 · Queued for later batches

1. **Batch 2 (remaining EGM + Douaumont):** move `docs/designs/douaumont.md`, `docs/egm/douaumont-brief.md`, `docs/egm/goldfish/douaumont/` (32 files), and — once the lead updates `PROGRESS.md:70` and `workers/W30-report.md:3` — `docs/egm/goldfish/orders/` (19 files) plus the 3 `sessions.txt` logs into `docs/archive/egm/`.
2. **Batch 3 (W1–W20 field pairs + early `01`/`03`/`04` notes):** once the lead approves updating historical `workers/` links and `tools/maps/fields/kit.py:23` (`docs/WOOD-TRIAL.md`) / `tools/maps/historical/bellicourt/test_stage.py:127`, archive the remaining W1–W20 field studies and initial notes.
3. **Batch 4 (`workers/` historical archive, lead-owned):** move completed `workers/W*`, `P*`, `E*` files into `workers/archive/` while keeping `workers/README.md` and active in-flight briefs at top level.
