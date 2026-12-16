
*2026-12-16T14:59:23.841Z openai/gpt-6.3-astra*

# Stage 8 · Zoom Out Review — Keep one open

**Target:** `docs/designs/orders.md`, lines 1–98
**Revision:** `efc006e4c88c9b226268e7cd8ace4a7594c60f61`
**SHA-256:** `202d79e601f4b60191deec48bdb1bbaefd7399e454b645d9f6f6144675550825`
**Initial review:** `b067182`, Stage 5 record and both complete reviewer reports
**Verdict:** Revise before implementation. Two Major findings and two Nits. No Blocker for the explicitly offline experiment. No approval for campaign activation.

## Context and architectural assessment

The objective is sufficiently clear. A defender can lose and recover a point while still obtaining a satisfactory ordinary result. Asking whether preventing that temporary loss warrants sacrificing another opportunity is a credible response to the owner's complaint about repetitive battles (`OWNER-DECISIONS.md:11–14,31–36`).

The proposal correctly limits itself to one unpaid responsibility, preserves stock settlement and refuses to treat strategic capture reports as tactical possession histories. Its most significant risk is still **building a reliable answer to a question the player may not find interesting**.

The proposal is unchanged from Stage 5. The resolution actions recorded in `zoom_out_report.md` are appropriate recommendations, not implemented safeguards. All three initial Zoom Out findings remain open, as does the inventive catalyst's overlapping advisory.

## Findings

### Z1 · Major — Separate the voluntary decision from automated adjudication

**Affected scope:** The Problem, line 13; Alternatives Considered, lines 62–65; Detailed Implementation Plan, lines 79–96.

**Status:** Stage 5 Z1 and inventive catalyst I1 remain open. Highest priority.

**Evidence:** Line 13 expressly identifies player preference as the hypothesis. Line 62 rejects stock play as a test of continuity because the game cannot distinguish the possession histories. Lines 79–92 nevertheless put the reducer, event contract and synthetic replays first. Line 96 postpones the live comparison until after proof of bindings.

The approved strategy already separates these questions. `strategy.md:93–97,195–206,208–214,234–247` describes ordinary and voluntary play on a fixed field, observation of the actual sacrifice, reversed exposure order, carryover checks and a replay preference tied to the original complaint.

The integration obstacles are substantial even before considering the reducer. `campaign-fronts.md:5,9–12` documents two edges sharing a layout and the absence of a corresponding attacker getter in the reviewed tactical surface. `03-code-study.md:52–55` distinguishes clock exhaustion, forced termination and settlement transfers. The draft recognizes these limitations at lines 27 and 48–58.

**Simplicity rationale:** Automatic adjudication is necessary for the proposed in-game feature, not for an initial investigation of whether the responsibility changes a player's decisions. Conversely, a perfectly functioning reducer cannot establish that a player would willingly replay the experience.

The current sequence makes the cheaper question unnecessarily dependent on the costlier one. It also risks allowing successful classifications to stand in for evidence of tactical value.

**Recommendation:** Introduce a distinct voluntary comparison using ordinary play, subject to separate authorization and access. Adapt the existing strategy protocol rather than designing another study:

- Establish that defence is a relevant repetitive role.
- Explain the voluntary rule before play, with the first qualifying visible challenge identifying its subject.
- Compare ordinary, voluntary, voluntary, ordinary under matched conditions. Record the actual opportunity forgone, replay preference, reasons and any retained instruction in the final ordinary exposure.
- Treat missing observations, unavailable comparisons and uncertain eligibility as inconclusive, not favourable evidence.

An automated tester can investigate feasibility, visibility and whether two commitments actually exist. It cannot supply the player's preference. If no suitable human comparison is available, report that limitation explicitly; do not substitute authored policies or an agent's preference.

Keep the offline reducer as a separate rule-correctness experiment. A voluntary comparison neither demonstrates complete callback coverage nor authorizes campaign integration.

### Z2 · Major — Prove a competing claim and isolate what continuity contributes

**Affected scope:** Overview and hypothesis, lines 7–17; journeys, lines 31–32; issue condition, lines 53 and 84; comparisons, lines 92 and 96.

