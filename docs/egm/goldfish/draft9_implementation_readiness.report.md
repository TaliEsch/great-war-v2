
*2026-12-15T17:53:12.728Z openai/gpt-6.3-astra*

# Goldfish Review — Implementation Readiness

**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 145–193 inclusive  
**Standard:** Implementation Readiness Standard  
**Verdict:** **Not ready for execution.**

The draft defines a bounded, non-invasive study with a precise repository write boundary and several useful safeguards. However, a new operator cannot yet execute every evidence-collection step or derive a unique disposition from every permitted outcome without making independent methodological decisions.

The findings below distinguish what the specification establishes from situations inferred by walking through its rules. No runtime behaviour is assumed.

## Findings

### IR-01 — The final decision rules do not resolve incomplete comparisons or the linked-layout outcome

**Severity:** Blocker  
**Affected scope:** Lines 155, 166, 176–180, 184–191.

**Evidence:** The plan distinguishes unavailable, invalid, absent and unknown observations from usable observations. Line 178 separately instructs the operator to recommend the existing linked setup if L alone works. Lines 186–188 give precedence to missing controls, positive signals and then the absence of signals, but do not specify where the linked recommendation belongs or whether an inconclusive comparison counts as no signal.

**Execution consequence:** Consider a usable campaign baseline, an inaccessible S, a valid responsibility signal on L and two qualifying campaign defences. The operator must decide whether the missing-control rule terminates the decision, whether responsibility advances independently, and whether an unavailable comparison can ever contribute to the field-selection fallback.

A second ambiguity arises if both layouts are available, L appears successful, S produces no signal and responsibility succeeds. The linked recommendation and standalone mission request have no explicit precedence.

**Guidance:** Define a result for each contrast independently, distinguishing positive, valid negative and inconclusive outcomes. Specify what constitutes success for L itself, since the repeat-signal definition is written for a candidate against an ordinary case. Provide an exhaustive disposition table covering those results, the linked recommendation and the fallback. State which rules terminate the entire decision and which suppress only one contrast. Make line 189's reporting requirements unconditional.

### IR-02 — The aftermath route requires prospective evidence that the campaign phase does not instruct the operator to collect

**Severity:** Blocker  
**Affected scope:** Lines 159–168, 174, 182, 187.

**Evidence:** Step 3B must use the existing campaign record rather than start another campaign. It requires the actual staff-choice pane, both alternatives and an independently recorded prediction before selection. The common forecast fields concern battle demands and commitments, not staff-choice outcomes. Step 1 does not instruct the operator to interrupt an eligible offer for this prospective check or collect the restatement response.

The baseline establishes that scheduled hard choices can be scarce and are not guaranteed (`docs/03-code-study.md:38,136,146`).

**Execution consequence:** An operator following the phases in order can encounter and resolve a qualifying offer during step 1, then discover in step 3B that the indispensable prediction was never obtained. The evidence cannot be reconstructed retrospectively without violating the study's restrictions. This is different from an offer never appearing.

**Guidance:** Move the conditional collection instructions into step 1, irrespective of eventual routing. Specify the eligible offer population, selection order across campaigns, prediction fields, original wording assessment, timing and content limits of the plain restatement, post-restatement comprehension check and observed-result reconciliation. Distinguish an unencountered offer from an encountered offer with missing evidence.

### IR-03 — Campaign forecast collection cannot support the required classification consistently

**Severity:** Major  
**Affected scope:** Lines 162–170, 172–174, 184.

**Evidence:** Line 162 requires prospective questioning before deployment and at first observable contact. Line 170 requires classification beginning **before choosing battle**, then deployment, contact or later, based on whether both the demand and commitment held through the remainder. Line 163 requires the first unexpected event, but does not explicitly require subsequent forecast revisions to be recorded. The scope of the first unprompted campaign battle is also unspecified across four fresh starts.

**Execution consequence:** A forecast first elicited before deployment does not establish what the player predicted before accepting the battle. A player may revise twice after the first unexpected event, making the distinction between a settled later forecast and `unsettled` dependent on what the observer chooses to record. Treating the first battle as retrospective once overall versus once per campaign also changes the prospective sample and potentially the route.

**Guidance:** Define the retrospective exclusion once for the whole study or once per start. Specify each prospective observation checkpoint, including what to do when an earlier checkpoint is unavailable. Record successive changes to demand and commitment with their stage and reason. Define the final cutoff for `unsettled` and prohibit backdating a prediction from later recollection.

### IR-04 — Campaign routing depends on uncollected or undefined classifications

**Severity:** Major  
**Affected scope:** Lines 164–174, 182–188.

**Evidence:** The specified interview captures perceived predictability, sacrifice and willingness to replay. Routing additionally requires identifying progression as the *only* complaint, aftermath as the *only* dissatisfaction, an engaging fight, a stated unmet consequence and an observable distinction between histories. Apart from noting an aftermath complaint, the record does not prescribe how those classifications are elicited or established. Step 3B selects one battle with a recorded next turn but does not identify the second history or the comparison criterion.

**Execution consequence:** Two operators could interpret the same positive replay answer and complaint about repeated battles with little lasting effect differently: one could enter the aftermath route, while the other could run the layout and responsibility contrasts. Even after routing to 3B, a single recorded balance change does not determine which distinction between histories is required for the feasibility request.

**Guidance:** Define the eligible encounters and explicit evidence predicates for each route. Include a neutral dissatisfaction question, a rule for mixed complaints and contradictory answers, and the treatment of `unsure`. Specify which two recorded histories qualify, what observable difference must exist and what happens if only one qualifying history is available.

