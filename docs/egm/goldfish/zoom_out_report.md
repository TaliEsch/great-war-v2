## zoom_out


*2026-12-15T17:43:32.561Z openai/gpt-6.3-astra*

# Stage 5 · Zoom-out review

**Persona:** Skeptical Architect  
**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 1–193  
**Verdict:** Revise before approval. Three Major findings, two Nits. No Blocker.

## Context and overall assessment

The document supplies sufficient context. The objective is to make repeated play more rewarding without dismantling the game's deliberate attrition, economic constraints or historical character. The distinction between familiar ground and familiar decisions is useful. The draft also correctly treats the available player accounts and static source inspection as evidence for hypotheses, not a diagnosis of the owner's experience.

The main weakness is architectural, but not technical: **the study is better at selecting between proposed interventions than deciding whether either intervention addresses the player's problem.** It can collect substantial evidence about interesting defensive skirmishes without establishing that defensive skirmishes are the experience worth changing.

The technical direction is appropriately conservative. Retain it. Simplify the decision that precedes implementation.

## Findings

### 1. Major — The diagnosis does not control which intervention gets tested

**Affected scope:** Lines 9, 23–26, 34, 88–90, 168–180, 186–188.

**Evidence:** The opening goal is to locate where predictability begins. Step 1 collects campaign observations across roles and starts. Yet line 174 routes almost every case that does not qualify for a narrow early exit into both tactical comparisons. Lines 178 and 180 fix both comparisons to Allied defence against a Central attacker. Line 188 can advance a successful comparison without requiring that the corresponding problem was observed in that role during campaign play.

This matters because the draft itself describes a player who tired of assaults but enjoyed a defence (line 17; `docs/02-design-strategy.md:44`). The baseline also distinguishes strategic incentives, tactical repetition and command friction (`docs/03-code-study.md:122–129`).

**Inference and simplicity rationale:** Consider a player who finds repeated manual attacks tedious, enjoys defence already and dislikes neither progression nor settlement. That player can satisfy the routing conditions for both defensive trials. A successful defensive comparison could then justify investigating a new campaign binding, despite the original complaint remaining untested.

There is also no explicit ordinary exit for a player who now enjoys the stock campaign and reports no material dissatisfaction. The later-start exit is not equivalent to that outcome.

**Simpler alternative:** Make the first decision a statement of the observed problem:

> In which role, at which stage, does the player stop wanting another encounter, and what decision has become unnecessary?

Require a connection between that answer and the next comparison. A defensive comparison is justified for a defensive complaint, or as an explicitly exploratory analogy with no direct promotion to a campaign intervention. If attacks are the problem, seek an attacking comparison. If no meaningful dissatisfaction recurs, recommend stock play or stop.

Retain the existing owner question at line 34 as a useful starting point rather than a prerequisite that blocks all research.

### 2. Major — A costly surprise is being used as a universal proxy for depth

**Affected scope:** Lines 23–25, 42–44, 139–142, 162–172, 178–180, 188.

**Evidence:** Line 166 requires an actual change of action prompted by a visible post-contact event. Different starting placements score zero. The same criterion feeds the stock 1916 recommendation and both tactical comparisons. However, the document explicitly seeks to distinguish campaign selection and deployment from later predictability. The future directions also recognise preparation, positioning and competing commitments as worthwhile sources of variety.

The baseline identifies players who enjoy preparation and marginal spending decisions (`docs/02-design-strategy.md:40, 129`). The source study describes technologies and fatigue effects that can change **when** players fight, not necessarily their actions after contact (`docs/03-code-study.md:89–90`).

**Inference and simplicity rationale:** A player who correctly anticipates a difficult situation and sacrifices one opportunity to prepare for another can have a better experience without ever revising the plan. A later start might solve the player's problem in precisely this way and still fail line 172. Conversely, two setups can both be enjoyable, with different costly revisions, without the candidate improving the experience that prompted the study.

There is a related measurement gap: line 170 classifies forecasts from before battle selection, but line 162 first explicitly solicits a forecast before deployment. The earliest strategic commitment may already have happened.

**Simpler alternative:** Use one common question across layers: **Did the familiar situation create a meaningful choice the player would willingly face again?** Record where the choice occurred and which credible alternative was sacrificed.

- For campaign selection or preparation, count a changed commitment made before battle.
- For a predictable second wave, retain the existing strict post-contact revision test.
- For aftermath, retain the requirement for a demonstrably different next option.

Ask whether the candidate is preferable to the ordinary case **for the diagnosed reason**, not merely whether it is independently replayable. This preserves the strongest existing tactical test without redefining the whole project's goal around surprise.

### 3. Major — The initial screening study is sized like a validation programme

**Affected scope:** Lines 84–90, 125, 145–168, 174–191.

**Evidence:** Before ordinary routing, step 1 prescribes four campaign starts covering both factions and years, up to twelve manual battles in total, and one historical scenario attempt. The default tactical route adds eight fresh skirmishes. That is up to **21 encounters**, plus strategic turns and recordkeeping, before selecting one follow-up.

Lines 159–164 prescribe detailed state capture for each encounter. Line 168 includes Verdun in the initial sequence even though line 80 correctly says it is not a control and the final decision rules do not require its result.

The baseline supports checking both sides, starts and balance outcomes before broad claims (`docs/02-design-strategy.md:217–220`). The draft, however, defines its current output as one personal screening decision rather than certification of compatibility or balance (lines 26, 147 and 166).

