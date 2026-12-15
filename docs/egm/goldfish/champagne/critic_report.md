## design_critic


*2026-12-15T20:45:32.164Z openai/gpt-6.3-astra*

# Design Critic Review — D4 Champagne: A second demand

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 1–81 inclusive  
**Standard:** Feature Specification Standard  
**Verdict:** Revise before approval. The investigation is defensible; the proposed player benefit is not yet sufficiently distinguished from existing gameplay.

The proposal correctly treats the unfinished developer work as evidence of intent rather than a recovered design. It identifies a genuine dispatch problem, avoids multiplying independent responses, confines the experiment to an exceptional historical mission and explicitly permits retaining stock. The principal weakness is that the proposed experiment could demonstrate different timings and different player actions without demonstrating additional strategic depth.

## Findings

### 1. Major — The proposed comparison can mistake existing mission differences for a new decision

**Affected scope:** `docs/designs/champagne.md:8–10, 20–21, 30–32, 37, 56–62`

**Evidence:** The player journey contrasts reconsidering a second commitment after a short task with committing before a reply after a longer task. The baseline already distinguishes these tasks: German balloon, superiority and harassment have base duration expressions of 70, 90 and 100 respectively, subject to modifiers (`docs/tests/lead.md:32`). Stock can already schedule replies anywhere within both proposed intervals (`docs/tests/lead.md:35–37`).

The design acknowledges the need to compare against stock and establish that a second option exists. It does not explain what would establish that the modified response, rather than the original mission choice, changes which second commitment is worthwhile.

**Inference:** A player could consistently reserve an option after one task and spend it after another because of their existing purposes, durations or resource commitments. Both proposed player journeys could then occur in stock. Even a newly learned rule of “wait after short tasks, spend after long tasks” could produce different actions without producing a decision that changes with the visible situation.

That distinction matters because the approved strategy explicitly rejects memorised answers as evidence of depth and requires an observable sacrifice and post-contact choice (`docs/designs/strategy.md:32–40, 119, 137`).

**Recommendation:** State a discriminating player-benefit criterion at feature level:

- Compare stock and variant within the **same first mission type**, with comparable visible pressure, resources and competing opportunities.
- Identify what the second commitment actually displaces, and why waiting can lose something worthwhile.
- Require a visible change of circumstances that reverses the preferred second commitment after the player understands the rule.
- Establish that the variant improves that decision over stock and gives the player a reason to prefer replaying it.

A different opening task, a different timestamp or a fixed response keyed to mission type is insufficient. If the only improvement is greater predictability, describe and assess that separately rather than counting it as depth.

### 2. Major — Narrowing the delay can change which target or action survives validation, not just when the player sees a response

**Affected scope:** `docs/designs/champagne.md:16, 20, 37–38, 49–54, 60–62, 72`

**Evidence:** The baseline reports that the delayed action reads event targets again, can fall back to headquarters, checks validity and may encounter a target replaced by a subsequent signal (`docs/tests/lead.md:43`). The existing fixture instead supplies synthetic positions and asserts a single configured spawn target when creation is requested (`tools/lua/champagne.lua:27–32, 77–81`).

The proposal preserves the original callback, chance and scheduler and distinguishes a request from successful creation. Its explicit balance discussion concentrates on the timing distribution, mission mix and drawing out the only reply.

**Inference:** Consider an initial qualifying signal followed by another signal 37 seconds later. An earlier request might already have executed, while a later request might still be pending when the second signal occurs. If that subsequent signal changes the applicable target or validity state, the two runs could differ in *what happens*, not merely *when it happens*. This is a plausible failure mode, not evidence that different effective targets actually occur in this mission.

The distinction is particularly important because the proposed second player commitment could itself generate the intervening signal. Preserving one scheduling path does not establish equivalent effective action availability, expenditure or pressure.