### IR-05 — Comparison invalidation and early termination are not specified at the series level

**Severity:** Major  
**Affected scope:** Lines 155, 163, 166, 176–180, 186–191.

**Evidence:** The layout series is L–S–S–L and the responsibility series is ordinary–relief–relief–ordinary. The plan prohibits silent rerolls, requires rejection for blocked routes or stalled opposition, and distinguishes unexplained lack of contact from rejection. It does not establish an observable stall criterion, the scope of rejection, or how an interrupted or invalid first pair affects the second exposure.

The baseline explicitly distinguishes failed movement, unavailable means and potentially rational waiting (`docs/03-code-study.md:100–103,126`). Static definitions do not establish connectivity or menu accessibility (`docs/03-code-study.md:143`).

**Execution consequence:** If the first S attempt is interrupted before meaningful exposure but the second S and final L are usable, the operator must decide whether the second S qualifies as a repeat. If an opponent remains inactive, different observers can classify the same run as stalled, inconclusive or a valid defence. These choices determine whether a contrast can advance.

**Guidance:** Define a qualifying exposure, minimum usable evidence per pair and series, observable rejection criteria, and the handling of insufficient evidence. For each interruption, mismatch, path failure and rejection, specify whether to stop that run, that layout, the whole contrast or the remaining study. State whether replacement attempts are prohibited or permitted under a fixed limit.

### IR-06 — The responsibility screening rule does not resolve missing conflict or failed duty

**Severity:** Major  
**Affected scope:** Lines 164–166, 180, 188, 191.

**Evidence:** Line 180 defines witnessed loss, observation gaps, absence of threat and carry-over contamination. It explicitly prohibits advancement after contamination, but does not say whether failed duty, unknown duty or an unthreatened point disqualifies a repeat signal. Line 166 defines that signal through revision, attribution, replay willingness and a different commitment, without requiring duty success.

**Execution consequence:** A player may make a qualifying costly revision to defend the designated point, lose it, recapture it and enthusiastically request another attempt. The duty is unambiguously failed, but the responsibility disposition is not. A similar problem occurs when the player sacrifices an alternative in anticipation of a threat that never materialises.

**Guidance:** Specify whether the screen measures the decision created by the responsibility independently of duty success. Explicitly map successful, failed, unknown and absent-conflict cases to signal eligibility. Define how to verify retention of the imposed intention in the final ordinary attempt without prompting it beforehand.

### IR-07 — The safety gate lacks an explicit mid-study abort and evidence-retention procedure

**Severity:** Major  
**Affected scope:** Lines 147, 151, 155–157, 163, 184–191.

**Evidence:** The initial gate correctly requires independent confirmation, prohibits environment setup and routes missing prerequisites to `blocked`. An early-ending run receives a row and reason. The draft does not explicitly specify the handling of a prerequisite that ceases to hold after observations have been collected, a runtime crash, or an unexpected request for real-profile or online access.

The baseline requires stopping when isolation or entitlement is uncertain and identifies crashes and real-profile dependence as trial stops (`docs/01-modding-map.md:48,107`; `docs/02-design-strategy.md:220`; `BRIEF.md:8–17`).

**Execution consequence:** The operator lacks a prescribed checkpoint for revalidating conditions between sessions and a rule for whether earlier observations remain admissible after a safety interruption. The record could consequently contain usable-looking partial evidence without a consistent disposition.

**Guidance:** Require revalidation before every runtime session and immediate termination upon loss or uncertainty of any mandatory safeguard. Define the status of the interrupted run and remaining groups, whether prior observations are retained for descriptive purposes only, and the disposition that overrides any earlier positive signal. Preserve the prohibition on investigating real user storage or repairing the environment within this study.

## Standard coverage

- **Target scope and file boundary:** Satisfied. Line 151 names the exact repository-relative output, the creation condition, existing-file stop, permitted content and commit boundary.
- **Phasing and checkpoints:** Substantially present. The numbered phases and bounded campaign sample are actionable, but prospective collection dependencies and interruption handling prevent reliable execution in the specified order.
- **Actionable steps:** Not satisfied. Several required classifications, eligibility decisions and disposition rules remain operator choices.
- **Verification plan:** Partially satisfied. Line 191 supplies useful concrete checks, particularly for initial safety failure, recapture, hidden ownership and simultaneous positive signals. It does not exercise the unresolved combinations identified above.
- **Build, migration and automated test requirements:** Not applicable to this human-authored, notes-only study. No implementation or runtime setup should be added merely to satisfy the standard.

## Minimum readiness recheck

Before approval, walk the revised rules through these additional hypothetical records:

1. S unavailable; L independently identified; responsibility succeeds.
2. L alone appears successful; responsibility also succeeds.
3. Both contrasts inconclusive; campaign evidence otherwise qualifies for a field-selection trace.
4. First candidate exposure interrupted; second exposure and matched ordinary case usable.
5. Qualifying staff offer encountered before the aftermath route is selected, with and without a recorded prediction.
6. Costly relief revision followed by duty failure, unknown ownership or no observed threat.
7. Multiple forecast revisions after contact, with no recorded pre-selection prediction.
8. Safety prerequisite lost after a positive comparison.

Each record should produce one prescribed disposition, an explicit account of unavailable evidence and no unauthorised recovery action.

**Final assessment:** The study is appropriately bounded, but its evidence dependencies and decision logic do not yet meet the zero-decision rule. Resolve those specification gaps before handing it to a new operator.
