## design_critic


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

## structural


*2026-12-15T17:47:12.184Z openai/gpt-6.3-astra*

# Structural Goldfish — Stage 7 draft review

**Mode:** REVIEW  
**Target:** `docs/designs/strategy.md`, lines 1–144 inclusive  
**Standard:** Feature Specification Standard  
**Verdict:** Revision required — 1 Major, 1 Nit, no Blockers.

## 1. Structural map

- H1 · The second fight for the same ground (1)
  - Author, status and date metadata (3–5)
  - H2 · Overview (7)
  - H2 · The Problem (13)
  - H2 · Goals (21)
  - H2 · Non-Goals (28)
  - H2 · Open Questions (32)
  - H2 · Critical User Journeys (CUJs) (38)
    - H3 · 1 · Discover that the game already has the answer (40)
    - H3 · 2 · One reserve, two claims (46)
    - H3 · 3 · Relief without a reward (52)
    - H3 · 4 · A fine battle, a disappointing return (58)
  - H2 · Technical Plan (Architecture) (64)
    - H3 · Keep one owner for each decision (66)
    - H3 · Ranked roadmap (82)
    - H3 · What would earn a mod? (98)
  - H2 · Alternatives Considered (110)
  - H2 · Non-Functional Requirements (121)
    - H3 · Additional Resources (128)
    - H3 · Future Improvements (135)

The document uses a single H1 and sequential heading levels. The four user journeys have consistent Given/When/Then structures. The architecture diagram is enclosed in a correctly terminated fenced block. Both tables have consistent column counts and valid separators. Lists and emphasis are consistent.

The relative document links point to the supplied baseline documents. The section fragment at line 17 corresponds to the heading at `docs/02-design-strategy.md:90`. No malformed link syntax was identified.

## 2. Findings

### S1 — Major — The established player problem is still presented as an unresolved diagnostic question

**Affected scope:** Lines 13–24, 32–36, 88–90, 108.

**Discrepancy:** The specification does not incorporate the owner's recorded clarification into its statement of the problem or its prioritisation rules.

**Evidence:** `OWNER-DECISIONS.md:11–14` records the owner's answer:

> It's more that it's the exact same battle repeated a bunch of times. Little strategy.

The decision explicitly identifies battle sameness and insufficient tactical choices as the primary problem, rather than campaign-layer motivation.

The draft's problem statement (15–19) presents campaign repetition, community complaints and possible mechanisms without stating that confirmed priority. Line 34 says the owner's experience has been queried and that the draft does not assume an answer. The goals at lines 23–24 and the branching rules at lines 90 and 108 still permit settlement or next-turn consequences to become the principal investigation.

**Rationale:** The narrower question about the timing of predictability in two remembered battles may genuinely remain unanswered. That is distinct from the broader question of which experience the owner wants improved, which the baseline answers.

A fresh reader cannot reliably distinguish those two evidence states. The resulting decision chain permits a changed campaign commitment to stand in for progress on the owner's stated tactical problem. This weakens both the problem statement and the connection between the feature's motivation, architectural priorities and verification criteria.

**Recommended correction:** State the confirmed owner priority in *The Problem*. Retain the timing and mechanism questions as open investigations. Make explicit that campaign consequences are a secondary direction unless fresh evidence establishes that they address the repeated-battle problem or the owner changes the priority. A next-turn improvement alone should not be reported as evidence that tactical sameness has been resolved.

### S2 — Nit — Resources and future directions are nested under non-functional requirements

**Affected scope:** Lines 121–143, particularly headings at 128 and 135.

**Discrepancy:** Both *Additional Resources* and *Future Improvements* are H3 headings beneath *Non-Functional Requirements*.

**Evidence:** The actual non-functional requirements occupy lines 123–126. Lines 130–133 provide document references, while lines 137–143 describe deferred design directions.

