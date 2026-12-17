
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
