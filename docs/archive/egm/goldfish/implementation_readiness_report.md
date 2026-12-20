## implementation_readiness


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

## codebase_details


*2026-12-15T17:53:15.401Z openai/gpt-6.3-astra*

# Codebase Details Goldfish — Stage 9

**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 145–193 inclusive  
**Standard:** Implementation Readiness Standard  
**Verdict:** Not implementation-ready. Six Major findings; no demonstrated Blockers.

## Evidence boundary

This review uses `docs/03-code-study.md` as the authorised source map, supplemented by the four other permitted baseline documents. The static study covers build `17044257` and expressly distinguishes authoring definitions from runtime behaviour. No proprietary source, runtime, feature-range material or additional reports were inspected.

The target specifies a human-operated research study, not a mod implementation. Its relevant implementation surfaces are the proposed Markdown record, observation protocol, comparison controls and decision rules. The absence of mod files, automated tests or runtime instrumentation is not a defect.

## Findings

### 1. Major — The study records the build but does not gate build-dependent assumptions

**Affected scope:** `docs/designs/strategy.md:155–157, 176, 182`

**Evidence:** `docs/03-code-study.md:3,9–11` confines its findings to build `17044257` and does not establish equivalence between the authoring export and runtime pack. `docs/01-modding-map.md:107` requires freezing the exact build and configuration.

The plan requires recording the build but supplies no disposition for a different build, an unverifiable build or a build change between groups. Its identification of the two skirmish definitions and the Central event window nevertheless relies on the studied build.

**Rationale:** A fresh operator must decide whether to accept version drift, discard earlier groups or continue using potentially stale identifiers. Recording a version does not resolve that decision.

**Required correction:** Specify the reference build, how its identity must be confirmed within the approved environment, and the disposition of mismatched, unknown or changed builds. Do not transfer static findings to another build without revalidation.

### 2. Major — The forecast collection procedure cannot support all forecast classifications

**Affected scope:** `docs/designs/strategy.md:162–166, 168–170, 184`

**Evidence:** Line 162 schedules prospective questioning before deployment and at first observable contact. Line 170 requires distinguishing predictions settled **before choosing battle**, at deployment, at contact or later. `docs/02-design-strategy.md:92,218` distinguishes pre-battle choice from subsequent tactical commitment.

The protocol never requires a contemporaneous forecast before deciding whether to fight. Nor does it require recording the revised demand and commitment at every subsequent change. Line 163 concentrates on the first unexpected event.

**Rationale:** An operator cannot reliably reconstruct the earliest stable forecast stage from those observations. A prediction first recorded at deployment cannot establish whether it was already settled when choosing battle. Similarly, a later revision can invalidate an apparently stable contact forecast.

**Required correction:** Define the observation checkpoints and fields for each forecast revision, including the pre-choice checkpoint where available. Specify how unavailable checkpoints, interrupted encounters and retrospective answers affect classification and eligibility. Define whether the unprompted exception applies once overall or once per campaign.

### 3. Major — The layout comparison lacks an executable control-validity and failure classification rule

**Affected scope:** `docs/designs/strategy.md:155, 163, 176–180, 186–188`

**Evidence:** `docs/03-code-study.md:143` confirms both skirmish definitions and their differing control objects, passability and template families. It explicitly does not establish menu visibility or AI connectivity. Lines 99–103 and 126 distinguish allocation constraints, delayed action, movement failure and rational waiting. Line 145 cautions against transferring campaign AI assumptions to other modes.

The plan correctly gates identification of L and S. It does not supply equivalent rules for:

- A required matching condition that is hidden rather than visibly different.
- Establishing that a route is blocked rather than merely unused.
- Distinguishing a stalled opponent from a deliberate wait or an unexplained lack of contact.
- Whether a detected failure invalidates one run, its matched pair or the entire layout series.

**Rationale:** The same observation could be classified as a rejected layout, an invalid comparison or an inconclusive encounter. These classifications have different consequences for the space signal and subsequent responsibility test. The static study supplies no runtime diagnostic that resolves them automatically.

**Required correction:** Define the minimum observable evidence for each rejection, the treatment of unknown control variables and the propagation of invalidity through the paired sequence. Where the permitted observation surface cannot distinguish causes, require an inconclusive result rather than a causal diagnosis.

