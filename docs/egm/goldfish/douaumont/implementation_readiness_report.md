## implementation_readiness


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

## codebase_details


*2026-12-15T22:10:19.147Z openai/gpt-6.3-astra*

# Codebase Details Review — Douaumont F1a

**Mode:** REVIEW  
**Target:** `docs/designs/douaumont.md:90–123`  
**Standard:** Implementation Readiness Standard  
**Disposition:** Revision required — no contradiction with the supplied implementation baseline, but the proposed implementation contract is not yet decision-free.

## Findings

### 🟡 Major — The measurement result and JSON schema are underspecified

**Affected scope:** `docs/designs/douaumont.md:96,106–110,114–116` — proposed `maps/douaumont/fit.py` and `maps/douaumont/test_fit.py`.

The plan specifies the arguments to `measure()` but not its return type or exact structure. The command output identifies several required fields but leaves the representation of centres, raster coordinates, distances, clearances, minimum and failure labels open.

There is also a numerically observable ambiguity about which quantities participate in the minimum. Lines 106–110 introduce signed clearances, eastward constraints, orientation and a positive distance contrast. Line 116 requests “named clearances, their minimum” without defining the membership of that collection.

For example, at radius 1,800 and half-side 400:

- F-to-fort clearance is approximately 1,284.15.
- R-minus-F fort-distance contrast is approximately 1,279.10.

Including the contrast in the minimum therefore changes the reported result, even though the disposition remains unchanged.

**Evidence:** The existing interchange contracts distinguish these matters explicitly. `docs/designs/map-analysis.md:24–44` specifies field names, types, units and status semantics; `docs/tests/simulator.md:20–22` identifies exact projection keys and validation rules. Neither defines a reusable sketch-fit result.

**Required resolution:** Specify the exact `measure()` return contract, JSON field names and nesting, numeric representation, minimum membership, and mapping from individual failed predicates to reason labels. Include one complete example row. State whether the per-axis bounds are reported as eight nearest-edge margins or as separately named directional edges.

### 🟡 Major — Invalid-input handling has incompatible or missing execution contracts

**Affected scope:** `docs/designs/douaumont.md:96–98,114–118`.

The plan requires a six-argument Python function, a no-argument command, `ValueError` for malformed inputs, tests for missing values, a single JSON object and an `invalid` disposition with exit 2 for command input errors.

These requirements do not define the following cases:

- Whether missing arguments to `measure()` must produce `ValueError`, or whether this refers only to incomplete point pairs. Python normally raises `TypeError` for omitted required arguments before the function body runs.
- Which point containers are accepted and what happens to integer values outside the representable range of the floating-point distance calculations.
- Whether unexpected command-line arguments produce JSON or ordinary usage diagnostics.
- What fields an `invalid` JSON result contains when valid centres or nine measurable rows do not exist.
- Whether failed program checks are evaluated inside the command or only by the separately invoked test suite.

The last distinction matters because a standalone invocation cannot know that a previous, separate test process failed unless some additional mechanism is specified. No such mechanism is presently proposed.

**Evidence:** `docs/tests/paired-objectives.md:17`, `docs/tests/simulator.md:20` and `docs/designs/map-analysis.md:24` distinguish command usage errors from domain errors and meaningful nonzero analytical outcomes. The proposed program need not adopt their exit codes, but it needs equally explicit boundaries.

**Required resolution:** Define separate contracts for API validation, command usage errors, internal invariant failures and external test failures. Specify the invalid-output schema, stdout/stderr handling, accepted numeric domain and whether the evidence note and ledger updates proceed following each category of failure. No new persistent state is necessary if test failure is explicitly an external workflow veto.

### 🟡 Major — The write allowlist and ledger ownership need explicit execution boundaries

**Affected scope:** `docs/designs/douaumont.md:94–98`.

The three new paths are individually marked `Create`. The other two paths are named collectively as “Update the existing `PLAN.md` and `PROGRESS.md`,” rather than individually classified as `Modify`. The intended five-path boundary is understandable, but does not literally satisfy the requested per-file operation classification.

There is a related ownership issue if this plan is handed to a worker. The project brief requires non-overlapping worker ownership, while the lead coordinates integration and maintains progress.

**Evidence:** `BRIEF.md:77–80,103–105,121–133`. The two ledgers themselves are outside the permitted review baseline; their current contents, existence and concurrent ownership cannot be independently certified here.

