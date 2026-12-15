## zoom_out


*2026-12-15T20:47:34.247Z openai/gpt-6.3-astra*

# Stage 8 · Zoom Out Review — D4 Champagne: A second demand

**Verdict: Revise before implementation.**

The investigation is justified, but the proposed implementation is premature. The frozen draft retains both high-level concerns identified at Stage 5: it incurs substantial integration work before establishing that the player faces the proposed decision, and its acceptance test does not adequately distinguish a better decision from a different random outcome.

The underlying architecture remains appropriately narrow. No additional blocker or independent scope expansion was identified.

## Major 1 — Establish the decision window before building the variant

**Affected scope:** Lines 8–10, 28–32, 84–95, 105–107.  
**Stage 5 disposition:** Unresolved.

**Evidence:** The draft explicitly acknowledges that two affordable options may never overlap, that the response may not become visible in time and that private launch remains blocked. Nevertheless, the implementation sequence specifies historical registration, localisation, two new Lua modules and extensive integration checks before establishing the proposed decision window.

The stock reconstruction establishes dispatch behaviour, not a playable opportunity (`docs/tests/lead.md:32–39`). The additional research identifies unresolved loading, registration and visibility boundaries (`docs/tests/lead.md:43–45`). The approved strategy calls for establishing meaningful alternatives and proving isolated registration before changing behaviour (`docs/designs/strategy.md:38–40, 93–100, 121`).

**Inference:** The entire candidate could work exactly as specified while providing no additional tactical choice. Neither successful packaging nor correct scheduler behaviour would eliminate that possibility.

**Simplicity rationale:** The design combines three separable investigations:

1. Whether the player has a consequential second commitment.
2. Whether a separate historical entry can be isolated safely.
3. Whether the proposed listener substitution works.

The first can disqualify the other two. It should therefore precede them.

**Recommendation:** Move the stock-only feasibility screen ahead of candidate implementation. Establish an actual competing opportunity, its displayed cost, its last useful commitment time and the relationship between response visibility and that deadline. Determine whether the proposed redistribution could plausibly affect information available before commitment.

If the necessary observation is unavailable within authorised short testing, record the result as unknown and retain the stock fixture. If promising, prove unchanged historical registration before introducing the behavioural adapter.

This respects the owner's two-hour blocking rule without abandoning D4 (`BRIEF.md:103–105`).

## Major 2 — Require a changed reason to wait, not merely a different realised action

**Affected scope:** Lines 20–21, 36–37, 56–62, 103–105.  
**Stage 5 disposition:** Unresolved.

**Evidence:** Both proposed delay ranges are subsets of the original range. The candidate redistributes existing outcomes rather than introducing a previously impossible response time.

Line 105 requires a repeatable reversal between situations, at least one difference from stock and a visible reason. These are useful safeguards, but they do not specify how to distinguish a changed commitment policy from an unchanged policy encountering different draws.

The stock reconstruction also establishes that earlier signals can survive eligibility boundaries and that delayed validation can affect the eventual result (`docs/tests/lead.md:35–39, 43`).

**Inference:** A player could use the same rule in both versions: act if a reply becomes visible before the opportunity closes; otherwise preserve the option. Different random draws could produce different observed actions without changing whether waiting was worthwhile beforehand.

**Simplicity rationale:** The missing evidence concerns the value of information available before commitment, not greater precision in measuring the dispatch distribution.

The Stage 5 analytical bound remains valid under the draft's isolated, fresh, eligible evaluation assumptions. At an illustrative request cutoff of 38 seconds:

- Stock includes eight of sixteen possible successful delay draws.
- The shorter distribution includes all eight of its draws.
- The longer distribution includes none.

With the unchanged 0.5 chance, the maximum absolute difference from stock in request probability by a fixed cutoff is **25 percentage points per isolated eligible evaluation**.

This is a request-time bound, not an observed decision deadline, arrival probability or measure of gameplay benefit.

**Recommendation:** Compare stock and proposed behaviour against the same observed first mission, visible circumstances, resources and competing opportunity. Record the intended second commitment before the response is known, why waiting or spending is preferable, and the opportunity actually sacrificed. Include the no-response case.

Require evidence that the redistribution changes whether waiting is worthwhile in at least one credible situation, while another situation still favours the alternative. A different realised action alone should not qualify.