### 4. Major — The aftermath branch requires prospective evidence that the earlier phase does not collect

**Affected scope:** `docs/designs/strategy.md:159–164, 168–174, 182, 187`

**Evidence:** `docs/03-code-study.md:33–38,136` establishes conditional scheduling, limited event slots and the Central choice's rounds 6–27 window. Line 146 identifies a discrepancy between the faction-labelled presentation fields and the intended recipient. `docs/01-modding-map.md:69` distinguishes event presentation, completion and expiration.

Step 3B explicitly reuses the completed campaign record without starting another campaign. It requires an independently recorded prediction before selecting a staff option, both alternatives, the actual pane, recipient, observed result and a comprehension check after a plain restatement. Step 1 provides no corresponding event observation procedure. Its normal entries cover battle forecasts, not strategic choice predictions.

**Rationale:** The branch is selected after the relevant decision may already have occurred. The operator cannot retrospectively produce an independent pre-selection forecast. This is particularly consequential because the short observation window and conditional scheduler make the opportunity scarce.

**Required correction:** Add a prospective event subrecord to step 1 for every qualifying opportunity, including a no-prompt-before-prediction sequence, both displayed alternatives, selected option, expected and observed recipient and ledger changes, and a defined restatement check. Distinguish an encountered but insufficiently recorded choice from an offer that never appeared.

### 5. Major — The aftermath decision requires a comparison between histories without defining the comparator

**Affected scope:** `docs/designs/strategy.md:164, 168, 182, 187`

**Evidence:** `docs/03-code-study.md:44–55,61–62,123` separates battle results, strategic writes, staged appearance and repeat-front persistence. Exact strategic writes and persistence semantics remain unverified. Lines 35 and 48 identify grants and other strategic effects that can confound a balance comparison.

Step 3B selects the first prospective manual battle with a recorded next turn. Step 4 then permits a feasibility request if there is an “observable distinction between histories.” The plan does not define the second history, its selection criteria or the minimum difference that qualifies.

**Rationale:** A before/after change in one campaign is not necessarily a distinction between histories. Operators could independently choose another campaign, another front, a return visit or a hypothetical alternative. Those choices support materially different conclusions.

**Required correction:** Define the two observable histories, matching requirements, permitted differences and required outcome evidence. If no qualifying counterpart exists within step 1, specify the missing-evidence disposition. Do not treat an imagined alternative outcome as an observed comparison.

### 6. Major — The final routing rules do not fully resolve missing, negative and linked-only results

**Affected scope:** `docs/designs/strategy.md:166, 176–180, 184–191`

**Evidence:** Line 176 expressly permits testing responsibility on independently identified L when the layout comparison is blocked. Line 178 recommends the existing linked setup if “L alone works.” Line 186 says missing controls permit no claim for that contrast; line 188 routes cases with no signal in either contrast toward a conditional field-selection trace. The static study establishes neither menu availability nor connectivity (`docs/03-code-study.md:143`).

The following outcomes lack a unique decision:

- L is identified, S is unavailable, and responsibility produces a valid repeat signal.
- Both comparisons are unavailable, but the campaign observations meet the field-selection condition.
- Both layouts are valid, only L produces an interesting decision, and responsibility produces no signal.

The repeat-signal definition also describes a candidate against its matched ordinary case without defining what constitutes a positive linked-only result.

**Rationale:** A missing comparison is not a measured negative. Depending on how the operator interprets “first applicable rule,” partial evidence could prematurely stop the study, suppress a valid independent result or advance another investigation by treating missing evidence as failure.

**Required correction:** Define per-contrast outcomes and explicit routing precedence for positive, measured-negative, unavailable, invalid and unknown results. Define the linked-only criterion and whether that recommendation terminates the decision. Add these mixed-outcome cases to the record checks.

## Verified references and correctly bounded assumptions