**Required resolution:** Mark both ledger paths individually as `Modify`, identify whether the lead executes the complete five-file change or performs the ledger updates during integration, and put the proposed-path collision check before all writes. Preserve unrelated ledger entries during both integration and rollback.

The absence of the three proposed files is not a finding.

### Nit — Freeze the expected nine-row disposition as an independent regression oracle

**Affected scope:** `docs/designs/douaumont.md:104,114–121`.

The plan requires nominal-value tests and a fixture in which only a non-nominal row fails. The actual frozen geometry already supplies that fixture. The plan does not explicitly require the production grid itself to reproduce that result.

**Independent arithmetic from the target formulas:** The only failing combination is radius 2,600 and half-side 1,200. At F, the displacement from the fort is `(3440,920)`. The nearest square point is therefore 2,240 units away at that half-side, giving a clearance of −360. At radius 2,200 with that same half-side, the clearance is still positive at 40.

The frozen command should consequently produce eight fitting rows, one failing row with exactly `["F_fort"]`, disposition `sensitive`, and exit 3.

**Required resolution:** Make those values an explicit end-to-end regression expectation, including row order and the distinction between an expected analytical exit 3 and an execution failure. This would catch accidental changes to the constants or aggregation logic even if the separate synthetic disposition fixtures continued to succeed.

## Verified correspondence with the baseline

### Coordinate frame and extents

**Target:** `docs/designs/douaumont.md:102–108`.

The proposed coordinate convention agrees with `tools/tools/maps/quentin/field.py:10–24` and `docs/designs/quentin-field.md:15`.

- Raster dimensions: 683 × 838.
- Centre indices: `(341,419)`.
- Step: 40 local units.
- Positive X east and positive Y north.
- Village raster location: `(257,356)`.
- Fort raster location: `(425,482)`.
- R raster location: `(425,361)`.
- F raster location: `(511,459)`.

The existing W3 `pixel()` function rounds coordinates. The proposed prohibition on rounding is compatible with the exact-grid validation in F1a. Reusing the entire W3 module would unnecessarily introduce NumPy and Pillow dependencies (`tools/tools/maps/quentin/field.py:5–6`); the standard-library implementation is justified.

`docs/tests/editor.md:34` records measured playable limits of ±12,440 and ±15,540. Subtracting the proposed extra 1,080 gives the stated 11,360 and 14,460. The additional margin is a design choice, correctly distinguished from the approximate W3 reserve.

One testing detail: 14,460 is not divisible by 40. With the required grid-aligned coordinates and extents, exact contact with a horizontal inner boundary is impossible. The inner-edge touching fixture can use the X boundary, which is grid-aligned. This is not an error in the geometry.

### Historical placement and marker evidence

**Target:** `docs/designs/douaumont.md:92,102–104`.

`docs/research/forts.md:13,25–27,36` supports the selected dates, divided possession, northwest village placement and rough 500 m historical separation. It does not establish a game-unit conversion. The target correctly treats the projected separation as a design liberty.

`docs/tests/fort-feasibility.md:15–16,28–30` supports:

- The ordinary marker's documented 2,200 tracking distance.
- The distinction between tracking distance, actual interaction area and no-build hexes.
- The sample's closest same-side separation of 8,209.65.
- The separate closest opposing separation of 10,216.67.

The target correctly identifies its comparator as same-side and does not turn that sample into a mandatory minimum. Neither the other radii nor the proposed square sizes are verified engine dimensions.

### Geometry and expected values

**Target:** `docs/designs/douaumont.md:102–114`.

The proposed centre distance, nominal claim gap and nominal F-to-fort clearance are arithmetically consistent:

- Claim separation: `hypot(6720,5040) = 8400`.
- Nominal gap: `8400 − 2 × 2200 = 4000`.
- R-to-fort centre distance: `4840`.
- F-to-fort centre distance: `hypot(3440,920) ≈ 3560.90`.
- Contrast: approximately `1279.10`.
- Nominal F-to-fort clearance: `hypot(2640,120) − 2200 ≈ 442.73`.

The square-to-disc expression correctly measures the nearest point of an axis-aligned square, including containment. Increasing either extent cannot improve any of the applicable geometric clearance predicates. The monotonicity requirement is therefore consistent with the proposed algorithm.

