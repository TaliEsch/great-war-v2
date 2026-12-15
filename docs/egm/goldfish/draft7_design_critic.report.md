
*2026-12-15T17:46:55.970Z openai/gpt-6.3-astra*

# Design Critic Goldfish — Stage 7 feature review

**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 1–144 inclusive  
**Standard:** Feature Specification Standard  
**Verdict:** Revise before approval. The strategy has a credible architecture and evaluates meaningful alternatives, but its decision criteria could still select an intervention that leaves the owner's central complaint intact.

**Findings:** 3 Major, 2 Nit. No Blocker identified.

## 1. Major — The owner's diagnosis is already narrower than the study assumes

**Affected scope:** `docs/designs/strategy.md:17–24, 34, 58–62, 88–91, 108`

**Evidence:** `OWNER-DECISIONS.md:11–14` records the owner's clarification: “It's more that it's the exact same battle repeated a bunch of times. Little strategy.” The accompanying direction explicitly prioritises battle variety and in-battle decisions over campaign-layer reasons to fight.

The draft appropriately investigates when predictability begins. However, line 34 presents the owner's experience as unanswered without stating the clarification already received. Line 90 allows an engaging field to redirect the third study to a post-battle choice. Lines 24 and 108 also allow settlement to become the principal outcome.

**Finding:** An enjoyable individual battle does not contradict the owner's diagnosis. The player might enjoy a defence, even repeatedly, while finding that the game offers too few substantially different problems across battles. Indeed, the account summarised at line 17 illustrates that distinction.

The draft could therefore promote a campaign consequence after observing one engaging tactical situation without establishing that the broader tactical complaint has been resolved. This is an inference about the proposed decision rule, not a claim that the author intends to disregard the owner.

**Recommendation:** State the owner's existing diagnosis explicitly and narrow the open question to what remains unknown: where the tactical repertoire collapses and which decisions the owner would like to see recur differently. Require evidence that repeated battles already provide sufficient tactical variation before substituting aftermath work for the third tactical comparison. Otherwise report aftermath as a separate opportunity, not an answer to the primary complaint.

## 2. Major — The replay test can reward two different but equally solved routines

**Affected scope:** `docs/designs/strategy.md:9–11, 23–26, 46–56, 80, 88–90, 100, 125`

**Evidence:** The layout comparison asks for a different costly response after contact even on the second play of each version. The campaign proposal would then fix one version to a connection and retain it on subsequent visits. The draft correctly recognises that the layouts differ as whole packages and rejects a deployment-only difference.

`docs/03-code-study.md:60–62, 143–145` establishes that existing layouts have different templates and movement conditions, and that ordinary repeat-front setup expects persistence. It does not establish that either layout generates a continuing variety of decisions. `docs/02-design-strategy.md:217–218` offers a stronger test: credible uses and refusals with an identifiable state difference.

**Finding:** Consider a player who learns to make commitment A after contact on the linked layout and commitment B after contact on the split layout. Each is costly, each displaces an alternative, and the player willingly repeats both. The proposed comparison can register a positive result even if each layout has exactly one reliable solution once learned.

That is evidence of **breadth between layouts**, not necessarily **depth within a returning battlefield**. Pinning one layout permanently could preserve the very routine the opening argument promises to challenge. Line 125's rejection of dominant routines helps, but the study does not specify how to distinguish them from successfully learned, context-sensitive play.

**Recommendation:** Separate two outcomes:

- **Breadth:** different layouts support different viable plans after familiarity.
- **Replay depth:** on a familiar layout, an observable change in circumstances makes a previously sensible commitment worth declining or revising.

Require the second outcome before claiming that layout binding addresses the central replay problem. If only breadth is demonstrated, retain the result as evidence for a wider portfolio of battle situations, with an explicit limitation on what pinning one field achieves.

## 3. Major — The responsibility experiment does not isolate the proposed change of role

**Affected scope:** `docs/designs/strategy.md:52–56, 80, 90, 93, 108, 143`

**Evidence:** The proposed third study asks the player to protect a point already held from the beginning. The later standalone scenario instead changes responsibility after securing a point. Line 108 permits a positive responsibility result to advance that scenario ahead of opponent work.

`docs/03-code-study.md:145` identifies a shipped example of successive capture, retention and additional responsibility, but also records changes in resources, timing and opposition. The draft correctly refuses to treat that example as a controlled comparison.

**Finding:** A voluntary obligation from the outset tests whether an additional constraint makes ordinary defence more interesting. It does not establish whether a transition from success to consolidation makes a previously familiar attack interesting.

The distinction matters because the initial-duty experiment can succeed through advance preparation, self-imposed difficulty or the satisfaction of perfect retention. The later scenario's proposed benefit depends on an existing commitment becoming costly to maintain as the player's job changes. Conversely, an uninteresting initial defence does not rule out an interesting transition after success.

This is not an objection to using an inexpensive voluntary test. It is a gap in what the result is allowed to justify.

**Recommendation:** Either narrow the conclusion to the value of an additional defensive obligation, or add a voluntary transition comparison on a fixed field where the player first obtains a point through ordinary play and then decides whether to consolidate while pursuing the normal result. Explicitly distinguish evidence for another simultaneous demand from evidence for a mid-battle reversal of responsibility. Use the latter to prioritise the proposed scenario.