**Recommendation:** Explicitly include target replacement, fallback and failed validation among the indirect balance risks. Require comparison of actual requests, effective targets, successful creations and expenditure in repeated-input situations, including signals arriving inside the changed timing window. If the configured target is demonstrably invariant, record that evidence. Otherwise, distinguish a useful timing change from an unintended targeting or action-success advantage, with a rejection criterion for repeatable one-sided effects.

### 3. Major — The variance argument is mathematically incorrect for an equally weighted mixture

**Affected scope:** `docs/designs/champagne.md:56–62`

**Evidence:** The stock integer delay is uniform over 31–46 seconds. The two proposed conditional distributions are uniform over 31–38 and 39–46 respectively. These are disjoint, equally sized halves of the stock interval.

With equal representation of the two groups among newly scheduled qualifying responses, each of the sixteen possible delays has probability `½ × ⅛ = 1/16`. The pooled distribution is therefore identical to stock, including its variance.

- Stock variance: **21.25 seconds²**.
- Variance within either modified group: **5.25 seconds²**.
- Variance between the two equally weighted group means: **16 seconds²**.
- Total pooled variance: **21.25 seconds²**.

The statement that equal use cancels the mean change but not the variance change is incorrect if referring to the pooled delay distribution.

**Inference:** The actual design intervention is more interesting than the stated statistical argument: it makes response timing **informative about mission category** and reduces uncertainty conditional on that category, potentially without changing the aggregate distribution at all. That is also the source of the predictable-boundary exploit already acknowledged by the proposal.

**Recommendation:** Distinguish conditional variance from pooled variance. Explain that equal representation among qualifying scheduled responses reproduces the stock marginal distribution, while mission-conditioned predictability changes. Unequal representation, retained signals and failed actions can produce different realised results. Evaluate those separately rather than treating aggregate variance change as inherent to the design.

## Strategic and cost assessment

The proposal has a legitimate reason to be investigated despite its narrow scope. D4 is an explicitly recorded developer intention, and the owner's current priority gives unfinished developer work precedence (`BRIEF.md:95–104`; `docs/04-dev-plans.md:33`). The dispatch reconstruction establishes that the specialist behaviours are not already operating as two independent active responses.

However, this is a **single-mission depth hypothesis**, not yet a meaningful expansion of strategic breadth. It introduces no new objective, layout, responsibility, resource constraint or opponent action. That is a reasonable experimental boundary, not itself a defect. Its value depends entirely on whether the changed timing makes a previously routine commitment genuinely contestable.

The runtime cost appears bounded by the proposed registration-only intervention. The integration cost is less trivial: the current mod registers additional instances and identifies itself as a skirmish mod (`mod/Data/XML/ModConfig.xml:1–8`; `mod/TheGreatWar_Mod.xml:5–9`). A historical entry introduces an unproven registration, identity and progress-isolation requirement. The baseline explicitly warns that the official example does not establish mixed-category compatibility or safe additional score storage (`docs/tests/lead.md:45`).

The proposal acknowledges these uncertainties and correctly refuses to replace the original mission if packaging fails. Given the one-week delivery window and the existing launcher obstruction, the highest-value early question is whether a costly second commitment can actually overlap a visible response in this mission. If that necessary condition fails, further integration effort has no demonstrated player benefit.

## Alternatives and limits

The mandatory alternatives requirement is substantially satisfied (`docs/designs/champagne.md:64–68`). Stock preservation, enabling specialist definitions and more intrusive changes receive concrete rejection or deferral rationales. In particular, simply enabling the dormant listeners is credibly rejected by the recorded overlapping filters and independent cooldowns.

The following are correctly presented as **future options**, not components of the current proposal:

- Overlapping delay intervals to reduce exploitability.
- A visible change of scenario responsibility if the timing intervention proves imperceptible.

Neither should be credited as an existing mitigation or criticised as an implemented scope expansion.

The private single-player boundary, avoidance of shared import mutation, prohibition on extra actions, fallback diagnostics, progression isolation and explicit lack of live evidence are appropriate constraints. The blocked launcher is an acknowledged external validation limitation, not proof that the design cannot work.

