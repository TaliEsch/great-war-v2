# Goldfish Annotated Review Report

**Target:** `docs/designs/champagne.md` (full file, lines 1–109 at `457a32e`). **Status: resolved.**

Claude [D4-AUTO] accepted A–T as one batch, including all three Blocker fixes. 49 accepted, 0 contested, escalated, declined or unaddressed. Severity preserved. Design approval does not waive execution gates.

All 49 findings are PROPOSE FIX, including the mathematical correction and the three Stage 9 Blockers. No severity changes or contests. Quoted rationale excerpts link to the complete independent reports. The exact edits A–T below use frozen line coordinates; apply together, not sequentially against shifted lines. No implementation or promotion is implied.

## Prioritized Findings & AI Suggestions

### [Issue 1] [`9_implementation_readiness`] - Severity: Blocker
* **Affected Scope:** Lines 84, 88–92, 99, 107. ([9_implementation_readiness · 1](draft9_implementation_readiness.report.md#L15))
* **Discrepancy Description:** The data-only prerequisite has no executable checkpoint
* **Rationale:** There is no defined intermediate configuration for proving the new registration independently of the behavioral change. An operator must decide whether to inherit the stock script temporarily, introduce a forwarding-only script, or proceed directly to the complete candidate. These are materially different checkpoints. Static XML validation cannot establish the required simulation identity.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Give each stage a runnable checker; Separate unchanged registration and positive identity proof; Text-only workflow and unchanged gate.
* ***Proposed Edit:***
  * Location: I L88–88; J L89–89; K L90–90
  * Change: replace the indicated lines verbatim with the corresponding blocks (I, J, K) in the replacement register.

### [Issue 2] [`9_implementation_readiness`] - Severity: Blocker
* **Affected Scope:** Lines 103–107. ([9_implementation_readiness · 7](draft9_implementation_readiness.report.md#L79))
* **Discrepancy Description:** The decision screen cannot produce a reproducible preference verdict
* **Rationale:** The plan does not determine who or what establishes preference, the observable criterion for preferring commitment over waiting, the minimum matched observations, or the treatment of contradictory results. Nor does it specify how an autonomous operator establishes the relationship between an internal request, a visible reply and the lost alternative.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, S) in the replacement register.

### [Issue 3] [`9_implementation_readiness`] - Severity: Blocker
* **Affected Scope:** Lines 84, 95, 99, 103, 105, 107. ([9_implementation_readiness · 8](draft9_implementation_readiness.report.md#L91))
* **Discrepancy Description:** Verification outcomes do not resolve to one disposition
* **Rationale:** The following cases have no uniquely specified disposition: Offline checks succeed and the scenario starts, but phase three is unreachable within the smoke-test limit. Listener installation is logged, but no qualifying branch is observed. A credible decision change is observed, but progress separation cannot be established. An implementation defect is established before a later access interruption. A supported setup works alongside another setup classified as inactive or unsupported.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** One disposition in precedence order.
* ***Proposed Edit:***
  * Location: T L107–107
  * Change: replace the indicated lines verbatim with the corresponding blocks (T) in the replacement register.

### [Issue 4] [`5_zoom_out`] - Severity: Major
* **Affected Scope:** Lines 8–10, 28–32, 64–68, 84–95, 105–107. ([5_zoom_out · 1](draft5_zoom_out.report.md#L10))
* **Discrepancy Description:** Establish decision feasibility before building the historical variant
* **Rationale:** The proposal treats packaging feasibility and gameplay value as though they must be investigated together. They need not be. The expensive part of this candidate is largely unrelated to the question of whether changing a delay matters.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Timing is a hypothesis, not an arrival guarantee; Check access and stock opportunity first; Give each stage a runnable checker; Separate unchanged registration and positive identity proof; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: A L8–10; H L84–84; I L88–88; J L89–89; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (A, H, I, J, S) in the replacement register.

### [Issue 5] [`5_zoom_out`] - Severity: Major
* **Affected Scope:** Lines 20–21, 36–37, 56–62, 103–105. ([5_zoom_out · 2](draft5_zoom_out.report.md#L31))
* **Discrepancy Description:** The proposed decision test can mistake a different random outcome for a different decision
* **Rationale:** A player might consistently follow the same rule in both versions: commit immediately if a reply appears before the opportunity closes; otherwise preserve the option. Different draws could produce different recorded actions without changing that rule or exposing a new trade-off.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Compare the same mission first; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; D L36–37; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, D, S) in the replacement register.

### [Issue 6] [`6_comprehension`] - Severity: Major
* **Affected Scope:** The Problem, lines 14–16; Goals, line 20; Detailed Implementation Plan, lines 93–94 and 102. ([6_comprehension · 1](draft6_comprehension.report.md#L14))
* **Discrepancy Description:** The lifetime of a response event is unclear
* **Rationale:** The action limit presumably applies to an individual activation rather than the entire event lifetime, and the cooldown apparently starts before the delayed request. Neither relationship is explicit. A new reader cannot reconstruct why the second request is permitted or derive its expected time from the stated rules.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Distinguish eligibility, scheduling and recurrence; Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: B L14–16; R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (B, R) in the replacement register.

### [Issue 7] [`6_comprehension`] - Severity: Major
* **Affected Scope:** Technical Plan, lines 56–62; Detailed Implementation Plan, lines 94, 101 and 103. ([6_comprehension · 2](draft6_comprehension.report.md#L22))
* **Discrepancy Description:** The four recognised types and three playable types are not reconciled
* **Rationale:** Bombing appears to be recognised by the original creation filter but unavailable to the human player in this scenario. A reader must supply that distinction to understand why bombing belongs in the endpoint tests but apparently not the statistical tests.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Distinguish eligibility, scheduling and recurrence; Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: B L14–16; R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (B, R) in the replacement register.

### [Issue 8] [`6_comprehension`] - Severity: Major
* **Affected Scope:** Verification plan, lines 99 and 107. ([6_comprehension · 3](draft6_comprehension.report.md#L30))
* **Discrepancy Description:** The private verification workflow assumes undocumented project setup
* **Rationale:** These appear to be coordination and isolation requirements rather than ordinary game settings. A new team member cannot determine how to obtain the required permissions and resources, establish the required state or recognise when it is safe to proceed.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Check access and stock opportunity first; Give each stage a runnable checker.
* ***Proposed Edit:***
  * Location: H L84–84; I L88–88
  * Change: replace the indicated lines verbatim with the corresponding blocks (H, I) in the replacement register.

### [Issue 9] [`7_design_critic`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:8–10, 20–21, 30–32, 37, 56–62` ([7_design_critic · 1](draft7_design_critic.report.md#L15))
* **Discrepancy Description:** The proposed comparison can mistake existing mission differences for a new decision
* **Rationale:** A player could consistently reserve an option after one task and spend it after another because of their existing purposes, durations or resource commitments. Both proposed player journeys could then occur in stock. Even a newly learned rule of “wait after short tasks, spend after long tasks” could produce different actions without producing a decision that changes with the visible situation.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Compare the same mission first; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; D L36–37; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, D, S) in the replacement register.

### [Issue 10] [`7_design_critic`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:16, 20, 37–38, 49–54, 60–62, 72` ([7_design_critic · 2](draft7_design_critic.report.md#L36))
* **Discrepancy Description:** Narrowing the delay can change which target or action survives validation, not just when the player sees a response
* **Rationale:** Consider an initial qualifying signal followed by another signal 37 seconds later. An earlier request might already have executed, while a later request might still be pending when the second signal occurs. If that subsequent signal changes the applicable target or validity state, the two runs could differ in *what happens*, not merely *when it happens*. This is a plausible failure mode, not evidence that different effective targets actually occur in this mission.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Correct pooled variance and expose indirect costs; Exhaust the discrete scheduler and define trace oracles; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: E L62–62; R L101–103; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (E, R, S) in the replacement register.

### [Issue 11] [`7_design_critic`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:56–62` ([7_design_critic · 3](draft7_design_critic.report.md#L50))
* **Discrepancy Description:** The variance argument is mathematically incorrect for an equally weighted mixture
* **Rationale:** The actual design intervention is more interesting than the stated statistical argument: it makes response timing **informative about mission category** and reduces uncertainty conditional on that category, potentially without changing the aggregate distribution at all. That is also the source of the predictable-boundary exploit already acknowledged by the proposal.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Correct pooled variance and expose indirect costs.
* ***Proposed Edit:***
  * Location: E L62–62
  * Change: replace the indicated lines verbatim with the corresponding blocks (E) in the replacement register.

### [Issue 12] [`7_structural`] - Severity: Major
* **Affected Scope:** Overview, lines 8–10; Goals, line 21; Critical User Journeys, line 37; Technical Plan, lines 56–62. ([7_structural · 1](draft7_structural.report.md#L31))
* **Discrepancy Description:** The proposed verification does not distinguish a timing-induced decision from an existing difference between mission types
* **Rationale:** The journey changes the initiating task as well as the expected response timing. A player could make exactly the illustrated choices under stock rules because the tasks themselves have different durations and opportunity costs. Conversely, learning one fixed answer for each task would satisfy the journey's illustrative contrast without necessarily adding depth.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Compare the same mission first; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; D L36–37; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, D, S) in the replacement register.

### [Issue 13] [`7_structural`] - Severity: Major
* **Affected Scope:** Overview, line 8; Technical Plan, lines 56–62. ([7_structural · 2](draft7_structural.report.md#L43))
* **Discrepancy Description:** The variance claim contradicts the specified delay distribution
* **Rationale:** Under the uniform integer-draw model implied by the table's means, an equal mixture of the two proposed distributions reproduces the entire stock delay distribution. Each of the sixteen possible delays again has probability 1/16. Both the aggregate mean and aggregate variance are unchanged.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Correct pooled variance and expose indirect costs.
* ***Proposed Edit:***
  * Location: E L62–62
  * Change: replace the indicated lines verbatim with the corresponding blocks (E) in the replacement register.

### [Issue 14] [`7_style`] - Severity: Major
* **Affected Scope:** Lines 8, 10, 16, 56–60 ([7_style · 1](draft7_style.report.md#L12))
* **Discrepancy Description:** The headline timing claim conflates request delay with visible response time
* **Rationale:** The opening makes a narrower mathematical prediction sound like an established gameplay effect. Four seconds is the magnitude of each applicable group's mean delay shift, not necessarily the overall average change or the change a player would observe. Identify the quantity, conditioning and predicted status at first mention.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Timing is a hypothesis, not an arrival guarantee; Text-only workflow and unchanged gate.
* ***Proposed Edit:***
  * Location: A L8–10; K L90–90
  * Change: replace the indicated lines verbatim with the corresponding blocks (A, K) in the replacement register.

### [Issue 15] [`7_style`] - Severity: Major
* **Affected Scope:** Line 62, referring to lines 56–60 ([7_style · 2](draft7_style.report.md#L21))
* **Discrepancy Description:** The variance claim is incorrect under the natural pooled interpretation
* **Rationale:** The sentence switches implicitly between aggregate and within-group statistics. Each group's conditional variance decreases, but the equally weighted pooled variance does not. The distinction matters because the design's proposed effect depends on mission type predicting timing, not on increasing or decreasing aggregate timing variability.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Correct pooled variance and expose indirect costs.
* ***Proposed Edit:***
  * Location: E L62–62
  * Change: replace the indicated lines verbatim with the corresponding blocks (E) in the replacement register.

### [Issue 16] [`8_zoom_out`] - Severity: Major
* **Affected Scope:** Lines 8–10, 28–32, 84–95, 105–107. ([8_zoom_out · 1](draft8_zoom_out.report.md#L12))
* **Discrepancy Description:** Establish the decision window before building the variant
* **Rationale:** The entire candidate could work exactly as specified while providing no additional tactical choice. Neither successful packaging nor correct scheduler behaviour would eliminate that possibility.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Timing is a hypothesis, not an arrival guarantee; Check access and stock opportunity first; Give each stage a runnable checker; Separate unchanged registration and positive identity proof; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: A L8–10; H L84–84; I L88–88; J L89–89; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (A, H, I, J, S) in the replacement register.

### [Issue 17] [`8_zoom_out`] - Severity: Major
* **Affected Scope:** Lines 20–21, 36–37, 56–62, 103–105. ([8_zoom_out · 2](draft8_zoom_out.report.md#L37))
* **Discrepancy Description:** Require a changed reason to wait, not merely a different realised action
* **Rationale:** A player could use the same rule in both versions: act if a reply becomes visible before the opportunity closes; otherwise preserve the option. Different random draws could produce different observed actions without changing whether waiting was worthwhile beforehand.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Compare the same mission first; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; D L36–37; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, D, S) in the replacement register.

### [Issue 18] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:88–91,99` ([9_codebase_details · 1](draft9_codebase_details.report.md#L13))
* **Discrepancy Description:** The data-first checkpoint cannot use the existing checker as specified
* **Rationale:** The plan requires confirming the data boundary before the script boundary. However, the proposed instance immediately references `V2_Champagne.lua`, which is not created until step 4. The existing checker requires every linked instance's map script to exist under the mod's own `luaversions/current` directory. It also requires both localisation tags to exist.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Give each stage a runnable checker; Separate unchanged registration and positive identity proof.
* ***Proposed Edit:***
  * Location: I L88–88; J L89–89
  * Change: replace the indicated lines verbatim with the corresponding blocks (I, J) in the replacement register.

### [Issue 19] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:90,95` ([9_codebase_details · 2](draft9_codebase_details.report.md#L24))
* **Discrepancy Description:** Regenerating the text table also writes an excluded artwork file
* **Rationale:** The existing generator writes `mod/Data/Text/V2.csv` and then unconditionally renders and saves `mod/TheGreatWar_Mod.jpg`. The latter is outside the proposed write boundary. Identical artwork source does not guarantee an identical encoded file across environments.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Text-only workflow and unchanged gate.
* ***Proposed Edit:***
  * Location: K L90–90
  * Change: replace the indicated lines verbatim with the corresponding blocks (K) in the replacement register.

### [Issue 20] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:91–92,99` ([9_codebase_details · 3](draft9_codebase_details.report.md#L35))
* **Discrepancy Description:** The map interception and AI binding sequence is not exercised by the existing fixture
* **Rationale:** The current fixture: Loads the stock map directly, without the proposed map-module `require` path. Installs `Send_AI_Function_Call` only after manager initialisation, and accepts only `AISetEventEnabled`. Calls `ai.LoadGameplayData` directly rather than through the map dispatch. Constructs `data.Managers` explicitly and calls both managers' `Init` methods itself. Provides a map instance-name double, but no explicit AI-side `PGGame.Get_Instance_Name` double in this fixture.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Name the dispatcher and reject duplicate loads; Exercise production binding and shared-cache isolation.
* ***Proposed Edit:***
  * Location: L L91–91; Q L99–99
  * Change: replace the indicated lines verbatim with the corresponding blocks (L, Q) in the replacement register.

### [Issue 21] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:92–94` ([9_codebase_details · 4](draft9_codebase_details.report.md#L54))
* **Discrepancy Description:** The live-event identity and compatibility contract is incomplete
* **Rationale:** The baseline establishes the general event name, the use of public manager methods, deep-copied event definitions and a live trigger supplied through registration user data. It does not establish every proposed access path or compatibility predicate.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Specify pristine cache and method surface; Define live identity and registration transitions.
* ***Proposed Edit:***
  * Location: M L92–92; N L93–93
  * Change: replace the indicated lines verbatim with the corresponding blocks (M, N) in the replacement register.

### [Issue 22] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:93–94,99,102` ([9_codebase_details · 5](draft9_codebase_details.report.md#L75))
* **Discrepancy Description:** Duplicate registration does not have a defined deactivation mechanism
* **Rationale:** The plan calls for rejecting duplicate registration as inactive while delegating registration once and never manufacturing another registration. It does not explain what happens when the first registration has already installed a wrapped callback and a second qualifying registration arrives.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Define live identity and registration transitions.
* ***Proposed Edit:***
  * Location: N L93–93
  * Change: replace the indicated lines verbatim with the corresponding blocks (N) in the replacement register.

### [Issue 23] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:94,102` ([9_codebase_details · 6](draft9_codebase_details.report.md#L86))
* **Discrepancy Description:** Restoration and nested dispatch rules leave an observable failure path undefined
* **Rationale:** The proposed temporary mutation is consistent with the documented synchronous selection of timer length. However, the listener contract says both that re-entry must cause no change and that unexpected nested dispatch must be rejected.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Define guard lifetime, error cleanup and listener inputs.
* ***Proposed Edit:***
  * Location: O L94–94
  * Change: replace the indicated lines verbatim with the corresponding blocks (O) in the replacement register.

### [Issue 24] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:88,99–103` ([9_codebase_details · 7](draft9_codebase_details.report.md#L99))
* **Discrepancy Description:** The expanded test matrix needs changes to shared doubles and explicit expected state transitions
* **Rationale:** The current fixture is sufficient for its documented stock examples but cannot distinguish several proposed test outcomes without additional instrumentation: It removes all events outside the three selected listeners, so it cannot establish that unrelated events remain unchanged. Object validity is simply non-nil, and the reinforcement double always succeeds and asserts the configured spawn target. The source map describes delayed target rereading and possible headquarters fallback. The fake timer queue sorts only by timestamp. Equal-time ordering is not explicitly controlled. The random double selects a fixed roll and either endpoint; it does not record draw purpose or consume paired quantiles. The reinforcement trace records an API attempt, not separate scheduling, delayed eligibility, API failure and successful creation outcomes.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (R) in the replacement register.

### [Issue 25] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:92–93,99` ([9_codebase_details · 8](draft9_codebase_details.report.md#L116))
* **Discrepancy Description:** Separate environments alone cannot prove that cached imports remain uncontaminated
* **Rationale:** The source map explicitly describes cached public imports. The fixture's `public(lib)` creates a new table per invocation, and its AI import override calls that helper directly. A stock run in a wholly separate environment can therefore appear unaffected even if candidate code would modify a shared cached table in the game.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exercise production binding and shared-cache isolation.
* ***Proposed Edit:***
  * Location: Q L99–99
  * Change: replace the indicated lines verbatim with the corresponding blocks (Q) in the replacement register.

### [Issue 26] [`9_codebase_details`] - Severity: Major
* **Affected Scope:** `docs/designs/champagne.md:84,95,105,107` ([9_codebase_details · 9](draft9_codebase_details.report.md#L127))
* **Discrepancy Description:** Runtime integration and decision evidence lack a reproducible acceptance rule
* **Rationale:** The plan correctly acknowledges the current launch block and refuses to substitute offline replay for game proof. However, it does not completely define what permits integration after access becomes available.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Check access and stock opportunity first; Require progress proof and a prospective decision reversal; One disposition in precedence order.
* ***Proposed Edit:***
  * Location: C L20–22; H L84–84; S L105–105; T L107–107
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, H, S, T) in the replacement register.

### [Issue 27] [`9_implementation_readiness`] - Severity: Major
* **Affected Scope:** Lines 90, 95. ([9_implementation_readiness · 2](draft9_implementation_readiness.report.md#L25))
* **Discrepancy Description:** Regenerating the text table also writes an excluded file
* **Rationale:** The existing regeneration procedure writes outside the declared boundary, even if the resulting JPEG happens to be identical. It also introduces Pillow and font requirements unrelated to the requested text change.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Text-only workflow and unchanged gate.
* ***Proposed Edit:***
  * Location: K L90–90
  * Change: replace the indicated lines verbatim with the corresponding blocks (K) in the replacement register.

### [Issue 28] [`9_implementation_readiness`] - Severity: Major
* **Affected Scope:** Lines 92–94, 99. ([9_implementation_readiness · 3](draft9_implementation_readiness.report.md#L35))
* **Discrepancy Description:** Manager replacement and registration rejection lack complete failure semantics
* **Rationale:** The plan does not define the exact pre-initialisation predicate, required method inventory, or transition after an initially successful installation encounters a second matching registration. Merely delegating the second registration unchanged could leave the first wrapped callback active. Conversely, suppressing it could change stock registration behavior. Reporting inactivity does not resolve either problem.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Specify pristine cache and method surface; Define live identity and registration transitions; Exercise production binding and shared-cache isolation.
* ***Proposed Edit:***
  * Location: M L92–92; N L93–93; Q L99–99
  * Change: replace the indicated lines verbatim with the corresponding blocks (M, N, Q) in the replacement register.

### [Issue 29] [`9_implementation_readiness`] - Severity: Major
* **Affected Scope:** Lines 94, 102. ([9_implementation_readiness · 4](draft9_implementation_readiness.report.md#L47))
* **Discrepancy Description:** Re-entry and exceptional dispatch have conflicting instructions
* **Rationale:** A nested invocation while the narrowed delay is installed cannot safely be treated as ordinary unchanged delegation without potentially observing the temporary values. The operator must choose whether to reject the nested call, abort the outer call, restore before delegation, or disable future intervention. The listed callback-error test does not specify the nested case or subsequent behavior.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Define guard lifetime, error cleanup and listener inputs; Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: O L94–94; R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (O, R) in the replacement register.

### [Issue 30] [`9_implementation_readiness`] - Severity: Major
* **Affected Scope:** Lines 88, 91–93, 99, 102. ([9_implementation_readiness · 5](draft9_implementation_readiness.report.md#L57))
* **Discrepancy Description:** The paired fixture does not specify how to prove the real binding path
* **Rationale:** The new plan correctly requires exercising dispatch before binding and verifying manager identity. It does not specify which production binding steps must execute rather than be reconstructed by the fixture. An operator could manually put the candidate manager into both consumers and obtain the expected identity without proving that the production loader does so. The reduced event set also cannot establish that unrelated events remain unchanged.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Name the dispatcher and reject duplicate loads; Exercise production binding and shared-cache isolation.
* ***Proposed Edit:***
  * Location: L L91–91; Q L99–99
  * Change: replace the indicated lines verbatim with the corresponding blocks (L, Q) in the replacement register.

### [Issue 31] [`9_implementation_readiness`] - Severity: Major
* **Affected Scope:** Lines 94, 101–103. ([9_implementation_readiness · 6](draft9_implementation_readiness.report.md#L67))
* **Discrepancy Description:** Several required edge cases have no unambiguous test oracle
* **Rationale:** The plan precisely specifies fresh endpoints and one retained-signal trace, but not the expected scheduling, target selection or branch classification for invalid targets, failed rolls followed by another signal, overlapping input during a pending request, and same-tick timer ordering. For example, an invalid primary target does not necessarily imply no creation when fallback remains valid. The current timer ordering does not deliberately exercise both tie orders.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (R) in the replacement register.

### [Issue 32] [`9_style`] - Severity: Major
* **Affected Scope:** Line 91, step 4. ([9_style · 1](draft9_style.report.md#L12))
* **Discrepancy Description:** The map wrapper has an ambiguous referent
* **Rationale:** Two functions are in scope. The argument triple identifies the dispatcher by implication, but the operator should not have to infer which function is being replaced. Name the wrapper target explicitly at the assignment instruction.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Name the dispatcher and reject duplicate loads.
* ***Proposed Edit:***
  * Location: L L91–91
  * Change: replace the indicated lines verbatim with the corresponding blocks (L) in the replacement register.

### [Issue 33] [`9_style`] - Severity: Major
* **Affected Scope:** Line 94, step 7. ([9_style · 2](draft9_style.report.md#L20))
* **Discrepancy Description:** Re-entry has two apparently different dispositions
* **Rationale:** The first instruction suggests unchanged delegation; the second suggests rejection. The distinction between ordinary re-entry and nested dispatch while the action fields are temporarily modified is not explicit. An operator could reasonably apply either instruction to the same callback. State the distinguishing condition and the required disposition for each case.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Define guard lifetime, error cleanup and listener inputs.
* ***Proposed Edit:***
  * Location: O L94–94
  * Change: replace the indicated lines verbatim with the corresponding blocks (O) in the replacement register.

### [Issue 34] [`9_style`] - Severity: Major
* **Affected Scope:** Line 99, “Offline, no game.” ([9_style · 3](draft9_style.report.md#L28))
* **Discrepancy Description:** The offline acceptance claim exceeds the stated verification boundary
* **Rationale:** “Still work” conflates passing offline regression checks with functioning in the game. Limit the offline assertion to the properties and replay cases actually exercised. Reserve an operational claim about earlier entries for the appropriate runtime evidence.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Give each stage a runnable checker; Exercise production binding and shared-cache isolation.
* ***Proposed Edit:***
  * Location: I L88–88; Q L99–99
  * Change: replace the indicated lines verbatim with the corresponding blocks (I, Q) in the replacement register.

### [Issue 35] [`5_zoom_out`] - Severity: Nit
* **Affected Scope:** Lines 88, 99–103. ([5_zoom_out · 3](draft5_zoom_out.report.md#L56))
* **Discrepancy Description:** Replace the large random timing sample with exhaustive paired coverage
* **Rationale:** For this particular isolated scheduler check, exhaustive coverage is smaller and stronger than a seeded estimate. Sampling does not resolve any of the gameplay uncertainties identified by the draft.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (R) in the replacement register.

### [Issue 36] [`6_comprehension`] - Severity: Nit
* **Affected Scope:** Technical Plan, lines 56–62; Detailed Implementation Plan, lines 94 and 103. ([6_comprehension · 4](draft6_comprehension.report.md#L38))
* **Discrepancy Description:** The variance claim does not identify which distribution it describes
* **Rationale:** Variance decreases within each group, but an equally weighted mixture of the two scheduled-delay distributions reproduces the original distribution, including its variance. The statement is understandable if it refers to variation within each mission group, but misleading if it refers to the combined responses.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Correct pooled variance and expose indirect costs.
* ***Proposed Edit:***
  * Location: E L62–62
  * Change: replace the indicated lines verbatim with the corresponding blocks (E) in the replacement register.

### [Issue 37] [`6_comprehension`] - Severity: Nit
* **Affected Scope:** Detailed Implementation Plan, line 91. ([6_comprehension · 5](draft6_comprehension.report.md#L46))
* **Discrepancy Description:** The map wrapper's target is ambiguous
* **Rationale:** The subsequent three-argument matching rule suggests that `Send_AI_Function_Call` is the intended wrapper target. Naming it explicitly would remove the need to infer which of the two functions is being intercepted.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Name the dispatcher and reject duplicate loads.
* ***Proposed Edit:***
  * Location: L L91–91
  * Change: replace the indicated lines verbatim with the corresponding blocks (L) in the replacement register.

### [Issue 38] [`6_comprehension`] - Severity: Nit
* **Affected Scope:** Detailed Implementation Plan, line 89. ([6_comprehension · 6](draft6_comprehension.report.md#L54))
* **Discrepancy Description:** The Vimy sample has no locator
* **Rationale:** A newcomer cannot tell whether the intended example is another stock historical entry, an official mod sample or an existing project implementation.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Separate unchanged registration and positive identity proof.
* ***Proposed Edit:***
  * Location: J L89–89
  * Change: replace the indicated lines verbatim with the corresponding blocks (J) in the replacement register.

### [Issue 39] [`7_structural`] - Severity: Nit
* **Affected Scope:** Goals, line 22; Open Questions, line 31; Critical User Journeys, lines 36 and 39; Technical Plan, lines 43–54 and 72. ([7_structural · 3](draft7_structural.report.md#L57))
* **Discrepancy Description:** The packaging question omits the existing mod-category constraint
* **Rationale:** The document correctly identifies historical registration and progress isolation as open questions, but it does not explicitly connect them to coexistence with the existing Skirmish content in the same V2 package. A historical entry working in isolation would not settle that integration question.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Keep decision and packaging claims falsifiable; Text-only workflow and unchanged gate; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: C L20–22; K L90–90; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (C, K, S) in the replacement register.

### [Issue 40] [`7_style`] - Severity: Nit
* **Affected Scope:** Line 8 ([7_style · 3](draft7_style.report.md#L30))
* **Discrepancy Description:** The opening misidentifies the number of opponents
* **Rationale:** The possessive changes the apparent scenario scope. Identify the two additional listeners or response paths rather than implying two additional opponents.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Timing is a hypothesis, not an arrival guarantee.
* ***Proposed Edit:***
  * Location: A L8–10
  * Change: replace the indicated lines verbatim with the corresponding blocks (A) in the replacement register.

### [Issue 41] [`7_style`] - Severity: Nit
* **Affected Scope:** Line 14 ([7_style · 4](draft7_style.report.md#L38))
* **Discrepancy Description:** “Anything” overstates the unused listener's input scope
* **Rationale:** The unused listener lacks an additional type filter; it does not accept arbitrary game events. The unrestricted wording obscures where filtering occurs and makes the later architecture diagram harder to reconcile with the problem statement.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Distinguish eligibility, scheduling and recurrence.
* ***Proposed Edit:***
  * Location: B L14–16
  * Change: replace the indicated lines verbatim with the corresponding blocks (B) in the replacement register.

### [Issue 42] [`7_style`] - Severity: Nit
* **Affected Scope:** Lines 10, 21, 30, 37 ([7_style · 5](draft7_style.report.md#L47))
* **Discrepancy Description:** The proposed player decision is initially stated as an established opportunity
* **Rationale:** The overview presents the intended dilemma more confidently than the supporting evidence permits. Distinguish the proposed decision from its unverified availability at first mention. The later open question remains necessary because it determines whether the feature is worth pursuing.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Timing is a hypothesis, not an arrival guarantee; Compare the same mission first.
* ***Proposed Edit:***
  * Location: A L8–10; D L36–37
  * Change: replace the indicated lines verbatim with the corresponding blocks (A, D) in the replacement register.

### [Issue 43] [`7_style`] - Severity: Nit
* **Affected Scope:** Lines 66–68 ([7_style · 6](draft7_style.report.md#L56))
* **Discrepancy Description:** The alternatives repeat authorship and obscure the stock fallback
* **Rationale:** Repeated attribution adds no decision information. The first alternative also compresses two different decisions into an awkward qualification: whether to investigate a change and whether to retain stock for release. Distinguishing those decisions would make the disposition easier to scan.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Make stock the explicit default.
* ***Proposed Edit:***
  * Location: F L66–68
  * Change: replace the indicated lines verbatim with the corresponding blocks (F) in the replacement register.

### [Issue 44] [`7_style`] - Severity: Nit
* **Affected Scope:** Line 80 ([7_style · 7](draft7_style.report.md#L64))
* **Discrepancy Description:** The future direction uses an undefined abstraction
* **Rationale:** The preceding alternative, overlapping timing intervals, names a concrete change. The second alternative is considerably less precise. Identify the kind of player-facing objective or obligation intended, without expanding the current feature's scope.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Name the fallback.
* ***Proposed Edit:***
  * Location: G L80–80
  * Change: replace the indicated lines verbatim with the corresponding blocks (G) in the replacement register.

### [Issue 45] [`8_zoom_out`] - Severity: Nit
* **Affected Scope:** Lines 88, 99–103. ([8_zoom_out · 3](draft8_zoom_out.report.md#L68))
* **Discrepancy Description:** Replace sampled timer verification with exhaustive paired coverage
* **Rationale:** Exhaustive coverage is smaller and stronger for this specific verification problem. Statistical sampling and tolerances introduce unnecessary machinery without resolving the gameplay uncertainty.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (R) in the replacement register.

### [Issue 46] [`9_style`] - Severity: Nit
* **Affected Scope:** Line 90, step 3. ([9_style · 4](draft9_style.report.md#L38))
* **Discrepancy Description:** The proposed description blurs scheduling and visible arrival
* **Rationale:** “Come” naturally reads as a visible arrival. The direction of the verified change concerns the scheduled delay; the comparison baseline is also implicit. Keep the description’s claim at that level unless runtime observation supports the stronger reading. The separate warning that a response is not guaranteed is justified.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Text-only workflow and unchanged gate.
* ***Proposed Edit:***
  * Location: K L90–90
  * Change: replace the indicated lines verbatim with the corresponding blocks (K) in the replacement register.

### [Issue 47] [`9_style`] - Severity: Nit
* **Affected Scope:** Lines 101 and 103, offline verification. ([9_style · 5](draft9_style.report.md#L48))
* **Discrepancy Description:** The statistical acceptance threshold depends on an implicit ordering
* **Rationale:** The expected association can be reconstructed, but an operator translating the prose into assertions could instead follow fixture order. Associate each expected shift directly with its input type or group.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Exhaust the discrete scheduler and define trace oracles.
* ***Proposed Edit:***
  * Location: R L101–103
  * Change: replace the indicated lines verbatim with the corresponding blocks (R) in the replacement register.

### [Issue 48] [`9_style`] - Severity: Nit
* **Affected Scope:** Lines 105–107. ([9_style · 6](draft9_style.report.md#L56))
* **Discrepancy Description:** The decision screen introduces its observation prerequisite before the access gate
* **Rationale:** The availability of the observation determines whether the operator can perform the decision comparison. Put that dependency at the point where the comparison begins, distinguishing use of an existing observation from collection during an authorised short run. Keep the full isolation instructions at the runtime gate; they need not be repeated.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Check access and stock opportunity first; Require progress proof and a prospective decision reversal.
* ***Proposed Edit:***
  * Location: H L84–84; S L105–105
  * Change: replace the indicated lines verbatim with the corresponding blocks (H, S) in the replacement register.

### [Issue 49] [`9_style`] - Severity: Nit
* **Affected Scope:** Line 95, step 8. ([9_style · 7](draft9_style.report.md#L66))
* **Discrepancy Description:** Missing antecedent for “progress”
* **Rationale:** The intended distinction is inferable, but the same word denotes two different records within one step. Qualify the final prohibition as referring to saved game or profile progress.
* ***AI Suggestion:*** PROPOSE FIX
* ***Justification:*** Record scope and rollback.
* ***Proposed Edit:***
  * Location: P L95–95
  * Change: replace the indicated lines verbatim with the corresponding blocks (P) in the replacement register.

## Replacement register

### A · Timing is a hypothesis, not an arrival guarantee
Replace L8–10 of the reviewed version:

```markdown
A fresh response in this trial would be **scheduled four game seconds earlier or later on average**, depending on the mission. That's a small change to one French opponent in one historical battle. It may never produce anything the player can see. Keep stock unless the timing changes a decision, not just a stopwatch.

Could the Central player afford a second commitment, yet have a reason to wait? First find out in the original Second Champagne. The trial would change how often useful information could arrive before an opportunity closes, not add a second response. Test the same first mission against stock before comparing different first missions.
```

### B · Distinguish eligibility, scheduling and recurrence
Replace L14–16 of the reviewed version:

```markdown
[Developer plan D4](../04-dev-plans.md) is a note about differentiating one response. The [stock reconstruction](../tests/lead.md#d4--champagne-dispatch-reconstruction-stock-only) found three listeners. The historical sequence enables only the general one, at phase three. Of the two dormant listeners one accepts every input passed by the creation filter and the other only two types. Each has its own chance and cooldown. Enabling both could add actions. The filter recognises four German mission types: balloon busting, superiority, harassment and bombing. The first three are candidates under the starting technology, not guaranteed available; bombing is a gated robustness check only.

A launch can leave a signal ready across a disabled phase, a failed chance check or a cooldown. On success the event schedules one delayed action, clears launch readiness and starts a 180-second cooldown **then**, not on arrival. `MaxFires=1` limits that activation, not the whole battle. Another signal can wait until cooldown expiry. At expiry of the separate 31–46 second action timer, the game checks the current target and whether it can act. A request, successful creation and visible arrival are different observations. A timestamp alone cannot identify the triggering input. France gets an exceptional 900,000 additional supply here. This is not a campaign balance model. The historical theme is competition for observation, not authentic timing.
```

### C · Keep decision and packaging claims falsifiable
Replace L20–22 of the reviewed version:

```markdown
* Preserve the single chance path, one 180-second cooldown and at most one scheduled action per success. No additional controller, information or guaranteed result.
* Find a matched situation where waiting becomes preferable to spending now or the reverse **before** the reply is known. Also require a counterexample where the other choice is better. Different realised actions under the same rule don't qualify.
* Preserve the original and both skirmishes. V2 currently declares `TEXT_MOD_MANAGER_MOD_TYPE_SKIRMISH`. Treat coexistence with a historical card, indexing and separate progress as unproved requirements, not permissions to change the category.
```

### D · Compare the same mission first
Replace L36–37 of the reviewed version:

```markdown
1. **Choose the study.** Given only local V2 enabled, when opening Historical Battles, then find the stock entry and “V2 | Champagne: A second demand”. Check both skirmishes too. The original must still load without V2 AI activity.
2. **Spend or wait.** Given the same first task and competing use of one scarce resource in both builds, when deciding whether to wait for a visible reply, then record the intention and its price before knowing the draw. Would earlier information make waiting worth the risk here but not under a different deadline? A single surprising arrival is not evidence.
```

### E · Correct pooled variance and expose indirect costs
Replace L62–62 of the reviewed version:

```markdown
Each band has variance 5.25 s², versus stock 21.25 s². With equal shares **among qualifying schedules**, the pooled distribution is exactly stock: every integer has probability 1/16, including the original mean and variance. What changes is predictability given type. The grouping follows the unused two-type filter and longer base harassment duration. At +38 seconds half the stock delays have expired versus all short or no long delays. Including a 0.5 chance, the maximum difference at any fixed cutoff is 25 percentage points for one isolated eligible evaluation. This bounds delayed checks, not sightings.

Different type mixes, retained signals and repeated use can change results. A later check can see a replacement target, headquarters fallback, changed validity or a different budget. Compare actual targets, checks, attempts, creations and spending. Reject a reproducible one-sided advantage from these effects or a routine that draws out the sole reply, even if schedule counts match.
```

### F · Make stock the explicit default
Replace L66–68 of the reviewed version:

```markdown
* **Stock is the default.** It costs nothing and avoids compatibility risk. Investigate the unfinished distinction, but keep the original alone if the test is inconclusive.
* **Both specialists:** easy to enable, but overlapping inputs, independent clocks and unchanged timing defeat the purpose even with the general listener disabled.
* **More actions, a changed chance or a new controller:** more conspicuous, but changes frequency, cost or unrelated battles before testing the premise.
```

### G · Name the fallback
Replace L80–80 of the reviewed version:

```markdown
If the difference is noticeable but exploitable, consider overlapping intervals in a separate review. If it is imperceptible, test a visible new duty instead, such as retaining a point after capturing it. Don't widen the delay or generalise this exceptional supply model to campaign opponents.
```

### H · Check access and stock opportunity first
Replace L84–84 of the reviewed version:

```markdown
**Boundary.** After Claude approves resolution, work on build 17044257, private single-player, human Central only. Keep any candidate in a separate git commit off the trial branch. While blocked, only stock tests, evidence, offline contract checks and an analysis-only scheduler model using the stock fixture are eligible. No candidate module, listener installation, registration in `mod/` or integration until the corresponding gates below. The two-hour limit is for switching work, never evidence or permission to extend play.

**Access before observation.** Currently blocked before menu. Do not repeat an unchanged failed launch. Only a new legitimate private access route may proceed. Use the project heavy-slot helper (wait, then claim the returned ticket for the whole command) for every suite, simulator or stand. A runtime check also needs the shared `/home/tali/Tali/AI/GreatWar/game.lock` for its lifetime, copied game under `work/game`, own Proton prefix, Documents, profile, isolated display and no access to real storage, owner play, online service or Workshop. Inkling stopped, Qwen left up. See [private checks](../tests/lead.md#authorised-developer-launch-2045-gmt) for the failed exception, not a reusable authorisation. Close every attempt within three minutes or at first failed prerequisite. Keep logs and images private. No phase forcing, score edits, long play or authorisation workaround.

**Stock opportunity gate.** Before any new card, observe an ordinary phase-three mission. Record elapsed times from a verified fresh signal, its schedule, check, creation and first player-visible cue separately, plus actual displayed costs, remaining capacity, competing use, and last useful commitment time. Require two individually affordable legal uses that cannot both be taken and an observable loss from waiting too long. Confirm the signal-to-cue link from private diagnostics and the visible sequence, never timing alone. For each measured visibility lag, enumerate the 16 delay positions below plus no response: can changing their weights change the probability of useful information by the observed deadline? A cue after closure counts as too late. Don't extrapolate an unmeasured lag; an invariant cutoff under all supported cases gives no lead. Require a credible difference for the same first task and a visible consequence before proceeding. No observation or ambiguous link means unknown, not authority to build.
```

### I · Give each stage a runnable checker
Replace L88–88 of the reviewed version:

```markdown
1. **Modify `tools/lua/check.py` and `tools/lua/champagne.lua`.** From the repository root use `python3 tools/lua/check.py --d4 stock` (default), `--d4 data` or `--d4 candidate` in a heavy claim. Require Python 3 with assertions, `libluajit-5.1.so.2` and the licensed private `work/game/ModTools/src` export. Keep the `replay.lua` entry unchanged. Pass the requested mode via a Lua global in the runner before replay. Fail missing requested inputs and contradictory modes, never skip. Stock requires no D4 links, tags or modules and runs all prior cases; it may compare a hypothetical schedule to the shipped scheduler in memory, not load a candidate. Data requires step 2–3 files, no new Lua, and stock tests. Candidate requires both new Lua files, an explicit map override and all paired checks. These are static and Lua contract checks, not evidence of game loading.
```

### J · Separate unchanged registration and positive identity proof
Replace L89–89 of the reviewed version:

```markdown
2. **After stock opportunity only**, modify `mod/Data/XML/ModConfig.xml`. Add `V2_Champagne.xml` to `AdditionalInstancesXMLFiles` and `V2_History.xml` to `AdditionalGameConstantsXMLFiles`; create both under `mod/Data/XML/`. Follow private `work/game/SampleMods/HistoricVimyRidge/Data/XML/{ModConfig,GameConstantsMod}.xml`. New `V2_CHAMPAGNE` derives from `FAR_HSTY_1915_Second_Champagne`; explicitly non-multiplayer, not skirmish or developer. Supply `TEXT_V2_CHAMPAGNE` and `TEXT_V2_CHAMPAGNE_DESC` as title and description IDs. **Omit `LuaMapScriptName`** at this stage. Only for this exact instance in data mode require inheritance from the exact parent in `xml/Instances.xml`:5735 and existence of `lua/MapScripts/FAR_HSTY_1915_SCND_CHMPGN01.lua` under the export's `lua/` root. Never relax local file checks elsewhere. In `GameConstants/GameConstantsClass/HistoricBattlesData` append one client entry (`network="client" append=""`). Reference the original date, year, art, Central faction, tint, header and lone active primary objective IDs from `xml/GameConstants.xml`:10259–10303. No other overrides or stock assets. Check both links once, no ID or tag collisions, append and active fields exactly, parent unchanged, previous entries preserved and 23-column CSV.
```

### K · Text-only workflow and unchanged gate
Replace L90–90 of the reviewed version:

```markdown
3. **Modify `tools/lua/presentation.py`, generated `mod/Data/Text/V2.csv` and `mod/TheGreatWar_Mod.xml`.** `python3 tools/lua/presentation.py --text-only` must write just the CSV and exit before importing Pillow or touching the JPEG. Keep the normal card path as default. Compare artwork bytes and mtime before and after, including rollback. Preserve other strings. English fallback across all existing languages. Use the journey title. Data description: “Central Powers. Registration check. Original objectives and behaviour.” Update descriptor description and increment VersionLow once from the integration base; keep category and existing entries.

   Run `--d4 data`, then the private unchanged controls below. Require both presentation and simulation to identify this exact variant with the inherited script. Menu, file discovery or static assertions alone are insufficient. Stop if unproved. Only after proof, set the candidate XML override to `lua\MapScripts\V2_Champagne.lua`, regenerate text only and use “Central Powers. Later in battle, eligible French checks can be scheduled earlier for balloon or superiority missions, later for harassment. No visible reply is guaranteed. Original objectives.”
```

### L · Name the dispatcher and reject duplicate loads
Replace L91–91 of the reviewed version:

```markdown
4. **Create `mod/Data/luaversions/current/lua/MapScripts/V2_Champagne.lua`.** Require `MapScripts.FAR_HSTY_1915_SCND_CHMPGN01` once. Missing base, `Start`, `SBAPhaseCheck`, `MapData` or `Send_AI_Function_Call` is a named load error. An absent or nil map identity at load is a hard error (stock concatenates it at line 15); a nonmatching uppercased `Get_Instance_Name()` keeps stock and marks D4 inactive. Only in `V2_CHAMPAGNE`, retain the original **`Send_AI_Function_Call`** locally and replace that global in this map VM alone. Preserve all arguments and returns except for the first exact three-argument call `(MapData.SideBInfo.PlayerRef, "LoadGameplayData", "AI.data.FAR_HSTY_1915_SCND_CHMPGN01_data")` with non-nil player. Substitute only argument three with `AI.data.V2_Champagne_data` and log once. Abort a second exact match before forwarding. A missing intended module or failed substitution invalidates the run.
```

### M · Specify pristine cache and method surface
Replace L92–92 of the reviewed version:

```markdown
5. **Create `mod/Data/luaversions/current/lua/AI/data/V2_Champagne_data.lua`.** Verify the compatibility contract in the private export before coding. Require `AI.data.FAR_HSTY_1915_SCND_CHMPGN01_data` once; missing `AIData.Events.CHAMPGN01_AIR_SUPERIORITY_ALLIED` is a load error. Require the exact variant via uppercased `PGGame.Get_Instance_Name()` and a pristine global `EventManager`: exactly these 14 function keys and no state or extra keys: `Print Init GamePhaseStarted RegisterSignal SendSignal AddHelpers RegisterEvents RegisterEvent RegisterTriggers RegisterActions SetEventEnabled GetEventFunctions GetTriggerFunctions GetActionFunctions` (`pglua/AI/EventManager.lua`, Init and export). Absent, uncertain, late or partial setup → diagnose inactive, no assignment. Copy only those references into a fresh table, override only `RegisterSignal`, assign the AI VM global before `TGWAI:Initialize`. Never edit cached imports, stock definitions or shared method tables; no metatable, native hooks or file access.
```

### N · Define live identity and registration transitions
Replace L93–93 of the reviewed version:

```markdown
6. **Registration.** Start pending. Delegate unrelated registrations to original `RegisterSignal(self,name,func,user_data)` once unchanged. At `AIR_MISSION_LAUNCHED` for `Champgn01_AirSuperiority_Allied` require `self` is the new manager; exactly one such name in the completed `self.Events`; its event, all three triggers and one action link back to that manager, triggers and action to that same event. `user_data.self` must be trigger 2 and `func` identical to `self.TriggerFunctions.AIR_MISSION_LAUNCHED.LAUNCH_SIGNAL`. See `EventManager.lua`:70–142,636–664 and scenario AI data:210–249. Exact triggers in order: `ENABLED` with `Enabled=false, ForceResetOnEnable=false`; `AIR_MISSION_LAUNCHED` with `AirMissionTypes=nil, TriggerChance=0.5, SetTargets=true`; `LAST_FIRED` with `Time=180, InitialWait=false`. One `LAUNCH_AIR_MISSION` with `Mission=COMPANY_AIRCRAFT_FRENCH_AIR_SUPERIORITY`, `MaxFires=1`, `MinDelay=30`, `Delay=45`, `RepeatCount`, `RepeatDelay`, `Mission2`, `AdjustDelayByDifficulty` absent. No double flag enabled.

   First incompatible match → permanently inactive, delegate original unchanged. Missing match or unverifiable identity never counts as installation. First verified match → delegate once with only the callback replaced; mark active on return. A duplicate after installation invalidates that wrapper permanently and aborts **before** registering again. The first callback remains registered once but delegates stock only in a post-failure probe. Loss of identity or compatibility later permanently disables intervention and forwards stock once. Record installation, fallback and abort distinctly; never continue a failed game study.
```

### O · Define guard lifetime, error cleanup and listener inputs
Replace L94–94 of the reviewed version:

```markdown
7. **Dispatch.** Check a private busy flag first. Nested entry while narrowed invalidates the wrapper and raises immediately: zero nested original calls. Otherwise if passive delegate unchanged; if active recheck identity, shape and original action reference. Narrow only when enabled and cooldown `ReadyStatus` are true and launch `ReadyStatus` is false. `AbilityManager.lua`:764–779 sends `data.Object_Type_Name`. Exact `COMPANY_AIRCRAFT_GERMAN_` suffixes `BALLOON_BUSTING` and `AIR_SUPERIORITY` use `(30,37)`; `HARASSMENT` uses `(38,45)`. Everything else, including stale, disabled or cooling signals, delegates stock. The engine draws `MinDelay + random(1, 1 + floor(Delay − MinDelay))`.

   Save the live action reference and both fields. Set busy, narrow that object, invoke the original void callback once via `pcall`, then restore both fields on **that object** and clear busy before logging or propagating. Failure, nested invalidation or replaced reference → permanently passive, abort without retry, rethrow the original error if present. Never roll back target, timer or readiness. Probe subsequent stock delegation in the fixture only. A branch diagnostic establishes no successful creation.
```

### P · Record scope and rollback
Replace L95–95 of the reviewed version:

```markdown
8. **Update `docs/tests/lead.md`, `PLAN.md`, `PROGRESS.md`.** Record build, candidate revision, evidence per gate, discrepancies and one disposition. No other project files, dependencies or deletions. Keep stock tests and notes on main; retain candidate-only code and tests together off the trial branch until accepted. Roll back an integrated regression by reversing just the candidate delta on the current base; remove its two tags, regenerate with `--text-only` before removing any generator support and repeat the stock checks. Retire private profiles with their versions. Never edit historical score, completion or unlock records.
```

### Q · Exercise production binding and shared-cache isolation
Replace L99–99 of the reviewed version:

```markdown
**Offline fixture.** Use the stock cases independently in all modes. In candidate mode resolve dotted names to the private Lua tree, except the two explicitly named candidate modules to the mod. Use separate restricted map and AI globals, instance-name doubles on each side, a dispatcher installed **before** loading either map, authentic public manager imports, and a second test sharing the same cached import table. Missing expected source must fail even if `require` silently returns nil. Stub native calls, player/faction, unrelated managers, default data, cinematics and mission setup, not the scenario data, dispatch substitution or binding. In order:

1. Run exported `InitializeAI` and zero-delay callback for the default load. Run `Main_NoLoad` and its one-second `Start` through the actual data dispatch (stop at following `LoadTrenchData` with a fixture sentinel). Record original and forwarded triples. Route to exported `LoadGameplayData` and verify exact module sequence and `AIData`. Check unrelated commands, wrong player, multiple returns, duplicate call and absent identities.
2. Run the five-second `TGWAI.Initialize` callback through `_gd.Managers = self.Managers` (`TGWAI.lua`:111–132). In the fixture only, use a write observer on the initially absent `Managers` field to capture the production assignment and stop via a unique sentinel. Never supply a manager table in this path. Continue with actual `Init` on the bound event and ability managers, battle-phase registration, `SBAPhaseCheck`, `AISetEventEnabled` and object creation. Assert phase enablement and `AbilityManager` reach that same object. These are bounded calls, not a full AI start. Suppress substitution, simulate late loading and substitute a wrong binding in negative controls; the activation check must detect each.
3. Before reducing to three events for trace isolation, compare the entire definition tree against a separate baseline including an unrelated sentinel event. Verify original public table keys and function identities, shared trigger/action tables, unchanged definitions, listener counts and effective manager before/after installation, registration, duplicate, error and subsequent stock import using that same cache. Distinguish normal stock `Init` writes from any change by the candidate. Force missing method, wrong callback, duplicate name and incompatible field individually. Expect no active narrowing on unsupported input. No duplicate registration after abort. Run stock again. No claim of engine caching or loader compatibility.
```

### R · Exhaust the discrete scheduler and define trace oracles
Replace L101–103 of the reviewed version:

```markdown
**Trace oracle.** Reset time, VM state, queue, counters and draws per pair. Count chance/delay/target draws separately, scheduled actions, delayed checks, API attempts and fake successes, plus selected target and readiness after each step. Default: enabled and cooled, no retained signal, supply 300, valid target A, roll 0.5, low delay, successful fake creation. Count tuple = schedules/checks/attempts/successes. Retain both disabled listeners and phase tests. Track target by distinct fake positions; inject validity, API failure with reason and explicit timer-versus-creation ordering. No change to stock random purpose or count on isolated matched inputs.

| Input | Required result |
|---|---|
| Four recognised types, each `q=0…15` | Delay draw index `1+floor(q*n/16)` for n possible values. Stock `31+q`; candidate balloon and superiority `31+floor(q/2)`, harassment `39+floor(q/2)`, bombing `31+q`. All 1/1/1/1 at A. Exact conditional shifts −4, −4, +4, 0 respectively, no tolerances. Any pair disagreeing on scheduling fails. Missing, empty or unsupported cells never pass. |
| Own or unknown; roll 0.5001 on eligible input | Own/unknown ignored. Failed chance leaves launch ready. All 0/0/0/0. Next eligible input after failed chance with 0.5 roll uses **stock** band, 1/1/1/1 at latest target. |
| Supply 299 or only invalid target; empty target list; API failure | First two 1/1/0/0; empty list uses valid HQ 1/1/1/1; API nil with reason 1/1/1/0. Check post-delay validation, not just scheduling. |
| Pre-enable at 0, enable 120, second input after check at 151 | Retained low draws give checks at 151 and 331; 2/2/2/2. Cooldown starts at 120 then 300. |
| Fresh harassment A at 0, new B at 37 | At 46 both 1/1/1/1; stock low checks A at 31, candidate B at 39. Second signal retained. Repeat with B invalid: candidate loses its attempt. Also repeat with constant A; no target difference. These are sensitivity cases, not measured in-game replacements. |
| First success at 0, no pending signal, harassment exactly at 180 | Run creation first then cooldown → retained stock +31; cooldown first then creation → fresh +39 in candidate, stock +31. Both 2/2/2/2 by 226. Use 0.5 for every chance check; compare draw sites with stock per ordering. |
| Forced nested entry or callback fault before evaluation | One outer original call, no nested original call, zero schedules. Original fields restored, busy clear, permanent passive state, error propagated. Next fixture-only clean input uses stock. For a fault after scheduling preserve that timer and never retry. |

This exhausts scheduler support, not game outcomes. A simulator may consume the same discrete timing ledger as a sensitivity analysis. The uncalibrated land model cannot measure air decisions, spending or wins; no invented calibration.
```

### S · Require progress proof and a prospective decision reversal
Replace L105–105 of the reviewed version:

```markdown
**Short runtime controls.** Under the access rule above, repeat for data then candidate: clean stock, V2 enabled original, V2 variant, V2 disabled clean restart. Compare historical order and indexes, both categories and earlier entries, Central side, objectives, exact loaded simulation instance and script in private logs, and no new errors. Original stays stock, disabled has no variant. Require the two script modules, one substitution, installation and at least one verified eligible schedule in each band only in the scripted variant. Check a disposable profile with both cards present: observe an ordinary distinct recorded result for one leaving the other unchanged, then vice versa and verify both after restart. Use only legitimate UI, no direct writes. Shared progress rejects; no natural result in the time box leaves separation unproved.

**Decision screen.** The operator preregisters the same visible objective in stock and candidate: preserve access to a named second opportunity through its displayed deadline while meeting the first stated task. Compare commit now against wait for a visible reply until the last useful decision, then take the still legal alternative; record what each spends and forfeits. Score 1 only if both observable conditions hold, otherwise 0; missing evidence is unknown. This is a policy test, not inferred player enjoyment. Use only private observations that identify the causal chain from fresh launch through check, creation and sighting. Record intended policy before the draw, legal options, cue time, actual action and lost alternative. Include failed chance and no visible reply as separate observations; late cues can't inform the decision. Hidden linkage or unobserved outcome is unknown, not a zero.

Match build, settings, side, phase, starting task, budget, availability, pressure and deadline **within** each stock/variant pair. Compare two observed situations differing only in competing deadline or pressure; name the difference first. Require two independent matched repetitions per situation and policy, stock then variant and reverse. For each use the observed outcomes by information state (timely cue vs none) and measured lags. Weight the 16 paired delay positions equally conditional on success and include the 0.5 failure mass. Require observed support for every contributing state; never infer visibility from a scheduled check or fill gaps with the land model. Require the same strict expected-score winner across repetitions and supported lags in each cell, a reversal across situations in the variant and at least one reversal versus stock **within** situation. Confirm actions and sacrifices reflect the reason. Test repeated and alternating types against the same criterion. A tie, contradictory complete repeats, fixed countdown, always-winning routine or unchanged preference fails. A change only in which random outcome occurred doesn't qualify.
```

### T · One disposition in precedence order
Replace L107–107 of the reviewed version:

```markdown
**Disposition.** Stop immediately on any safety issue, script fault, unsupported setup or exhausted time box. Always log interruptions separately. Choose the first applicable row across accumulated evidence; keep notes and safe stock tests only on main unless accepted. A later interruption cannot erase a known defect. Roll back any previously integrated candidate whenever acceptance is lost.

| First applicable evidence | Single disposition |
|---|---|
| Confirmed defect, extra action, shared progress, cross-mode effect, repeated one-sided target, creation or spending advantage | Reject; quarantine candidate, no integration. |
| Isolation doubt, owner activity, online prompt, approval withdrawn or safety interruption | Safety stop; withdraw recommendation, no retry. |
| Missing legitimate access, required dependency or build | Blocked; record prerequisite, keep separate. |
| Any required setup incompatible, inactive or silently falling back, even if another works | Unsupported; exclude this implementation. Expected negative fixture controls aren't supported setups. |
| Completed feasibility or decision comparison rules out worthwhile change | Negative; retain stock. |
| Missing evidence including unreachable phase, unobserved branch, ambiguous attribution, unmatched decisions, unproved score isolation or expired observation budget | Unverified; retain isolated evidence only, no promotion. |
| All gates positive including repeatable matched reversal, coexistence, isolation and no adverse findings | Eligible for private integration of the tested delta only. No publication. |
```
