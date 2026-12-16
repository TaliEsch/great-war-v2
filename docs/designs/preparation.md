# Reserve now or keep the Supply? · Verdun pilot · 16 Dec 2026

**Offline proposal, not in the observer or daily.** The narrow implementation is a strategic rule with synthetic receipts, not a tactical bonus. No live adapter, charge, effect, choice, activation or evidence of campaign save survival. [Checks and counterexamples](../tests/preparation.md).

## Native alternative · one turn to establish a depot

**0.7 daily experiment, independent of the fee idea below.** Choose a region now, tying up resources while the front can shift, or keep funds and rely on existing depots. This is advance staging for either attack or defence, not a reserved assault, railway graph, free stock or delayed grant. The one-turn interval is a game value, not a historical estimate. See the Verdun/Somme timing references below. Unlike a custom fee, the engine owns technology, purchase, region, completion and any resulting cap. No Lua debit, event, timer, second source of supply or data from a different VM.

Build 17044257. `SampleMods/CampaignMod/Data/XML/ModConfig.xml:127–176` documents leaf `Modify` and `AdditionalGameObjectXMLFiles`. Relative to `ModTools/src`:

- `xml/Objects/Strategic_Objects/Strategic_Structure_Objects.xml:633–712` defines level I, price 600, cap modifier 400, construction 0 (instant; 1+ following turns). The GUI comment warns about a baked-in offset. Change only its name ID and `TurnsToBuild` to 1. No change to upgrades, defence against theft or other structures. A displayed limit isn't a measurement of tactical availability.
- `xml/Objects/Strategic/Strategic_Tech_Tree_Objects.xml:1980–2014`, `xml/Instances.xml:8924–8988`: both 1916 sides have the first storage technology. `xml/Strategic/Regions_1916.xml:211–236,455–489`: Verdun already has level II and Villers-Bretonneux level I; Amiens and Abbeville start without one. `xml/GameConstants.xml:198–201,1135–1259`: difficulty and reserve settings matter. Record them; don't derive the local limit from a national balance.
- `lua/lua/AI/TGWStrategicAI.lua:1839–1968` builds on planned attack and defensive fronts and checks `BuildCompleted` before upgrades. Delaying delivery could leave the AI underprepared; no proof that it plans around the delay. Test AI, both factions and starts, already-built levels, capture during construction, upgrades, actual deployment limits and disposable reload separately before release. Global modification while loaded: avoid old saves and tutorials.

Control refinement for [P4](../../workers/P4.md): `xml/Strategic/Regions_1916.xml:87–91,455–489,1008–1012` and `xml/Objects/Strategic/Strategic_Regions.xml:421–462,3013–3054,3110–3144,5900–5916,7542–7583` distinguish two adjacent empty three-star non-sources (Amiens and Montdidier) from supply sources (Abbeville and Formerie). Use the other non-source for a same-turn control. `xml/Instances.xml:8939–8942,8965–8979` and `xml/Objects/Strategic/Strategic_Tech_Tree_Objects.xml:1979–2075` unlock **both** first and second levels. Level II uses the same icon slot but stock price 900, cap +600; buying that alone would not test the change. Don't infer the first buildable level from research alone.

The stock AI orders structures **after** attacking and planning (`lua/lua/AI/TGWStrategicAI.lua:1160–1194,1839–1865`). Its planning guard at 2628–2644 uses a structure count, not the completion flag checked before upgrading. Do not assume that a pending order counts or that a nonzero count proves a usable depot. Before release check next-turn readiness separately from the visible purchase.

First test: [daily card](../DAILY.md). Require a visibly delayed completion, not merely a changed name. Record actual debit and cap; do not infer settlement from net next-turn cash. Reject instant access, repeated purchase/charge or a stuck queue. If unsupported, remove the change rather than simulating a delay with a tooltip.

## Decision

In one window (round 19) either keep the common reserve or pay 50 Supply now. Wait through round 20. Only the first attack **from Verdun (19) into Thionville (32)** by the paying Allied side in round 21 would cost 25 rather than the ordinary 100 Supply attack fee. No change to deployment, unit prices or victory. Decline for free; after payment abandon without refund. Going early on that edge, losing either end's original ownership even briefly, or letting the window pass wastes the 50. Only the exact reverse front and the Verdun → Metz (19→20) control are known unrelated attacks and preserve the reservation. One plan per campaign in this pilot, not one per direction. Reverse the ordered pair and factions only as a synthetic Central comparison. Never infer direction from layout; [same pinned family on both edges](campaign-fronts.md), `Strategic_Regions.xml:1525–75,1643–68,2801–17`, `Regions_1916.xml:211,239,420`.