These are mathematical deductions from the specified inputs, not observations from an editor or an executed implementation.

### Identifier and integration boundaries

**Target:** `docs/designs/douaumont.md:92,96–98,104,116`.

`R`, `F` and the proposed rejection labels are local analytical identifiers. They should not be mistaken for existing engine object names, faction assignments or registered objectives.

The local `version:1`, `units:"sketch"` document is not a W2 graph or W1 projection. `docs/designs/map-analysis.md:26–40` and `docs/tests/simulator.md:22` establish different interchange requirements. The target makes no incompatible integration claim and appropriately excludes simulator changes.

`mod/TheGreatWar_Mod.xml:4–9` describes the private skirmish mod and advertises Belleau Wood and Cambrai, not Douaumont. No descriptor or registration change is warranted for this phase.

## Unproven dependencies and proof limits

**Target:** `docs/designs/douaumont.md:92,102–104,120–121`.

The following remain unresolved dependencies for any subsequent phase, not defects requiring additional F1a implementation:

1. **Editor automation is field-specific.** `tools/editor/isolate.py:55–85` restricts recipes and checks `V2_QC_PORTAL` outputs. `tools/editor/create.steps:44,53,56,70–73` hardcodes the Quentin input and save stems. The existing workflow is evidence that isolated authoring is possible, not an existing reusable Douaumont recipe. A later study requires separately approved identifiers, output protection and automation changes.

2. **Raster correspondence is not object registration.** `docs/tests/editor.md:34–38` establishes a W3 authoring round trip, not exact marker placement, a validated triangle-grid transform or native collision geometry.

3. **Independent ownership cannot be demonstrated by paper geometry.** `docs/tests/fort-feasibility.md:14–16,37–40,52–56` distinguishes attachment, occupancy, ownership, marker identity, template dispatch and settlement grants. An editor-only comparison can investigate placement and some static constraints; it cannot establish live ownership transitions or independently functioning claims.

4. **Distinct approaches require separate access evidence.** `docs/designs/map-analysis.md:48–69,75–80` requires identified legal exits, interaction points, verified movement and corridor continuity. Positive geometric clearance neither establishes those properties nor proves independent approaches.

5. **No runtime or balance evidence is supplied by the existing harnesses.** `docs/tests/paired-objectives.md:3,17,71–78` and `docs/tests/simulator.md:3,59–76` describe synthetic or uncalibrated evidence. `docs/tests/lead.md:113–119` records the superseding live-client restriction and absence of confirmed gameplay observations. A future editor request does not lift that restriction.

The target's refusal to promote a paper fit to playable status is consistent with these limits. Its later gate should continue to distinguish static editor measurements from separately authorised runtime observations.

## Conclusion

The historical premise, drafting frame, extents, central tracking-distance reference and geometric calculations match the permitted evidence. The frozen proposal predicts **`sensitive`**, not `candidate`.

Resolve the measurement schema, invalid-execution contract and file-operation ownership before implementation. No expansion into editor authoring, proprietary inputs, simulation or mod registration is necessary to resolve these findings.

## style


*2026-12-15T22:09:59.494Z openai/gpt-6.3-astra*

# Style Goldfish — Stage 9 review

**Target:** `docs/designs/douaumont.md`, lines 90–123 inclusive  
**Mode:** REVIEW  
**Scope:** Detailed Implementation Plan only

## Findings

### 1. Major — The overwrite guard comes after the instructions it governs

**Affected scope:** Lines 96–98, Target files and order.  
**Editorial action:** `RELOCATE`

**Evidence:** Steps 1 and 2 instruct the operator to create files and run commands. The instruction to stop if any proposed new path already exists appears at the end of step 3, after the instruction to commit.

**Style rationale:** An operator following the numbered sequence could modify an existing file before encountering the prohibition. This is a prerequisite for the entire sequence, not a qualification of the documentation step. Place the existence check before the first creation instruction and identify the three new paths as its subjects.

### 2. Major — The reported minimum has no unambiguous set of operands

**Affected scope:** Lines 106–110, 116, Frozen geometry and Verification and disposition.

**Evidence:** Line 106 introduces signed clearances collectively. Lines 108–110 specify edge margins, east-of-axis margins, claim separation, four claim-to-square clearances, orientation and distance contrast. Line 116 requires “named clearances, their minimum” without specifying which quantities participate.