**Rationale:** The heading levels are syntactically valid, but their semantic hierarchy is misleading. Neither the bibliography nor the future feature concepts are subordinate requirements concerning privacy, compatibility, balance or performance. In particular, placing deferred concepts inside the requirements section obscures the distinction between constraints that apply now and possibilities that require later evaluation.

**Recommended correction:** Promote both headings to H2, making them siblings of *Non-Functional Requirements*.

## 3. Feature-standard compliance

### Problem statement and motivation — Partial

The overview communicates the intended experience clearly, and the problem statement distinguishes selected player testimony from static technical evidence. The caveats against treating definition counts as encounter frequencies or proof of causation are appropriate.

The principal omission is the confirmed owner priority described in S1.

### Goals and non-goals — Present

Lines 21–30 establish a bounded research deliverable, meaningful player commitments, preservation of balance, legitimate negative outcomes and explicit exclusions. The distinction between designing a future experiment and granting permission to implement it is clear.

### Proposed architecture — Present

Lines 64–108 identify ownership of campaign decisions, battlefield setup, opponent behaviour and strategic consequences. The diagram distinguishes the existing game flow from the proposed human observation layer. The progression from stock observations to reversible data changes and then bounded Lua changes is intelligible without implementation-level knowledge.

The separation between comparisons across fresh runs and continuity within one campaign (80) is particularly important. It prevents layout variation from being mistaken for remapping previously fought ground.

### Alternatives considered — Meets the mandatory alternatives rule

Lines 110–119 evaluate six alternatives with identifiable benefits and concrete rejection rationales. The discussion addresses compatibility, opportunity cost, balance changes, uncertain mission credit, unavailable starting conditions and persistence limitations.

The rejection rationales are attributed to the author rather than an unsupported maintainer decision. The proposed roadmap also retains conditional alternatives instead of treating every candidate as a committed feature.

### Risks and mitigations — Present

The document distributes risks across open questions, intervention-specific acceptance conditions and non-functional requirements. Together these cover access uncertainty, causal attribution, loader behaviour, unintended changes to other fronts, privacy, isolation, compatibility, balance drift and performance.

Lines 123–126 provide explicit boundaries and stop conditions. Lines 100–108 add candidate-specific failure modes. The standard does not prescribe a standalone heading named *Risks & Mitigations*, so its absence is not a structural failure.

### Verification and scope — Substantially present

The ranked roadmap identifies the first three investigations and gives each candidate a player problem, intervention boundary, effort, risk and continuation test. The journeys distinguish deployment novelty from meaningful decisions after contact, separate voluntary objectives from official outcomes and reject apparent variety produced by broken behaviour.

The main qualification is the relationship between those tests and the owner's confirmed primary objective, as described in S1. Detailed execution procedures, source-level changes and test harnesses are not necessary to establish compliance at feature-specification level.

## 4. Overall assessment

The draft has a coherent feature-level structure, substantive alternatives, credible scope boundaries and a useful progression from observed player behaviour to narrowly justified changes. It avoids treating the entire roadmap as a promised implementation package.

The necessary substantive revision is to establish **which player problem is already known and which causal questions remain open**. Once that distinction governs the goals and roadmap branches, the feature's motivation, architectural choices and verification criteria will form a substantially stronger chain. The remaining heading correction is editorial.

## style


*2026-12-15T17:47:39.265Z openai/gpt-6.3-astra*

# Stage 7 · Style review

**Mode:** REVIEW  
**Scope:** `docs/designs/strategy.md`, lines 1–144 inclusive  
**Findings:** 0 Blocker · 3 Major · 7 Nit

The draft generally distinguishes proposed experiments from observed behaviour and gives concrete reasons to reject unsuccessful interventions. Its main editorial weaknesses are an outdated account of the owner's position, inconsistent terminology for the proposed comparisons, and several claims or decision criteria that are less precise than the supporting evidence.

## Major findings

### 1. The owner's stated diagnosis is presented as unresolved

**Affected scope:** Lines 17, 23, 34 and 90.

