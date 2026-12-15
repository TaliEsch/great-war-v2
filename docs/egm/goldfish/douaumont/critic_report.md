## design_critic


*2026-12-15T22:03:29.753Z openai/gpt-6.3-astra*

# Design Critic Review — Douaumont F1

**Scope:** `docs/designs/douaumont.md`, lines 1–89 only.  
**Standard:** Feature Specification Standard.  
**Verdict:** Approve the geometric feasibility study only. Revise the criteria for retaining a playable field before authorising the subsequent stages.

The proposal makes a credible case for investigating divided possession at Douaumont. The historical evidence supports the situation, the engine evidence supports investigating separate ownership and occupation, and the comparison is substantially better controlled than the existing French Forts variants. The principal weakness is that the proposed evidence could establish a difference between layouts without establishing the intended improvement to play.

## Findings

### 1. The comparison can reward removing a useful shoulder position rather than creating a useful fort position

**Severity:** Major  
**Affected scope:** `docs/designs/douaumont.md:8, 21, 57–59, 65–67, 88`

**Evidence:** R and F relocate the same trench. The decision comparison requires a placement-attributable preference switch, but its listed alternatives are fort, village, wait and abstain. It does not explicitly distinguish committing to the fort ground from committing to its occupiable position. The feasibility baseline expressly rejects a position that can be ignored (`docs/tests/fort-feasibility.md:46`).

**Finding:** Relocation is a valid single intervention, but it has two consequences: the shoulder loses a position and the fort gains one. Suppose the shoulder previously made a village commitment viable. Removing it changes the preferred commitment, while the new fort position contributes nothing to that decision. The matched comparison could detect a genuine relocation effect, and separate entry and exit checks could succeed, without demonstrating the proposed fort dilemma.

**Recommendation:** Require decision evidence that distinguishes occupation, leaving the position empty and contesting the ordinary flag. Record whether the changed preference depends on a credible use or threat of use of the fort position. A model sensitivity check that removes the position's occupancy contribution while preserving the surveyed geometry could help discriminate the explanations. Classify a shoulder-removal effect separately.

### 2. The model risks manufacturing the scarcity that is supposed to emerge from ordinary play

**Severity:** Major  
**Affected scope:** `docs/designs/douaumont.md:8, 22, 36–38, 57, 66–67`

**Evidence:** The model requires one shared finite commitment per seat. The playable proposal preserves ordinary forces, allowances, reinforcement eligibility and construction. The existing paired model demonstrates expenditure competition under deliberately limited synthetic policies, not the availability of substitutes in a real skirmish (`docs/tests/paired-objectives.md:17, 51, 63, 78`).

**Finding:** A company cannot be in two places at once, but that alone does not establish a sacrifice for the player. Another available company, an existing occupied work or ordinary construction might satisfy the second demand in time. The specification recognises free occupation and construction as risks but does not explicitly require the model's scarcity assumption to match the observed alternatives available to the whole side.

**Recommendation:** Make simultaneous fulfilment a competing policy wherever ordinary conditions permit it. Require evidence that neither an affordable substitute nor timely reassignment removes the sacrifice. Test sensitivity to the next available commitment. If the switch exists only under an artificially restricted dispatch policy, reject it as evidence of the player benefit.

### 3. A difference between R and F is not yet a reason to retain either over stock

**Severity:** Major  
**Affected scope:** `docs/designs/douaumont.md:21–22, 54, 64, 66–67, 73, 88`

**Evidence:** Split French Forts is an optional benchmark. The proposed acceptance criteria require pressure-dependent choices, a matched placement difference and a reason to replay. The approved strategy distinguishes breadth from depth and prefers accessible stock situations that already resolve the complaint (`docs/designs/strategy.md:38–40, 93–99, 156`).

**Finding:** R and F could both offer worthwhile decisions, differ from each other, and still reproduce an accessible stock dilemma. Conversely, the difference might establish that R is preferable to F. The diagram permits retaining either, but the text supplies no comparative selection rule beyond rejecting some failures. Isolating the placement effect answers the research question; it does not establish the incremental value of maintaining a new field.

