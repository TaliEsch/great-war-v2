# Research investment · a laboratory or an operation?

**Author:** The Great War V2 project · **Date:** 16 December 2026 · **Status:** parked after the [XML scale audit](../research/scale-parity.md) and [unlock fee cut](../research/unlock-payment.md). The tests below are conditions for any different approach, not a current assignment. No gameplay changes or reserved trial slot.

## Overview

A commander could commit Gold to a research lab in an exposed region or spend it elsewhere. Even after earning enough Research Points (RP), deploying a technology could consume national Supply otherwise available for operations. Test those two decisions separately and together. The baseline is unchanged play, not an obligation to ship a new system.

**Binding unit choice:** [the owner selected integer rescaling](../archive/owner-decisions-2026.md#later-16-dec--binding-choice-rescale-research-option-1). The review may challenge feasibility, factor, cap and exposure, not silently substitute another economy. No release if parity fails.

## The Problem

An automatic income boost can make the first lab compulsory. A fee on every unlock can slow the losing side twice. Neither creates a good choice if it is always optimal to build immediately, or if the computer opponent gets free technology. At one ordinary RP per turn, a permanent +1 is a 100% increase before other grants. Gold alone cannot be assumed to offset that lead.

## Goals

- A player changes their mind about **the same** investment when the front moves or a competing use of funds becomes urgent. Keep ordinary research close to stock, including for a side that skips labs.
- Human and AI face the same costs, legal actions, construction delay, losses and income cap. A voluntary unlock must leave at least one normal attack affordable from national Supply. Defer the unlock, never the attack.
- Establish whether either component works alone. Introduce neither if available interfaces cannot enforce parity, show consequences or support balance checks before release.

## Non-Goals

No changes to tactical research, multiplayer, general AI difficulty advantages, existing save files, startup technologies or the price of an attack. No new daily registration from this draft. Do not replace a stock building, reuse its category or add a second currency ledger.

## Open Questions

Can a new structure have a distinct visible slot, construction state and AI priority? Can native capture, damage and repair be observed before income settles? Can a technology quote, eligibility check, RP debit, Supply debit and unlock form **one** native transaction for either buyer? Can all point awards and thresholds be rescaled? Each unanswered question excludes the affected option from shipping, not from review.

## Critical User Journeys

1. **Site or defer.** Compare the same affordable lab with and without a competing depot or reinforcement. Before ordering, show the region, Gold cost, turns, marginal RP income and exposure. Make one debit. No income while under construction. A region lost during construction must not pay the former owner. Do not promise salvage or refunds.
2. **Capture or disrupt.** Test ownership and damage independently. A captured completed lab stops paying its former owner. Require a full uncontested operational interval under the new owner before it pays again. A damaged lab pays nothing until repaired. If damage is not observable, test capture alone as an explicitly narrower option. No payment to both sides, including after reload or immediate recapture.
3. **Unlock or attack.** Show the technology, RP and Supply prices, resulting balances and reason for refusal before acceptance. The first test prices are 10/20/30/40/50 Supply for cost bands 1–5, not release values. At 129 Supply a band-3 purchase leaves 99: refuse without spending or unlocking. At 130 it leaves 100: allow once if other requirements hold. Recheck the current balance and actual attack fee at commitment; protect the higher of 100 and the known current fee. Missing or varying fees without a reliable bound exclude the charge. Other requirements for an attack still apply.
4. **Wait instead.** Declining research costs nothing and preserves banked points. Recheck eligibility after spending or income. No compulsory conversion of Gold to Supply to finance research. Exclude scripted grants, starting nodes and debug actions from voluntary purchases; verify that ordinary AI purchases cannot use those exemptions.

## Technical Plan

### Check parity before tuning

References below are to the private modding source under `ModTools/src/`. They establish constraints, not live behaviour.

- `lua/lua/AI/TGWStrategicAI.lua:147–154,1839–1956`: construction considers planned assaults and threatened fronts. Six named categories feed a priority-indexed table and a 1–6 loop. An unknown key risks an invalid table index; sharing a priority can overwrite another offer. Demonstrate registration, visible slot, affordability and AI selection without displacing stock structures **before** offering a lab. New AI behaviour needs full review, not an XML-only experiment.
- `TGWStrategicAI.lua:1139–1158,1198–1237,2391–2410,2980–3004,3075–3081`: normal upgrades precede purchases and use a different call flag from forced grants. The AI has its own 500-Gold conversion path and an explicit `< 5` RP stop rule. Trace normal, forced and free paths separately, including cached balances after a purchase. A ×4 unit change must preserve that threshold's meaning (equivalent 20), not merely multiply XML prices. One [human Supply order](../tests/preparation.md#p5--one-order-settled) is not AI evidence.
- `lua/pglua/Utils/GameSignals.lua:1023–1040`: `ServerStrategicTechResearched` reports only `Tech`, **after** research. It neither identifies a payer nor vetoes an unlock. Never charge from this signal. `xml/Objects/Strategic/Strategic_Tech_Tree_Objects.xml` contains `SkirmishMultiplayerSupplyCost`, not evidence of a strategic debit. Without a supported shared pre-commit path drop the Supply component.
- `xml/GameConstants.xml:11248` sets `StrategicCampaignAttackSupplyCost` to 100. Use national Supply, not local capacity. A lookup or UI label is not settlement proof. A payment failure, cancellation, duplicate request, stale quote or insufficient balance must leave the whole transaction unchanged.

### Preserve the units

- `xml/Instances.xml:70–79,8598–8607,8923–8935`: 3 starting RP for the early campaign but **1** in the Allied 1916 setup, with prior research. `xml/Objects/Misc/Players.xml:109–114,245–250` gives 1 RP per turn. Control each bookmark separately. Keep already-owned nodes unchanged.
- `xml/Objects/Strategic/Events_System.xml:275–323` includes a one-off TechPoints award **and** the `IncreasedResearchAllowance` state. `xml/Effects/Research_Effect_Generators.xml:2223–2257` adds 1 to `ResearchPointsPerTurn` under that state. The Allied strategic script `lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua:184` schedules Science Grants from turn 10; verify actual timing and late starts. This is not a ready-made lab attachment. Do not award that global state for building a lab.
- The tech XML has 118 node definitions, all with `Tier` 1. Four zero-cost debug definitions are not playable price bands. For review use **original** positive `UnlockPointCost` 1–5 as a transparent proxy, independent of rescaling. Compare against true progression depth and reject the proxy if it misprices late unlocks. Never multiply the Supply price by the RP scale.
- First control: multiply point units by four **without** a lab. Base 1→4, early/late starting banks 3→12 and 1→4, positive costs 1–5→4–20, one-off and recurring grants 1→4. Inventory all other awards, costs, scaling, rounding, scenario overrides, caps, technology-triggered events, AI thresholds and UI. Keep zero, percentages and dimensionless multipliers unchanged. With identical decisions, every normalized balance, eligible turn and unlock turn must match stock exactly. Any missing path rejects rescaling.

### Scale audit before a build

Use one positive integer factor **k**. For every resolved stock value in RP, including losses, apply `new = k × stock` exactly once; only the new lab bonus is +1. At k=4 a 2 RP event grants 8, not 2 or 32. Compare 3, 4 and 5 first, keep 4 if it passes and prefer the smallest departure from 4 meeting the pace and decision tests. No scale choice from arithmetic alone.

- Parsed non-comment XML: `FactionStartingStrategicResearchCurrency` in `Instances.xml` has 28 explicit values (0, 1 or 3). Resolve inheritance, faction, difficulty and start overrides, not just the first definition. Check all 118 `UnlockPointCost` values: 114 positive, four zero. Never charge again for pre-unlocked nodes.
- `xml/Objects/Strategic/Events_{Guided,Historical,Objective,System,Tutorial}.xml` contain 4/3/3/2/4 `CurrencyType=TechPoints` entries respectively, worth 1–3 before scaling. Distinguish sample data, inherited events and faction-specific awards. Multiply point quantities, **not** `RewardCurrencyResearchPointsMultiplier`. Test rounding before and after modifiers. An altered grant time, state duration, net reward or affected recipient fails parity.
- `BonusResearchPoints` in `Strategic_Tech_Tree_Objects.xml:5400–5722` occurs on four debug nodes (10, 50, 0, 0; the −10 example is commented). `GainResearchPoints` in `Strategic_Region_Effects.xml:823` is a post-battle test reward (10). Cover both fields in the conversion checks (40, 200, 0, 0 and 40 at ×4), including any future playable definitions. Do not activate test content or count it as ordinary income. Require a complete map of loaded awards, including any engine-only grants; a text match alone is insufficient.
- Compare AI and human technology eligibility, buy order, points remaining and skipped choices against their own stock traces. With a blocked first node, compare the branch just below and at `5 × k`; verify stock stop/continue behaviour. A different hard-coded native cap, inability to preserve rounding, or an unscaled AI path fails the control. AI thresholds use the same units even when its strategy differs.

### Candidate and boundaries

Test a two-turn, 1,200-Gold lab on an owned front-line region, exposed to capture. This is an experimental price, twice the reference price but three times the [400 Gold P7 actually paid](../tests/preparation.md#p7--amiens-one-order), not evidence of affordability. Require adjacency to an enemy region at order and on each qualifying income interval. If the front moves away the building remains but pays nothing. Start with **one shared bonus per side**, not per lab: +1 rescaled RP for a complete eligible interval, regardless of captured duplicates. Disallow buying another while one is owned or queued. Extra captured labs cannot stack or trigger catch-up. If eligibility changes during the interval, skip the affected grant; verify lifecycle order rather than guessing from end-turn ownership.

A continuous +1 on a base of 4 is still **25%**, or **12.5%** while a +4 Science Grant applies. A one-lab cap alone cannot ensure near-stock pace. Test shorter uptime, higher cost and a different common factor; do not use Supply starvation to mask excessive RP production. Measure the no-threat, earliest-build case as well as repeated losses. A successful permanent runaway economy rejects that configuration.

Prefer supported native structure, income and purchase rules. Any necessary event adaptation goes through [Hooks, Core and Store](../../ARCHITECTURE.md) only, using bounded per-side data, confirmed actor and round, not private files or new global callbacks. Unknown facts suppress proposed actions, never stock play. No post-hoc simulation of native ownership or price deductions. Use a fresh campaign and disable the entire variant before play if its prerequisites are absent.

## Alternatives Considered

- **Integer rescaling + exposed site:** selected because fractions need not survive. Reject if it alters even the no-lab control, UI or AI decision order. Compare high costs and construction delays, not just one price.
- **Fractional +0.25 at stock scale:** not selected; even as a comparator it would require proving four qualifying intervals produce exactly one extra spendable RP, with the remainder preserved across interruption, spending, capture and permitted reload. Test both buyers; a decimal in XML is not proof.
- **Shared cap versus infrequent grant:** cap the rescaled +1 across the side. A delayed lump sum would need a second clock, partial credits and rules for transfer on capture; reject that complexity. Raw +1 each turn with cost and exposure alone is a stress comparison, not the default.
- **Labs only, Supply only, both, neither:** test each against stock. A lab must stand on its own without a compensating levy. Test fees after lab pacing, not before. A fee without a supported transaction is out even if the full loop looks balanced in a model. Prefer the simpler effective option on a tie.

## Non-Functional Requirements

Pre-register paired baselines for both factions, early and late starts, human and AI, default and harder difficulty. Pair the same strategy, grants and opportunity history for accounting; separately let strategy respond to the price. Record deviations rather than discarding losses. Include no build, earliest build, damage, capture, recapture, redundant captures, low Supply, multiple unlocks and grants. Test with and without the larger Supply order and, if retained, the regional depot. Use a genuinely untouched control, not a V2 build assumed equivalent.

Proposed rejection limits for independent review: at 12-turn checkpoints and campaign end, normalized cumulative RP **earned and spent separately** must each stay within 10% of paired stock per cohort (at most 1 stock RP absolute difference when the reference is below 10). Compare common elapsed turns, not unequal end dates. Median comparable technology milestone shift at most one turn, no key milestone more than two turns early or late. Preselect milestones before tuning, count missing milestones and report early endings separately. Reject asymmetric rules, any research-induced loss of the protected attack, a dominant opening or a systematic leader snowball regardless of averages. These limits are hypotheses, not a balance verdict.

## Additional Resources

[Owner correction](../archive/owner-decisions-2026.md#16-dec-2026--research-investment-proposal-and-balance-correction-recorded-by-lead-at-owners-request) · [Campaign priorities](campaign-v2.md) · [Verification rules](../SANITY.md) · [Shared tool contracts](../../tools/twwf/README.md).

## Detailed Implementation Plan

1. Freeze this proposal for independent review. Resolve findings before any prototype. First audit AI category safety, both purchase paths, all RP sources and the shared attack reserve. Stop each unsupported component; do not alter the strategic AI to obtain a test result.
2. After the current priorities, use the shared simulator for paired accounting if supported. Demonstrate identical no-lab outcomes, then test labs alone, then fees alone and combined. Reserve independent unseen histories and voluntary player choices for validation; no fitting on holdouts.
3. Only if those checks warrant it, propose a separately reviewed native experiment. Require real-game proof of cost, delayed income, transfer, refusal and AI parity for the chosen parts, and campaign-length comparisons before release. If evidence is insufficient, retain stock. No change to the checkpoint, slot limit, test clock, package count or game permissions.