## 4. Nit — The later stopping example establishes scarcity, not necessarily a reason to stop fighting

**Affected scope:** `docs/designs/strategy.md:95, 106, 139, 142`

**Evidence:** Line 106 correctly distinguishes strategic treasury, supply stock and field allowance. It proposes checking whether an intelligence assignment competes with another expenditure.

`docs/03-code-study.md:46, 54–55, 146` distinguishes battle termination and settlement from an intelligence objective requiring the start of a mission within five turns. `docs/01-modding-map.md:62` likewise distinguishes strategic balances from battle budgets.

**Finding:** Two strategic expenditures can compete without either being affected by the player's decision to end or continue a battle. Demonstrating that only one is affordable would establish a strategic allocation dilemma, but not the advertised stopping dilemma.

This affects a reserved direction, not the first study.

**Recommendation:** Require a demonstrable connection between the marginal commitment made by continuing the battle and the other option's later cost, availability or deadline. If that connection cannot be established, describe the example as competing strategic expenditures rather than a reason to stop.

## 5. Nit — Relative effort obscures the cost of validating the first campaign change

**Affected scope:** `docs/designs/strategy.md:84–85, 91, 100, 108, 124–126`

**Evidence:** The campaign binding is rated M. Its stated checks include two fixed alternatives and a stock control, both directions, dated variants, repeat visits, unrelated assignments, disablement and compatibility. The wider balance conditions add both factions, both starts and separate difficulty checks before support claims.

`docs/03-code-study.md:60–62, 143–144` documents the unresolved selection distribution, dated variants, persistence and potential displacement of other random assignments. `docs/01-modding-map.md:49–50` adds loader precedence and collection replacement uncertainty.

**Finding:** A bounded XML change could reasonably be M to author. The cost of establishing that it behaves safely across the stated conditions is less clearly bounded. In particular, a clean comparison against ordinary random campaign assignment may require more repeated play than proving that the intended instance loaded.

The draft does distinguish effort from balance risk, but it does not distinguish authoring effort from validation effort. This makes the data-first candidate look cheaper relative to the later scenario or Lua candidates than the evidence necessarily supports.

**Recommendation:** Identify the M rating as the cost of a bounded feasibility experiment, if intended. Separate that from the larger adoption and regression burden. State when enough evidence exists to reject the binding without running the full coverage programme.

## Assessment against the standard

### Problem and player benefit

The core proposition is strong: preserve the recognisable front while changing which commitment the player can afford to make. The draft avoids claiming that the selected public reports establish prevalence or that static definitions establish actual play frequencies. The first three studies are recognisably attempts to learn something before modifying the game.

The principal weakness is the distinction between finding **one interesting situation** and addressing **repeatedly encountering the same tactical solution**. The former is an appropriate feasibility milestone; it is not sufficient evidence of the latter.

### Architecture and feasibility

The division between campaign state, battle setup, local opponent decisions and strategic settlement is consistent with the supplied technical study. The human observation record is proportionate to the proposed first study. The explicit preference for official data before Lua, rejection of native work and refusal to assume that available definitions are selectable are technically sound.

The opponent proposal is notably restrained. It recognises existing reselection, requires an already competitive alternative and avoids a second evaluation pass. This matches the limitations documented in `docs/03-code-study.md:101–103, 147`. There is no basis in the supplied evidence for declaring that proposal impossible or for assuming it will produce the intended experience.

### Alternatives and strategic breadth

The mandatory alternatives requirement is met. Lines 110–119 give concrete reasons for rejecting or deferring alternatives rather than merely naming them. The rejection of the reserve swap and the caution around local capture rewards are particularly well supported by `docs/03-code-study.md:135–137`.

The strategy also looks meaningfully beyond a single reference game. It considers space, changing responsibilities, opponent response, preparedness, finite opportunities and strategic memory. Lines 135–143 offer plausible longer-term synthesis rather than an indiscriminate feature catalogue.

The distinction between the first three proposed studies, later candidates requiring separate design and longer-term directions is clear at lines 84 and 137. The absence of implementation-level detail for the latter is not itself a feature-specification defect. The issue is whether the proposed evidence would justify promoting those options.

### Risks and limitations

The draft addresses the important technical and operational risks for this scope: hidden state, ambiguous causality, inaccessible layouts, persistence, settlement differences, compatibility, resource drift, isolation and performance. Its refusal to equate unchanged numerical values with unchanged balance is especially important.

The remaining material risk is **false attribution of player benefit**. An interesting self-imposed challenge, a different fixed routine or an enjoyable battle followed by a meaningful campaign decision could all be useful discoveries without solving the owner's complaint. The feature argument needs to discriminate those outcomes before the roadmap can reliably rank its next investment.

## Approval recommendation

Retain the observation-first architecture, the data-before-code boundary and the breadth of later options. Revise the owner framing and the promotion criteria for layout and responsibility experiments. Approval should depend on whether the strategy can distinguish a genuinely renewed tactical decision from another rehearsed solution, not on adding further features or expanding implementation scope.
