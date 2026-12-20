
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
