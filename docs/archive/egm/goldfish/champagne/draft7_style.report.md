
*2026-12-15T20:46:09.369Z openai/gpt-6.3-astra*

# Style review — Champagne · A second demand (D4)

**Mode:** REVIEW  
**Scope:** `docs/designs/champagne.md`, lines 1–81 inclusive  
**Disposition:** 2 Major, 5 Nit. No Blocker.

## Findings

### 1. Major — The headline timing claim conflates request delay with visible response time

**Affected scope:** Lines 8, 10, 16, 56–60  
**Editorial action:** CALIBRATE

**Evidence:** Line 8 states that “the average change is **four game seconds** on a response”. Line 10 describes a French response that tends to come earlier or later. The table actually specifies changes of −4 and +4 seconds to the conditional mean **requested delay**. Line 16 distinguishes requests from creation and arrival. `docs/tests/lead.md:35–39` establishes stock scheduling behaviour using a simulated clock and a substitute creation API, not observed arrival times.

**Style rationale:** The opening makes a narrower mathematical prediction sound like an established gameplay effect. Four seconds is the magnitude of each applicable group's mean delay shift, not necessarily the overall average change or the change a player would observe. Identify the quantity, conditioning and predicted status at first mention.

### 2. Major — The variance claim is incorrect under the natural pooled interpretation

**Affected scope:** Line 62, referring to lines 56–60  
**Editorial action:** CALIBRATE

**Evidence:** “Equal use of both groups would cancel the mean change, **not** the change in variance.” The proposed intervals contain eight integer values each and partition the sixteen stock values. With equal representation among scheduled requests and uniform draws, each value has probability ½ × ⅛ = 1/16. The pooled distribution therefore has the same mean **and variance** as stock.

**Style rationale:** The sentence switches implicitly between aggregate and within-group statistics. Each group's conditional variance decreases, but the equally weighted pooled variance does not. The distinction matters because the design's proposed effect depends on mission type predicting timing, not on increasing or decreasing aggregate timing variability.

### 3. Nit — The opening misidentifies the number of opponents

**Affected scope:** Line 8

**Evidence:** “Do not enable two extra opponents' actions” grammatically attributes actions to two additional opponents. Lines 10 and 14 describe one French opponent with two unused listeners.

**Style rationale:** The possessive changes the apparent scenario scope. Identify the two additional listeners or response paths rather than implying two additional opponents.

### 4. Nit — “Anything” overstates the unused listener's input scope

**Affected scope:** Line 14  
**Editorial action:** CALIBRATE

**Evidence:** “One unused listener accepts anything” omits the upstream creation filter. `docs/tests/lead.md:34` describes four recognised object types and an ownership check. `tools/lua/champagne.lua:136–148` exercises recognised, own and unrecognised inputs.

**Style rationale:** The unused listener lacks an additional type filter; it does not accept arbitrary game events. The unrestricted wording obscures where filtering occurs and makes the later architecture diagram harder to reconcile with the problem statement.

### 5. Nit — The proposed player decision is initially stated as an established opportunity

**Affected scope:** Lines 10, 21, 30, 37  
**Editorial action:** CALIBRATE

**Evidence:** Line 10 says the player “has to decide” whether to commit another mission. Line 30 explicitly leaves the availability of two overlapping options unresolved. Line 37 correctly makes the second option a precondition. `docs/tests/lead.md:32,39` documents wing counts and the limits of the stock fixture, not simultaneous player availability.

**Style rationale:** The overview presents the intended dilemma more confidently than the supporting evidence permits. Distinguish the proposed decision from its unverified availability at first mention. The later open question remains necessary because it determines whether the feature is worth pursuing.

### 6. Nit — The alternatives repeat authorship and obscure the stock fallback

**Affected scope:** Lines 66–68

**Evidence:** All three alternatives repeat “Rejected by author”. Line 66 additionally describes preserving stock as both rejected “as the only investigation” and the default release decision if testing is inconclusive.

**Style rationale:** Repeated attribution adds no decision information. The first alternative also compresses two different decisions into an awkward qualification: whether to investigate a change and whether to retain stock for release. Distinguishing those decisions would make the disposition easier to scan.

### 7. Nit — The future direction uses an undefined abstraction

**Affected scope:** Line 80

**Evidence:** “Favour a visible change of scenario responsibility” does not identify what responsibility changes, who assumes it or what the player would observe.

**Style rationale:** The preceding alternative, overlapping timing intervals, names a concrete change. The second alternative is considerably less precise. Identify the kind of player-facing objective or obligation intended, without expanding the current feature's scope.