## Disposition

**Revise the feature argument before approval.** No blocker establishes that the bounded experiment is technically impossible. The significant outstanding issues are the causal test for player benefit, the indirect consequences of delayed-action state changes and the incorrect variance claim.

Retaining stock remains the correct default if the proposed timing split cannot demonstrate a worthwhile decision beyond what the original mission already provides.

## structural


*2026-12-15T20:45:52.516Z openai/gpt-6.3-astra*

# Structural review — Champagne · A second demand (D4)

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 1–81 inclusive  
**Standard:** Feature Specification Standard  
**Verdict:** Revision required — 2 Major findings, 1 Nit. No Blockers.

## Structural map

- H1 · Champagne · A second demand (D4) — line 1
  - Author and status — lines 3–4
  - H2 · Overview — line 6
  - H2 · The Problem — line 12
  - H2 · Goals — line 18
  - H2 · Non-Goals — line 24
  - H2 · Open Questions — line 28
  - H2 · Critical User Journeys — line 34
  - H2 · Technical Plan (Architecture) — line 41
    - H3 · Alternatives Considered — line 64
    - H3 · Non-Functional Requirements — line 70
    - H3 · Additional Resources — line 74
    - H3 · Future Improvements — line 78

The hierarchy is sequential, with no skipped levels. The standard specifies required subject matter rather than an exact heading template. Nesting alternatives and non-functional requirements beneath architecture is therefore acceptable. The document covers all applicable subject areas, although two substantive inconsistencies weaken the connection between them.

## Findings

### 1. Major — The proposed verification does not distinguish a timing-induced decision from an existing difference between mission types

**Affected scope:** Overview, lines 8–10; Goals, line 21; Critical User Journeys, line 37; Technical Plan, lines 56–62.

**Evidence:** Line 21 requires a change in the better second commitment under the same visible pressure and asks whether that differs from stock. Line 37 illustrates reconsideration after a short task versus committing before a reply after a longer task. Line 62 acknowledges that the underlying task durations already differ. The baseline research confirms different base durations independently of the proposed change (`docs/tests/lead.md:32`). The approved strategy distinguishes a genuine change of decision from two memorised answers (`docs/designs/strategy.md:36–40`).

**Discrepancy and rationale:** The journey changes the initiating task as well as the expected response timing. A player could make exactly the illustrated choices under stock rules because the tasks themselves have different durations and opportunity costs. Conversely, learning one fixed answer for each task would satisfy the journey's illustrative contrast without necessarily adding depth.

The goal mentions comparison with stock, but the journey does not establish what comparison would demonstrate the claimed improvement. This leaves the central player benefit less precisely specified than the scheduling mechanism.

**Required clarification:** State a feature-level acceptance condition that compares the same initiating task and comparable visible circumstances against stock, identifies a genuinely available second commitment and its opportunity cost, and requires evidence that the changed response affects that decision. Distinguish this from simply learning a fixed response for each task. No implementation procedure or trial count is necessary here.

### 2. Major — The variance claim contradicts the specified delay distribution

**Affected scope:** Overview, line 8; Technical Plan, lines 56–62.

**Evidence:** The table divides the stock range of 31–46 seconds into two equally sized, disjoint ranges of 31–38 and 39–46 seconds. Line 62 states that equal use of both groups would cancel the mean change, **not** the change in variance. The stock research describes an integer draw spanning sixteen outcomes (`docs/tests/lead.md:35`).

**Discrepancy and rationale:** Under the uniform integer-draw model implied by the table's means, an equal mixture of the two proposed distributions reproduces the entire stock delay distribution. Each of the sixteen possible delays again has probability 1/16. Both the aggregate mean and aggregate variance are unchanged.

What changes is the variance **conditional on mission type**. Each proposed group has variance 5.25 s², compared with 21.25 s² for stock. The difference between the groups' means supplies the remaining 16 s² of aggregate variance when they are equally represented.

