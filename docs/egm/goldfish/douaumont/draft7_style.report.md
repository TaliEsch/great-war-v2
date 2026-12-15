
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