**Inference and simplicity rationale:** The study pays much of the cost of broad validation before demonstrating which experience warrants investigation. This also risks introducing fatigue and familiarity into the very experience being measured. That risk is an inference, not an observed effect.

**Simpler alternative:** Distinguish discovery from validation.

1. **Discover:** Start with the player's ordinary faction, start and role. Seek one dull encounter and one worthwhile comparable encounter or return. Record the anticipated plan, actual commitment, alternative forgone and willingness to replay.
2. **Discriminate:** Run one matched stock comparison addressing that difference. Use 1916 for progression, the layout comparison for spatial pressure, the voluntary duty for responsibility, or the existing campaign record for aftermath.
3. **Confirm:** Repeat the promising contrast before requesting a follow-up. Expand to the other side, starts and compatibility cases when the intended claim requires them.

Keep the current bounded campaigns as a fallback if the first sample is inconclusive. Make Verdun conditional on investigating a change of responsibility. Collect the full economic ledger when economic consequences are the hypothesis or when evaluating an actual change.

This reduces the initial commitment without relaxing the safety requirements at lines 123 and 157 or the later balance requirements.

### 4. Nit — The responsibility experiment unnecessarily depends on one specific layout

**Affected scope:** Lines 35, 54–56, 80, 176–180, 186.

**Evidence:** Step 3A requires the linked Belgian layout even if the layout comparison cannot be conducted. Line 176 correctly permits proceeding when the split variant alone is unavailable, but not when the linked variant cannot be identified.

The baseline establishes the existence of the Belgian definitions, not their menu availability (`docs/03-code-study.md:143`). The stated responsibility hypothesis requires an unchanged field and observable competing commitments, not a comparison between Belgian variants.

**Inference and simplicity rationale:** An access problem specific to one candidate can unnecessarily prevent testing an independent hypothesis. The design couples two questions that it otherwise makes an effort to separate.

**Simpler alternative:** Prefer the linked layout for continuity. If inaccessible, permit one identifiable stock defensive layout satisfying the same ownership, visibility, opposition and repeatability requirements. Fix it before the series and use it for both conditions. Make no claim about Belgian layouts from that result.

### 5. Nit — An unrelated staff choice can divert an aftermath investigation

**Affected scope:** Lines 58–62, 91, 102, 182, 187.

**Evidence:** The aftermath journey concerns whether a battle changed subsequent campaign options. Step 3B combines that investigation with comprehension of an encountered staff trade. Line 187 gives the verified clarity lead precedence over the follow-up feasibility study.

The source study establishes that the Central supply-versus-Will choice is a conditional scheduled offer, not a demonstrated consequence of the preceding battle (`docs/03-code-study.md:38, 136, 146`).

**Inference and simplicity rationale:** A player can misunderstand that particular offer while independently caring about the lack of consequences from a successful battle. Improving the offer's description might be useful, but it would not necessarily address the reason the player entered the aftermath route.

**Simpler alternative:** Keep the staff offer as an opportunistic comprehension observation. Advance it only if misunderstanding that decision explains the reported dissatisfaction. Otherwise retain the battle-to-next-turn comparison as the deciding evidence. The existing decision and outcome panes are sufficient for this first investigation.

## Existing systems and reuse

The draft makes good use of the mechanisms established in the permitted baseline:

- **Existing starts:** The 1916 campaign is a genuine alternative with different technology, forces and event eligibility, not merely a cosmetic date change (`docs/03-code-study.md:15, 37, 90`).
- **Existing field packages:** Testing authored layouts before producing new terrain is sensible. The distinction between a layout package and objective spacing, and between a fresh assignment and a persistent return, is important (`docs/03-code-study.md:60–62, 143–144`).
- **Existing command logic:** A bounded change at normal target reselection is preferable to a second director or persistent opponent memory. The documented selection path supports investigating that possibility without assuming the observed cause (`docs/03-code-study.md:101–102, 147`).
- **Existing campaign authority:** Reusing scheduled orders and verified state rather than introducing a parallel scheduler, new currency or save format is consistent with the documented interfaces and their limits (`docs/01-modding-map.md:67–69, 87–89`).

The draft proposes no new software utility, module, class or helper requiring a separate implementation search. Reuse assessment is therefore based on the supplied system studies, not independent inspection of game material.

I found no material premature performance optimisation or unnecessary runtime abstraction. The excessive detail is concentrated in the proposed research protocol, not the software architecture. The wider inspiration and deferred alternatives are appropriate to the owner's explicit request to explore broadly (`BRIEF.md:44–55`; `OWNER-DECISIONS.md:6–10`).

## Recommended disposition

Keep the phased roadmap, stock-first approach, official data-before-script boundary, rejection of unverified persistence and separation of later proposals. Change the order of commitment:

**Identify an unwanted experience → find a worthwhile stock counterexample → repeat the smallest relevant contrast → decide whether anything needs changing.**

The first deliverable should be able to conclude that the game already contains an enjoyable experience, that the enjoyable experience is too rare, that the problem lies elsewhere, or that there is insufficient evidence. Only then should it choose among layout, responsibility, opponent response and campaign consequences.

The strongest simplification is not deleting ambitious possibilities. It is making them compete for attention **after** the player's actual problem has earned an intervention.

## inventive_catalyst


*2026-12-15T17:44:49.303Z openai/gpt-6.3-astra*

No false compromise detected