If the relevant outcomes all favour the same commitment, reject the timing split. If the available evidence cannot distinguish them, retain unknown.

## Nit — Replace sampled timer verification with exhaustive paired coverage

**Affected scope:** Lines 88, 99–103.  
**Stage 5 disposition:** Unresolved.

**Evidence:** The existing fixture independently controls chance and delay draws, advances a synthetic clock and records requests (`tools/lua/champagne.lua:63–98, 135–162`). The existing runner supplies the LuaJIT execution path (`tools/lua/check.py:41–52`).

Line 103 proposes 10,000 paired isolated inputs per playable type to estimate properties of a fully specified distribution containing sixteen stock outcomes and eight specialised outcomes.

**Simplicity rationale:** Exhaustive coverage is smaller and stronger for this specific verification problem. Statistical sampling and tolerances introduce unnecessary machinery without resolving the gameplay uncertainty.

**Recommendation:** Exercise sixteen equally weighted paired delay quantiles per type, covering every stock delay once and every specialised delay twice. Assert exact conditional means, ranges and unchanged scheduling behaviour. Retain the independent chance-boundary, failure and retained-signal cases.

Reserve large seeded trials for models that represent competing choices and observable consequences. The owner's simulation requirement concerns decision diversity and outcomes, not merely reproducing a known timer distribution (`BRIEF.md:142–148`).

## Scope drift and architectural complexity

**Affected scope:** Lines 14–26, 41–54, 64–80, 88–107.

No intervening revision is assumed. The supplied target is frozen; there is no evidence on which to attribute particular passages to comprehension or critic additions.

The independent reassessment finds no new high-level scope drift:

- **Root problem:** The proposed second commitment remains aligned with the owner's complaint about repetitive tactical choices (`OWNER-DECISIONS.md:11–14`). The developer comment justifies investigating differentiation, not assuming this timing mechanism is the correct answer (`docs/04-dev-plans.md:33`).
- **Behavioural boundary:** Retaining the general event, existing chance path and shared cooldown is preferable to activating overlapping dormant definitions. The stock reconstruction supports that choice.
- **Isolation:** A separate historical entry has a legitimate purpose if the behavioural hypothesis survives screening. Replacing the original mission to reduce implementation effort would undermine reversibility.
- **Implementation detail:** Lines 91–94 are dense, but the safeguards address documented risks involving cached imports, manager identity, retained signals and temporary changes. They are confined to the detailed implementation section. Their cost is principally a sequencing concern, not an independent architectural defect.
- **Future scope:** Line 80 identifies alternatives without requiring speculative infrastructure. No immediate expansion is necessary.

The draft does not introduce another scheduler, persistent state system, general-purpose AI framework or campaign dependency. Those exclusions should remain intact.

## Existing infrastructure and reuse

The permitted code search confirms that the draft already identifies the appropriate reusable components:

- `tools/lua/champagne.lua:33–62, 70–134` — restricted environments, manager imports, scenario setup, synthetic timing and phase progression.
- `tools/lua/check.py:13–39, 41–52` — registration, localisation, script-path validation and Lua execution.
- `tools/lua/presentation.py:7–20` — existing localisation generation.
- `mod/Data/XML/ModConfig.xml:4–6` — existing additive instance registration.

The current fixture directly invokes the stock data loader and restricts the event set. Extending it to test the proposed loading boundary is justified if the candidate advances; its existing success does not establish that boundary.

No equivalent production listener adapter or historical registration implementation was identified within the permitted baseline. There is no evidence supporting a separate harness or generalised adapter library.

## Recommended disposition

Retain D4 as a bounded investigation. Preserve the existing general event as the preferred implementation boundary.

Resolve the two major findings before authorising the candidate:

1. Establish that a genuine, observable second commitment exists and could be affected by the timing redistribution.
2. Define acceptance in terms of a changed value of waiting under comparable circumstances, rather than different random outcomes.

Then, if warranted, prove unchanged registration and introduce the smallest isolated adapter.

**Stage 8 conclusion:** Both Stage 5 major findings remain substantive. The sampling concern remains a minor simplification opportunity. No additional architectural finding is warranted. The necessary revision changes the order of investment and the evidence required to advance—not merely the wording of the proposal.

