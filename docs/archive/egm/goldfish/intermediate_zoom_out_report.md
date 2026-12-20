## zoom_out


*2026-12-15T17:50:50.305Z openai/gpt-6.3-astra*

# Stage 8 · Zoom-out reassessment

**Persona:** Skeptical Architect  
**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 1–193  
**Initial assessment:** `docs/egm/goldfish/zoom_out_report.md`, Stage 5  
**Verdict:** Revise before approval. Three Majors, two Nits. No Blocker.

## Overall assessment

The context is sufficient. The draft identifies a worthwhile problem, respects the game's deliberate attrition and proposes a conservative technical approach. Its distinction between returning to familiar ground and repeating a familiar decision is particularly strong.

The owner's recorded answer materially strengthens the case for a battle-first strategy (`OWNER-DECISIONS.md:11–14`). The complaint is repeated battles with little tactical choice, not primarily insufficient campaign justification. This narrows the investigation without establishing which tactical mechanism is responsible.

**The central architectural problem remains: the proposed study can select an intervention without establishing that it improves the experience the owner wants changed.** It also requires substantially more observation than necessary to select the first relevant experiment.

The target is unchanged. I found no basis for attributing any complexity to intervening comprehension or critic revisions. The findings below reassess the existing draft, including whether the owner's recorded answer changes the weight of the initial findings.

## Reassessment of Stage 5

| Initial finding | Stage 8 disposition |
|---|---|
| Diagnosis does not control intervention | **Major — unresolved.** The owner's answer narrows the problem to battles but does not establish defence as the relevant role. |
| Costly surprise used as a universal proxy | **Major — unresolved, with narrower rationale.** Post-contact decisions deserve priority, but an unexpected revision is not the only evidence of tactical depth or improvement. |
| Screening study sized like validation | **Major — unresolved.** The owner clarification makes a smaller first investigation more defensible. |
| Responsibility depends on one layout | **Nit — unresolved.** Independent hypotheses share an avoidable access dependency. |
| Staff choice can divert aftermath investigation | **Nit — unresolved.** Lower immediate priority given the owner's answer, but still a real routing problem. |

## Findings

### 1. Major — The battle-first strategy still lacks a role-matched diagnosis

**Affected scope:** Lines 9, 17, 23–26, 34, 48–56, 88–93, 168–180, 186–188.

**Evidence:** The owner identifies battle sameness and insufficient tactical choice as the primary problem (`OWNER-DECISIONS.md:11–14`). The draft correctly proposes examining attack, defence and return visits. However, line 174 defaults to both tactical comparisons unless a narrow alternative condition applies. Lines 178 and 180 conduct both comparisons as Allied defence against a Central attacker.

Line 188 permits promotion from either comparison without requiring evidence that the corresponding defensive situation was the source of the dissatisfaction.

The distinction matters. The draft itself identifies an account of repeated, disappointing assaults alongside an enjoyable defence (line 17; `docs/02-design-strategy.md:44`). The source study also identifies different offensive and defensive decision paths despite considerable shared machinery (`docs/03-code-study.md:97–103`).

**Inference and simplicity rationale:** A player could find assaults repetitive and defence already excellent. Both proposed tactical comparisons could succeed for that player while leaving the original problem untouched.

A similar mismatch exists between the responsibility test and its proposed successor. Protecting an already-owned point throughout a defence (line 180) tests divided responsibility. Securing a point and subsequently retaining it (line 93) additionally tests a change of role during battle. Evidence for the former makes the latter interesting, but does not establish that the transition is what the player needs.

These are not reasons to abandon either experiment. They are reasons to make the observed problem determine which experiment earns attention.

**Simpler alternative:** Begin with one explicit diagnostic question:

> In the repeated battle the player wants changed, which commitment can they now make without seriously considering an alternative?

Record the player's role and when that decision became routine. Select the smallest comparison capable of challenging it.

- If defence is repetitive, the proposed defensive comparisons are appropriate.
- If attacks are repetitive, seek an attacking comparison or explicitly limit defensive observations to exploratory evidence.
- If the ordinary game already provides an enjoyable counterexample, investigate why the player encounters it too rarely before proposing new behaviour.
- If the complaint cannot be reproduced, stop without requiring both tactical series.

The owner's answer should determine the initial emphasis. It does not eliminate the need to identify the particular tactical problem.

### 2. Major — The success rule measures revision more reliably than improvement

**Affected scope:** Lines 9–11, 23–25, 42–50, 162–172, 178–180, 188.

**Evidence:** Line 166 defines a costly revision through a prior plan, a visible post-contact reason, an actual change of action and a foregone alternative. The repeat signal additionally requires such a revision on the second exposure, willingness to replay and a different commitment from the matched ordinary case.

This rule determines the general stock 1916 recommendation and promotion of the two tactical candidates.

However:

- The player is not required to prefer the candidate to the ordinary case for the diagnosed reason.
- The second candidate exposure must differ from its ordinary comparator, but the rule does not establish whether repeated exposure to the candidate itself continues to support competing viable approaches.
- A correctly anticipated tactical dilemma can produce a meaningful commitment without requiring a reversal of the player's original plan.

