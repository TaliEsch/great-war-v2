
*2026-12-15T20:49:50.393Z openai/gpt-6.3-astra*

# D4 Champagne · Stage 9 · Style review

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 82–109 only  
**Verdict:** 3 Major, 4 Nit, no Blocker.

## Findings

### 1. Major — The map wrapper has an ambiguous referent

**Affected scope:** Line 91, step 4.

**Evidence:** The instruction names the phase function, `MapData` and `Send_AI_Function_Call`, then says “leave the original function in place” and “Save the function locally and wrap it”. The stock fixture distinguishes the phase callback from the dispatcher (`tools/lua/champagne.lua:111–122`).

**Style rationale:** Two functions are in scope. The argument triple identifies the dispatcher by implication, but the operator should not have to infer which function is being replaced. Name the wrapper target explicitly at the assignment instruction.

### 2. Major — Re-entry has two apparently different dispositions

**Affected scope:** Line 94, step 7.

**Evidence:** “No change on […] re-entry” precedes “Reject unexpected nested dispatch during the change rather than permit leakage.”

**Style rationale:** The first instruction suggests unchanged delegation; the second suggests rejection. The distinction between ordinary re-entry and nested dispatch while the action fields are temporarily modified is not explicit. An operator could reasonably apply either instruction to the same callback. State the distinguishing condition and the required disposition for each case.

### 3. Major — The offline acceptance claim exceeds the stated verification boundary

**Affected scope:** Line 99, “Offline, no game.”

**Editorial action:** `CALIBRATE`

**Evidence:** “Assert all earlier entries and baseline cases still work.” The existing checker verifies registration, text references, paths and selected field attributes (`tools/lua/check.py:13–39`). The baseline explicitly distinguishes fixture execution from actual HUD visibility, VM imports and in-game confirmation (`docs/tests/lead.md:5,22,26`). The real-game gate remains blocked before the menu (`docs/tests/lead.md:48–50`).

**Style rationale:** “Still work” conflates passing offline regression checks with functioning in the game. Limit the offline assertion to the properties and replay cases actually exercised. Reserve an operational claim about earlier entries for the appropriate runtime evidence.

### 4. Nit — The proposed description blurs scheduling and visible arrival

**Affected scope:** Line 90, step 3.

**Editorial action:** `CALIBRATE`

**Evidence:** The proposed description says a fresh French response “can come earlier […] later”. The baseline establishes timer selection and requests to a fake creation API, not successful arrival (`docs/tests/lead.md:35–39,43`). Line 101 itself distinguishes scheduling, delayed requests and successful fake creation.

**Style rationale:** “Come” naturally reads as a visible arrival. The direction of the verified change concerns the scheduled delay; the comparison baseline is also implicit. Keep the description’s claim at that level unless runtime observation supports the stronger reading. The separate warning that a response is not guaranteed is justified.

### 5. Nit — The statistical acceptance threshold depends on an implicit ordering

**Affected scope:** Lines 101 and 103, offline verification.

**Evidence:** Line 103 gives “−4/−4/+4 respectively” without naming the three playable types in that sentence. Line 101 establishes one ordering, whereas the current fixture iterates harassment first (`tools/lua/champagne.lua:136`).

**Style rationale:** The expected association can be reconstructed, but an operator translating the prose into assertions could instead follow fixture order. Associate each expected shift directly with its input type or group.

### 6. Nit — The decision screen introduces its observation prerequisite before the access gate

**Affected scope:** Lines 105–107.

**Editorial action:** `RELOCATE`

**Evidence:** Line 105 requires a private observation of legal options and displayed costs. Line 107 subsequently states that access is blocked and that an unreachable phase-three opportunity leaves the decision unverified. The latest baseline records no game observations (`docs/tests/lead.md:50`).

**Style rationale:** The availability of the observation determines whether the operator can perform the decision comparison. Put that dependency at the point where the comparison begins, distinguishing use of an existing observation from collection during an authorised short run. Keep the full isolation instructions at the runtime gate; they need not be repeated.

### 7. Nit — Missing antecedent for “progress”

**Affected scope:** Line 95, step 8.

**Evidence:** The step requires modifying `PROGRESS.md` and ends with “never edit progress.” The immediately preceding instruction concerns private profiles. The project brief requires progress-document updates while protecting game saves and profiles (`BRIEF.md:85–87,103–105`).

**Style rationale:** The intended distinction is inferable, but the same word denotes two different records within one step. Qualify the final prohibition as referring to saved game or profile progress.

## Overall assessment

The plan is direct and largely free of promotional language, subjective judgments and filler. Its main editorial weakness is compression: several instructions leave the operator to reconstruct a referent, condition or comparison from surrounding sentences.

The repeated distinction between script evidence and game evidence is warranted where it changes an acceptance decision. The isolation, blocked-access and rollback instructions likewise serve concrete operator decisions. No separate removal of those safeguards is recommended.