- **Repository write boundary — lines 149–151:** `docs/research/decision-trials.md` is explicitly marked Create, with a collision stop and no additional repository output. It is a proposed file, not a missing existing reference.
- **Private environment — lines 147, 157:** The runtime prerequisites respect `BRIEF.md:8–17` and `docs/01-modding-map.md:48,107`. Crucially, `docs/03-code-study.md:9` documents only a partial private copy. The plan correctly does not represent that copy as a complete runnable environment.
- **Campaign starts — line 168:** Both factions and both starting years are supported by `docs/03-code-study.md:15,90`. The later start is not merely a calendar change.
- **Historical Verdun — line 168:** The changing objective sequence and simultaneous resource, timer and opposition confounds are supported by `docs/03-code-study.md:145`. Runtime reachability of the transition remains conditional.
- **Skirmish definitions — line 176:** `FAR_20x25_MAP_03_V1` is linked and `FAR_20x25_MAP_03` is split, consistent with `docs/03-code-study.md:143`. The plan correctly refuses identification by visual resemblance alone.
- **Continuous ownership — line 180:** Separating witnessed control from settlement awards is justified by `docs/03-code-study.md:40,54`. The proposed duty is an observational instruction, not an asserted stock mission capability.
- **Central choice — line 182:** The `F2_03` identity, Central recipient and rounds 6–27 window agree with `docs/03-code-study.md:136,146`. The plan correctly avoids guaranteeing its appearance. The static study does not establish that the player-facing pane exposes its internal identifier or that every offer supports expiration or refusal.
- **Future implementation boundary — line 189:** Requiring broader campaign validation rather than treating one skirmish as rollout evidence is consistent with `docs/03-code-study.md:143–145`.

## Readiness assessment

The plan has a precise repository boundary, appropriate safety gates, a logical phase sequence and a defensible separation between static evidence and runtime proof. No cited existing file or documented identifier was demonstrated to be nonexistent or incorrectly mapped.

The remaining failures concern the **zero-decision rule**: an operator must still invent parts of the observation schedule, comparison validity criteria and final routing logic. These can be resolved within the proposed Markdown-only research protocol, without adding tooling, proprietary-source access or mod implementation.

## style


*2026-12-15T17:53:34.997Z openai/gpt-6.3-astra*

# Style Goldfish — Stage 9 draft review

**Mode:** REVIEW  
**Scope:** `docs/designs/strategy.md`, lines 145–193 inclusive. Detailed Implementation Plan only.

## Findings

### 1. Major — Forecast collection and classification use different observation points

**Affected scope:** Lines 162–163, 170, 184.

**Evidence:** Line 162 instructs the operator to ask before deployment and at first observable contact. Line 170 requires classification at four stages, including “before choosing battle,” and adds `unsettled` for a forecast “revised again.” Line 163 records the first unexpected event, not necessarily the last revision.

**Style rationale:** The classification vocabulary is more precise than the collection instructions. An operator cannot reliably distinguish a forecast made before choosing battle from one made before deployment using the specified prompts alone. It is also unclear when a revision belongs to “later” rather than `unsettled`, given that the classification already asks when the prediction held through the remainder.

**Editorial requirement:** Align the named observation points across collection and reporting. Distinguish a forecast that eventually stabilises from one that never does, and specify how an unobserved stage is recorded.

### 2. Major — Step 3B introduces a prospective requirement after the observation window

**Affected scope:** Lines 162–164, 168, 174, 182.

**Evidence:** Step 3B expressly uses the existing campaign record rather than a new campaign. It requires an independently recorded prediction before selecting a staff offer. Neither the encounter fields nor step 1 instructs the operator to collect that prediction when the offer appears. The forecast in line 162 concerns battlefield demand and commitment.

**Style rationale:** The instruction arrives after the operator has completed the campaign observations and chosen the aftermath route. A reader following execution order could encounter an eligible offer without recording the evidence subsequently required. The resulting omission is not equivalent to an offer being `absent`.

**Editorial action: RELOCATE.** Put the time-sensitive collection instruction where the operator encounters the offer. Retain the interpretation and routing criteria in step 3B.

### 3. Major — “If L alone works” has no single operational meaning

**Affected scope:** Lines 176–180, 186, 188.

**Evidence:** Line 176 permits testing 3A when only L is independently identified. Line 178 then says, “If L alone works, recommend the existing linked setup, not a split campaign test.” Elsewhere the plan distinguishes availability, valid comparison, observable contact and a repeat signal. Line 186 prohibits claims for a contrast with missing controls.