**Status:** Stage 5 Z2 remains open. The full-design review adds an inexpensive discrimination test.

**Evidence:** Line 84 requires two legal, affordable, timely, mutually exclusive options. It does not require observable evidence that committing to the other point would accomplish anything worthwhile. Line 32 allows the first challenged point to change on replay. Line 92 includes opposite targets, temporary recovery and an already secure target, but does not specify a matched reversal of the same decision at the same place. Line 96 requires a replay reversal without defining what must remain fixed.

`strategy.md:38,60–64,119,247` distinguishes breadth from depth. `paired-objectives.md:9,29,35–39` warns that a destination can be favoured by construction and that changed completion rates do not establish changed decisions.

**Simplicity rationale:** There are three distinct explanations for apparent success:

1. The player always follows whichever destination the order names.
2. The player would defend that point anyway because it is the only consequential option.
3. The player genuinely values uninterrupted possession enough to change a costly decision.

The current comparisons can demonstrate the first two without distinguishing the third.

There is an additional confound in comparing continuous retention only with final spread of control. Those conditions differ in both **which point matters** and **whether its history matters**. An apparent improvement might come entirely from designating one particular point rather than requiring uninterrupted possession.

**Recommendation:** Define the principal comparison as **protect the named home versus spend elsewhere**. Hold the named point, layout, objective and available commitment fixed. Vary a visible circumstance that changes the value of spending elsewhere. Require an attributable reversal in that decision, not merely different destination letters.

Include an affordable but irrelevant second option as a negative control. It should not count as evidence of a meaningful dilemma.

For the authored histories, add a simpler analytical control using the same observations: distinguish continuous retention of A, ownership of A at natural expiry, and final spread of control. A recovery history can separate the first two without introducing another runtime objective. If naming A alone explains the difference, the additional continuity machinery has not yet earned its complexity.

This is an experimental criterion, not a recommendation to build a tactical opportunity evaluator, route solver or AI prediction system. No additional runtime detection is justified by this finding.

### Z3 · Nit — Keep enablement under one authority

**Affected scope:** Technical Plan, line 44; Non-Functional Requirements, line 69; implementation and fixture setup, lines 79 and 90.

**Status:** Stage 5 Z3 remains open.

**Evidence:** Line 79 assigns a disabled switch to `ordersData.lua`. `ARCHITECTURE.md:13–14` assigns enablement to shared Config and domain tables to mechanic data.

The target revision already provides:

- `V2/Config.lua:3–4` — default-off runtime configuration.
- `V2/Store.lua:4–7` — refusal to initialize a disabled runtime.
- `MapScripts/V2_Campaign.lua:32–51` — explicit module composition and an initialization gate.
- `tools/lua/preparation.lua:3–12` and `tools/lua/crises.lua:4–13` — isolated fixture selection and private enablement.

**Simplicity rationale:** A mechanic-local switch creates another possible interpretation of disabled without an identified independent responsibility. In particular, refusing inside the reducer cannot guarantee that no callbacks were registered.

**Recommendation:** Put accepted edges, field identifiers and domain constants in `ordersData.lua`. Use shared Config and explicit fixture-only module selection for enablement. Preserve default refusal, rejection of unsupported restores and absence from production registration. If a separate switch is genuinely required, identify its distinct purpose and precedence first.

### Z4 · Nit — Make early-ending language conditional on an unresolved duty

**Affected scope:** Critical User Journeys, lines 32–33; Presentation and rollback, line 58; terminal rule, lines 84–86.

**Status:** Newly apparent on the full-design pass.

**Evidence:** Line 32 makes a witnessed loss irreversible. Line 33 withdraws an **unresolved** duty when an offer is accepted. Lines 84–86 likewise close on a witnessed loss and ignore subsequent events. However, line 58 proposes the unconditional player-facing statement “Early finish: not assessed.”

**Simplicity rationale:** A player who has already received a broken-hold result could reasonably interpret the general early-finish message as cancelling that result. The underlying state machine already distinguishes resolved from unresolved duties, so this ambiguity needs no additional state or exception.

