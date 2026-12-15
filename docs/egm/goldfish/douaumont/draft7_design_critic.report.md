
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