This distinction matters to the feature's rationale and verification. An aggregate comparison could correctly find no distributional change while the proposed type-dependent behaviour is operating exactly as intended.

**Required clarification:** Distinguish conditional predictability from aggregate variance. Describe the four-second figure as the magnitude of the conditional mean shift, and identify mission-conditioned comparisons as the relevant evidence. Preserve the warning about uneven usage and exploitation.

### 3. Nit — The packaging question omits the existing mod-category constraint

**Affected scope:** Goals, line 22; Open Questions, line 31; Critical User Journeys, lines 36 and 39; Technical Plan, lines 43–54 and 72.

**Evidence:** The proposed entry belongs to Historical Battles. The existing V2 manifest declares a Skirmish mod and describes two Skirmish entries (`mod/TheGreatWar_Mod.xml:4–9`). Its configuration currently registers additional instances only (`mod/Data/XML/ModConfig.xml:3–6`). The baseline explicitly identifies mixed-category compatibility as unproven (`docs/tests/lead.md:45`). The owner requires one private mod folder (`BRIEF.md:90–92`).

**Discrepancy and rationale:** The document correctly identifies historical registration and progress isolation as open questions, but it does not explicitly connect them to coexistence with the existing Skirmish content in the same V2 package. A historical entry working in isolation would not settle that integration question.

This is a minor omission because the existing nonlocal-effect prohibition already provides a general rejection rule.

**Suggested clarification:** Extend line 31 or the first user journey to require that the historical variant coexist with the existing V2 Skirmish entries without making either inaccessible or changing their behaviour.

## Standard compliance

- **Problem statement:** Present. The overview establishes the intended player decision and acknowledges that the proposed effect may be too small. The problem section explains why activating the unused definitions is not equivalent to restoring a finished feature.
- **Goals and non-goals:** Present and appropriately bounded. The document distinguishes a private historical variant from changes to the general AI, economy, campaign or progression.
- **Proposed architecture:** Present. The diagram and accompanying prose identify the relevant components, data flow, isolation boundary and ownership of scheduling. The exceptional supply model and retained-signal behaviour are acknowledged.
- **Alternatives considered:** Meets the mandatory alternatives rule. Lines 66–68 identify viable alternatives and concrete reasons for rejecting them. The author does not attribute rejection to an unsupported maintainer decision. Preserving stock remains an explicit fallback.
- **Risks and mitigations:** Substantially present across the overview, open questions, architecture and non-functional requirements. The specification addresses isolation, compatibility, hidden state, action failure, predictable timing, performance and fallback behaviour. The variance error and mixed-category omission require the corrections above.
- **Verification:** Present in principle, but the central decision-quality criterion requires the clarification in Finding 1. The document correctly avoids claiming that successful scheduling establishes gameplay benefit.

## Formatting and link audit

The heading levels, metadata bullets, ordered journeys, alternatives list, fenced architecture diagram and three-column timing table are well formed. The relative resource paths and cited heading anchors correspond to the supplied baseline. No malformed Markdown, unclosed fence, broken table structure or unsupported external-link dependency was identified.

## Overall assessment

The specification has a coherent structure and a defensible scope. Its strongest feature is the explicit willingness to reject the change if it produces only a measurable timing difference. The remaining major work is to make that rejection criterion logically discriminating and to correct the statistical explanation supporting the architecture. Neither requires expanding the feature into an implementation plan.

## style


*2026-12-15T20:46:09.369Z openai/gpt-6.3-astra*

# Style review — Champagne · A second demand (D4)

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 1–81 inclusive  
**Disposition:** 2 Major, 5 Nit. No Blocker.

## Findings

### 1. Major — The headline timing claim conflates request delay with visible response time

**Affected scope:** Lines 8, 10, 16, 56–60  
**Editorial action:** CALIBRATE