**Recommendation:** Separate the experimental verdict from the product verdict. Specify what would favour F, favour R, or favour existing stock. Require a distinct viable trade-off or demonstrated replay preference attributable to the identified problem, not merely a preference reversal somewhere in the comparison. If stock access is unavailable, report incremental breadth over stock as unresolved rather than established.

### 4. The later evidence sequence understates its dependence on actual game observations

**Severity:** Major  
**Affected scope:** `docs/designs/douaumont.md:47–54, 63–67, 80`

**Evidence:** The diagram places survey and paired modelling before short smoke. Map gate v1 requires observed visibility, coverage, legal exits and withheld arrival checks for a complete survey (`docs/designs/map-analysis.md:40–42, 65–69`). The simulator's existing calibration does not validate coupled choices, geometry or AI behaviour (`docs/tests/simulator.md:69–76`; `docs/tests/paired-objectives.md:71–78`). The latest lead evidence records no menu observation or calibration and a 90-second sandbox lifetime (`docs/tests/lead.md:105–111`).

**Finding:** A complete survey and a calibrated placement comparison cannot presently be obtained from editor outputs and existing simulator results alone. Moreover, a short autonomous smoke can demonstrate interaction and observed responses, but cannot itself supply a human replay preference. The specification appropriately leaves unseen requirements open; it does not make sufficiently clear how much of the proposed evidence depends on access and observation beyond the final smoke.

**Recommendation:** Distinguish provisional offline screening, separately authorised live measurement, calibrated comparison and final smoke. Identify replay preference as separate human evidence, or explicitly limit autonomous conclusions to observed decision opportunities. Do not extend runtime guards to obtain missing evidence. This is a downstream dependency, not a reason to block the sketch.

### 5. The cost of moving beyond the sketch deserves an explicit scope estimate

**Severity:** Nit  
**Affected scope:** `docs/designs/douaumont.md:30–32, 50–54, 63–66, 80`

**Evidence:** The existing editor automation accepts only three recipes and explicitly checks Quentin-specific filenames (`tools/editor/isolate.py:55–57, 74–85`; `tools/editor/create.steps:44–73`). The measured clean creation took 98.86 seconds, before authoring actual control arrangements or verifying game behaviour (`docs/tests/editor.md:34–40`). The project ranks fortress maps as stretch work under a one-week deadline (`BRIEF.md:95–109`).

**Finding:** The preliminary drawing is inexpensive. The subsequent proposal requires new editor automation, two validated arrangements, role-specific template verification, a new coupled model and live measurement. The existing editor workflow is a precedent, not a reusable Douaumont authoring pipeline. Its measured creation time also exceeds the cited lead runtime limit if that limit applies unchanged to editor work.

**Recommendation:** State the relative effort of the sketch and downstream validation separately. Identify the guard-compatible editor workflow and model extension as prerequisites for a later investment decision. Preserve the current two-hour blocker rule.

## Standard compliance and scope boundaries

- **Problem, goals and historical rationale:** Adequately established. The 26–27 February choice is supported by `docs/research/forts.md:25–28`. The proposal correctly avoids treating later damage or literal elevation as executable terrain evidence.
- **Alternatives:** Meets the mandatory evaluation requirement. Stock, decoration, additional benefits, scripted relief and Vaux interiors receive concrete rejection or deferral reasons. The main remaining issue is comparative adoption, not absence of alternatives.
- **Architecture and limitations:** The separation of terrain, movement, ownership, occupation and template identity is credible. The two-point arrangement, February settings and isolated template binding are explicitly unresolved, not asserted capabilities.
- **Balance:** The planned checks are appropriate, but the later protocol should explicitly reject repeatable one-sided outcome or loss drift beyond matched stock variation, consistent with `docs/tests/fort-feasibility.md:55`. Checking bias without specifying its consequence is insufficient for adoption.
- **Security and reversibility:** The proposed private, isolated, reversible scope is appropriate. No new runtime service, persistent state or global AI change is proposed.

