
*2026-12-15T22:10:05.624Z openai/gpt-6.3-astra*

# Implementation Readiness Review — Douaumont F1a

**Mode:** REVIEW  
**Scope:** `docs/designs/douaumont.md`, lines 90–123 inclusive  
**Standard:** Implementation Readiness Standard  
**Verdict:** **Not ready — two Major findings and one Nit.**

The frozen geometry is sufficiently specified to derive the intended disposition independently. The remaining gaps concern the reproducibility of the reported measurements and the handling of invalid or incomplete studies, not the choice of geometry itself.

## Findings

### IR-01 — Major — The reported minimum and row schema are not uniquely defined

**Affected scope:** Lines 96, 106–110, 114–116.

**Evidence:** Lines 106–110 specify geometric clearances, eastern placement constraints, orientation requirements and a distance contrast. Line 116 requires distances, named clearances and “their minimum,” but does not enumerate the quantities included in that minimum. The four claim-to-square clearances have explicit names; the other scalar measurements do not. The return structure of `measure()` is also unspecified.

This distinction affects the frozen results. For `(radius=1800, half=400)`:

- The F-to-fort clearance is `hypot(3040,520)−1800`, approximately **1,284.15**.
- The centre-distance contrast is `4840−hypot(3440,920)`, approximately **1,279.10**.

**Inference:** One implementer could report the former as the minimum physical clearance, while another could report the latter as the minimum signed constraint margin. Both could satisfy the stated positivity checks and produce identical dispositions but different evidence. Deterministic repetition within one implementation would not expose that disagreement.

**Guidance:** Specify the exact `measure()` return structure and JSON row fields. Enumerate the minimum’s operands explicitly, including whether eastern margins and contrast participate and whether orientation is a predicate or numerical margin. Define the axis-specific boundary field names and their aggregation into `bounds`. Add a fixture for the `(1800,400)` row that distinguishes the intended interpretation.

### IR-02 — Major — The invalid disposition lacks a complete execution and evidence contract

**Affected scope:** Lines 96–98, 114–121.

**Evidence:** The command accepts no arguments, while line 118 assigns exit 2 to command input errors. Line 116 requires a single JSON object containing input centres, raster coordinates and rows. Line 98 requires complete nine-row evidence. Line 118 additionally assigns `invalid` to failed program checks and explicitly prohibits a geometric conclusion following test failure.

The plan does not specify:

- Whether unexpected command arguments are rejected and how that rejection is represented.
- Which checks establish that a result contains the complete, unique, correctly ordered nine-row matrix before classification.
- What JSON is emitted when invalid inputs prevent raster conversion or row construction.
- Whether the measurement command is skipped after a failed unit-test run, and what evidence replaces the mandatory nine-row record in that case.

**Inference:** An implementation could classify an incomplete matrix containing only successful rows as `candidate`, or treat an absent nominal row as a geometric rejection. Another operator could attempt to satisfy the evidence requirement by recording results from a program whose verification failed. None is an acceptable substitute for an invalid study.

**Guidance:** Define a fail-closed execution sequence:

1. Check all three proposed new paths before creating any of them; stop for integration on collision.
2. Require successful unit tests before executing the study.
3. Validate the frozen inputs and exact nine-case matrix, including one nominal row, before applying geometric dispositions.
4. Specify the invalid-output schema, diagnostic destination and exit status separately from the complete-result schema.
5. Define the failure evidence and ledger policy when no trustworthy nine-row result exists. Require the failed stage and reason, mark subsequent stages unattempted, and prohibit a geometric recommendation.

Add negative fixtures for missing, duplicate and unexpected cases, absent nominal input, malformed command invocation and invalid frozen inputs. Keep ordinary geometric failures distinct from program failures.

### IR-03 — Nit — Timing evidence lacks a measurement boundary

**Affected scope:** Lines 97–98, 114.

**Evidence:** The plan requires elapsed seconds in the evidence note and excludes timing from deterministic command output. It does not specify what interval to measure. The baseline distinguishes several legitimate conventions: `docs/tests/editor.md:32,42` separates queue and lock waits from execution and identifies interpreter-inclusive timings; `docs/tests/simulator.md:26` distinguishes computation from wall time.

**Inference:** Operators could record queue-inclusive duration, unit-test time, calculation-only time or combined execution time under the same label.

**Guidance:** Require separate elapsed wall-clock seconds for the test and measurement payloads, excluding queue admission and including interpreter startup. Record the Python version, invocation and process exit status alongside each duration. No additional output file is necessary.

## Independent geometry check

The following is arithmetic derived from the specified inputs, not an executed study or measured engine evidence.

The centre spacing is 8,400. The nominal claim gap is 4,000. R is 4,840 units from the fort; F is approximately 3,560.90 units away. The intended contrast is positive.

The limiting physical interaction is F against the fort. Its calculated clearances are:

| Radius | Half 400 | Half 800 | Half 1,200 |
|---:|---:|---:|---:|
| 1,800 | 1,284.15 | 842.73 | 440 |
| 2,200 | 884.15 | 442.73 | 40 |
| 2,600 | 484.15 | 42.73 | −360 |

Values displayed here are rounded only for review. The implementation must use unrounded comparisons.

All other specified geometric constraints remain positive throughout the frozen matrix. The nominal case fits. Exactly one non-nominal case, `(2600,1200)`, fails with `F_fort`.

**Expected disposition: `sensitive`, exit 3**, conditional on successful program verification and a complete matrix. The appropriate next request is measurement of the unknown bounds in a separately approved disposable editor study, not construction of a full map.

## Readiness assessment

- **File boundary:** Satisfactory. Lines 96–98 identify three additions and two ledger updates, with a restricted commit and rollback boundary.
- **Prerequisites:** Satisfactory for F1a. The standard-library-only study needs neither private game material nor editor access. The project queue procedure is documented in the supplied baseline.
- **Measurement provenance:** Satisfactory. The W3 frame is explicitly an authoring convention rather than a surveyed transform (`docs/designs/quentin-field.md:15`). The 2,200 reference is a stock tracking distance rather than a demonstrated capture boundary (`docs/tests/fort-feasibility.md:15`). The sample spacing is comparative evidence, not a minimum (`docs/tests/fort-feasibility.md:30`). The historical source does not establish a metres conversion (`docs/research/forts.md:25,36`).
- **Geometric rejection logic:** Satisfactory for complete valid inputs. The nearest-square formula, strict inequalities, alternative-site treatment and ordered dispositions are sufficient to derive one result.
- **Verification and abort paths:** Require IR-01 and IR-02 before implementation. The unit-test coverage is otherwise appropriately broad for a paper feasibility screen.

No editor recipe, runtime configuration, simulator integration, historical terrain construction or gameplay validation should be added to resolve these findings. Those would exceed the stated F1a boundary.

## Recommendation

Resolve IR-01 and IR-02 before handing the study to an implementer. The geometry need not change. The plan should make independently implemented evidence comparable and ensure that incomplete or unverified execution can never produce a positive geometric recommendation.