**Evidence:** Line 34 says, “Already relayed; the draft does not assume an answer.” `OWNER-DECISIONS.md:11–14` records the owner's answer: repeated battles with little strategy are the primary complaint, rather than campaign-layer reasons to fight.

**Style rationale:** The specific timing of predictability in two remembered battles may remain unknown. The broader diagnosis does not. The draft does not distinguish these two levels of uncertainty, leaving readers to infer that tactical repetition and unsatisfying campaign consequences have equal support as explanations of the owner's complaint.

**Editorial action: CALIBRATE.** State the established priority and limit the open question to information the owner has not supplied. Preserve the aftermath comparison as an alternative investigation rather than presenting it as an equally supported diagnosis.

### 2. The same experimental variables acquire several names

**Affected scope:** Lines 9, 35, 46–56, 76–80, 89–90, 100 and 108.

**Evidence:** The layout comparison is variously described as dividing attention, two versions of the terrain, space, layout packages, and linked versus split layouts. The other comparison uses responsibilities, relief, voluntary intention, purpose, job and duty. The diagram introduces “scenario test” for responsibility, although the first comparison of responsibilities is an unmodified voluntary task.

**Style rationale:** A reader must reconstruct which terms identify experimental variables, which describe the intended player experience, and which denote subsequent implementation routes. In particular, “relief” does not by itself communicate the continuous-possession condition defined at lines 54–56.

**Editorial requirement:** Establish stable names for the two comparisons and distinguish the voluntary task from the later scripted scenario. Define the linked/split distinction when first introducing the layouts, rather than relying on the baseline study to supply its meaning.

### 3. An existing AI capability is stated as observed behaviour

**Affected scope:** Line 19; related lines 92 and 104.

**Evidence:** Line 19 says, “The opponent already revisits targets.” `docs/03-code-study.md:9–11,101–102` describes static inspection and establishes that target selection **can** return to the same point. It supplies no runtime trace demonstrating that recurrence. Line 104 correctly requires establishing whether the opponent actually selected the same point twice.

**Style rationale:** The declarative wording collapses a reachable selection path into an established occurrence. The subsequent qualification concerning observed frequencies does not fully correct that distinction: whether something occurred and how frequently it occurred are separate claims.

**Editorial action: CALIBRATE.** Limit the existing-behaviour claim to the capability established by the inspected selection logic. Retain the observation requirement at line 104.

## Minor findings

### 4. The opening relies on an unsupported generalisation

**Severity:** Nit  
**Affected scope:** Line 9.

**Evidence:** “A new battlefield buys a first visit” and “where the player stops having to think” introduce the problem before the evidence is presented. `docs/02-design-strategy.md:79–82,139–150` documents differing experiences and a deliberately selected sample.

**Style rationale:** The first phrase is promotional shorthand for an assumed effect of novelty. The second equates predictable play with an absence of thought, although a player may anticipate the outcome while still making difficult decisions. Neither formulation is as precise as the later commitment-and-alternative test.

**Editorial action: CALIBRATE.** Frame novelty and predictability as hypotheses about replay decisions, not universal properties of player behaviour.

### 5. The evidence summary narrows two category labels

**Severity:** Nit  
**Affected scope:** Line 17.

**Evidence:** `docs/02-design-strategy.md:141–150` reports 14 items under “Orders / feedback / convenience” and 13 under “Little effect / resets.” The draft abbreviates these to “orders or feedback” and “weak consequences.”

**Style rationale:** The counts agree, but the shortened descriptions can imply narrower coding criteria than were used. For example, the convenience category includes a request to save setup (`docs/02-design-strategy.md:117,148`).

**Editorial action: CALIBRATE.** Preserve the breadth of the original categories when quoting their counts. The existing warning against interpreting them as prevalence is justified.

### 6. Several success criteria use subjective intensifiers instead of their available definitions

