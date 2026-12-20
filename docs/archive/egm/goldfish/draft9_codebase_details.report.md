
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