**Recommendation:** Qualify the presentation rule: an early finish leaves a **pending** hold unassessed; a previously witnessed break remains final. Keep the existing single terminal request.

## Reuse verification

I searched tracked `mod/` and `tools/` sources at the frozen revision for proposed order identifiers, possession and recovery logic, tactical lifecycle callbacks, front identification, enablement, dispatch, fixture recording and paired decision comparisons.

No equivalent implementation of the complete proposed order was identified.

### Reuse directly

- **Offline runtime:** `tools/lua/harness.lua:1–22`, `tools/lua/preparation.lua:3–66` and `tools/lua/crises.lua:4–36` already establish isolated loading, dummy registration, private operation recording, dispatch and restore checks. The proposed fixture fits this pattern. No new framework is needed.
- **Bounded dispatch and validation:** `V2/Core.lua:65–98`, `V2/Store.lua:4–39` and `V2/Util.lua:3–28` already supply ordered dispatch, private copies, slot validation and bounded plain-value handling. Line 81 correctly recognizes that Core filters off-round reports before the mechanic sees them. Do not introduce a second dispatcher or store.
- **Experimental method:** `tools/sim/foothold.py:18–49` explicitly checks that compared histories share the same observation prefix before the decision. `tools/sim/paired.py:45–65,126–145` provides single-commitment and paired-comparison precedents. Reuse those comparison principles for the authored cases; do not add another simulator or imply the existing simulation already represents this campaign field.

### Reuse as precedents, not dependencies

- `MapScripts/V2_Field.lua:47–54,80–130` demonstrates roster enumeration and stock lifecycle forwarding, but assumes Side A, polls ownership and hides the ordinary timer group. It is not a suitable campaign adapter as written.
- `tools/lua/bridge.lua:345–395` and `tools/lua/fort.lua:51–89` already exercise scripted capture, timer pause, multiple challenges, duplicate delivery and termination cases. They are useful future integration-test precedents, not proof of native delivery or permission to expand the current package.
- `tools/sim/objectives.py:9–63,75–98` distinguishes ordered ownership changes, observation completeness, pressure and end control. Its existing objectives and bounded time range are different; do not import it into the Lua runtime or treat its aggregate home-loss count as the named-point rule.
- `tools/lua/retired/V2_Relief.lua:25–35` contains an irreversible-loss precedent. It is retired code built around a different timed assignment, not a maintained dependency.
- `V2/Mechanics/preparationData.lua:4–10` already identifies the same two directions, but for a different role and purpose. Keep the shared identity convention without importing a sibling mechanic or creating a general front registry for this experiment.

## What should remain unchanged

The following elements are proportionate to the proposed experiment:

- One responsibility, one field family, one bounded battle-local slot and no speculative objective framework.
- No score change, campaign payment, economic adjustment, AI change or invented persistence.
- Explicit separation of tactical and strategic evidence.
- Refusal on unknown identity, interrupted coverage, unsafe presentation or ambiguous settlement.
- No polling substitute, new clock, production operation, observer change or daily registration.
- Deferral of raid, breakthrough and siege-relief alternatives until their distinct evidence requirements can be met.

The event schema at lines 81–86 is detailed, but it is appropriately located in the implementation section. The static binding discussion at lines 48–54 explains why integration remains blocked. Neither warrants a separate altitude finding. No premature performance optimization was identified.

## Priority and simpler solution

The Stage 5 priority order stands. The added named-point-at-expiry control strengthens Z2 without requiring another feature or study series. The presentation clarification is minor.

The simplest supported path is to retain ordinary play as the default, use the existing voluntary comparison to investigate the decision, and score the same authored histories against the simpler named-point alternative before committing to continuity-specific integration.

If ordinary play already produces the desired choice, retain it. If naming a point is sufficient, investigate that simpler responsibility. If uninterrupted possession produces a distinct, costly, preferred decision, the bounded reducer is justified as the next experiment. If evidence is unavailable, leave the conclusion open and the feature disabled.

**Bottom line:** The proposed order remains a credible candidate. Its classification architecture is appropriately restrained; its evidence sequence is not. Establish what the player gains from the distinction before paying the integration cost of enforcing it.