**Style rationale:** “Works” could mean that L is accessible, that the opponent functions on it, or that L produces the desired player response. These are different observations with different implications. In particular, accessibility of L alone does not establish its comparative merits. The static evidence in `docs/03-code-study.md`, line 143, explicitly distinguishes the existence of the definitions from menu visibility and connectivity.

**Editorial action: CALIBRATE.** Name the evidence required for the linked-setup recommendation and distinguish it from permission to continue with 3A.

### 4. Major — The decision list mixes precedence rules with unconditional reporting duties

**Affected scope:** Lines 184–189.

**Evidence:** Line 184 directs the operator to “Apply the first applicable rule.” Items 1–3 contain stopping conditions and recommendations. Item 4 instead requires recording the strongest rival explanation and the observation that would reverse the decision, followed by restrictions on subsequent work.

**Style rationale:** Under a literal first-match reading, an operator who reaches a decision in items 1–3 never reaches item 4. The same list also places “Missing controls → no claim for that contrast” alongside study-wide stops, although line 176 explicitly allows another contrast to proceed independently.

**Editorial requirement:** Separate study-wide stops, restrictions on individual comparisons, mutually exclusive recommendations and duties that apply to every decision. Make the scope of each stop explicit.

### 5. Major — The reporting vocabulary does not cover all stated comparison outcomes consistently

**Affected scope:** Lines 155, 166, 178, 180, 184, 188.

**Evidence:** Line 155 establishes `U`, `blocked`, `invalid`, `absent` and `observed`. Line 178 introduces “inconclusive” for unexplained lack of contact; line 180 introduces “contaminated” for retained intention. Line 184 requests counts of “usable” and “unknown” observations, while line 188 routes on “No signal in either.”

**Style rationale:** The text does not explicitly map the additional outcome terms to the reporting codes or distinguish an unavailable verdict from an observed negative signal at the final routing point. An operator could reasonably classify an inconclusive encounter as either `U` or `invalid`, or treat two unavailable comparisons as yielding no signal. That undermines the distinction the record format expressly intends to preserve at line 151.

**Editorial requirement:** Use the declared codes consistently, identify whether each applies to a field, encounter or comparison, and distinguish a tested negative result from an unavailable comparison in the decision wording.

### 6. Nit — Subjective decision terms are disconnected from the recorded answers

**Affected scope:** Lines 164, 172, 174, 182, 187.

**Evidence:** Line 164 specifies a yes/no/unsure replay answer and a paraphrased reason. Subsequent rules use “willingness to replay,” “worth replaying,” “understandable choices,” “legible but uninteresting” and “an engaging fight.”

**Style rationale:** These expressions shift between the player's reported judgement and the operator's interpretation. “An engaging fight” in particular is not explicitly tied to the recorded replay answer or another stated player assessment. A reader must infer whether these are equivalent criteria.

**Editorial requirement:** Use the recorded answer consistently where it is the intended criterion. Attribute other judgements to the player or identify the observation that supports them.

### 7. Nit — The implementation boundary is repeated beyond its operational use

**Affected scope:** Lines 147, 151, 157, 189, 191.

**Evidence:** Line 147 excludes implementation and runtime setup. Line 151 limits repository output to the notes. Line 157 specifies the access gate and prohibits creating the environment or changing services. Line 189 prevents automatic follow-up. Line 191 closes with another exclusion of builds, automated game tests and new tooling.

**Style rationale:** The access gate and follow-up restriction govern concrete decisions and should remain at those points. The final sentence of line 191 largely restates the established output and implementation boundary inside a paragraph otherwise devoted to checking the record. It adds no record-validation instruction.

**Editorial action: DROP** the redundant closing reminder, retaining any distinct exclusion in the initial scope boundary.

## Overall assessment

The plan uses restrained language and generally distinguishes static evidence from observations that would require an authorised run. The principal editorial risks are inconsistent outcome terminology and instructions appearing after the operator needs them. These affect reproducibility and decision routing more than tone or sentence-level brevity.

**Finding count:** 0 Blockers, 5 Major, 2 Nit.