The 50 and 75 are design values, not historical quantities or measured exchange rates. Successful saving **25**, failure loss **50**, break-even use probability 2/3 before considering other bills. At 600 Supply an intervening 100 commitment leaves 500 if waiting but 450 if prepaid. At 2,000 and a certain matching attack, paying early saves 25. A fee reduction rather than reimbursement avoids a second source of Supply. Reject if the attack is already free, discounted, not normally affordable or if this routinely rewards a foregone conclusion. A delayed underground project (Messines as a narrative reference only) or reserve concentration could instead compete for this same slot and expiry; neither is implemented or priced.

Historical basis **via prior project research**, not a fresh page read: [W6, map F and chronology](../research/forts.md), [French IGN, Verdun nord, 21–26 February 1916](https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=GEOGRAPHICALGRIDSYSTEMS.EDUGEO.VERDUN_NORD_fronts_francais_20K&STYLE=normal&TILEMATRIXSET=PM_6_16&TILEMATRIX=16&TILECOL=33758&TILEROW=22446&FORMAT=image%2Fpng), [Mémorial de Verdun, *Le déroulement de la bataille*](https://memorial-verdun.fr/fr/ressources/la-bataille-de-verdun). The changing positions near Verdun and the June crisis at Vaux motivate the risk that another demand intervenes. [National Army Museum, Somme, via the comparative study](../02-design-strategy.md) ([museum](https://www.nam.ac.uk/explore/battle-somme)) ties Verdun to pressure on another timetable. **Not** evidence for a historical Verdun–Thionville operation, a two-month interval or either budget.

## Where the native path ends

Build 17044257, relative to `ModTools/src/`; S = `xml/Objects/Strategic/`, G = `xml/GameConstants.xml`, L = `lua/pglua/Libs/`, signals = `lua/pglua/Utils/GameSignals.lua`. Static source only.

* G:11248 sets the campaign attack fee to 100, not a per-attack setter. G:3142–51 gives the currency limit; `L/PGGame/Players.lua:44–62` and `L/PGGame/TGWUtils.lua:69–76` expose balances, not isolated transactions. Retain 500 after prepayment ([depletion reference](crises.md), `S/Events_Player_Action.xml:238–274,350–386`). `S/Events_Hard_Choice.xml:37–116,151–166,638–651` provides a player-choice pattern and signed Supply precedent for both sides. `L/InstanceServer/ServerTGWUtils.lua:172–178` acknowledges **start**, signals:1313–1418 provide specific terminal contexts, starting turn and an unverified choice index, not an attributable debit. `L/InstanceServer/ServerPlayers.lua:13–38` currency writes return nil; do not call them or infer payment from a balance change.
* `S/Events_Region.xml:124–149` selects a random frontline region for two turns. `S/Strategic_Region_Effects.xml:10–47,1059–81,1153–78` actually wires Local Holiday to price changes of −5/−1 on lists, for **both** sides and potentially many purchases. The supply states at 755–785 are commented out; G:399–403 labels do not activate them. `ServerTGWUtils.lua:180–193` takes region and effect, no source or battle. A narrower supported **regional** experiment would be a time-limited local price event, not a paid attack reservation. Don't register it as a substitute.
* Signals:935–951 (AI return), 988–1022 (single region), 1141–1236 (ordered post-battle aggregates), 1262–74 (ownership by ID) cannot bind a charge before battle. `L/PGGame.lua:104–118,257–259` (lead trace) exposes tactical attacker player and human-attacker status, `ServerTGWUtils.lua:266–286` the defender's region, age and count. **Missing:** attacking *source* region there, live plan and battle join across VMs, pre-fee operation and isolated confirmation. G:3356–71 has distinct auto-resolve inputs, not proof of the same debit path. No extra attack or timing inference from object counts.
* Use only the [existing observer](../OBSERVER.md) to check ordered post-battle reports, churn and stock event timing. No proposed receipt is a native signal. The smallest next proof is a **read-only** linked strategic order and corresponding charge, for both manual and automatic resolution, before any paid pane. No matching hook found in this surface. If absent, keep stock; do not pay, force manual play, simulate the reward with a headline, or send an unbounded regional effect.

## Proposed fact boundary

`V2/Mechanics/preparationData.lua` fixes terms and allowed plan IDs. `preparation.lua` returns the shared pure reducer. Only `tools/lua/preparation.lua` installs two recording operations on its own Core. Generic `round` and `ownership` exist; all enrichments and `prep_*` names are proposals. No actual choice resolution, AI orders or new scheduler.

1. Common `round,id,side,source,dest` (plan ID `V2_preparation_19_32_r19` or mirror `V2_preparation_32_19_r19`; exact strategic faction and `STRATEGIC_REGION_<n>` strings). Require fresh `payload={role='attacker',source_owner=side,dest_owner=opponent,continuous=true}` on offer, payment, both advances, attack and settlement. Role means prospective attacker until a real order. Continuity requires known uninterrupted control and chronology, including through restore. No inferred side, relabelled stale snapshot or tactical team number. `ownership.region` on either endpoint closes immediately; `prep_cancel` needs the five common fields, before the discount request. End of campaign, lost attribution or interrupted observation must disarm, never refund or reissue.
2. `prep_offer` at 19 adds integer `supply=550..9999999` and `cleared=true` **only** if both receipt paths, controller, freshness, exclusive budget, safe stock-first slot, edge eligibility and both resolution modes are proven. Not true today. `prep_choice` proposes the option with supply snapshot and signed amount, not a charge. Recheck unchanged facts immediately before admission and at decision; no deferred/unread pane. [Crisis handoff](crises.md) applies, including reentrancy, timing and unknown index limitations. No second scheduler or competing V2 expenditure.
3. Only same-round `prep_payment`, `result='paid'`, `payload.currency='Supply', amount=-50, before=offered supply, after=before-50` after **independent attributed confirmation** arms the plan. The delta is an additional check, not proof. The first `prep_payment` while offered must match the single plan ID. A missing, unknown or other ID closes the window immediately, even if corrected later that round. Refusal, uncertainty or missed round: no retry. Normalized `round` 20 then 21 with common evidence → waiting then ready. Only the exact mirror and `preparationData.control` are skipped. A premature matching order, malformed, self or unlisted edge closes the plan; no later attack can qualify.
4. `prep_attack` adds `first=true`, `battle` (unique integer 1–999999), `mode='manual'|'auto'`, `fee=100`. Require an otherwise legal, committed order, not a preview. One `prep_discount` proposal, request ID `<plan>_<battle>`, expires at 22, same mode, battle, payer, role and edge. Reserve before application, forbid overlapping discounts, apply **within** the fee only. Pending never retries. Only `prep_settlement` with common fields, `result='applied'`, payload `request`, same `battle,mode,fee`, `currency='Supply',charged=25` confirms use. Round 22 closes even without acknowledgment. Neither state copies nor a script trace authenticate native facts.

## Unregistered Allied choice fragment

Design only; use `HardChoiceEventPane` / `HardChoiceEventCompletionPane`, `PlayerChoice`, `DisplayFromUnreadQueue=False`, no ordinary rewards. Proposed object `V2_preparation_19_32_r19`. Below: the two `StrategicEventComponent` children and English fallback for the lead's shared text table. Verify the empty decline branch in the native schema and map the ten suffixes to `ObjectNameTextID`, `ObjectDescriptionTextID` and `Faction01StrategicEventInfo/Choice0{1,2}{Title,Description,Button,Result}TextID` in that order. No invented discount XML. Cancellation UI, receipt chain and AI choice remain unavailable.

```xml
<FactionChoiceRewards01>
  <Entry><Faction>Faction1_Strategic</Faction><Rewards>
    <Entry><RewardType>Currency</RewardType><CurrencyType>Supply</CurrencyType><Amount>-50</Amount></Entry>
  </Rewards></Entry>
</FactionChoiceRewards01>
<FactionChoiceRewards02/>
```

```tsv
TEXT_V2_PREP_NAME	Reserve supplies at Verdun?
TEXT_V2_PREP_DESC	The reserve is for our first attack from Verdun to Thionville in round 21 only. Attack early, abandon the plan, miss the turn or see either region change hands and the stores are lost.
TEXT_V2_PREP_A_TITLE	Set aside supplies
TEXT_V2_PREP_A_DESC	Pay 50 Supply now. The qualifying attack costs 25 instead of 100. No refund.
TEXT_V2_PREP_A_BUTTON	Commit 50 Supply
TEXT_V2_PREP_A_RESULT	Check the reserve before committing elsewhere.
TEXT_V2_PREP_B_TITLE	Keep our options open
TEXT_V2_PREP_B_DESC	No payment. The ordinary attack fee stays in force.
TEXT_V2_PREP_B_BUTTON	Keep the Supply
TEXT_V2_PREP_B_RESULT	No stores have been reserved.
```
