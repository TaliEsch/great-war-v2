
*2026-12-16T14:12:58.787Z openai/gpt-6.3-astra*

## Finding 1 — Separate the player-preference test from the engine-integration test

**Severity:** Major (advisory)

**Affected Scope:** The Problem (line 13), Alternatives Considered (lines 62–63), Detailed Implementation Plan (lines 92–96).

**False Compromise:** The draft treats the stock game's inability to assess continuous ownership as a reason to reject stock play as a test of continuity. That limitation applies to automatic adjudication, but not necessarily to testing whether the responsibility changes a player's decisions.

**Evidence:** Line 13 identifies player preference as the hypothesis. Line 62 rejects stock as a continuity test. Line 92 correctly limits synthetic replays to authored counterexamples, while line 96 places the live comparison after proof of the integration bindings. The approved `strategy.md` (lines 94–95, 212–214 and 247) already describes a voluntary objective comparison using stock play, independently observed ownership, recorded sacrifices and replay preference.

**Inference:** The proposed sequence unnecessarily couples evidence of tactical value to the availability of a reliable tactical adapter. The team could resolve difficult callback, identity and presentation questions before discovering that players consistently prefer ordinary play. Conversely, an unavailable binding could prevent investigation of an otherwise worthwhile decision.

**Proposed Resolution — Extraction / Taking Out:** Separate behavioural validation from automated adjudication. Define a distinct, subsequently authorised stock-play comparison in which the player knows the voluntary rule in advance and the first qualifying visible challenge identifies the point. Compare ordinary and voluntary play in reverse-order pairs, recording both feasible commitments, the actual sacrifice, the visible reason for any reversal and replay preference. Keep uncertain ownership histories unassessed. Preserve every existing integration and release gate; the comparison neither authorises activation nor substitutes for campaign proof.

**Secondary Liabilities:** This introduces a separate observation protocol and additional play-test time. Voluntary instructions can influence attention and carry over into control runs. Human observation may miss brief ownership changes, and qualifying encounters may be scarce. Consequently, this comparison can establish evidence about the decision and player preference, but cannot certify continuous event coverage, HUD delivery or automated adjudication.