The baseline explicitly recognises the value of preparation, allocation and marginal decisions (`docs/02-design-strategy.md:40,129,162`). It also distinguishes additional capabilities from their actual use (`docs/03-code-study.md:89–91,125`).

**Inference and simplicity rationale:** The owner's clarification makes a demanding tactical test appropriate. It does not establish that tactical depth requires surprise.

For example, a player may recognise two credible demands, understand the cost of each response and deliberately commit to one after contact. If that commitment matches the original intention, the draft can score the encounter as having no revision even when it contains exactly the strategic tension the owner wants.

Conversely, a player may revise a plan in both ordinary and candidate encounters, willingly replay both and prefer the ordinary one. The candidate can still qualify under the stated rule.

The distinction is fundamental: the project seeks to improve repeated decisions, not maximise changes of mind.

There is also a supporting measurement inconsistency. Line 170 classifies forecasts as early as before choosing a battle, whereas line 162 first explicitly solicits a forecast before deployment. A prospective campaign-selection forecast is not assured.

**Simpler alternative:** Use one primary test:

> On replay, did this situation create a consequential choice between credible alternatives that the player preferred to the ordinary experience, for a reason connected to the original complaint?

Record when the choice occurred, what was sacrificed and why the player would face it again.

Retain the strict post-contact revision measure as particularly strong evidence when examining predictable reactions or repeated waves. Do not make it the exclusive measure of tactical depth. Keep preparation and campaign consequences distinguishable from in-battle evidence rather than allowing them to substitute for it.

This changes the interpretation of existing observations; it does not require another experimental series or scoring system.

### 3. Major — The first decision still carries the cost of a validation programme

**Affected scope:** Lines 26, 84–90, 125, 145–168, 174–191.

**Evidence:** Before completing ordinary routing, the detailed plan prescribes:

- Four campaign starts covering both factions and starting years, allowing up to twelve manual battles.
- One historical Verdun attempt.
- Four layout skirmishes and four responsibility skirmishes on the default tactical route.

That is up to **21 encounters**, in addition to campaign turns and extensive manual recordkeeping, to decide whether to request one subsequent investigation.

Lines 159–164 prescribe substantial state collection for each encounter. Line 168 requires Verdun even though line 80 correctly identifies it as a reference rather than a control, and the final selection rules do not depend on its result.

The wider baseline supports broad comparisons before making balance or compatibility claims (`docs/02-design-strategy.md:215–220`). The draft, however, describes the immediate deliverable as evidence for one personal screening decision (lines 26, 147 and 166).

**Inference and simplicity rationale:** The design has not sufficiently separated discovering a promising direction from establishing that a change is safe across the game.

The owner's answer makes exhaustive initial consideration of progression, settlement and both factions less necessary. Those remain legitimate rival explanations, but they do not all need equally complete investigation before examining the recurring tactical problem.

The proposed workload also risks making fatigue and accumulated familiarity part of the observed experience. That is a methodological risk, not a claim about observed behaviour.

**Simpler alternative:** Divide the same work into conditional commitments.

1. **Discover.** Start with the player's usual campaign circumstances and role. Seek one representative repetitive fight and, if available, one worthwhile comparable fight or return.
2. **Discriminate.** Run one matched stock comparison addressing the observed difference. Record the anticipated decision, actual commitment, credible alternative, cost and comparative replay preference.
3. **Confirm.** Repeat the promising contrast before requesting a follow-up. Expand across starts, factions and other conditions when the proposed claim requires that coverage.

Use the later start when access to different capabilities appears relevant. Use Verdun when investigating a change of responsibility. Collect detailed economic and settlement evidence when those consequences are under examination or when evaluating an actual modification.

Retain the complete safety requirements at lines 123 and 157. Retain the broader balance and compatibility checks for subsequent changes. Simplifying discovery must not weaken those boundaries.

### 4. Nit — The responsibility comparison remains unnecessarily coupled to Belgian layout access

**Affected scope:** Lines 35, 54–56, 80, 176–180, 186.

**Evidence:** Step 3A requires the linked Belgian layout. Line 176 allows the responsibility experiment to proceed if only the split layout is unavailable, but provides no equivalent route when the linked layout cannot be positively identified.

The source study establishes the definitions and related templates, not menu availability (`docs/03-code-study.md:143`).

**Inference and simplicity rationale:** The responsibility hypothesis requires a stable, identifiable field with observable ownership and competing commitments. It does not inherently require the particular terrain used to investigate layout differences.

One unresolved access question can therefore prevent investigation of an otherwise independent hypothesis.

**Simpler alternative:** Prefer the linked layout for continuity. If unavailable, permit one independently identifiable stock layout satisfying the existing responsibility controls. Select it before the series and keep it fixed throughout. Do not derive any conclusion about the Belgian comparison from that substitute.

This avoids both an unnecessary dependency and pressure to build a workaround merely to obtain a control.

### 5. Nit — Staff-choice comprehension remains a possible distraction from battle consequences

