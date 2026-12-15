# Goldfish Annotated Review Report

**Target:** [Douaumont](../../../designs/douaumont.md) · full file, reviewed version `341a044` lines 1–123. Status: resolved. Ten final reports, no missing reviewers. [Inventive catalyst](draft5_inventive_catalyst.report.md) returned “No false compromise detected”. Failed first attempts are not reviews. The [two comprehension summaries](draft6_comprehension.report.md) stand unchanged. 0 Blocker, 28 Major and 16 Nit. Standing instruction DOUAUMONT REVIEWS DONE: auto-accept all proposed repairs. 44 accepted in 26 changes; none contested, escalated, declined or left open. Approval covers F1a, not map production or unsafe testing.

## Prioritized Findings & AI Suggestions

Original scope and discrepancy headings below. Linked raw findings contain the reviewers’ full reasoning. Edit links point to the applied replacements in the resolved version.

### [Issue 1] [draft5_zoom_out 1] — Severity: Major

* **Affected Scope:** Lines 22, 48–50, 92–121, particularly 96–98 and 114–121.
* **Discrepancy Description:** The proposed geometry program has an answer already
* **Rationale:** [Reviewer evidence and reasoning](draft5_zoom_out.report.md#L16).
* **AI Suggestion:** PROPOSE FIX · accepted (A).
* **Justification:** All inputs are fixed; an extensible interface adds error handling without changing the decision.
* **Proposed Edit:** [Applied, lines 109–115](../../../designs/douaumont.md#L109-L115). Use the evidence note, not a fit library.

### [Issue 2] [draft5_zoom_out 2] — Severity: Major

* **Affected Scope:** Lines 8, 20–22, 36–38, 57–59, 64–67, 73 and 88.
* **Discrepancy Description:** The comparison needs a cheaper test of whether relocation adds a decision, not merely changes an answer
* **Rationale:** [Reviewer evidence and reasoning](draft5_zoom_out.report.md#L62).
* **AI Suggestion:** PROPOSE FIX · accepted (C).
* **Justification:** A preference change can reflect travel alone or artificially limited supply. Do not remove affordable alternatives.
* **Proposed Edit:** [Applied, lines 71–81](../../../designs/douaumont.md#L71-L81). Require a natural window, conflicting uses and an improved repeat decision in each seat.

### [Issue 3] [draft5_zoom_out 3] — Severity: Major

* **Affected Scope:** Lines 16, 30–32, 45–57, 63–66 and 69–76.
* **Discrepancy Description:** The alternatives omit a smaller controlled treatment on an existing field
* **Rationale:** [Reviewer evidence and reasoning](draft5_zoom_out.report.md#L104).
* **AI Suggestion:** PROPOSE FIX · accepted (B).
* **Justification:** An existing-field relocation would isolate the same question more cheaply; switching versions changes other variables.
* **Proposed Edit:** [Applied, lines 65–67](../../../designs/douaumont.md#L65-L67). Assess a single SM09 package before requesting new terrain.

### [Issue 4] [draft6_comprehension 1] — Severity: Major

* **Affected Scope:** Critical User Journeys, lines 36–38; Technical Plan → What would justify keeping it?, line 66.
* **Discrepancy Description:** The proposed comparison does not distinguish waiting from abstaining
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L14).
* **AI Suggestion:** PROPOSE FIX · accepted (D).
* **Justification:** A player retaining an option is not the analyst declining to rank it.
* **Proposed Edit:** [Applied, lines 77–77](../../../designs/douaumont.md#L77-L77). Separate ground, occupation, delayed choice, and holding for the window.

### [Issue 5] [draft6_comprehension 2] — Severity: Major

* **Affected Scope:** Open Questions, lines 31–32; Technical Plan → What would justify keeping it?, lines 64–65.
* **Discrepancy Description:** The relationship between seats, roles, templates and starting works is unclear
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L22).
* **AI Suggestion:** PROPOSE FIX · accepted (E).
* **Justification:** A template is an initial package, not a human side. Both roles must load correctly.
* **Proposed Edit:** [Applied, lines 58–60](../../../designs/douaumont.md#L58-L60). Define seats and all four roles; repeat both assignments in both arrangements.

### [Issue 6] [draft6_comprehension 3] — Severity: Major

* **Affected Scope:** Non-Functional Requirements, line 80; Detailed Implementation Plan → Target files and order, lines 96–97.
* **Discrepancy Description:** The required execution wrapper is an unstated prerequisite for the current phase
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L30).
* **AI Suggestion:** PROPOSE FIX · accepted (F).
* **Justification:** Protect existing paths and ledgers; distinguish tracked additions, edits and disposable evidence.
* **Proposed Edit:** [Applied, lines 113–115](../../../designs/douaumont.md#L113-L115). Require the lead preflight and project admission commands before execution.

### [Issue 7] [draft6_comprehension 4] — Severity: Major

* **Affected Scope:** Detailed Implementation Plan → Frozen geometry, lines 106–110; Verification and disposition, lines 114–116.
* **Discrepancy Description:** The minimum clearance has no unambiguous set of inputs
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L38).
* **AI Suggestion:** PROPOSE FIX · accepted (G).
* **Justification:** Orientation and contrast are separate constraints. Including the distance contrast changes the first minimum.
* **Proposed Edit:** [Applied, lines 123–131](../../../designs/douaumont.md#L123-L131). Use just eight edge margins, one separation and four disc-to-square margins.

### [Issue 8] [draft7_design_critic 1] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:8, 21, 57–59, 65–67, 88`
* **Discrepancy Description:** The comparison can reward removing a useful shoulder position rather than creating a useful fort position
* **Rationale:** [Reviewer evidence and reasoning](draft7_design_critic.report.md#L14).
* **AI Suggestion:** PROPOSE FIX · accepted (K).
* **Justification:** Removal of a useful shoulder alone could change the answer.
* **Proposed Edit:** [Applied, lines 79–81](../../../designs/douaumont.md#L79-L81). Require a contribution from use of the new site with an occupancy-off diagnostic.

### [Issue 9] [draft7_design_critic 2] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:8, 22, 36–38, 57, 66–67`
* **Discrepancy Description:** The model risks manufacturing the scarcity that is supposed to emerge from ordinary play
* **Rationale:** [Reviewer evidence and reasoning](draft7_design_critic.report.md#L25).
* **AI Suggestion:** PROPOSE FIX · accepted (C).
* **Justification:** A preference change can reflect travel alone or artificially limited supply. Do not remove affordable alternatives.
* **Proposed Edit:** [Applied, lines 71–81](../../../designs/douaumont.md#L71-L81). Require a natural window, conflicting uses and an improved repeat decision in each seat.

### [Issue 10] [draft7_design_critic 3] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:21–22, 54, 64, 66–67, 73, 88`
* **Discrepancy Description:** A difference between R and F is not yet a reason to retain either over stock
* **Rationale:** [Reviewer evidence and reasoning](draft7_design_critic.report.md#L36).
* **AI Suggestion:** PROPOSE FIX · accepted (L).
* **Justification:** Neither an easier outcome nor distinct answers prove value over stock.
* **Proposed Edit:** [Applied, lines 81–83](../../../designs/douaumont.md#L81-L83). Require a repeated reason to prefer the retained layout to ordinary French Forts.

### [Issue 11] [draft7_design_critic 4] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:47–54, 63–67, 80`
* **Discrepancy Description:** The later evidence sequence understates its dependence on actual game observations
* **Rationale:** [Reviewer evidence and reasoning](draft7_design_critic.report.md#L47).
* **AI Suggestion:** PROPOSE FIX · accepted (M).
* **Justification:** The editor cannot show actual entry, legal responses or calibration error.
* **Proposed Edit:** [Applied, lines 47–75](../../../designs/douaumont.md#L47-L75). Move minimum live measurements before the complete survey and model.

### [Issue 12] [draft7_structural 1] — Severity: Major

* **Affected Scope:** Goals, line 21; What would justify keeping it?, lines 66–67; Future Improvements, line 88.
* **Discrepancy Description:** The pressure-response requirement does not explicitly apply to the treatment being retained
* **Rationale:** [Reviewer evidence and reasoning](draft7_structural.report.md#L39).
* **AI Suggestion:** PROPOSE FIX · accepted (O).
* **Justification:** A responsive reference cannot validate a fixed answer in its alternative.
* **Proposed Edit:** [Applied, lines 79–79](../../../designs/douaumont.md#L79-L79). Require the pressure switch in the layout being retained, on both seats.

### [Issue 13] [draft7_structural 2] — Severity: Major

* **Affected Scope:** Goals, line 22; What would justify keeping it?, lines 65–67; Future Improvements, line 88.
* **Discrepancy Description:** Balance measurements lack an explicit rejection rule
* **Rationale:** [Reviewer evidence and reasoning](draft7_structural.report.md#L49).
* **AI Suggestion:** PROPOSE FIX · accepted (P).
* **Justification:** An unchanged price is not unchanged balance, and a missing observation is not a negative one.
* **Proposed Edit:** [Applied, lines 81–83](../../../designs/douaumont.md#L81-L83). Reject repeatable drift or loss of choice. Withhold judgement on insufficient evidence.

### [Issue 14] [draft7_style 1] — Severity: Major

* **Affected Scope:** Line 66, *Decision comparison*.
* **Discrepancy Description:** The decision alternatives are not mutually intelligible
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L14).
* **AI Suggestion:** PROPOSE FIX · accepted (D).
* **Justification:** A player retaining an option is not the analyst declining to rank it.
* **Proposed Edit:** [Applied, lines 77–77](../../../designs/douaumont.md#L77-L77). Separate ground, occupation, delayed choice, and holding for the window.

### [Issue 15] [draft7_style 2] — Severity: Major

* **Affected Scope:** Lines 66, 73 and 88, *Decision comparison*, *Alternatives Considered* and *Future Improvements*.
* **Discrepancy Description:** Negative evidence and insufficient evidence receive overlapping dispositions
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L22).
* **AI Suggestion:** PROPOSE FIX · accepted (P).
* **Justification:** An unchanged price is not unchanged balance, and a missing observation is not a negative one.
* **Proposed Edit:** [Applied, lines 81–83](../../../designs/douaumont.md#L81-L83). Reject repeatable drift or loss of choice. Withhold judgement on insufficient evidence.

### [Issue 16] [draft7_style 3] — Severity: Major

* **Affected Scope:** Line 67, *Short game proof*; related lines 57 and 64.
* **Discrepancy Description:** The replay comparison lacks an identifiable pair
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L30).
* **AI Suggestion:** PROPOSE FIX · accepted (Q).
* **Justification:** A first look at a new field is not a test of replay.
* **Proposed Edit:** [Applied, lines 83–83](../../../designs/douaumont.md#L83-L83). Pair first and second R with corresponding F for the same player and seat.

### [Issue 17] [draft8_zoom_out 1] — Severity: Major

* **Affected Scope:** Lines 92–121, especially 96–98, 102–110 and 114–120.
* **Discrepancy Description:** F1a implements a decision already determined by the document
* **Rationale:** [Reviewer evidence and reasoning](draft8_zoom_out.report.md#L16).
* **AI Suggestion:** PROPOSE FIX · accepted (A).
* **Justification:** All inputs are fixed; an extensible interface adds error handling without changing the decision.
* **Proposed Edit:** [Applied, lines 109–115](../../../designs/douaumont.md#L109-L115). Use the evidence note, not a fit library.

### [Issue 18] [draft8_zoom_out 2] — Severity: Major

* **Affected Scope:** Lines 8, 20–22, 36–38, 57–59, 66–67 and 88.
* **Discrepancy Description:** The acceptance criterion still permits a changed answer without an improved decision
* **Rationale:** [Reviewer evidence and reasoning](draft8_zoom_out.report.md#L52).
* **AI Suggestion:** PROPOSE FIX · accepted (C).
* **Justification:** A preference change can reflect travel alone or artificially limited supply. Do not remove affordable alternatives.
* **Proposed Edit:** [Applied, lines 71–81](../../../designs/douaumont.md#L71-L81). Require a natural window, conflicting uses and an improved repeat decision in each seat.

### [Issue 19] [draft8_zoom_out 3] — Severity: Major

* **Affected Scope:** Lines 16, 30–32, 45–57, 63–66 and 69–76.
* **Discrepancy Description:** The smaller controlled existing-field alternative remains unevaluated
* **Rationale:** [Reviewer evidence and reasoning](draft8_zoom_out.report.md#L88).
* **AI Suggestion:** PROPOSE FIX · accepted (B).
* **Justification:** An existing-field relocation would isolate the same question more cheaply; switching versions changes other variables.
* **Proposed Edit:** [Applied, lines 65–67](../../../designs/douaumont.md#L65-L67). Assess a single SM09 package before requesting new terrain.

### [Issue 20] [draft8_zoom_out 4] — Severity: Major

* **Affected Scope:** Lines 30–32, 48–54, 63–67 and 120–121.
* **Discrepancy Description:** The later evidence sequence needs an explicit boundary between editor proof and live proof
* **Rationale:** [Reviewer evidence and reasoning](draft8_zoom_out.report.md#L125).
* **AI Suggestion:** PROPOSE FIX · accepted (M).
* **Justification:** The editor cannot show actual entry, legal responses or calibration error.
* **Proposed Edit:** [Applied, lines 47–75](../../../designs/douaumont.md#L47-L75). Move minimum live measurements before the complete survey and model.

### [Issue 21] [draft9_codebase_details 1] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:96,106–110,114–116` — proposed `maps/douaumont/fit.py` and `maps/douaumont/test_fit.py`.
* **Discrepancy Description:** The measurement result and JSON schema are underspecified
* **Rationale:** [Reviewer evidence and reasoning](draft9_codebase_details.report.md#L13).
* **AI Suggestion:** PROPOSE FIX · accepted (G).
* **Justification:** Orientation and contrast are separate constraints. Including the distance contrast changes the first minimum.
* **Proposed Edit:** [Applied, lines 123–131](../../../designs/douaumont.md#L123-L131). Use just eight edge margins, one separation and four disc-to-square margins.

### [Issue 22] [draft9_codebase_details 2] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:96–98,114–118`.
* **Discrepancy Description:** Invalid-input handling has incompatible or missing execution contracts
* **Rationale:** [Reviewer evidence and reasoning](draft9_codebase_details.report.md#L32).
* **AI Suggestion:** PROPOSE FIX · accepted (W).
* **Justification:** The only input is the frozen table. A partial or invalid table cannot support a verdict.
* **Proposed Edit:** [Applied, lines 131–139](../../../designs/douaumont.md#L131-L139). Delete the CLI, schema and malformed-call contracts. Invalidate on any failed calculation or check before classification.

### [Issue 23] [draft9_codebase_details 3] — Severity: Major

* **Affected Scope:** `docs/designs/douaumont.md:94–98`.
* **Discrepancy Description:** The write allowlist and ledger ownership need explicit execution boundaries
* **Rationale:** [Reviewer evidence and reasoning](draft9_codebase_details.report.md#L52).
* **AI Suggestion:** PROPOSE FIX · accepted (F).
* **Justification:** Protect existing paths and ledgers; distinguish tracked additions, edits and disposable evidence.
* **Proposed Edit:** [Applied, lines 113–115](../../../designs/douaumont.md#L113-L115). Require the lead preflight and project admission commands before execution.

### [Issue 24] [draft9_implementation_readiness 1] — Severity: Major

* **Affected Scope:** Lines 96, 106–110, 114–116.
* **Discrepancy Description:** The reported minimum and row schema are not uniquely defined
* **Rationale:** [Reviewer evidence and reasoning](draft9_implementation_readiness.report.md#L15).
* **AI Suggestion:** PROPOSE FIX · accepted (G).
* **Justification:** Orientation and contrast are separate constraints. Including the distance contrast changes the first minimum.
* **Proposed Edit:** [Applied, lines 123–131](../../../designs/douaumont.md#L123-L131). Use just eight edge margins, one separation and four disc-to-square margins.

### [Issue 25] [draft9_implementation_readiness 2] — Severity: Major

* **Affected Scope:** Lines 96–98, 114–121.
* **Discrepancy Description:** The invalid disposition lacks a complete execution and evidence contract
* **Rationale:** [Reviewer evidence and reasoning](draft9_implementation_readiness.report.md#L30).
* **AI Suggestion:** PROPOSE FIX · accepted (W).
* **Justification:** The only input is the frozen table. A partial or invalid table cannot support a verdict.
* **Proposed Edit:** [Applied, lines 131–139](../../../designs/douaumont.md#L131-L139). Delete the CLI, schema and malformed-call contracts. Invalidate on any failed calculation or check before classification.

### [Issue 26] [draft9_style 1] — Severity: Major

* **Affected Scope:** Lines 96–98, Target files and order.
* **Discrepancy Description:** The overwrite guard comes after the instructions it governs
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L12).
* **AI Suggestion:** PROPOSE FIX · accepted (F).
* **Justification:** Protect existing paths and ledgers; distinguish tracked additions, edits and disposable evidence.
* **Proposed Edit:** [Applied, lines 113–115](../../../designs/douaumont.md#L113-L115). Require the lead preflight and project admission commands before execution.

### [Issue 27] [draft9_style 2] — Severity: Major

* **Affected Scope:** Lines 106–110, 116, Frozen geometry and Verification and disposition.
* **Discrepancy Description:** The reported minimum has no unambiguous set of operands
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L21).
* **AI Suggestion:** PROPOSE FIX · accepted (G).
* **Justification:** Orientation and contrast are separate constraints. Including the distance contrast changes the first minimum.
* **Proposed Edit:** [Applied, lines 123–131](../../../designs/douaumont.md#L123-L131). Use just eight edge margins, one separation and four disc-to-square margins.

### [Issue 28] [draft9_style 3] — Severity: Major

* **Affected Scope:** Lines 96–97, 114, 116–118.
* **Discrepancy Description:** Input errors, test failures and command dispositions are conflated
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L31).
* **AI Suggestion:** PROPOSE FIX · accepted (W).
* **Justification:** The only input is the frozen table. A partial or invalid table cannot support a verdict.
* **Proposed Edit:** [Applied, lines 131–139](../../../designs/douaumont.md#L131-L139). Delete the CLI, schema and malformed-call contracts. Invalidate on any failed calculation or check before classification.

### [Issue 29] [draft6_comprehension 5] — Severity: Nit

* **Affected Scope:** Open Questions, line 31; Detailed Implementation Plan → Frozen geometry, line 102.
* **Discrepancy Description:** The sample used as a numerical reference is not identified
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L46).
* **AI Suggestion:** PROPOSE FIX · accepted (H).
* **Justification:** The sample is not a surveyed conversion or a Verdun minimum.
* **Proposed Edit:** [Applied, lines 119–121](../../../designs/douaumont.md#L119-L121). Name the sample, use sketch units and distinguish the object from the two sites.

### [Issue 30] [draft6_comprehension 6] — Severity: Nit

* **Affected Scope:** Critical User Journeys, line 39; Technical Plan → What would justify keeping it?, line 64.
* **Discrepancy Description:** The private V2 environment is not introduced
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L54).
* **AI Suggestion:** PROPOSE FIX · accepted (I).
* **Justification:** A reader must know what enabling or disabling V2 means.
* **Proposed Edit:** [Applied, lines 4–4](../../../designs/douaumont.md#L4-L4). Introduce the private single mod and its current scope.

### [Issue 31] [draft6_comprehension 7] — Severity: Nit

* **Affected Scope:** Non-Functional Requirements, line 80.
* **Discrepancy Description:** Several operational safeguards rely on unexplained project terminology
* **Rationale:** [Reviewer evidence and reasoning](draft6_comprehension.report.md#L62).
* **AI Suggestion:** PROPOSE FIX · accepted (J).
* **Justification:** A separate prefix alone cannot keep the account out of a profile read.
* **Proposed Edit:** [Applied, lines 97–97](../../../designs/douaumont.md#L97-L97). Name the service, isolation boundary and remote profile risk.

### [Issue 32] [draft7_design_critic 5] — Severity: Nit

* **Affected Scope:** `docs/designs/douaumont.md:30–32, 50–54, 63–66, 80`
* **Discrepancy Description:** The cost of moving beyond the sketch deserves an explicit scope estimate
* **Rationale:** [Reviewer evidence and reasoning](draft7_design_critic.report.md#L58).
* **AI Suggestion:** PROPOSE FIX · accepted (N).
* **Justification:** The prior blank already exceeded the current 90-second limit.
* **Proposed Edit:** [Applied, lines 67–67](../../../designs/douaumont.md#L67-L67). Price two placements and reopens, and split or defer over-budget work.

### [Issue 33] [draft7_structural 3] — Severity: Nit

* **Affected Scope:** One field, one difference, lines 47–55; What would justify keeping it?, lines 63–67.
* **Discrepancy Description:** The architecture diagram obscures the dependency on earlier live observations
* **Rationale:** [Reviewer evidence and reasoning](draft7_structural.report.md#L61).
* **AI Suggestion:** PROPOSE FIX · accepted (M).
* **Justification:** The editor cannot show actual entry, legal responses or calibration error.
* **Proposed Edit:** [Applied, lines 47–75](../../../designs/douaumont.md#L47-L75). Move minimum live measurements before the complete survey and model.

### [Issue 34] [draft7_style 4] — Severity: Nit

* **Affected Scope:** Line 14, *The Problem*.
* **Discrepancy Description:** The problem statement makes an unsupported categorical claim
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L40).
* **AI Suggestion:** PROPOSE FIX · accepted (R).
* **Justification:** Aesthetic preferences were not tested.
* **Proposed Edit:** [Applied, lines 14–14](../../../designs/douaumont.md#L14-L14). Limit the art claim to what would count as evidence.

### [Issue 35] [draft7_style 5] — Severity: Nit

* **Affected Scope:** Line 22, *Goals*, item 3.
* **Discrepancy Description:** The instruction to control outcomes is ambiguous
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L50).
* **AI Suggestion:** PROPOSE FIX · accepted (S).
* **Justification:** Matching outcomes would hide effects.
* **Proposed Edit:** [Applied, lines 22–22](../../../designs/douaumont.md#L22-L22). Fix inputs and compare, rather than force, results.

### [Issue 36] [draft7_style 6] — Severity: Nit

* **Affected Scope:** Line 37, *Critical User Journeys*, item 2.
* **Discrepancy Description:** The Allied journey obscures the player's decision
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L58).
* **AI Suggestion:** PROPOSE FIX · accepted (T).
* **Justification:** A flag alone does not identify an occupant or the next action.
* **Proposed Edit:** [Applied, lines 37–37](../../../designs/douaumont.md#L37-L37). Name the French gain and both competing uses.

### [Issue 37] [draft7_style 7] — Severity: Nit

* **Affected Scope:** Line 45, *One field, one difference*.
* **Discrepancy Description:** The terrain paragraph ends with an unclear authority claim
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L66).
* **AI Suggestion:** PROPOSE FIX · accepted (U).
* **Justification:** Unseen occupancy remains unknown.
* **Proposed Edit:** [Applied, lines 45–45](../../../designs/douaumont.md#L45-L45). Distinguish normal visible information from independently verified state.

### [Issue 38] [draft7_style 8] — Severity: Nit

* **Affected Scope:** Lines 74–75, *Alternatives Considered*.
* **Discrepancy Description:** The alternatives table assigns benefits without evidence
* **Rationale:** [Reviewer evidence and reasoning](draft7_style.report.md#L74).
* **AI Suggestion:** PROPOSE FIX · accepted (V).
* **Justification:** Neither legibility nor cost was measured.
* **Proposed Edit:** [Applied, lines 87–92](../../../designs/douaumont.md#L87-L92). Describe potential benefits and the cheaper control.

### [Issue 39] [draft9_codebase_details 4] — Severity: Nit

* **Affected Scope:** `docs/designs/douaumont.md:104,114–121`.
* **Discrepancy Description:** Freeze the expected nine-row disposition as an independent regression oracle
* **Rationale:** [Reviewer evidence and reasoning](draft9_codebase_details.report.md#L66).
* **AI Suggestion:** PROPOSE FIX · accepted (X).
* **Justification:** A complete nine-row result can still be consistently wrong.
* **Proposed Edit:** [Applied, lines 133–133](../../../designs/douaumont.md#L133-L133). Freeze pixel, nominal, monotonic and independent worst-corner checks.

### [Issue 40] [draft9_implementation_readiness 3] — Severity: Nit

* **Affected Scope:** Lines 97–98, 114.
* **Discrepancy Description:** Timing evidence lacks a measurement boundary
* **Rationale:** [Reviewer evidence and reasoning](draft9_implementation_readiness.report.md#L55).
* **AI Suggestion:** PROPOSE FIX · accepted (Y).
* **Justification:** Scheduling delay is not screening time.
* **Proposed Edit:** [Applied, lines 114–114](../../../designs/douaumont.md#L114-L114). Time each payload including startup and excluding queue wait.

### [Issue 41] [draft9_style 4] — Severity: Nit

* **Affected Scope:** Lines 92, 104, 109.
* **Discrepancy Description:** “Position” alternates between an object and its location
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L41).
* **AI Suggestion:** PROPOSE FIX · accepted (H).
* **Justification:** The sample is not a surveyed conversion or a Verdun minimum.
* **Proposed Edit:** [Applied, lines 119–121](../../../designs/douaumont.md#L119-L121). Name the sample, use sketch units and distinguish the object from the two sites.

### [Issue 42] [draft9_style 5] — Severity: Nit

* **Affected Scope:** Line 102, Frozen geometry.
* **Discrepancy Description:** The historical spacing comparison implies a scale that has not been established
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L49).
* **AI Suggestion:** PROPOSE FIX · accepted (H).
* **Justification:** The sample is not a surveyed conversion or a Verdun minimum.
* **Proposed Edit:** [Applied, lines 119–121](../../../designs/douaumont.md#L119-L121). Name the sample, use sketch units and distinguish the object from the two sites.

### [Issue 43] [draft9_style 6] — Severity: Nit

* **Affected Scope:** Lines 92, 96–97.
* **Discrepancy Description:** The dependency disclaimer repeats the phase boundary
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L58).
* **AI Suggestion:** PROPOSE FIX · accepted (A).
* **Justification:** All inputs are fixed; an extensible interface adds error handling without changing the decision.
* **Proposed Edit:** [Applied, lines 109–115](../../../designs/douaumont.md#L109-L115). Use the evidence note, not a fit library.

### [Issue 44] [draft9_style 7] — Severity: Nit

* **Affected Scope:** Lines 120–121, Verification and disposition.
* **Discrepancy Description:** A condition shared by two outcomes is nested under only one
* **Rationale:** [Reviewer evidence and reasoning](draft9_style.report.md#L67).
* **AI Suggestion:** PROPOSE FIX · accepted (Z).
* **Justification:** A sensitive result does not waive the later gate.
* **Proposed Edit:** [Applied, lines 137–141](../../../designs/douaumont.md#L137-L141). Apply the same later prerequisites to both positive dispositions.
