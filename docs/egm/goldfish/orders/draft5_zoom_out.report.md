
*2026-12-16T14:13:20.391Z openai/gpt-6.3-astra*

# Zoom Out Review — Keep one open

**Target:** `docs/designs/orders.md`, lines 1–98  
**Revision:** `efc006e4c88c9b226268e7cd8ace4a7594c60f61`  
**Verdict:** Revise before implementation. Two Major findings, one Nit. No Blocker for the explicitly offline experiment.

## Context and root problem

The objective is clear. Uninterrupted possession and eventual recovery are different responsibilities, and distinguishing them directly addresses the owner's complaint about repetitive battles. The proposal appropriately preserves ordinary victory, costs and settlement. Its weakest point is establishing that the additional responsibility changes a meaningful decision, rather than merely recording another outcome.

## Findings

### 1. Major — Test the voluntary decision before investing in its machinery

**Affected scope:** Lines 13, 60–65, 75–96.

**Evidence:** Line 13 identifies player preference as the hypothesis. Line 62 rejects stock play as a continuity test because the game cannot distinguish possession histories. Lines 90–92 propose a reducer and authored counterexamples; line 96 defers actual comparisons until after binding proof. However, `strategy.md:93–95,204–214,247` already describes a voluntary objective comparison using ordinary play, observed ownership and a replay preference.

**Simplicity rationale:** The game does not need to adjudicate continuity for an observer to test whether voluntarily pursuing it changes a player's decision. Authored histories establish that different outcomes can be classified, not that the player values the distinction. The proposal risks completing the classification machinery before discovering whether the objective deserves it.

**Recommendation:** Add the voluntary, unmodified comparison as the cheapest preliminary alternative. Adapt the existing strategy protocol to the first visibly challenged point, retain the ordinary controls, and require a costly post-contact choice and an attributable replay preference. Where observations are incomplete, report unknown. Keep the offline reducer as a separate test of rule correctness, not a substitute for preference evidence. Campaign activation still requires independent binding and settlement proof.

### 2. Major — Two available destinations do not establish two competing claims

**Affected scope:** Lines 7, 11–17, 31–32, 53, 84, 92 and 96.

**Evidence:** The proposed issue condition establishes pressure at the named point and two legal, affordable, timely, mutually exclusive commitments. It does not establish why the other point benefits from commitment. The replay examples also allow the named point to change. `strategy.md:38,60–64,119,247` distinguishes depth from following a different fixed instruction. `paired-objectives.md:29,37–39` explicitly warns against a destination favoured by construction.

**Simplicity rationale:** A player who always protects whichever point the order names can switch from A to B on replay without changing strategy. Conversely, an affordable commitment to a safe point may be a meaningless alternative. Neither demonstrates the intended dilemma. A costly action by itself is insufficient evidence of an opportunity forgone.

**Recommendation:** Define the comparison in terms of **protect the named point versus spend elsewhere**, not A versus B. Require an observable reason the other commitment matters, and include a negative control where it is legal but irrelevant. For depth, hold the named point and objective fixed across a comparison and require a visible change that reverses the preferred response. Record this as an experimental criterion before proposing additional runtime detection.

### 3. Nit — Avoid a second enablement authority

**Affected scope:** Lines 44, 69, 79 and 90.

**Evidence:** Line 79 assigns a disabled switch to `ordersData.lua`. `ARCHITECTURE.md:13–14` assigns enablement to shared Config and domain tables to mechanic data. `V2/Config.lua:3–4`, `V2/Store.lua:4–7` and `MapScripts/V2_Campaign.lua:40–51` already provide the runtime gate. `tools/lua/preparation.lua:3–12` demonstrates private fixture enablement.

**Simplicity rationale:** An additional mechanic-local switch creates two potentially divergent meanings of disabled without a demonstrated need. A reducer-local flag alone cannot guarantee the absence of registrations.

**Recommendation:** Keep the ordered cases and accepted fields in mechanic data. Use the existing Config gate and fixture-local module selection. If a distinct switch is necessary, identify its independent responsibility and precedence.

## Reuse and architectural assessment

Searches of tracked `mod/` and `tools/` sources at the specified revision found no equivalent implementation of the complete proposed order.

- **Reuse the existing fixture pattern.** `tools/lua/harness.lua:1–22`, `tools/lua/preparation.lua:3–66` and `tools/lua/crises.lua:4–36` already demonstrate isolated runtime construction, dummy registration, local intent recording and dispatch. `V2/Core.lua:65–98` supports this without a production operation.
- **Keep the tactical controls separate.** `MapScripts/V2_Field.lua:47–54,80–130` provides relevant roster and lifecycle precedents, but assumes Side A, polls ownership and changes clock visibility. It is not a safe campaign adapter as written. `V2_BELLEAU.lua:10–28` and `V2_CAMBRAI.lua:15–28` implement materially different objectives.
- **Reuse experimental methods, not incompatible rules.** `tools/sim/objectives.py:9–98` already distinguishes ordered changes, interrupted observations and ownership outcomes. `tools/sim/paired.py:45–89,126–145` provides matched commitments and comparison conventions. Neither implements this particular duty. The retired `tools/lua/retired/V2_Relief.lua:25–35` supplies a useful irreversible-loss precedent, not a maintained runtime dependency.

The bounded state machine, separation of strategic and tactical evidence, refusal on uncertainty and absence of a new simulator are justified. The detailed event schema belongs in the implementation section and does not warrant an altitude finding. No premature optimization or compelling reason for a new shared abstraction was identified.

**Bottom line:** Retain the single unpaid defence order as a candidate. First establish that the player sometimes wants to disobey it for a meaningful competing opportunity. If that distinction cannot be demonstrated, keeping stock play is the simpler solution.