**Final disposition:** No blocker to the authorised geometric study. A successful sketch should establish only that the proposed spatial separation remains worth investigating. It must not be interpreted as evidence of playable scarcity, strategic improvement, balance or readiness for integration.

## structural


*2026-12-15T22:03:43.846Z openai/gpt-6.3-astra*

# Structural review — Douaumont F1 · Stage 7

**Target:** `docs/designs/douaumont.md`, lines 1–89 inclusive  
**Standard:** `feature-spec-standard.md`  
**Verdict:** Revision recommended. No structural blocker to the proposed geometric feasibility study. Two major ambiguities remain in the eventual feature acceptance criteria.

## Structure and standard compliance

The target contains one H1, seven H2 sections and six H3 subsections.

- H1 — Douaumont · Two places, one reserve (F1) (1)
  - H2 — Overview (6)
  - H2 — The Problem (12)
  - H2 — Goals (18)
  - H2 — Non-Goals (24)
  - H2 — Open Questions (28)
  - H2 — Critical User Journeys (34)
  - H2 — Technical Plan (Architecture) (41)
    - H3 — One field, one difference (43)
    - H3 — What would justify keeping it? (61)
    - H3 — Alternatives Considered (69)
    - H3 — Non-Functional Requirements (78)
    - H3 — Additional Resources (82)
    - H3 — Future Improvements (86)

Heading levels are sequential and logically nested. The standard specifies required subject matter rather than exact heading names, levels or ordering. The placement of alternatives and non-functional requirements under architecture is therefore compliant.

The alternatives evaluation is substantive. Lines 71–76 document benefits and concrete rejection rationales for four alternatives, including retaining stock. None improperly attributes a rejection to a maintainer.

Risks and mitigations are distributed across the problem statement, open questions, architecture and non-functional requirements. A separate risk heading is not mandatory. The document addresses operational isolation, reversibility, compatibility, misleading presentation, uncertain engine behaviour and the limits of the existing models.

The numbered lists, bullets, fenced diagram, alternatives table and relative Markdown links are well formed. All eight linked destinations correspond to supplied baseline documents.

## Findings

### 1. Major — The pressure-response requirement does not explicitly apply to the treatment being retained

**Affected scope:** Goals, line 21; What would justify keeping it?, lines 66–67; Future Improvements, line 88.

**Evidence:** Line 66 requires a reproducible preference switch across pressure for each seat and a switch between R and F at matched pressure. It does not specify which version must exhibit the pressure-driven switch. Line 88 rejects an always-preferred fort or an ineffective placement. The strategy distinguishes situational depth on the same layout from differences between layouts (`docs/designs/strategy.md:36–40`).

**Inference and rationale:** The stated criteria could be read as satisfied when both seats respond to pressure in R, while F consistently favours the village and differs from R under one pressure condition. Placement would demonstrably affect preference without preserving the situational choice that motivates the feature. The explicit rejection of an always-preferred fort does not cover every such fixed answer.

Require pressure-dependent choice for each seat **within F itself**, separately from the matched R/F placement contrast. This is a feature acceptance condition, not a request for a detailed experimental protocol.

### 2. Major — Balance measurements lack an explicit rejection rule

**Affected scope:** Goals, line 22; What would justify keeping it?, lines 65–67; Future Improvements, line 88.

**Evidence:** The specification requires controlling for outcomes, checking ordinary results, supply, losses and side bias, and excluding an easier win as evidence of replay value. It explicitly rejects several access failures. It does not explicitly reject a treatment that creates a repeatable one-sided outcome advantage despite introducing a genuine decision.

The supplied fortress feasibility baseline expressly rejects repeatable one-sided outcome or loss drift beyond matched stock variation (`docs/tests/fort-feasibility.md:55`). The strategy makes the same distinction between preserving numerical settings and preserving balance (`docs/designs/strategy.md:165–167`).