**Severity:** Nit  
**Affected scope:** Lines 24–25, 50, 62, 88–90 and 104.

**Evidence:** The draft uses “meaningful commitment,” “really differs,” “real option,” “real sacrifice,” “credible” and “modest preference.” Elsewhere it offers more concrete distinctions: a named forgone alternative, changed cost or availability, and a different response after contact.

**Style rationale:** Some evaluative language is appropriate for a study of player preference. These adjectives, however, do not consistently distinguish the player's reported judgement from the observer's acceptance criterion. “Modest” and “competitive” at line 104 also leave the intended selection boundary unclear.

**Editorial requirement:** Use the existing observable distinctions consistently. Identify judgements that belong to the player and thresholds that remain to be established rather than implying they are already defined.

### 7. Two roadmap rows combine unrelated decisions under a single rank

**Severity:** Nit  
**Affected scope:** Lines 90–91.

**Evidence:** Rank 3 combines a voluntary defensive task with inspecting a post-battle choice. Rank 4 combines a campaign layout assignment with a staff-text comprehension experiment. Each row then gives a combined continuation test.

**Style rationale:** In a table intended for comparison, the reader has to determine which intervention, risk and stopping condition belong together. “Either result” at line 91 is particularly ambiguous until the reader reaches the two possible staff-choice outcomes at line 102.

**Editorial requirement:** Make the conditional branches and their corresponding acceptance criteria identifiable within the roadmap. Distinguish the two staff-choice outcomes from the layout comparison results.

### 8. The alternatives table repeatedly announces its own disposition

**Severity:** Nit  
**Affected scope:** Lines 112–119.

**Evidence:** Every row begins its disposition with “Rejected by author,” sometimes followed by a further qualification. The column heading already identifies the disposition.

**Style rationale:** Repeating authorship throughout the table adds no distinction between alternatives. It also makes immediate rejection, provisional deferral and retention as a possible eventual outcome harder to distinguish at a glance.

**Editorial requirement:** State authorship or decision status once where necessary. Preserve the substantive distinction between rejection and deferral in individual rows.

### 9. Compatibility scope is ambiguous across experiments

**Severity:** Nit  
**Affected scope:** Lines 91, 100, 124–125.

**Evidence:** Line 124 specifies “one configuration, one new campaign.” Lines 91 and 100 require separate fresh campaigns and an ordinary control; line 125 calls for both factions and both starts. `docs/02-design-strategy.md:217,220` distinguishes separate runs from reuse within an identical configuration.

**Style rationale:** The intended restriction appears to be that a campaign remains tied to its configuration, not that the entire investigation uses one campaign. That interpretation is inferential because the opening fragment does not state the unit to which “one” applies.

**Editorial requirement:** Specify whether the restriction applies per run, per configuration or across the whole investigation.

### 10. The future-improvement descriptions repeat attribution at the expense of the proposed decision

**Severity:** Nit  
**Affected scope:** Lines 139–143.

**Evidence:** Each entry begins with a group of reference titles and abbreviated mechanics. `docs/02-design-strategy.md:164–187` already contains the individual reference mechanisms and fit assessments.

**Style rationale:** The repeated “Combine” or “Borrow” construction makes the section read partly as a catalogue of influences. Phrases such as “commitment across layers,” “future cost” and “situational choices” are too compressed to explain the borrowing independently. The concrete player decisions and rejection tests later in each entry carry more information.

**Editorial requirement:** Foreground the proposed decision and retain attribution where it explains a specific mechanism or constraint. Avoid duplicating the baseline catalogue merely to demonstrate breadth.

## Overall assessment

The feature range does not need a wholesale tonal change. The strongest passages are those that specify what the player gives up, what the observer can establish and when an experiment should stop. Preserve that distinction, particularly in the treatment of inaccessible layouts, ambiguous capture credit, separate resource accounts and isolation requirements. The principal revision priority is to align the opening diagnosis and terminology with the evidence and decision criteria already available.