**Style rationale:** The distinction changes the recorded result even for the frozen inputs. At radius 1,800 and half-side 400, the F-to-fort clearance is approximately 1,284.15, while the R-minus-F distance contrast is approximately 1,279.10. Including or excluding contrast therefore changes the minimum.

Define the set over which the minimum is taken and distinguish clearance measurements from independent eligibility checks. This is necessary for two implementations to produce comparable evidence.

### 3. Major — Input errors, test failures and command dispositions are conflated

**Affected scope:** Lines 96–97, 114, 116–118.

**Evidence:** Line 96 defines a six-argument function and a no-argument command. Line 114 requires malformed inputs to raise `ValueError` and lists missing input values among the tests. Line 116 requires a single JSON object on stdout. Line 118 combines invalid inputs and failed program checks under `invalid`, but specifies exit 2 only for command input errors.

**Style rationale:** The operator cannot determine which interface owns each failure. In particular, the text does not establish whether missing values mean an incomplete point or omitted function arguments, whether an invalid command emits the normal JSON structure, or whether a failed test produces a command disposition at all.

Separate the function exception contract, command error contract and test-run stop condition. State which outputs are expected in each case. The existing distinction between program failure and geometric rejection is important and should remain.

### 4. Nit — “Position” alternates between an object and its location

**Affected scope:** Lines 92, 104, 109.

**Evidence:** The plan describes “the same separate position,” gives it two different centres, then calls the alternatives “site guides.” The baseline distinguishes an existing legal garrison position from its relocation (`docs/tests/fort-feasibility.md:46,53`).

**Style rationale:** In a geometry specification, “same position” ordinarily suggests identical coordinates. Here the invariant is the represented object and its assumed dimensions; the location changes. Name the represented object consistently and reserve *site* or *centre* for its location. This would also reduce the need to reiterate that the alternatives never coexist.

### 5. Nit — The historical spacing comparison implies a scale that has not been established

**Affected scope:** Line 102, Frozen geometry.  
**Editorial action:** `CALIBRATE`

**Evidence:** The plan calls 8,400 local units “a deliberate stretch relative to the museum's rough 500 m” and subsequently states that there is no general metres conversion. `docs/research/forts.md:25,36` supports the approximate historical separation but not a scale transfer. `docs/tests/fort-feasibility.md:30` establishes the sample's 8,209.65-unit spacing and explicitly leaves conversion unresolved.

**Style rationale:** A deliberate departure from literal geographic scale is a design decision. A quantified enlargement relative to historical distance would require a common scale. Distinguish those propositions and identify the sample by name or reference at the comparison itself. The sample measurement is a useful precedent, not evidence of the amount of geographic enlargement.

### 6. Nit — The dependency disclaimer repeats the phase boundary

**Affected scope:** Lines 92, 96–97.  
**Editorial action:** `DROP`

**Evidence:** Line 92 excludes editor authoring, game runs, configuration, simulator changes and mod files. Line 96 specifies standard-library Python with no game inputs. Line 97 adds “No editor, Steam, host sensors, profile, private copy or worker outputs required.”

**Style rationale:** The final exclusion list introduces no additional operator decision for the two specified Python commands. In particular, mentioning host sensors and profiles imports concerns from runtime procedures that are not invoked here. Retain the positive dependency declaration, the phase boundary and the heavy-wrapper requirement; remove the redundant inventory of unrelated prerequisites.

### 7. Nit — A condition shared by two outcomes is nested under only one

**Affected scope:** Lines 120–121, Verification and disposition.  
**Editorial action:** `RELOCATE`

**Evidence:** The `sensitive` outcome permits only a request to measure unknown bounds. The `candidate` outcome permits a request for a blank editor comparison. The subsequent sentence beginning “For either follow-up” is contained within the numbered `candidate` item.

**Style rationale:** Its wording applies to both branches, but its placement visually associates it with only one. An operator stopping at the first applicable disposition could miss the shared restriction. Place the common commissioning conditions outside the numbered outcomes and preserve the distinction between what each outcome permits immediately and what must be demonstrated later.

## Assessment

**No blockers. Three major findings and four nits.**

The plan is generally direct and restrained. Its principal editorial weaknesses concern the order of a mandatory precondition and the precision of the measurement and error contracts. The distinctions between sketch geometry, actual placement, reachable approaches and playable balance are supported by the supplied evidence and should remain.

