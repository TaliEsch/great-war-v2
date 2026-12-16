
*2026-12-16T14:43:37.837Z openai/gpt-6.3-astra*

# Design Critic — Orders, draft 7

**Mode:** REVIEW  
**Target:** `docs/designs/orders.md`, lines 1–74 inclusive  
**Revision:** `efc006e4c88c9b226268e7cd8ace4a7594c60f61`  
**SHA-256:** `202d79e601f4b60191deec48bdb1bbaefd7399e454b645d9f6f6144675550825` — verified  
**Standard:** Feature Specification Standard

## Overall assessment

**Changes recommended before feature-design approval.** The proposal is appropriately bounded for an offline experiment. Its principal remaining weaknesses concern whether the experiment can establish the intended improvement and whether requiring natural clock exhaustion creates an unintended incentive.

The specification addresses the mandatory alternatives rule, explains the player problem and identifies substantial integration uncertainties without claiming they have been solved. I found no blocker to pursuing the explicitly offline scope.

## Findings

### 1. Major — The proposed hypothesis lacks a sufficiently discriminating acceptance test

**Affected scope:** `docs/designs/orders.md:11–19,27,31–33,38–41,73`

**Evidence:** Line 13 identifies two rejection conditions: ordinary play always earns the order, or the sensible response is always the same. Lines 17–19 require competing uses of an allowance and a refusal test. The journeys demonstrate possible outcomes, while the technical plan describes synthetic replay.

The baseline distinguishes breadth from depth and requires a preference attributable to the repeated decision (`docs/designs/strategy.md:36–40,119,247`). The earlier paired design explicitly warns that a destination can dominate by construction and that synthetic policy comparisons do not establish player preference (`docs/designs/paired-objectives.md:13,29,39`).

**Finding:** The feature specification does not establish what evidence would distinguish an interesting new decision from correct accounting of an existing decision.

For example, a player could always protect whichever point is challenged first. A replay where B is challenged instead of A would change the physical destination and produce a different recorded history, while preserving precisely the same routine. Similarly, proving that two expenditures are technically available does not establish that both represent credible competing demands.

Synthetic histories can establish that retention and recovery receive different classifications. They cannot independently establish that the order changes player preferences.

**Recommendation:** Add a concise feature-level acceptance rule distinguishing:

- **Mechanical success:** identical histories produce the intended classifications for both defending factions.
- **Decision success:** under comparable visible conditions, the order changes a costly post-contact choice relative to ordinary play.
- **Depth:** on the same field, with the same named point and objective, a visible state difference makes declining a previously sensible commitment worthwhile.
- **Player value:** the player prefers replaying the changed situation for that decision, not merely for the additional notification.

Treat a changed target alone as insufficient, missing comparable opportunities as inconclusive, and a consistently dominant response as a negative result. Explicitly reserve the player-value conclusion for subsequent observed play.

### 2. Major — Natural-expiry-only success creates an unaddressed incentive to prolong battles

**Affected scope:** `docs/designs/orders.md:7,13,23,31–33,54,58,62–65,69`

**Evidence:** The order succeeds only on positively identified ordinary clock exhaustion. Accepted settlement offers and forced timeout, including all-points victory, cannot complete it. Declining an offer permits continuation.

The stock study establishes that campaign battles can end through different paths, that AI offers can be declined, and that acquiring every remaining point can force timeout (`docs/03-code-study.md:46,52–55`). The strategy requires checking indirect advantages and preserving ordinary decisions, not merely leaving numerical rewards unchanged (`docs/designs/strategy.md:31–33,167`).

**Finding:** A player who values completing the optional order may acquire a reason to reject a favourable settlement or avoid ending an otherwise successful battle. Continuous retention followed by an early victory receives no successful assessment, whereas continued play until natural expiry can earn one.

This is an inferred incentive, not an observed player behaviour. Nevertheless, it arises directly from the proposed rules. The absence of a monetary reward does not eliminate it: the hypothesis itself depends on players caring about the optional objective.

The alternatives section rejects a fresh hold timer partly because it can reward waiting, but does not evaluate whether the selected rule creates a comparable problem.

**Recommendation:** Explicitly evaluate the alternative of assessing uninterrupted possession through a positively verified last live state, including distinguishable early endings before settlement transfers. Document why natural expiry remains preferable if that alternative cannot be verified safely.

If natural expiry remains mandatory, add a rejection condition for evidence that players prolong battles, refuse otherwise desirable settlements or avoid ordinary victory primarily to preserve order eligibility. Keep ambiguous endings unassessed regardless of the selected policy.

### 3. Nit — The early-finish message does not distinguish unresolved orders from completed failures

**Affected scope:** `docs/designs/orders.md:32–33,54,58,69`

**Evidence:** A witnessed loss is terminal and recovery cannot undo it. Journey 3 correctly withdraws an **unresolved** order on accepted settlement. The proposed general explanation instead says, “Early finish: not assessed.” The non-functional requirements permit only one terminal request.

**Finding:** The general explanation can imply that an early finish erases a previously established failure. The journeys suggest otherwise, but the player-facing wording does not preserve that distinction.

**Recommendation:** State that early termination leaves **unresolved** holds unassessed and that an already witnessed break remains final. For example: “No reward. Early finish before a decision: not assessed.” Ensure the terminal-state precedence is consistent throughout the feature specification.

## Standard compliance

- **Problem statement:** Satisfied. The distinction between uninterrupted possession and recovered ownership is clear and relevant to the stated player complaint.
- **Goals and non-goals:** Substantially satisfied. The scope is narrow and the exclusions are explicit. The positive decision-quality acceptance criterion needs clarification.
- **Proposed architecture:** Satisfied for an offline experiment. The specification distinguishes strategic Hooks, the existing skirmish adapter, synthetic tactical facts and future integration. It does not claim that the current Core supports production delivery of an orders operation.
- **Alternatives considered:** Satisfied. Lines 62–65 give concrete technical or scope reasons for rejecting or deferring multiple alternatives. The early-ending trade-off warrants an additional comparison.
- **Risks and mitigations:** Substantially satisfied. Front attribution, variant identity, ownership continuity, settlement ordering, presentation, reload safety, bounded state and information disclosure receive explicit treatment. The behavioural incentive introduced by the success condition remains insufficiently addressed.

## Evidence boundary

The static baseline supports the caution surrounding front identity, settlement transfers and the separation of strategic and tactical runtimes. It does not establish reliable tactical origin identification, complete event ordering, an available presentation row or actual player behaviour. The proposal correctly describes those uncertainties as release gates rather than verified capabilities.

No implementation, runtime behaviour or later revision was reviewed.

**Disposition:** Two Major findings and one Nit. No Blockers for the stated offline experiment. Address the decision-evidence and early-ending incentive gaps before treating the feature design as ready for approval.
