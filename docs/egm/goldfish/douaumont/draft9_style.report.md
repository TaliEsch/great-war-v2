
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
