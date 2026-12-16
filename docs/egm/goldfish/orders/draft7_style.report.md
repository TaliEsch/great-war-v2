
*2026-12-16T14:43:35.823Z openai/gpt-6.3-astra*

# Style Goldfish — Orders, Stage 7

**Mode:** REVIEW  
**Target:** `docs/designs/orders.md`, lines 1–74  
**Revision:** `efc006e4c88c9b226268e7cd8ace4a7594c60f61`  
**Findings:** 0 Blockers, 1 Major, 4 Nits.

## Findings

### 1. Major — Early-termination message omits the unresolved-order condition

**Affected scope:** Critical User Journeys, lines 32–33; Presentation and rollback, line 58.

**Evidence:** Line 32 establishes that a witnessed loss breaks the hold irreversibly. Line 33 withdraws an **unresolved** order upon acceptance of a settlement offer. Line 58 instructs the interface to state “Early finish: not assessed.”

**Style rationale:** The player-facing sentence is broader than the rule it describes. A reader could reasonably conclude that an early finish invalidates an already witnessed failure. That interpretation also conflicts with the distinction between cancellation and failure on line 69.

**Editorial action — CALIBRATE:** Qualify the message without introducing another rule. For example: “Early finish: unresolved holds are not assessed.”

### 2. Nit — The hypothesis uses an undefined subjective rejection criterion

**Affected scope:** The Problem, line 13.

**Evidence:** The rejection criterion is “the only sensible response is always the same.” The baseline strategy distinguishes feasible alternatives, observable opportunity costs and decisions that change in response to visible circumstances (`strategy.md:38–40,64`).

**Style rationale:** “Sensible” leaves the evaluator to decide what constitutes a rational response. The sentence can express the intended rejection criterion through observable choices instead.

**Suggested wording:** “Drop the order if ordinary play always satisfies it or if the same choice remains preferable across the tested situations.”

### 3. Nit — Template ordering does not match journey ordering

**Affected scope:** Critical User Journeys, lines 31–33; Presentation and rollback, line 58.

**Evidence:** The journeys introduce the offer, successful hold, broken hold and unassessed hold in that order. The template list instead gives `HOLD`, `BROKEN`, `HELD`, `VOID`, followed by “in journey order by meaning.”

**Style rationale:** The identifier names communicate their intended meanings, but the accompanying ordering instruction contradicts the sequence of examples. A fresh reader must choose which instruction to follow.

**Suggested edit:** List `HOLD`, `HELD`, `BROKEN`, `VOID` in journey order, or remove “in journey order by meaning” and explicitly associate each identifier with its message.

### 4. Nit — Stock capability claim exceeds the stated evidence

**Affected scope:** Alternatives Considered, line 62.

**Evidence:** “It cannot distinguish the two possession histories” refers broadly to stock play. Line 11 makes the narrower claim about final counts and strategic capture reports. The stock study documents live ownership handling (`03-code-study.md:52–55`) and limits its conclusions about existing capture objectives (`03-code-study.md:40`).

**Style rationale:** The evidence supports rejecting the documented stock outcome measures as tests of uninterrupted possession. It does not establish that every stock mechanism is incapable of distinguishing the histories.

**Editorial action — CALIBRATE:** “The documented stock outcome measures do not establish uninterrupted possession. Reject them as a continuity test.”

### 5. Nit — Subjective praise adds no decision-relevant information

**Affected scope:** Alternatives Considered, line 64.

**Evidence:** “Strong exit decision” follows an explanation of the raid’s withdrawal choice and precedes the concrete reason for deferral.

**Style rationale:** “Strong” is an unsupported quality judgment. The preceding sentence already describes the decision, and the following clause identifies the missing evidence.

**Suggested edit:** Delete “Strong exit decision, but” and begin the sentence with “A point flip proves neither identity nor return.”

## Overall assessment

The draft generally distinguishes proposed behaviour, static evidence and unverified delivery. The release restrictions on line 27 and the evidence qualifications on lines 48–54 support concrete implementation and release decisions; retain them. The historical qualification on line 73 appropriately limits how the cited research may be used.

The principal editorial issue is the discrepancy between the early-finish message and the treatment of an already broken hold. The remaining findings are localized wording corrections.