**Evidence:** Line 8 states that “the average change is **four game seconds** on a response”. Line 10 describes a French response that tends to come earlier or later. The table actually specifies changes of −4 and +4 seconds to the conditional mean **requested delay**. Line 16 distinguishes requests from creation and arrival. `docs/tests/lead.md:35–39` establishes stock scheduling behaviour using a simulated clock and a substitute creation API, not observed arrival times.

**Style rationale:** The opening makes a narrower mathematical prediction sound like an established gameplay effect. Four seconds is the magnitude of each applicable group's mean delay shift, not necessarily the overall average change or the change a player would observe. Identify the quantity, conditioning and predicted status at first mention.

### 2. Major — The variance claim is incorrect under the natural pooled interpretation

**Affected scope:** Line 62, referring to lines 56–60  
**Editorial action:** CALIBRATE

**Evidence:** “Equal use of both groups would cancel the mean change, **not** the change in variance.” The proposed intervals contain eight integer values each and partition the sixteen stock values. With equal representation among scheduled requests and uniform draws, each value has probability ½ × ⅛ = 1/16. The pooled distribution therefore has the same mean **and variance** as stock.

**Style rationale:** The sentence switches implicitly between aggregate and within-group statistics. Each group's conditional variance decreases, but the equally weighted pooled variance does not. The distinction matters because the design's proposed effect depends on mission type predicting timing, not on increasing or decreasing aggregate timing variability.

### 3. Nit — The opening misidentifies the number of opponents

**Affected scope:** Line 8

**Evidence:** “Do not enable two extra opponents' actions” grammatically attributes actions to two additional opponents. Lines 10 and 14 describe one French opponent with two unused listeners.

**Style rationale:** The possessive changes the apparent scenario scope. Identify the two additional listeners or response paths rather than implying two additional opponents.

### 4. Nit — “Anything” overstates the unused listener's input scope

**Affected scope:** Line 14  
**Editorial action:** CALIBRATE

**Evidence:** “One unused listener accepts anything” omits the upstream creation filter. `docs/tests/lead.md:34` describes four recognised object types and an ownership check. `tools/lua/champagne.lua:136–148` exercises recognised, own and unrecognised inputs.

**Style rationale:** The unused listener lacks an additional type filter; it does not accept arbitrary game events. The unrestricted wording obscures where filtering occurs and makes the later architecture diagram harder to reconcile with the problem statement.

### 5. Nit — The proposed player decision is initially stated as an established opportunity

**Affected scope:** Lines 10, 21, 30, 37  
**Editorial action:** CALIBRATE

**Evidence:** Line 10 says the player “has to decide” whether to commit another mission. Line 30 explicitly leaves the availability of two overlapping options unresolved. Line 37 correctly makes the second option a precondition. `docs/tests/lead.md:32,39` documents wing counts and the limits of the stock fixture, not simultaneous player availability.

**Style rationale:** The overview presents the intended dilemma more confidently than the supporting evidence permits. Distinguish the proposed decision from its unverified availability at first mention. The later open question remains necessary because it determines whether the feature is worth pursuing.

### 6. Nit — The alternatives repeat authorship and obscure the stock fallback

**Affected scope:** Lines 66–68

**Evidence:** All three alternatives repeat “Rejected by author”. Line 66 additionally describes preserving stock as both rejected “as the only investigation” and the default release decision if testing is inconclusive.

**Style rationale:** Repeated attribution adds no decision information. The first alternative also compresses two different decisions into an awkward qualification: whether to investigate a change and whether to retain stock for release. Distinguishing those decisions would make the disposition easier to scan.

### 7. Nit — The future direction uses an undefined abstraction

**Affected scope:** Line 80

**Evidence:** “Favour a visible change of scenario responsibility” does not identify what responsibility changes, who assumes it or what the player would observe.

**Style rationale:** The preceding alternative, overlapping timing intervals, names a concrete change. The second alternative is considerably less precise. Identify the kind of player-facing objective or obligation intended, without expanding the current feature's scope.

