# Goldfish Annotated Review Report

Status: resolved

**Target:** `docs/designs/strategy.md` (full file, draft `20b7bf0`, lines 1–193). **Revised proposal:** [feature 1–182](../../designs/strategy.md#L1-L182), [plan 183–255](../../designs/strategy.md#L183-L255). Owner approval pending. The instruction to apply the 21 changes covers document edits only, not execution.

[Consolidation and traceability matrix](consolidated_review_report.md) · [Owner decision](../../../../OWNER-DECISIONS.md)

**Disposition:** 56 PROPOSE FIX findings addressed by 21 applied changes, 0 contested, 0 escalated, 0 declined, 0 outstanding in this document pass. Two Blockers, 35 Majors and 19 Nits retain their original severities. No independent re-audit or playtest claimed. Access, feasibility and balance remain unverified. Where the review suggested gathering more evidence for an unrelated campaign decision, the fix removes the dependency instead. The owner’s priority is battle variety.

## Prioritized Findings & AI Suggestions

Each original scope refers to the frozen draft in git. Follow the issue ID for the raw finding, including examples; discrepancy titles and rationale excerpts are from those reports. Replacement links point to the revised text, not the old line numbers. Shared action IDs denote a single edit covering multiple findings.

### [I1](draft9_implementation_readiness.report.md#L17) · `implementation_readiness` · Severity: Blocker

* **Affected Scope:** draft lines 155, 166, 176–180, 184–191.
* **Discrepancy Description:** The final decision rules do not resolve incomplete comparisons or the linked-layout outcome
* **Rationale:** Consider a usable campaign baseline, an inaccessible S, a valid responsibility signal on L and two qualifying campaign defences. The operator must decide whether the missing-control rule terminates the decision, whether responsibility advances independently, and whether an unavailable comparison can ever contribute to the field-selection fallback.
* **AI Suggestion:** PROPOSE FIX · B1 applied.
* **Justification:** An unavailable comparison is not a negative, and a linked-only menu cannot establish preference.
* **Proposed Edit:** [Decision rules, lines 234–247](../../designs/strategy.md#L234-L247) — Replace competing fallbacks with one contrast per screen. Require two intact pairs; distinguish preference for either layout from access. Give every result one disposition.

### [I2](draft9_implementation_readiness.report.md#L30) · `implementation_readiness` · Severity: Blocker

* **Affected Scope:** draft lines 159–168, 174, 182, 187.
* **Discrepancy Description:** The aftermath route requires prospective evidence that the campaign phase does not instruct the operator to collect
* **Rationale:** An operator following the phases in order can encounter and resolve a qualifying offer during step 1, then discover in step 3B that the indispensable prediction was never obtained. The evidence cannot be reconstructed retrospectively without violating the study's restrictions. This is different from an offer never appearing.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [Z1](draft5_zoom_out.report.md#L21) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 9, 23–26, 34, 88–90, 168–180, 186–188.
* **Discrepancy Description:** The diagnosis does not control which intervention gets tested
* **Rationale:** Consider a player who finds repeated manual attacks tedious, enjoys defence already and dislikes neither progression nor settlement. That player can satisfy the routing conditions for both defensive trials. A successful defensive comparison could then justify investigating a new campaign binding, despite the original complaint remaining untested.
* **AI Suggestion:** PROPOSE FIX · M2 applied.
* **Justification:** A fresh defence says nothing about a repetitive attack. A known stock alternative is a possible recommendation.
* **Proposed Edit:** [Choose the comparison, lines 193–198](../../designs/strategy.md#L193-L198) — Lock faction, role and missing decision before testing. Select one relevant comparison or stop; do not generalise defence to attack.

### [Z2](draft5_zoom_out.report.md#L41) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 23–25, 42–44, 139–142, 162–172, 178–180, 188.
* **Discrepancy Description:** A costly surprise is being used as a universal proxy for depth
* **Rationale:** A player who correctly anticipates a difficult situation and sacrifices one opportunity to prepare for another can have a better experience without ever revising the plan. A later start might solve the player's problem in precisely this way and still fail line 172. Conversely, two setups can both be enjoyable, with different costly revisions, without the candidate improving the experience that prompted the study.
* **AI Suggestion:** PROPOSE FIX · M3 applied.
* **Justification:** Two rehearsed routines show breadth at best. An anticipated trade-off can still be interesting.
* **Proposed Edit:** [What counts as an improvement, lines 36–40](../../designs/strategy.md#L36-L40) — Require a decision with a cost and a reason for preferring the replay. Separate between-field breadth, within-field reversal and surprise.

### [Z3](draft5_zoom_out.report.md#L61) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 84–90, 125, 145–168, 174–191.
* **Discrepancy Description:** The initial screening study is sized like a validation programme
* **Rationale:** The study pays much of the cost of broad validation before demonstrating which experience warrants investigation. This also risks introducing fatigue and familiarity into the very experience being measured. That risk is an inference, not an observed effect.
* **AI Suggestion:** PROPOSE FIX · M4 applied.
* **Justification:** The full 21 encounters could introduce fatigue before identifying a worthwhile contrast.
* **Proposed Edit:** [Detailed Implementation Plan, lines 183–198](../../designs/strategy.md#L183-L198) — Replace four starts, mandatory Verdun and two series with one short screen. Reserve broad checks for an actual candidate.

### [C1](draft6_comprehension.report.md#L14) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 23, 162–164, 170, 184.
* **Discrepancy Description:** The forecast record cannot establish every proposed prediction stage
* **Rationale:** A forecast recorded before deployment does not establish what the player knew before selecting the battle. Nor is there a specified way to identify when a later prediction became stable, as distinct from a prediction revised more than once. The retrospective question about when the player knew the outcome is not distinguished from prospective evidence for this classification. Two operators could assign different stages to the same recorded encounter.
* **AI Suggestion:** PROPOSE FIX · M5 applied.
* **Justification:** A forecast cannot be backdated. Multiple revisions do not identify a unique earlier moment of certainty.
* **Proposed Edit:** [Collect the evidence in order, lines 200–206](../../designs/strategy.md#L200-L206) — Remove earliest-stable-forecast classification. Record only prospective plans at defined checkpoints and separate revisions from depth.

### [C2](draft6_comprehension.report.md#L22) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 161–164, 168, 174, 182, 187.
* **Discrepancy Description:** The aftermath route needs observations that the campaign phase does not explicitly collect
* **Rationale:** The operator learns that these observations are required after the phase in which they can be obtained. A staff choice could have appeared and been resolved during ordinary play without producing the evidence needed for the clarity decision. The document does not distinguish that missed observation from an offer that never appeared.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [C3](draft6_comprehension.report.md#L30) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 102, 168, 182.
* **Discrepancy Description:** The staff-choice example may fall outside the study window
* **Rationale:** The document does not explain how rounds relate to player turns or where round numbering begins for either starting year. If they advance together from round one, the named offer cannot appear within the observation window. That is an inference, not an established fact about the game. A new reader cannot determine whether this is a realistic example for the first study or only a candidate for later work.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [C4](draft6_comprehension.report.md#L38) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 62, 95, 166, 182, 187.
* **Discrepancy Description:** The aftermath decision requires a distinction between histories without specifying the histories
* **Rationale:** A change over time within one campaign and a difference between two campaign histories are different observations. It is unclear whether an attributable change in one campaign is sufficient to request the feasibility study, or whether the operator must already have found a comparable second history in the campaign record. The distinction determines whether the same evidence warrants a request or a stop.
* **AI Suggestion:** PROPOSE FIX · M8 applied.
* **Justification:** Before and after one battle may reflect unrelated costs and grants, not a different history.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Remove aftermath from the screen. Require two matched, observed histories for any later follow-up.

### [C5](draft6_comprehension.report.md#L46) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 166, 178, 188.
* **Discrepancy Description:** The linked-layout recommendation has no defined success rule
* **Rationale:** The linked layout is the ordinary comparator in the defined space test. The reader is not told whether to reverse the comparison, use a different criterion for the linked layout or treat an enjoyable linked replay as sufficient. It is also unclear whether a linked-only success ends the study with a stock recommendation or enters the no-signal branch.
* **AI Suggestion:** PROPOSE FIX · B1 applied.
* **Justification:** An unavailable comparison is not a negative, and a linked-only menu cannot establish preference.
* **Proposed Edit:** [Decision rules, lines 234–247](../../designs/strategy.md#L234-L247) — Replace competing fallbacks with one contrast per screen. Require two intact pairs; distinguish preference for either layout from access. Give every result one disposition.

### [C6](draft6_comprehension.report.md#L54) · `comprehension` · Severity: Major

* **Affected Scope:** draft lines 123, 130–133, 157, 186.
* **Discrepancy Description:** Two mandatory service prerequisites assume local knowledge
* **Rationale:** A new operator cannot tell what these names denote in this environment, why their states matter to the study or what independent confirmation would satisfy the requirement. The prohibition on changing services is clear; the missing information concerns recognising and confirming the prerequisite, not operating the services.
* **AI Suggestion:** PROPOSE FIX · M7 applied.
* **Justification:** A copied executable does not establish isolation and a changed build can invalidate all comparisons.
* **Proposed Edit:** [Access and interruption, lines 187–191](../../designs/strategy.md#L187-L191) — Require session confirmation for the exact private build and services; specify overrides, interrupt handling and evidence retention.

### [D1](draft7_design_critic.report.md#L13) · `design_critic` · Severity: Major

* **Affected Scope:** draft lines 17–24, 34, 58–62, 88–91, 108.
* **Discrepancy Description:** The owner's diagnosis is already narrower than the study assumes
* **Rationale:** An enjoyable individual battle does not contradict the owner's diagnosis. The player might enjoy a defence, even repeatedly, while finding that the game offers too few substantially different problems across battles. Indeed, the account summarised at line 17 illustrates that distinction.
* **AI Suggestion:** PROPOSE FIX · M1 applied.
* **Justification:** The missing information is which tactical choice has gone stale, not whether the owner wants more reasons to repeat it.
* **Proposed Edit:** [The Problem, lines 15–34](../../designs/strategy.md#L15-L34) — Open with the owner’s answer. Separate regional orders from local objectives; move campaign-only work below in-battle changes.

### [D2](draft7_design_critic.report.md#L27) · `design_critic` · Severity: Major

* **Affected Scope:** draft lines 9–11, 23–26, 46–56, 80, 88–90, 100, 125.
* **Discrepancy Description:** The replay test can reward two different but equally solved routines
* **Rationale:** Consider a player who learns to make commitment A after contact on the linked layout and commitment B after contact on the split layout. Each is costly, each displaces an alternative, and the player willingly repeats both. The proposed comparison can register a positive result even if each layout has exactly one reliable solution once learned.
* **AI Suggestion:** PROPOSE FIX · M3 applied.
* **Justification:** Two rehearsed routines show breadth at best. An anticipated trade-off can still be interesting.
* **Proposed Edit:** [What counts as an improvement, lines 36–40](../../designs/strategy.md#L36-L40) — Require a decision with a cost and a reason for preferring the replay. Separate between-field breadth, within-field reversal and surprise.

### [D3](draft7_design_critic.report.md#L46) · `design_critic` · Severity: Major

* **Affected Scope:** draft lines 52–56, 80, 90, 93, 108, 143.
* **Discrepancy Description:** The responsibility experiment does not isolate the proposed change of role
* **Rationale:** A voluntary obligation from the outset tests whether an additional constraint makes ordinary defence more interesting. It does not establish whether a transition from success to consolidation makes a previously familiar attack interesting.
* **AI Suggestion:** PROPOSE FIX · M6 applied.
* **Justification:** Protecting a point from the start cannot demonstrate a change of role after success. Interesting play need not end in success.
* **Proposed Edit:** [Objective comparison, lines 208–214](../../designs/strategy.md#L208-L214) — Separate an attack transition from simultaneous defence. Specify onset, conflict, loss, unknowns and carry-over for each.

### [S1](draft7_structural.report.md#L40) · `structural` · Severity: Major

* **Affected Scope:** draft lines 13–24, 32–36, 88–90, 108.
* **Discrepancy Description:** The established player problem is still presented as an unresolved diagnostic question
* **Rationale:** The narrower question about the timing of predictability in two remembered battles may genuinely remain unanswered. That is distinct from the broader question of which experience the owner wants improved, which the baseline answers.
* **AI Suggestion:** PROPOSE FIX · M1 applied.
* **Justification:** The missing information is which tactical choice has gone stale, not whether the owner wants more reasons to repeat it.
* **Proposed Edit:** [The Problem, lines 15–34](../../designs/strategy.md#L15-L34) — Open with the owner’s answer. Separate regional orders from local objectives; move campaign-only work below in-battle changes.

### [F1](draft7_style.report.md#L14) · `style` · Severity: Major

* **Affected Scope:** draft lines 17, 23, 34 and 90.
* **Discrepancy Description:** The owner's stated diagnosis is presented as unresolved
* **Rationale:** The specific timing of predictability in two remembered battles may remain unknown. The broader diagnosis does not. The draft does not distinguish these two levels of uncertainty, leaving readers to infer that tactical repetition and unsatisfying campaign consequences have equal support as explanations of the owner's complaint.
* **AI Suggestion:** PROPOSE FIX · M1 applied.
* **Justification:** The missing information is which tactical choice has gone stale, not whether the owner wants more reasons to repeat it.
* **Proposed Edit:** [The Problem, lines 15–34](../../designs/strategy.md#L15-L34) — Open with the owner’s answer. Separate regional orders from local objectives; move campaign-only work below in-battle changes.

### [F2](draft7_style.report.md#L24) · `style` · Severity: Major

* **Affected Scope:** draft lines 9, 35, 46–56, 76–80, 89–90, 100 and 108.
* **Discrepancy Description:** The same experimental variables acquire several names
* **Rationale:** A reader must reconstruct which terms identify experimental variables, which describe the intended player experience, and which denote subsequent implementation routes. In particular, “relief” does not by itself communicate the continuous-possession condition defined at lines 54–56.
* **AI Suggestion:** PROPOSE FIX · M10 applied.
* **Justification:** Stable terms prevent a voluntary constraint from becoming an implied engine feature.
* **Proposed Edit:** [Technical Plan, lines 70–85](../../designs/strategy.md#L70-L85) — Use objective and layout throughout. Define the Belgian packages and separate unmodified intentions from scripted goals.

### [F3](draft7_style.report.md#L34) · `style` · Severity: Major

* **Affected Scope:** draft lines 19; related lines 92 and 104.
* **Discrepancy Description:** An existing AI capability is stated as observed behaviour
* **Rationale:** The declarative wording collapses a reachable selection path into an established occurrence. The subsequent qualification concerning observed frequencies does not fully correct that distinction: whether something occurred and how frequently it occurred are separate claims.
* **AI Suggestion:** PROPOSE FIX · M11 applied.
* **Justification:** The source is static; a choice, its execution and an arrival are different observations.
* **Proposed Edit:** [Enemy behaviour, lines 131–137](../../designs/strategy.md#L131-L137) — State what selection can do, not what it did. Separate observed arrivals from proof of a repeated decision.

### [R1](draft8_zoom_out.report.md#L34) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 9, 17, 23–26, 34, 48–56, 88–93, 168–180, 186–188.
* **Discrepancy Description:** The battle-first strategy still lacks a role-matched diagnosis
* **Rationale:** A player could find assaults repetitive and defence already excellent. Both proposed tactical comparisons could succeed for that player while leaving the original problem untouched.
* **AI Suggestion:** PROPOSE FIX · M2 applied.
* **Justification:** A fresh defence says nothing about a repetitive attack. A known stock alternative is a possible recommendation.
* **Proposed Edit:** [Choose the comparison, lines 193–198](../../designs/strategy.md#L193-L198) — Lock faction, role and missing decision before testing. Select one relevant comparison or stop; do not generalise defence to attack.

### [R2](draft8_zoom_out.report.md#L63) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 9–11, 23–25, 42–50, 162–172, 178–180, 188.
* **Discrepancy Description:** The success rule measures revision more reliably than improvement
* **Rationale:** The owner's clarification makes a demanding tactical test appropriate. It does not establish that tactical depth requires surprise.
* **AI Suggestion:** PROPOSE FIX · M3 applied.
* **Justification:** Two rehearsed routines show breadth at best. An anticipated trade-off can still be interesting.
* **Proposed Edit:** [What counts as an improvement, lines 36–40](../../designs/strategy.md#L36-L40) — Require a decision with a cost and a reason for preferring the replay. Separate between-field breadth, within-field reversal and surprise.

### [R3](draft8_zoom_out.report.md#L99) · `zoom_out` · Severity: Major

* **Affected Scope:** draft lines 26, 84–90, 125, 145–168, 174–191.
* **Discrepancy Description:** The first decision still carries the cost of a validation programme
* **Rationale:** The design has not sufficiently separated discovering a promising direction from establishing that a change is safe across the game.
* **AI Suggestion:** PROPOSE FIX · M4 applied.
* **Justification:** The full 21 encounters could introduce fatigue before identifying a worthwhile contrast.
* **Proposed Edit:** [Detailed Implementation Plan, lines 183–198](../../designs/strategy.md#L183-L198) — Replace four starts, mandatory Verdun and two series with one short screen. Reserve broad checks for an actual candidate.

### [I3](draft9_implementation_readiness.report.md#L43) · `implementation_readiness` · Severity: Major

* **Affected Scope:** draft lines 162–170, 172–174, 184.
* **Discrepancy Description:** Campaign forecast collection cannot support the required classification consistently
* **Rationale:** A forecast first elicited before deployment does not establish what the player predicted before accepting the battle. A player may revise twice after the first unexpected event, making the distinction between a settled later forecast and `unsettled` dependent on what the observer chooses to record. Treating the first battle as retrospective once overall versus once per campaign also changes the prospective sample and potentially the route.
* **AI Suggestion:** PROPOSE FIX · M5 applied.
* **Justification:** A forecast cannot be backdated. Multiple revisions do not identify a unique earlier moment of certainty.
* **Proposed Edit:** [Collect the evidence in order, lines 200–206](../../designs/strategy.md#L200-L206) — Remove earliest-stable-forecast classification. Record only prospective plans at defined checkpoints and separate revisions from depth.

### [I4](draft9_implementation_readiness.report.md#L54) · `implementation_readiness` · Severity: Major

* **Affected Scope:** draft lines 164–174, 182–188.
* **Discrepancy Description:** Campaign routing depends on uncollected or undefined classifications
* **Rationale:** Two operators could interpret the same positive replay answer and complaint about repeated battles with little lasting effect differently: one could enter the aftermath route, while the other could run the layout and responsibility contrasts. Even after routing to 3B, a single recorded balance change does not determine which distinction between histories is required for the feasibility request.
* **AI Suggestion:** PROPOSE FIX · M2 applied.
* **Justification:** A fresh defence says nothing about a repetitive attack. A known stock alternative is a possible recommendation.
* **Proposed Edit:** [Choose the comparison, lines 193–198](../../designs/strategy.md#L193-L198) — Lock faction, role and missing decision before testing. Select one relevant comparison or stop; do not generalise defence to attack.

### [I5](draft9_implementation_readiness.report.md#L65) · `implementation_readiness` · Severity: Major

* **Affected Scope:** draft lines 155, 163, 166, 176–180, 186–191.
* **Discrepancy Description:** Comparison invalidation and early termination are not specified at the series level
* **Rationale:** If the first S attempt is interrupted before meaningful exposure but the second S and final L are usable, the operator must decide whether the second S qualifies as a repeat. If an opponent remains inactive, different observers can classify the same run as stalled, inconclusive or a valid defence. These choices determine whether a contrast can advance.
* **AI Suggestion:** PROPOSE FIX · M9 applied.
* **Justification:** Inaction alone cannot distinguish waiting, movement failure and a bad decision. A partial attempt is not a repeat.
* **Proposed Edit:** [Exposure and status, lines 220–232](../../designs/strategy.md#L220-L232) — Define control visibility, observable failure, exposure, status precedence, pair invalidation and no retries.

### [I6](draft9_implementation_readiness.report.md#L78) · `implementation_readiness` · Severity: Major

* **Affected Scope:** draft lines 164–166, 180, 188, 191.
* **Discrepancy Description:** The responsibility screening rule does not resolve missing conflict or failed duty
* **Rationale:** A player may make a qualifying costly revision to defend the designated point, lose it, recapture it and enthusiastically request another attempt. The duty is unambiguously failed, but the responsibility disposition is not. A similar problem occurs when the player sacrifices an alternative in anticipation of a threat that never materialises.
* **AI Suggestion:** PROPOSE FIX · M6 applied.
* **Justification:** Protecting a point from the start cannot demonstrate a change of role after success. Interesting play need not end in success.
* **Proposed Edit:** [Objective comparison, lines 208–214](../../designs/strategy.md#L208-L214) — Separate an attack transition from simultaneous defence. Specify onset, conflict, loss, unknowns and carry-over for each.

### [I7](draft9_implementation_readiness.report.md#L89) · `implementation_readiness` · Severity: Major

* **Affected Scope:** draft lines 147, 151, 155–157, 163, 184–191.
* **Discrepancy Description:** The safety gate lacks an explicit mid-study abort and evidence-retention procedure
* **Rationale:** The operator lacks a prescribed checkpoint for revalidating conditions between sessions and a rule for whether earlier observations remain admissible after a safety interruption. The record could consequently contain usable-looking partial evidence without a consistent disposition.
* **AI Suggestion:** PROPOSE FIX · M7 applied.
* **Justification:** A copied executable does not establish isolation and a changed build can invalidate all comparisons.
* **Proposed Edit:** [Access and interruption, lines 187–191](../../designs/strategy.md#L187-L191) — Require session confirmation for the exact private build and services; specify overrides, interrupt handling and evidence retention.

### [K1](draft9_codebase_details.report.md#L19) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 155–157, 176, 182.
* **Discrepancy Description:** The study records the build but does not gate build-dependent assumptions
* **Rationale:** A fresh operator must decide whether to accept version drift, discard earlier groups or continue using potentially stale identifiers. Recording a version does not resolve that decision.
* **AI Suggestion:** PROPOSE FIX · M7 applied.
* **Justification:** A copied executable does not establish isolation and a changed build can invalidate all comparisons.
* **Proposed Edit:** [Access and interruption, lines 187–191](../../designs/strategy.md#L187-L191) — Require session confirmation for the exact private build and services; specify overrides, interrupt handling and evidence retention.

### [K2](draft9_codebase_details.report.md#L31) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 162–166, 168–170, 184.
* **Discrepancy Description:** The forecast collection procedure cannot support all forecast classifications
* **Rationale:** An operator cannot reliably reconstruct the earliest stable forecast stage from those observations. A prediction first recorded at deployment cannot establish whether it was already settled when choosing battle. Similarly, a later revision can invalidate an apparently stable contact forecast.
* **AI Suggestion:** PROPOSE FIX · M5 applied.
* **Justification:** A forecast cannot be backdated. Multiple revisions do not identify a unique earlier moment of certainty.
* **Proposed Edit:** [Collect the evidence in order, lines 200–206](../../designs/strategy.md#L200-L206) — Remove earliest-stable-forecast classification. Record only prospective plans at defined checkpoints and separate revisions from depth.

### [K3](draft9_codebase_details.report.md#L43) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 155, 163, 176–180, 186–188.
* **Discrepancy Description:** The layout comparison lacks an executable control-validity and failure classification rule
* **Rationale:** The same observation could be classified as a rejected layout, an invalid comparison or an inconclusive encounter. These classifications have different consequences for the space signal and subsequent responsibility test. The static study supplies no runtime diagnostic that resolves them automatically.
* **AI Suggestion:** PROPOSE FIX · M9 applied.
* **Justification:** Inaction alone cannot distinguish waiting, movement failure and a bad decision. A partial attempt is not a repeat.
* **Proposed Edit:** [Exposure and status, lines 220–232](../../designs/strategy.md#L220-L232) — Define control visibility, observable failure, exposure, status precedence, pair invalidation and no retries.

### [K4](draft9_codebase_details.report.md#L60) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 159–164, 168–174, 182, 187.
* **Discrepancy Description:** The aftermath branch requires prospective evidence that the earlier phase does not collect
* **Rationale:** The branch is selected after the relevant decision may already have occurred. The operator cannot retrospectively produce an independent pre-selection forecast. This is particularly consequential because the short observation window and conditional scheduler make the opportunity scarce.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [K5](draft9_codebase_details.report.md#L72) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 164, 168, 182, 187.
* **Discrepancy Description:** The aftermath decision requires a comparison between histories without defining the comparator
* **Rationale:** A before/after change in one campaign is not necessarily a distinction between histories. Operators could independently choose another campaign, another front, a return visit or a hypothetical alternative. Those choices support materially different conclusions.
* **AI Suggestion:** PROPOSE FIX · M8 applied.
* **Justification:** Before and after one battle may reflect unrelated costs and grants, not a different history.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Remove aftermath from the screen. Require two matched, observed histories for any later follow-up.

### [K6](draft9_codebase_details.report.md#L84) · `codebase_details` · Severity: Major

* **Affected Scope:** draft lines 166, 176–180, 184–191.
* **Discrepancy Description:** The final routing rules do not fully resolve missing, negative and linked-only results
* **Rationale:** A missing comparison is not a measured negative. Depending on how the operator interprets “first applicable rule,” partial evidence could prematurely stop the study, suppress a valid independent result or advance another investigation by treating missing evidence as failure.
* **AI Suggestion:** PROPOSE FIX · B1 applied.
* **Justification:** An unavailable comparison is not a negative, and a linked-only menu cannot establish preference.
* **Proposed Edit:** [Decision rules, lines 234–247](../../designs/strategy.md#L234-L247) — Replace competing fallbacks with one contrast per screen. Require two intact pairs; distinguish preference for either layout from access. Give every result one disposition.

### [P1](draft9_style.report.md#L11) · `style` · Severity: Major

* **Affected Scope:** draft lines 162–163, 170, 184.
* **Discrepancy Description:** Forecast collection and classification use different observation points
* **Rationale:** The classification vocabulary is more precise than the collection instructions. An operator cannot reliably distinguish a forecast made before choosing battle from one made before deployment using the specified prompts alone. It is also unclear when a revision belongs to “later” rather than `unsettled`, given that the classification already asks when the prediction held through the remainder.
* **AI Suggestion:** PROPOSE FIX · M5 applied.
* **Justification:** A forecast cannot be backdated. Multiple revisions do not identify a unique earlier moment of certainty.
* **Proposed Edit:** [Collect the evidence in order, lines 200–206](../../designs/strategy.md#L200-L206) — Remove earliest-stable-forecast classification. Record only prospective plans at defined checkpoints and separate revisions from depth.

### [P2](draft9_style.report.md#L21) · `style` · Severity: Major

* **Affected Scope:** draft lines 162–164, 168, 174, 182.
* **Discrepancy Description:** Step 3B introduces a prospective requirement after the observation window
* **Rationale:** The instruction arrives after the operator has completed the campaign observations and chosen the aftermath route. A reader following execution order could encounter an eligible offer without recording the evidence subsequently required. The resulting omission is not equivalent to an offer being `absent`.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [P3](draft9_style.report.md#L31) · `style` · Severity: Major

* **Affected Scope:** draft lines 176–180, 186, 188.
* **Discrepancy Description:** “If L alone works” has no single operational meaning
* **Rationale:** “Works” could mean that L is accessible, that the opponent functions on it, or that L produces the desired player response. These are different observations with different implications. In particular, accessibility of L alone does not establish its comparative merits. The static evidence in `docs/03-code-study.md`, line 143, explicitly distinguishes the existence of the definitions from menu visibility and connectivity.
* **AI Suggestion:** PROPOSE FIX · B1 applied.
* **Justification:** An unavailable comparison is not a negative, and a linked-only menu cannot establish preference.
* **Proposed Edit:** [Decision rules, lines 234–247](../../designs/strategy.md#L234-L247) — Replace competing fallbacks with one contrast per screen. Require two intact pairs; distinguish preference for either layout from access. Give every result one disposition.

### [P4](draft9_style.report.md#L41) · `style` · Severity: Major

* **Affected Scope:** draft lines 184–189.
* **Discrepancy Description:** The decision list mixes precedence rules with unconditional reporting duties
* **Rationale:** Under a literal first-match reading, an operator who reaches a decision in items 1–3 never reaches item 4. The same list also places “Missing controls → no claim for that contrast” alongside study-wide stops, although line 176 explicitly allows another contrast to proceed independently.
* **AI Suggestion:** PROPOSE FIX · M12 applied.
* **Justification:** A first-match rule must not bypass disclosure of contrary evidence.
* **Proposed Edit:** [Always report, lines 249–253](../../designs/strategy.md#L249-L253) — Separate the single disposition from reporting, include rival explanations and require an audit of skipped or conflicting cases.

### [P5](draft9_style.report.md#L51) · `style` · Severity: Major

* **Affected Scope:** draft lines 155, 166, 178, 180, 184, 188.
* **Discrepancy Description:** The reporting vocabulary does not cover all stated comparison outcomes consistently
* **Rationale:** The text does not explicitly map the additional outcome terms to the reporting codes or distinguish an unavailable verdict from an observed negative signal at the final routing point. An operator could reasonably classify an inconclusive encounter as either `U` or `invalid`, or treat two unavailable comparisons as yielding no signal. That undermines the distinction the record format expressly intends to preserve at line 151.
* **AI Suggestion:** PROPOSE FIX · M9 applied.
* **Justification:** Inaction alone cannot distinguish waiting, movement failure and a bad decision. A partial attempt is not a repeat.
* **Proposed Edit:** [Exposure and status, lines 220–232](../../designs/strategy.md#L220-L232) — Define control visibility, observable failure, exposure, status precedence, pair invalidation and no retries.

### [Z4](draft5_zoom_out.report.md#L83) · `zoom_out` · Severity: Nit

* **Affected Scope:** draft lines 35, 54–56, 80, 176–180, 186.
* **Discrepancy Description:** The responsibility experiment unnecessarily depends on one specific layout
* **Rationale:** An access problem specific to one candidate can unnecessarily prevent testing an independent hypothesis. The design couples two questions that it otherwise makes an effort to separate.
* **AI Suggestion:** PROPOSE FIX · N1 applied.
* **Justification:** Only the layout comparison requires both variants.
* **Proposed Edit:** [Objective comparison, lines 208–210](../../designs/strategy.md#L208-L210) — Allow an independently identifiable fixed field for the objective comparison, without drawing Belgian conclusions.

### [Z5](draft5_zoom_out.report.md#L95) · `zoom_out` · Severity: Nit

* **Affected Scope:** draft lines 58–62, 91, 102, 182, 187.
* **Discrepancy Description:** An unrelated staff choice can divert an aftermath investigation
* **Rationale:** A player can misunderstand that particular offer while independently caring about the lack of consequences from a successful battle. Improving the offer's description might be useful, but it would not necessarily address the reason the player entered the aftermath route.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [C7](draft6_comprehension.report.md#L62) · `comprehension` · Severity: Nit

* **Affected Scope:** draft lines 155, 162, 168, 172–174.
* **Discrepancy Description:** The unit of the retrospective exclusion is ambiguous
* **Rationale:** “First” could mean once for the entire study or once per fresh campaign. With at most three manual battles in each campaign, the difference materially affects the available observations. State which sequence resets the exclusion.
* **AI Suggestion:** PROPOSE FIX · M5 applied.
* **Justification:** A forecast cannot be backdated. Multiple revisions do not identify a unique earlier moment of certainty.
* **Proposed Edit:** [Collect the evidence in order, lines 200–206](../../designs/strategy.md#L200-L206) — Remove earliest-stable-forecast classification. Record only prospective plans at defined checkpoints and separate revisions from depth.

### [C8](draft6_comprehension.report.md#L70) · `comprehension` · Severity: Nit

* **Affected Scope:** draft lines 80, 168.
* **Discrepancy Description:** The Verdun transition is described differently in the feature and the plan
* **Rationale:** The first description suggests that retaining the first point and pursuing the second become responsibilities together. The second suggests an intervening holding phase. A reader cannot tell whether the operator should stop when the first point is taken or wait for a subsequent change in instructions.
* **AI Suggestion:** PROPOSE FIX · N5 applied.
* **Justification:** Holding one point precedes the additional demand. The example changes several variables.
* **Proposed Edit:** [Technical Plan, lines 70–85](../../designs/strategy.md#L70-L85) — Give Verdun’s four phases in sequence and omit it from mandatory screening.

### [C9](draft6_comprehension.report.md#L78) · `comprehension` · Severity: Nit

* **Affected Scope:** draft lines 184–189.
* **Discrepancy Description:** The final decision list mixes alternatives with a common reporting requirement
* **Rationale:** Read literally, selecting an earlier rule bypasses rule 4, including when recommending a follow-up. The wording of rule 4 suggests it may instead be intended for every decision. Separate it from the alternative branches if it is a common reporting requirement.
* **AI Suggestion:** PROPOSE FIX · M12 applied.
* **Justification:** A first-match rule must not bypass disclosure of contrary evidence.
* **Proposed Edit:** [Always report, lines 249–253](../../designs/strategy.md#L249-L253) — Separate the single disposition from reporting, include rival explanations and require an audit of skipped or conflicting cases.

### [D4](draft7_design_critic.report.md#L62) · `design_critic` · Severity: Nit

* **Affected Scope:** draft lines 95, 106, 139, 142.
* **Discrepancy Description:** The later stopping example establishes scarcity, not necessarily a reason to stop fighting
* **Rationale:** Two strategic expenditures can compete without either being affected by the player's decision to end or continue a battle. Demonstrating that only one is affordable would establish a strategic allocation dilemma, but not the advertised stopping dilemma.
* **AI Suggestion:** PROPOSE FIX · N6 applied.
* **Justification:** A stopping incentive needs a link from marginal battle cost to the later option.
* **Proposed Edit:** [Campaign work comes last, lines 139–143](../../designs/strategy.md#L139-L143) — Do not equate competing strategic expenditures with an incentive to end a battle.

### [D5](draft7_design_critic.report.md#L76) · `design_critic` · Severity: Nit

* **Affected Scope:** draft lines 84–85, 91, 100, 108, 124–126.
* **Discrepancy Description:** Relative effort obscures the cost of validating the first campaign change
* **Rationale:** A bounded XML change could reasonably be M to author. The cost of establishing that it behaves safely across the stated conditions is less clearly bounded. In particular, a clean comparison against ordinary random campaign assignment may require more repeated play than proving that the intended instance loaded.
* **AI Suggestion:** PROPOSE FIX · N4 applied.
* **Justification:** A small change can require a large verification effort, especially on persistent fronts.
* **Proposed Edit:** [Ranked roadmap, lines 87–103](../../designs/strategy.md#L87-L103) — Give each roadmap candidate its own test. Distinguish pilot and validation cost and pin configuration per run.

### [S2](draft7_structural.report.md#L60) · `structural` · Severity: Nit

* **Affected Scope:** draft lines 121–143, particularly headings at 128 and 135.
* **Discrepancy Description:** Resources and future directions are nested under non-functional requirements
* **Rationale:** The heading levels are syntactically valid, but their semantic hierarchy is misleading. Neither the bibliography nor the future feature concepts are subordinate requirements concerning privacy, compatibility, balance or performance. In particular, placing deferred concepts inside the requirements section obscures the distinction between constraints that apply now and possibilities that require later evaluation.
* **AI Suggestion:** PROPOSE FIX · N2 applied.
* **Justification:** The reader can distinguish constraints, options and actual commitments.
* **Proposed Edit:** [Alternatives Considered, lines 150–181](../../designs/strategy.md#L150-L181) — Promote resources and future options, put author attribution once and lead with decisions rather than lists of titles.

### [F4](draft7_style.report.md#L46) · `style` · Severity: Nit

* **Affected Scope:** draft lines 9.
* **Discrepancy Description:** The opening relies on an unsupported generalisation
* **Rationale:** The first phrase is promotional shorthand for an assumed effect of novelty. The second equates predictable play with an absence of thought, although a player may anticipate the outcome while still making difficult decisions. Neither formulation is as precise as the later commitment-and-alternative test.
* **AI Suggestion:** PROPOSE FIX · N3 applied.
* **Justification:** Shorter labels can change what a count appears to measure. The player judges preference, not the observer.
* **Proposed Edit:** [The Problem, lines 15–27](../../designs/strategy.md#L15-L27) — Use the original category names and frame novelty as a hypothesis. Use recorded judgements and observable costs.

### [F5](draft7_style.report.md#L57) · `style` · Severity: Nit

* **Affected Scope:** draft lines 17.
* **Discrepancy Description:** The evidence summary narrows two category labels
* **Rationale:** The counts agree, but the shortened descriptions can imply narrower coding criteria than were used. For example, the convenience category includes a request to save setup (`docs/02-design-strategy.md:117,148`).
* **AI Suggestion:** PROPOSE FIX · N3 applied.
* **Justification:** Shorter labels can change what a count appears to measure. The player judges preference, not the observer.
* **Proposed Edit:** [The Problem, lines 15–27](../../designs/strategy.md#L15-L27) — Use the original category names and frame novelty as a hypothesis. Use recorded judgements and observable costs.

### [F6](draft7_style.report.md#L68) · `style` · Severity: Nit

* **Affected Scope:** draft lines 24–25, 50, 62, 88–90 and 104.
* **Discrepancy Description:** Several success criteria use subjective intensifiers instead of their available definitions
* **Rationale:** Some evaluative language is appropriate for a study of player preference. These adjectives, however, do not consistently distinguish the player's reported judgement from the observer's acceptance criterion. “Modest” and “competitive” at line 104 also leave the intended selection boundary unclear.
* **AI Suggestion:** PROPOSE FIX · M3 applied.
* **Justification:** Two rehearsed routines show breadth at best. An anticipated trade-off can still be interesting.
* **Proposed Edit:** [What counts as an improvement, lines 36–40](../../designs/strategy.md#L36-L40) — Require a decision with a cost and a reason for preferring the replay. Separate between-field breadth, within-field reversal and surprise.

### [F7](draft7_style.report.md#L79) · `style` · Severity: Nit

* **Affected Scope:** draft lines 90–91.
* **Discrepancy Description:** Two roadmap rows combine unrelated decisions under a single rank
* **Rationale:** In a table intended for comparison, the reader has to determine which intervention, risk and stopping condition belong together. “Either result” at line 91 is particularly ambiguous until the reader reaches the two possible staff-choice outcomes at line 102.
* **AI Suggestion:** PROPOSE FIX · N4 applied.
* **Justification:** A small change can require a large verification effort, especially on persistent fronts.
* **Proposed Edit:** [Ranked roadmap, lines 87–103](../../designs/strategy.md#L87-L103) — Give each roadmap candidate its own test. Distinguish pilot and validation cost and pin configuration per run.

### [F8](draft7_style.report.md#L90) · `style` · Severity: Nit

* **Affected Scope:** draft lines 112–119.
* **Discrepancy Description:** The alternatives table repeatedly announces its own disposition
* **Rationale:** Repeating authorship throughout the table adds no distinction between alternatives. It also makes immediate rejection, provisional deferral and retention as a possible eventual outcome harder to distinguish at a glance.
* **AI Suggestion:** PROPOSE FIX · N2 applied.
* **Justification:** The reader can distinguish constraints, options and actual commitments.
* **Proposed Edit:** [Alternatives Considered, lines 150–181](../../designs/strategy.md#L150-L181) — Promote resources and future options, put author attribution once and lead with decisions rather than lists of titles.

### [F9](draft7_style.report.md#L101) · `style` · Severity: Nit

* **Affected Scope:** draft lines 91, 100, 124–125.
* **Discrepancy Description:** Compatibility scope is ambiguous across experiments
* **Rationale:** The intended restriction appears to be that a campaign remains tied to its configuration, not that the entire investigation uses one campaign. That interpretation is inferential because the opening fragment does not state the unit to which “one” applies.
* **AI Suggestion:** PROPOSE FIX · N4 applied.
* **Justification:** A small change can require a large verification effort, especially on persistent fronts.
* **Proposed Edit:** [Ranked roadmap, lines 87–103](../../designs/strategy.md#L87-L103) — Give each roadmap candidate its own test. Distinguish pilot and validation cost and pin configuration per run.

### [F10](draft7_style.report.md#L112) · `style` · Severity: Nit

* **Affected Scope:** draft lines 139–143.
* **Discrepancy Description:** The future-improvement descriptions repeat attribution at the expense of the proposed decision
* **Rationale:** The repeated “Combine” or “Borrow” construction makes the section read partly as a catalogue of influences. Phrases such as “commitment across layers,” “future cost” and “situational choices” are too compressed to explain the borrowing independently. The concrete player decisions and rejection tests later in each entry carry more information.
* **AI Suggestion:** PROPOSE FIX · N2 applied.
* **Justification:** The reader can distinguish constraints, options and actual commitments.
* **Proposed Edit:** [Alternatives Considered, lines 150–181](../../designs/strategy.md#L150-L181) — Promote resources and future options, put author attribution once and lead with decisions rather than lists of titles.

### [R4](draft8_zoom_out.report.md#L131) · `zoom_out` · Severity: Nit

* **Affected Scope:** draft lines 35, 54–56, 80, 176–180, 186.
* **Discrepancy Description:** The responsibility comparison remains unnecessarily coupled to Belgian layout access
* **Rationale:** The responsibility hypothesis requires a stable, identifiable field with observable ownership and competing commitments. It does not inherently require the particular terrain used to investigate layout differences.
* **AI Suggestion:** PROPOSE FIX · N1 applied.
* **Justification:** Only the layout comparison requires both variants.
* **Proposed Edit:** [Objective comparison, lines 208–210](../../designs/strategy.md#L208-L210) — Allow an independently identifiable fixed field for the objective comparison, without drawing Belgian conclusions.

### [R5](draft8_zoom_out.report.md#L147) · `zoom_out` · Severity: Nit

* **Affected Scope:** draft lines 58–62, 91, 102, 182, 187.
* **Discrepancy Description:** Staff-choice comprehension remains a possible distraction from battle consequences
* **Rationale:** A player can misunderstand a staff offer and independently feel that a successful battle produced no worthwhile consequence. Correcting the former does not necessarily address the latter.
* **AI Suggestion:** PROPOSE FIX · B2 applied.
* **Justification:** A scheduled offer is neither needed to judge tactics nor guaranteed within a short window. No retrospective answer can replace a forecast.
* **Proposed Edit:** [Campaign work comes last, lines 139–148](../../designs/strategy.md#L139-L148) — Delete step 3B and staff evidence from screening. Confine any prospective offer record to a separately commissioned clarity question.

### [P6](draft9_style.report.md#L61) · `style` · Severity: Nit

* **Affected Scope:** draft lines 164, 172, 174, 182, 187.
* **Discrepancy Description:** Subjective decision terms are disconnected from the recorded answers
* **Rationale:** These expressions shift between the player's reported judgement and the operator's interpretation. “An engaging fight” in particular is not explicitly tied to the recorded replay answer or another stated player assessment. A reader must infer whether these are equivalent criteria.
* **AI Suggestion:** PROPOSE FIX · N3 applied.
* **Justification:** Shorter labels can change what a count appears to measure. The player judges preference, not the observer.
* **Proposed Edit:** [The Problem, lines 15–27](../../designs/strategy.md#L15-L27) — Use the original category names and frame novelty as a hypothesis. Use recorded judgements and observable costs.

### [P7](draft9_style.report.md#L71) · `style` · Severity: Nit

* **Affected Scope:** draft lines 147, 151, 157, 189, 191.
* **Discrepancy Description:** The implementation boundary is repeated beyond its operational use
* **Rationale:** The access gate and follow-up restriction govern concrete decisions and should remain at those points. The final sentence of line 191 largely restates the established output and implementation boundary inside a paragraph otherwise devoted to checking the record. It adds no record-validation instruction.
* **AI Suggestion:** PROPOSE FIX · N7 applied.
* **Justification:** The output and access rules already state that boundary where it matters.
* **Proposed Edit:** [Always report, lines 249–253](../../designs/strategy.md#L249-L253) — End with record checks, not another exclusion of implementation work.
