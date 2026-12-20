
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
