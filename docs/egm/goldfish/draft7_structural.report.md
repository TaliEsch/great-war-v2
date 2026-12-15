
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