**Affected scope:** Lines 58–62, 91, 102, 182, 187.

**Evidence:** The aftermath journey concerns whether the battle changed a subsequent campaign decision. Step 3B also examines comprehension of a scheduled staff choice. Line 187 gives a verified clarity lead precedence over the follow-up feasibility investigation.

The source study establishes eligibility and conditional scheduling of the Central supply-versus-Will choice, not a causal relationship between that offer and the preceding battle (`docs/03-code-study.md:38,136,146`).

**Inference and simplicity rationale:** A player can misunderstand a staff offer and independently feel that a successful battle produced no worthwhile consequence. Correcting the former does not necessarily address the latter.

The owner's clarification further reduces the immediate value of making this a competing route to the first intervention.

**Simpler alternative:** Retain the staff offer as an opportunistic observation. Advance a description experiment only when misunderstanding that particular decision explains the reported dissatisfaction. Otherwise let the battle-to-next-turn evidence determine the aftermath recommendation.

## Scope drift and architectural complexity

### Appropriate breadth to retain

The broader roadmap and future directions (lines 82–108, 135–143) are justified by the explicit request to explore beyond the initial hypothesis (`BRIEF.md:44–55`; `OWNER-DECISIONS.md:6–10`).

The draft distinguishes future possibilities from the proposed first study and explicitly rejects implementing the roadmap as a package (lines 84 and 147). Considering strategic AI, scenarios, campaign orders and persistent consequences is therefore not itself a YAGNI violation.

The relevant distinction is between **exploring alternatives now** and **requiring evidence for every alternative before making the first decision**. The latter is where the current protocol becomes unnecessarily expensive.

### Detail that earns its place

The following distinctions materially protect the validity or safety of the strategy:

- Comparing whole layout packages rather than claiming to isolate point spacing (line 80).
- Separating fresh campaign assignments from repeat visits to the same field (lines 50, 80 and 100).
- Distinguishing an unavailable or invalid comparison from an unsuccessful one (lines 155–157).
- Separating voluntary responsibility, actual ownership and settlement awards (lines 56 and 180).
- Refusing to infer hidden opponent decisions from visible arrivals alone (lines 104 and 163).
- Requiring explicit isolation, authorisation and rollback boundaries (lines 123–126 and 157).

These are not implementation weeds. They prevent misleading conclusions or unacceptable operational risk.

### Detail that should become conditional

The exhaustive encounter record, compulsory historical reference, fixed four-start sequence and default execution of both tactical series are the principal sources of avoidable complexity.

No additional framework, telemetry system, experiment manager, automated scoring mechanism or persistent research store is warranted. The single proposed human-authored record is sufficient.

## Existing systems and reuse

The technical architecture continues to satisfy the reuse principle within the permitted evidence.

- **Stock campaign alternatives:** The later start changes actual forces, capabilities and eligibility. It is a meaningful existing comparison rather than a cosmetic substitute (`docs/03-code-study.md:15,37,90`).
- **Existing battlefield packages:** The authored Belgian variants provide a plausible spatial comparison without immediately requiring new terrain, templates or a procedural generator (`docs/03-code-study.md:143–144`).
- **Existing responsibility mechanisms:** The historical Verdun sequence provides a relevant example of changing objectives, while its simultaneous changes correctly prevent treating it as a controlled experiment (`docs/03-code-study.md:145`).
- **Existing field command:** Investigating ordinary target reselection before considering a new director or persistent opponent memory is architecturally sound (`docs/03-code-study.md:101–103,147`).
- **Existing campaign authority:** Reusing scheduled orders, existing eligibility and verified outcomes avoids a parallel scheduler, new economy or speculative persistence layer (`docs/01-modding-map.md:67–69,86–89`).

The draft proposes no new software utility, class, module or helper requiring an independent implementation search. Its present repository deliverable is a human-authored Markdown record. Reuse assessment is based on the expressly permitted technical studies; no game material was inspected.

I found no material premature performance optimisation, unnecessary runtime abstraction or architectural commitment to unsupported native behaviour.

## Recommended disposition

**Retain the technical strategy. Simplify the research strategy before approval.**

The first three priorities should be understood as conditional decisions rather than a compulsory programme:

1. Identify the repeated tactical decision that has become routine in the player's relevant role.
2. Find the smallest existing contrast that might restore a consequential choice.
3. Repeat that contrast and establish whether the player actually prefers it for the diagnosed reason.

If the ordinary game already provides the desired experience, determine whether the problem is access or frequency. If a distinct layout helps, investigate the narrow data-only route. If a different responsibility helps, investigate that responsibility before adding a scenario transition. If the opponent's repeated behaviour is implicated, investigate existing selection before proposing a policy change. If the evidence is insufficient, stop.

Preserve the official data-before-script boundary, independent approval of follow-ups, balance protections and rejection of unsupported persistence.

The owner's clarification makes the central direction clearer, not larger: **find a familiar battle in which the player still has something consequential to decide. Prove that the decision is worth repeating before extending the game.**

