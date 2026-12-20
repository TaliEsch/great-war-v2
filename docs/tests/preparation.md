# Campaign preparation checks · 16 Dec 2026

> **Canonical role:** historical P5/P6/P7 run evidence ledger (linked from `features.json`). For design rationale and cut status, see [docs/designs/preparation.md](../designs/preparation.md).

## Reading a Supply purchase · 0.8

P5 checks **one transaction**, not balance or rail capacity. See [lot size](../designs/preparation.md#supply-orders--08-pilot). In a new 1916 Allied campaign compare the last unchanged quote, the immediate receipt and reopening Purchase **without another order or passing time**. Use the same two global counters, not the regional stockpile or pipeline. Let `G`, `S` be the balances just before ordering and `Q` the visible credit. Require:

- Loaded 0.8, a quote for 1,000 Gold and `Q > 0`, and no other confirmed spending, income or reward in the interval.
- `G − 1,000` and `S + Q` both immediately and after reopening. Where a count is visible, expect one fewer purchase, not one fewer unit of Supply. Report a missing counter as unknown. Record a discrepancy before any further action. Never buy again just to disambiguate.
- If another transaction or reward coincides, retain the actual frames. A net zero debit does not establish a free order. Don't claim an isolated transaction without a separate clean observation. A displayed price alone establishes the offered choice but not its execution.

### P5 · decision point before purchase

Lead review, private `../play-evidence/P5/`: F01k is Loaded 0.8 General (Supply orders); F01l build 822194; F02d Trainee → F02e Allied Soldier; F03f the May 1916 Allied campaign map, active events *The Road to Sedan: Break the Line* and *Men in Uniform*. F03h shows 6,000 Gold and 2,000 Supply. F04a displays **Global Purchases** with the matching coin → crates icons priced at **1,000**, distinct from the 900 and 600 items; the Purchase Menu tooltip covers part of the balances. No visible yield or remaining purchase count. No visible Supply conversion objective in these frames.

The worker stopped before ordering under the original quote rule. At 12:45 UTC the lead authorized **one** actual purchase on a fresh identical offer, based on the matching global icons and stock tutorial, without a pre-displayed output. This tests price, debit and realized credit only. It cannot validate a missing advance quote. Reopening cannot be substituted for pre-purchase evidence. No added input method, forced advance or second purchase.

### P5 · one order settled

**Verified for one Allied Soldier transaction, May 1916.** Lead inspected the original game frames and close crops in `../play-evidence/P5/`. F04b repeats the 1,000 Gold coins-to-crates offer. P5 reports a single click at 12:46:26 UTC. F05a is **after** that click: the tooltip reads 400 National Supply (5), 1,000, with 6,000 Gold and 2,000 Supply still showing beneath. F05b reads 400 National Supply (4), 1,000, with 5,000 Gold and 2,400 Supply. The tooltip describes a five-conversion limit. No intervening spending, income, objective reward or month change observed.

F06b shows the menu closed; F07a shows it reopened with the same price but a tooltip over Gold. F07b shows it closed again, clear **5,000 Gold / 2,400 Supply**, still May 1916. Net −1,000 Gold, +400 Supply (0.4 per Gold), one fewer displayed conversion. The yield matches the post-click tooltip. Not a pre-click yield check, proof of enforced cap, AI behaviour, balance, or a measured change against the control. [P6](../../workers/P6.md) was assigned the same start without the override.

### P6 · no matched result

Lead checked private `../play-evidence/P6/G01a.png` through `G01f.png`. The six frames were identical over 12:53:15–12:56:16 UTC: photosensitivity warning only. Worker stopped without input. Neither the menu nor the version appeared. No observed control price, conversion or cap. P5 establishes what happened in 0.8, not the difference from stock. No further package for this comparison.

### Interactions that can invalidate the comparison

References below are relative to the private `ModTools/src/`. They are inputs to the test, not observations.

- `lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua:264` includes `EVENT_OBJ_306` among the secondary draws from round 2 through 48. `xml/Objects/Strategic/Events_Objective.xml:3271–3319` sets a five-turn `PurchaseSupplyStrategic` objective of 400 with **1,000 Resources back** for either faction. One 400-Supply order could complete it if the game counts Supply bought. Do not infer the counting unit or delivery time. Capture any card or reward separately. With the same 0.4 rate the old two 500 orders would cost the same total; the difference is the ability to split spending, and perhaps one transaction slot.
- `xml/Objects/Misc/Players.xml:75–102` initializes the human's two count fields to 5. `xml/Attributes.xml:2533–2549` describes a decrement for available count but questions cap use. Five purchases at a constant 0.4 rate would change the ceiling from 1,000 to 2,000 Supply and tie up 5,000 instead of 2,500 Gold. This conditional arithmetic is **not** evidence of an enforced limit. Compare a later normal turn, not a series of purchases in P5.
- `xml/AI/Personality/BalancedPersonality.xml:43` lists 1,000 for AI conversion. `lua/lua/AI/TGWStrategicAI.lua:120,940–941,2391–2417` instead requests **500** up to five times using a strict `>` funds check. `lua/pglua/Libs/AI/PGAI.lua:299` passes the amount explicitly. The loop updates its estimates without checking the returned success value. Neither number proves the live debit. No AI change here. An unobserved opponent is not evidence of parity; require independent evidence before a balance claim.

If a normal quote is absent or the modified game never reaches the campaign, retain the separate failure stage (restart, Loaded, selection, map or Purchase). Do not substitute a run with the older depot build. A baseline requires the same start, difficulty, technology and visible offer without the override; the unmodified XML is not a played baseline.

### Matched comparison if P5 reaches Purchase

For a no-override comparison, use `v2-day2` (0.6), **not** 0.7 (a depot change). The 0.6 and 0.8 archives have identical map, skirmish Lua and text payloads. Within `V2/` the differences are the manager tile and metadata, `ModConfig.xml` and the added `V2_Supply.xml`. This controls for the fields; the manager category differs (Skirmish versus General). Call it a comparison without the Supply override, not a mod-free launch.

Match side, campaign start, difficulty, date, pre-order balances, available order count if shown and objective context. Record any mismatch; no click on an ambiguous quote. Do not match an Allied 1916 run with Central Powers or 1914: `xml/Instances.xml:8932–8997,9136–9203` assigns Factory Construction I to Faction1 only in the 1916 starts. Read the actual quote. Distinguish the **minimum cash commitment** (price), **yield per Gold** (credit divided by price) and **slot usage** (counter change). If both price and credit double at one slot per purchase, this changes order size, not the exchange rate. It does not prove the maximum number of orders or an AI change.

## Reading a regional order · 0.7

[P7](../../workers/P7.md) is a fresh test of the original `7f77666` build, not a second purchase in P5. [Source and design](../designs/preparation.md#native-alternative--one-turn-to-establish-a-depot). P3 and P4 did not test the rule. Separate four observations:

1. **Identity.** Check 0.7 Loaded, an empty slot in an owned non-source region, the Supply Depot category and level. Level II has the same art. A prebuilt depot can identify the icon but cannot show a new order was delayed.
2. **Commitment.** Record Gold before the order and after counters settle, plus any simultaneous rewards or fees. Compare the visible price with the debit. Do not use next month's net balance to infer payment. Buying national Supply is a different operation.
3. **Delay.** Require construction still pending on reselection before advancing, not just a transient progress animation. Record both local numbers separately. An empty store is not zero capacity. An immediate increase to the usable limit would contradict the intended delay even if the icon says one turn.
4. **Delivery.** Compare the same region, ownership and construction status on the next player turn. Record any change common to the untouched control. A filled level-I slot and newly increased local limit support delayed capacity. A missing or unreadable limit can support a narrower construction observation only. This does not test tactical availability, capture during construction, AI planning or balance.

Two stock events matter when interpreting the counters (paths relative to `ModTools/src`):

- `lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua:226,271` schedules *Home for Bullets* (`EVENT_OBJ_107`) in rounds 3–17, before the May 1916 round 18 start. `xml/Objects/Strategic/Events_Objective.xml:790–836` requires research and a tier-I depot, with 500 **national Supply** as the reward. Not an expected new draw in P7. In a 1914 campaign an extra turn of construction could matter near its five-turn deadline; the data does not tell us whether the order or completion counts.
- The same script lists *Preemptive Distribution* (`EVENT_HIST_17`) in May 1916. `xml/Objects/Strategic/Events_Historical.xml:876–914` defines 800 **Resources** for the Allies. The calendar is not proof of delivery on a fresh start. Use visible balances around the order itself; neither add this value to the starting total nor subtract it from a later one without an observed award.

An inconclusive restart provides no reason to replace the verified 0.8 transaction. If 0.7 shows real delayed delivery, prefer it as a regional preparation choice. Test integration separately before claiming both mechanics work together. Never infer a result from the build's title or from the intended XML values.

### P7 · Amiens, one order

Private `../play-evidence/P7/`, 16 Dec 2026. H01k: General **Supply depots** tile Loaded. H02e: Allied 1916 Soldier. This is tagged **0.7**, not the larger global order in 0.8. H04a: existing Villers-Bretonneux crates I, 400/900, upgrade offered at 700. H05a: Amiens empty, matching crates at 400. The 600/900 prices were expectations from the reference XML, **not** the observed prices; 0.7 did not explicitly change the price. Lead approved one basic order at the displayed 400 before purchase.

| Frame | Date | Amiens | Gold | Global Supply | Pipeline / local |
|---|---|---|---:|---:|---:|
| H05b | May 1916 | Empty | 6,000 | 2,000 | 0 / 0 |
| H06b | May 1916 | I; next offer Supply Depot II, 700 | 5,600 | 2,000 | 400 / 0 |
| H07b | May 1916 | I after reselection | 5,600 | 2,000 | 400 / 0 |
| H09c | June 1916 | I retained; next price 700 | 6,720 | 1,900 | 400 / 0 |

**Cut the 0.7 one-turn delay.** H09d shows untreated Montdidier still empty at 0/0 with a 400 offer. At Amiens the level and pipeline appeared in May, not on advance, and were unchanged in June. H08l shows Rethel → Châtillon-sur-Marne, Major Loss (−80 Gold / −100 Supply). H08m shows June income of +1,200 Gold and +2 RP, reconciling the visible balances (`5,600 − 80 + 1,200 = 6,720`). No further depot charge observed. No claim about which loader or native rule produced this result. No second order.

Immediate **400 Gold debit**, no national Supply purchase, no visible pending order. The II tooltip describes a future 600 cap; it is not a report of the current local stock. The zero on the right does not prove a one-turn delay. This does not tell us when the native engine counts a depot for tactical use or AI evaluation.

### Why the 1916 price can be 400

**Source prediction, not an extra purchase.** In build 17044257 under `ModTools/src/xml/`, `Instances.xml:8935–8943` gives the Allied May start Sourced Materials. `Objects/Strategic/Strategic_Tech_Tree_Objects.xml:1932–1954` applies `TECH_LOG_SourcedMaterials`. The human avatar registers the matching generator (`Objects/Avatars/Avatar_Default.xml:36–47`). Its active definition (`Effects/Research_Effect_Generators.xml:1054–1105`) subtracts **200 Gold** from each depot price. The base prices (`Objects/Strategic_Objects/Strategic_Structure_Objects.xml:633–712`) therefore predict **600 − 200 = 400** for I and **900 − 200 = 700** for II. Both fit P7 without a V2 price change.

Use the [pre-agreed quote rule](../../workers/P38-contract.md) unchanged. A 400 quote is compatible with either stock or modified construction time. A 600 quote would match the base alone and need explanation. Neither price identifies the active duration. Never infer the discount from a capacity of 400 or the amount charged from the June balance.

**Scale of the commitment.** The same start includes Taxation and Bonds I. It sets `StrategicResourcesPerTurn` to 1,200 (`Strategic_Tech_Tree_Objects.xml:1788–1817`), matching P7’s June income. At that rate 400 Gold ties up a third of a month’s income, not a third of the opening treasury. With no other changes, 6,000 − 400 + 2 × 1,200 predicts 8,000 in July. Reconcile intervening bills and awards before attributing any shortfall to the depot. `ServerStrategicItemPurchased` is [not a depot receipt](../research/unlock-payment.md): the stock signal documents luxury goods and supplies only the item type.

**Which number to watch.** `ModTools/src/lua/lua/UI/AdvisorManager_UI_Data_Volume_1.lua:4845–4884` ends the right-hand local highlight and starts the left-hand pipeline highlight while enabling depot slot `05`. At Villers-Bretonneux the right-hand 900 seen by P7 matches five starting British corps × 180 (`xml/Strategic/Regions_1916.xml:476–489`, `xml/Objects/Misc/Corps_Objects.xml:28–62`). Amiens and Montdidier start without corps. Read the left number for the pipeline. Do not count the right as a shipment, infer that it will fill next month or claim a measured tactical allowance.

### Is a depot site a real step?

The [1B test](../../workers/P39-contract.md) needs more than an empty pipeline. Build 17044257 `xml/GameConstants.xml:198–199` already describes an **empty region** as simulated level zero. The 20 stock structures in `Objects/Strategic_Objects/Strategic_Structure_Objects.xml` start at I. `Enum/StrategicStructureCategoryType.xml` has one depot category. Adding a new member to the faction list and the Storage I unlock does not say which member the empty slot will quote. A tooltip for stock I instead would defeat this offer, not disprove XML additions in general.

The site inherits the 600 base. Sourced Materials names I–V but not the site. A 600 site plus a 400 upgrade would cost **1,000**, not the 400 for ordinary I. Setting ordinary I to zero would risk a free direct purchase and still leave the −200 modifier. Neither is a fair commission path. No second order in this test.

`Objects/Strategic/Strategic_Region_Effects.xml:270–299` uses `BlocksStructureTypes` for airfields. The depot entries at 811–815 are **commented out**. Blocking an upgrade would not deliver it. `lua/pglua/Utils/GameSignals.lua:1073–1103` reports object type, source, destination and count, not a Gold receipt. It does not establish that a site emits this signal. Adding or removing a region effect (`lua/pglua/Libs/InstanceServer/ServerTGWUtils.lua:180–193`) is not a strategic build order. No such hooks in the test.

## W27 · Verdun supply reservation


**Synthetic replay only.** [Decision, sources and unmet adapter contract](../designs/preparation.md). No installed mod, in-game proof, payment, strategic attack interception, native reload, calibration, AI decision or battle simulation. No live Core operation or registration. `tools/check` runs `tools/lua/preparation.lua` after crises. The standalone command below times the same fixture separately.

## Reproduce

From this checkout's root with the supplied read-only check environment and private 0700 `work/`. Use the ticket returned by `wait` in place of `TICKET`:

```sh
/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs wait 'W27 late Store starts'
/usr/bin/node /home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs claim TICKET -- taskset -c 0 nice -n 15 bash -ec 'umask 077; export TWWF_CHECK_ENV=/home/tali/Tali/AI/GreatWar/twwf-extended/work/checks OPENBLAS_NUM_THREADS=1; { "$TWWF_CHECK_ENV/usr/bin/lua5.1" -v; time "$TWWF_CHECK_ENV/usr/bin/lua5.1" tools/lua/preparation.lua; time tools/check; } >work/w27-store.log 2>&1'
```

Private `work/w27-store.log`: Lua 5.1.5 standalone 0.249 s, 207 synthetic starts, 45 Store restore copies, 13 invalid restores rejected. Shared gate 11.316 s, 16 mod Lua files linted, 48 Python + four guard cases, front-memory, crises and preparation replays. `work/check-report.kiG84nDw/duplicates.txt` (0 duplicate lines). Counts are not independent campaign trials.

## What changed in the comparison

* Both ordered directions × starting Supply 549, 550, 600, 650, 2,000 × qualifying round-21 attack or none = **20 matched ledger pairs** against doing nothing. No other income or bills. Four below the admission floor leave the ledger unchanged. Eight with an attack are 25 Supply ahead (50 paid plus 25 discounted fee instead of 100); eight without it are 50 behind. At 600, an intermediate 100 bill instead leaves 450 vs 500 before readiness. These are counterfactuals from recorded requests with synthetic confirmations, not measured win rates or a recommended balance change.
* `tools/lua/harness.lua` loads the shared V2 libraries with fixture globals. Real `Hooks.start`, Store, Core dispatch and validators; `Hooks.receive` for opening round and ownership. All enriched advances, identities and receipts are supplied **after** the absent adapter boundary. Only local recorders for `prep_choice` and `prep_discount`. No `region`, native writes, state alias or second application. A plain-state copy is not evidence of actual signal order or serialization. Structural validation cannot authenticate a forged but internally consistent history.
* Both directions × manual/auto labels, duplicate offers, payments, advances, attacks and confirmations; reload at each phase. Missing and wrong IDs, owners, direction, attacker, role and continuity; stale but arithmetically correct debit, wrong currency, insufficient funds, generic success, late payment, cancellation, premature attack, skipped and stale rounds, either endpoint changing twice, bad request, fee, mode or battle, no receipt, unknown outcome then late success. Only exact Verdun → Metz and the mirror are skipped. Without an auto fee, a later manual attempt **cannot** claim the benefit. Same arithmetic for either strategic side; no AI-only discount or demonstrated access for AI.
* PR #16 regressions: `?`, wrong case, padded names, self edges and an unlisted distinct edge all close readiness before a subsequent valid attack with a new battle ID. A missing, unknown or mirror payment ID closes the sole offer before a valid same-round correction; advancing through round 21 cannot produce a discount.
* Store regressions: start and restore `{}` at rounds 20, 21, 22 and `max_round` through `Hooks.start`. No late or backdated offer, attack discount or entitlement after reload. Next legal advance closes the window. Reject an unknown phase, not the valid empty seed. Each invalid payment, first or second advance, matching attack or settlement must close **immediately**, before another event could mask the error. A corrected receipt cannot reopen it.
* Next gate for lead: require attributable, isolated debit and per-order settlement plus fresh ownership and pre-fee correlation on both modes; otherwise no paid test. If proven, compare unchanged vs declined vs paid, uninterrupted vs supported reload, both starts/sides/controllers, Soldier then harder. Capture balances before choice and order, actual fee and after, any interruption, other-front control, second attack and round-22 expiry. Stop on extra credit, lost ordinary choice, AI-only treatment, unknown origin or changed ordinary battle costs. Without this evidence keep out of trial.