**Inference and rationale:** A treatment could satisfy the decision and replay requirements while materially favouring one faction. Recording that advantage is not equivalent to making it disqualifying. The owner requires balanced maps as well as interesting ones (`OWNER-DECISIONS.md:19–22`).

State that persistent one-sided drift outside the predeclared acceptable comparison range prevents retention, and that insufficient evidence prevents a balance claim. Numerical thresholds can remain deferred to the later protocol.

### 3. Nit — The architecture diagram obscures the dependency on earlier live observations

**Affected scope:** One field, one difference, lines 47–55; What would justify keeping it?, lines 63–67.

**Evidence:** The diagram presents survey and role checks, paired modelling and short smoke in that order. The referenced survey requires observed in-game visibility, coverage and legal arrivals (`docs/designs/map-analysis.md:42,65–69`). The model comparison is inconclusive without calibration, which also requires independent live observations (`docs/tests/simulator.md:59–76`).

**Inference and rationale:** A fresh reader could interpret the final smoke as the first required runtime observation and assume that the preceding gates can be completed entirely offline. The prose does not prohibit earlier observations, so this is a dependency clarification rather than a demonstrated circular requirement.

Distinguish prerequisite live survey and calibration evidence from the final comparative smoke in the architectural flow. Preserve the separate approval boundary for everything beyond the geometric study.

## End-to-end assessment

The primary design chain is coherent: repetitive battles motivate a scarce commitment; historically divided possession supplies competing demands; an unchanged field with one relocated stock position isolates the proposed intervention; survey, paired comparison and live observation address progressively stronger claims.

The specification correctly separates geometric plausibility from editor support, runtime compatibility and demonstrated player benefit. Its historical limitations, exclusion of custom rewards, preservation of ordinary rules and willingness to retain stock are consistent with the supplied evidence.

The outstanding issues concern **what evidence authorises keeping F**, not how to implement it. Neither major finding requires expanding the initial study, specifying code changes or supplying experimental results before design approval.

## style


*2026-12-15T22:03:54.498Z openai/gpt-6.3-astra*

# Style Goldfish — Douaumont F1, Stage 7

**Mode:** REVIEW  
**Scope:** `docs/designs/douaumont.md`, lines 1–89 inclusive  
**Findings:** 0 Blockers · 3 Major · 5 Nits

The draft generally distinguishes the proposed experiment from demonstrated capability. The most consequential editorial issues concern how the reader interprets the comparison and decides whether to retain it. No rewrite is necessary for this review.

## Major findings

### 1. The decision alternatives are not mutually intelligible

**Affected scope:** Line 66, *Decision comparison*.

**Evidence:** The draft asks the reader to compare “fort, village, wait and abstain.” It does not distinguish waiting from abstaining. The existing comparison in `docs/tests/paired-objectives.md:51–63` treats waiting as a delayed response policy and uses abstention for an inconclusive analytical judgement.

**Style rationale:** The list mixes terms that the cited evidence uses at different levels of decision-making. A reader cannot tell whether abstention means declining to commit the company for the remainder of play or declining to rank the alternatives because evidence is insufficient. Those interpretations produce different comparisons. Define the behavioural distinction and reserve separate terminology for an analytical refusal to decide.

### 2. Negative evidence and insufficient evidence receive overlapping dispositions

**Affected scope:** Lines 66, 73 and 88, *Decision comparison*, *Alternatives Considered* and *Future Improvements*.

**Evidence:** Line 66 says “Inconclusive if the choice disappears or calibration is absent.” Line 73 prefers stock if the comparison adds no decision. Line 88 likewise retains stock if the fort has no effect. `docs/tests/fort-feasibility.md:55–58` distinguishes choices that disappear on repetition from missing challenges or conflicting sensitivity evidence.

**Style rationale:** “The choice disappears” could describe either a reproducible negative finding or an inability to establish whether the choice exists. The draft gives the reader no explicit distinction between those cases. Both may prevent adoption, but they support different conclusions about the proposal. Clarify which observations warrant rejection and which leave the question unanswered.

### 3. The replay comparison lacks an identifiable pair

**Affected scope:** Line 67, *Short game proof*; related lines 57 and 64.

**Evidence:** “Pair the second exposure with the reference” follows instructions covering fresh stock, both treatments, both human sides and a disabled comparison. Line 57 defines R as the reference, while line 64 also introduces an unchanged stock benchmark. The strategy distinguishes a repeated matched pair from a second encounter alone (`docs/designs/strategy.md:93–95`).

**Style rationale:** The reader cannot determine which condition receives a second exposure, whether its comparison is also a repeat, or whether the same player and role supply both observations. The reference label itself is defined; the unit of comparison is not. Specify the intended pairing at feature level without importing the later experimental protocol.

## Minor findings

### 4. The problem statement makes an unsupported categorical claim

**Affected scope:** Line 14, *The Problem*.

**Evidence:** “New art cannot fix that.” The owner identifies repetition and limited strategy as the problem (`OWNER-DECISIONS.md:11–14`). The strategy says novelty alone does not qualify as evidence of improvement (`docs/designs/strategy.md:38–40`).

**Style rationale:** Neither source establishes that visual changes can never affect tactical decisions. The experimentally relevant point is that visual novelty alone would not demonstrate the intended improvement.

**Editorial action:** `CALIBRATE` — limit the assertion to what this comparison would accept as evidence.

### 5. The instruction to control outcomes is ambiguous

**Affected scope:** Line 22, *Goals*, item 3.

**Evidence:** “Control for outcomes as well as settings.” Line 66 subsequently asks for comparison of results, supply, losses, remaining options and side bias.

**Style rationale:** Controlling for outcomes can mean holding them constant, adjusting for them statistically or checking for unintended differences. These are not equivalent. The later paragraph suggests the third interpretation, but the goal does not say so. Distinguish fixed experimental inputs from measured effects.

### 6. The Allied journey obscures the player's decision

**Affected scope:** Line 37, *Critical User Journeys*, item 2.

**Evidence:** The player can “pursue the ordinary result” and should compare “pressing on with preserving the village.” The direction of the fort flag change is unspecified.

**Style rationale:** “Ordinary result” could mean stock victory, ownership of the fort or continuation of the current advance. Without stating who gained the flag, “pressing on” also lacks a definite destination. The journey's useful distinction between ownership and occupancy is harder to follow than necessary.

### 7. The terrain paragraph ends with an unclear authority claim

**Affected scope:** Line 45, *One field, one difference*.

**Evidence:** “Labels identify places; ordinary teammates, indicators and fog remain authoritative.” The feasibility evidence distinguishes displayed ownership, actual ownership, visibility and concealed occupants (`docs/tests/fort-feasibility.md:15–16`).

**Style rationale:** “Ordinary teammates” has no defined function in the proposal. More importantly, the sentence groups people, interface indications and visibility restrictions as authorities without specifying what each establishes. This muddies the distinction between information available to the player and state verified by the experiment.

### 8. The alternatives table assigns benefits without evidence

**Affected scope:** Lines 74–75, *Alternatives Considered*.

**Evidence:** The benefits include “Clear landmark at low cost” and “Easy to communicate a second priority.” The draft itself requires later checks for misleading decoration and unreadable ownership (line 63). The feasibility note establishes the existence of decorative objects but not their placement cost or legibility (`docs/tests/fort-feasibility.md:13`).

**Style rationale:** “Clear,” “low cost” and “easy” present anticipated advantages as established qualities. No comparative effort or comprehension evidence is supplied. The rejection rationale does not depend on establishing those qualities.

**Editorial action:** `CALIBRATE` — identify these as potential benefits rather than demonstrated ones.

## Overall assessment

The historical framing, limited approval scope and distinction between source evidence and observed gameplay are appropriately restrained. The repeated restrictions on free occupants, additional benefits and settlement credit serve identifiable decisions at different stages; they are not redundant merely because they recur.

Prioritise the terminology and decision rules in lines 66–67. Those passages determine whether independent readers would interpret the same evidence consistently.

