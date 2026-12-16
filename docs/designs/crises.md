# A vote in Australia · Allied pilot, October–November 1916

**Review slice only.** No entry point, adapter, shipped text or active XML. [Offline checks](../tests/crises.md). Keep allied demands, Nivelle, the 1917 mutinies and distribution/timing of the Eastern release for separate review after this path. No free divisions or duplicate history. In particular, investigate `EVENT_HIST_25` before any mutiny card (E:234 vs H:1294–1335, round 29 vs comment 31, native rewards).

## What can change

[Australian War Memorial, *Conscription during the First World War*](https://www.awm.gov.au/articles/encyclopedia/conscription/ww1), paragraphs from “At the outbreak” through “In the ensuing political fall-out”: fewer volunteers, Hughes's proposal, the **28 October 1916 ballot question** (primary wording reproduced there), narrow rejection and Labor split. The vote concerned extending compulsory service **outside** the Commonwealth; it did not give an Allied general power to draft Australians. The source is a retrospective account, not evidence for our budgets or a particular Allied intervention.

Play the public commitment, not the electorate. Support Hughes's case and spend **100 Resources** on the campaign, or back voluntary service and commit **200 Supply** to volunteer depots. No forecast of the vote. The November card reports the historical result either way. If both balances and Will headroom still allow it, decide between issuing stores to families (**−200 Supply, +5 National Will**) or recovering surplus stores (**+100 Supply**). These relief arrangements and the Allied role are fictional. No vote simulation, manpower grant, map predicate or assertion about which side the player backed. Losing eligibility means no second card or automatic bill.

With sufficient Will headroom, at 800 Supply and 2,000 Resources, absent other transactions, one October option preserves November eligibility, the other leaves 600 Supply. At 2,000 Supply and 1,100 Resources with a separate 100-Resource bill due, only the voluntary campaign keeps both balances at or above the stock warnings. Intervening spending or purchases can reverse either outcome. Near 700 Supply take the return to preserve the reserve; with surplus stores and a close Will race take relief. Compare getting neither card, and test whether ordinary purchases dominate. This isn't a pure bonus: even the return leaves **−100 Supply** or **−100 Resources/+100 Supply** across both months. Relief costs up to 400 Supply in total. The 200/5 pair matches an Allied exchange; 100 Resources is a fifth of the stock 500 purchase step or a tenth of the [0.8 pilot](preparation.md#supply-orders--08-pilot) step, not a claim about either conversion yield. Full-price purchase for just 200 Supply saved would risk being strictly inferior. Require room for the full +5 even if the player might pick the other button. Do not rely on native clamping.

## Stock audit and proposed handoff

Build 17044257, relative to `ModTools/src/`. E = `lua/lua/MapScripts/FAR_STRATEGIC_EVENTS_FACTION_01.lua`; C, H, P = `xml/Objects/Strategic/Events_{Hard_Choice,Historical,Player_Action}.xml` respectively; G = `xml/GameConstants.xml`. L = `lua/pglua/Libs/`.

* [Start evidence](../03-code-study.md#1--what-a-campaign-can-actually-offer): `xml/Instances.xml:8503–9224`, Dec 1914 (1) or May 1916 (18). Synthetic Oct/Nov labels 23/24 are **not predicates**. `L/PGGame.lua:84–102,254–257` provides `Get_Campaign_Date_Year`, `Get_Campaign_Date_Month`, `Get_Campaign_Game_Round`. E:316–339,363–370,397–409,440–466,474–482,712–716: verify single human `Is_Player_Human` + `Get_Player_Faction`, supported campaign, regular player turn, not starting round/tutorial, not AI or game over. Don't infer side from the instance. Region ownership changes do not change the national recipient. Abort on human change.
* E:116–122,213–257: three Allied choices can compete in both months, including Poster Boy. No scheduled history/headline in that gap (Somme 20 → 27; H:1039–1128’s comments say 22 → 29; those **Auto** display events can pay both sides and permit unread delivery). No Australian ballot identified in the schedule; this doesn't exclude thematic overlap in localized prose. C:37–116,123–181,537–588: **PlayerChoice**, paired `FactionChoiceRewards01/02`, signed currency and independent localized fields. Never use ordinary `FactionRewards` too. No unread delivery, even on load (C:44). `lua/lua/UI/UI_StrategicEvent_HardChoice.lua:29–53,69–90` checks built-in instance names and can hide headers, so show price before confirmation. No response mapping there.
* E:494–518, `L/PGGame/Players.lua:44–62`, G:3142–3151: read `PGGame.Get_Player_Currency` (Supply) and `Get_Player_Strategic_Currency` (Resources) from that human in the same round callback as the date. Require both integers ≤9,999,999; keep ≥500/1,000 after either branch (P:238–274,350–386, depletion penalties). G:210–211,229–234,11248: purchase step, Will cap 999 and 100 Supply campaign cost; comments aren't a rate table. Don't debit Will or infer it from start values.
* Proposed `round` carries `round,side,payload={year,month,supply,resources,national_will}`. Validate a positive integer year and integer month 1–12 from the first observation; an invalid early date closes this chain. `national_will` is optional for the ballot but **required for relief**: current human integer 1–994 (G:230 cap 999 minus 5). No Will getter is assumed. Do not cache a Will update signal; without a proven fresh source, omit Will and suppress relief. No cached or mixed snapshots: if freshness, turn, date or identity cannot be verified, **omit** facts; the reducer cannot detect a stale value relabelled as current. Require September observation, then adjacent October and, only if armed, November. One `event` candidate per month at most. Core must independently check `crisesData` type, cause, human, `V2_crises_<ballot|relief>_<round>`, exclusive expiry `round+1`; re-read and compare all facts and price/headroom at the last safe point. Discard if changed, even if the new Will still fits. Acceptance returns a new pending state without editing the previous state. No native effects until modal spending isolation and queue safety are proved.
* E:538–709 dispatches systems, history, primary, objectives, random choices (>0.5 if space), region draws, stored and delayed calls. Neither `eventCount` nor subscriber order proves the queue clear. Keep **stock first**, no edits to its pools, RNG, timers or mission counts. Reserve one global V2 slot only with proven safe handoff and no competing modal, deferred start, queued event, mission conflict or duplicate payment (including objectives). Unknown/busy → drop, even if starved; no swap, retry, catch-up, unread queue or penalty for non-delivery. `expires` bounds our request, **not** the native pane (`DurationTurns=-1`).
* E:603–623 queues off-turn and loses the return. `L/InstanceServer/ServerTGWUtils.lua:172–178,355,397` documents a boolean for `Start_Strategic_Event`. Before calling, reserve correlation in Core; buffer at most one matching nested terminal signal until the call returns (ambiguity/overflow → unknown). Send `event_result` with `round,id,object_type,side,result` = `accepted` **only** on true; `refused` on false, `unknown` on uncertainty, `deferred` on no safe slot. All but true close this window. Drain after the receipt outside dispatch. No observer change: its busy guard loses nested facts. An accepted start isn't completion, payment or even proof of display.
* `lua/pglua/Utils/GameSignals.lua:1283–1418`, E:404–406,796–811: subscribe only to `ServerStrategicEventCompleted{Success,Expired,Failed}`, not generic too. Validate specific signal/context, match `EventObjectType` and `StartingTurn` to the sole reserved start, verify unchanged human; neither our ID nor side is in that signal. No match → no attribution. Project `completion` with the same four correlation fields, `payload={start=StartingTurn}`, `result=success|expired|failed`. Only specific success after acceptance arms follow-up; expiry/failure clean up. `PlayerChoiceIndex` is numeric with unknown base/sentinel: **discard**, including 1. No grant in Lua. Stock handlers iterate their own names. Never replay an unresolved start across restore. Check handler/state survival, duplicate payment, modal saving and cleanup live before enabling.

## Proposed fragments for lead assembly only

Original object list and English fallback (tab-separated ID/value; translate via shared table, not a second runtime). Image references the stock pane's existing placeholder by name only; verify fit or replace before release. Validate registration, wrapping, header visibility and native settlement for both buttons before combining.

```xml
<ObjectTypeList>
  <ObjectTypeClass Name="V2_CRISES_AUS_BALLOT" Classification="StrategicEvent">
    <StrategicEventComponent>
      <GUIEventStartPaneType>HardChoiceEventPane</GUIEventStartPaneType>
      <GUIEventCompletePaneType>HardChoiceEventCompletionPane</GUIEventCompletePaneType>
      <GUIImageName>ui_event_hist_26.tga</GUIImageName>
      <CompletionType>PlayerChoice</CompletionType>
      <CanBeFailed>False</CanBeFailed>
      <DisplayFromUnreadQueue>False</DisplayFromUnreadQueue>
      <TrackWithCompletedEvents>True</TrackWithCompletedEvents>
      <DurationTurns>-1</DurationTurns>
      <Objectives/>
      <FactionChoiceRewards01>
        <Entry><Faction>Faction1_Strategic</Faction><Rewards>
          <Entry><RewardType>Currency</RewardType><CurrencyType>Resources</CurrencyType><Amount>-100</Amount></Entry>
        </Rewards></Entry>
      </FactionChoiceRewards01>
      <FactionChoiceRewards02>
        <Entry><Faction>Faction1_Strategic</Faction><Rewards>
          <Entry><RewardType>Currency</RewardType><CurrencyType>Supply</CurrencyType><Amount>-200</Amount></Entry>
        </Rewards></Entry>
      </FactionChoiceRewards02>
    </StrategicEventComponent>
    <EncyclopediaComponent>
      <ObjectNameTextID>TEXT_V2_CRISES_BALLOT_NAME</ObjectNameTextID>
      <ObjectDescriptionTextID>TEXT_V2_CRISES_BALLOT_DESC</ObjectDescriptionTextID>
      <Faction01StrategicEventInfo>
        <Choice01TitleTextID>TEXT_V2_CRISES_BALLOT_A_TITLE</Choice01TitleTextID>
        <Choice01DescriptionTextID>TEXT_V2_CRISES_BALLOT_A_DESC</Choice01DescriptionTextID>
        <Choice01ButtonTextID>TEXT_V2_CRISES_BALLOT_A_BUTTON</Choice01ButtonTextID>
        <Choice01ResultTextID>TEXT_V2_CRISES_BALLOT_A_RESULT</Choice01ResultTextID>
        <Choice02TitleTextID>TEXT_V2_CRISES_BALLOT_B_TITLE</Choice02TitleTextID>
        <Choice02DescriptionTextID>TEXT_V2_CRISES_BALLOT_B_DESC</Choice02DescriptionTextID>
        <Choice02ButtonTextID>TEXT_V2_CRISES_BALLOT_B_BUTTON</Choice02ButtonTextID>
        <Choice02ResultTextID>TEXT_V2_CRISES_BALLOT_B_RESULT</Choice02ResultTextID>
      </Faction01StrategicEventInfo>
    </EncyclopediaComponent>
  </ObjectTypeClass>
  <ObjectTypeClass Name="V2_CRISES_AUS_RELIEF" Classification="StrategicEvent">
    <StrategicEventComponent>
      <GUIEventStartPaneType>HardChoiceEventPane</GUIEventStartPaneType>
      <GUIEventCompletePaneType>HardChoiceEventCompletionPane</GUIEventCompletePaneType>
      <GUIImageName>ui_event_hist_26.tga</GUIImageName>
      <CompletionType>PlayerChoice</CompletionType>
      <CanBeFailed>False</CanBeFailed>
      <DisplayFromUnreadQueue>False</DisplayFromUnreadQueue>
      <TrackWithCompletedEvents>True</TrackWithCompletedEvents>
      <DurationTurns>-1</DurationTurns>
      <Objectives/>
      <FactionChoiceRewards01>
        <Entry><Faction>Faction1_Strategic</Faction><Rewards>
          <Entry><RewardType>Currency</RewardType><CurrencyType>Supply</CurrencyType><Amount>-200</Amount></Entry>
          <Entry><RewardType>Currency</RewardType><CurrencyType>NationalWill</CurrencyType><Amount>5</Amount></Entry>
        </Rewards></Entry>
      </FactionChoiceRewards01>
      <FactionChoiceRewards02>
        <Entry><Faction>Faction1_Strategic</Faction><Rewards>
          <Entry><RewardType>Currency</RewardType><CurrencyType>Supply</CurrencyType><Amount>100</Amount></Entry>
        </Rewards></Entry>
      </FactionChoiceRewards02>
    </StrategicEventComponent>
    <EncyclopediaComponent>
      <ObjectNameTextID>TEXT_V2_CRISES_RELIEF_NAME</ObjectNameTextID>
      <ObjectDescriptionTextID>TEXT_V2_CRISES_RELIEF_DESC</ObjectDescriptionTextID>
      <Faction01StrategicEventInfo>
        <Choice01TitleTextID>TEXT_V2_CRISES_RELIEF_A_TITLE</Choice01TitleTextID>
        <Choice01DescriptionTextID>TEXT_V2_CRISES_RELIEF_A_DESC</Choice01DescriptionTextID>
        <Choice01ButtonTextID>TEXT_V2_CRISES_RELIEF_A_BUTTON</Choice01ButtonTextID>
        <Choice01ResultTextID>TEXT_V2_CRISES_RELIEF_A_RESULT</Choice01ResultTextID>
        <Choice02TitleTextID>TEXT_V2_CRISES_RELIEF_B_TITLE</Choice02TitleTextID>
        <Choice02DescriptionTextID>TEXT_V2_CRISES_RELIEF_B_DESC</Choice02DescriptionTextID>
        <Choice02ButtonTextID>TEXT_V2_CRISES_RELIEF_B_BUTTON</Choice02ButtonTextID>
        <Choice02ResultTextID>TEXT_V2_CRISES_RELIEF_B_RESULT</Choice02ResultTextID>
      </Faction01StrategicEventInfo>
    </EncyclopediaComponent>
  </ObjectTypeClass>
</ObjectTypeList>
```

```tsv
TEXT_V2_CRISES_BALLOT_NAME	Australia votes on overseas service
TEXT_V2_CRISES_BALLOT_DESC	Volunteers are scarce. On 28 October Australians vote on compulsory service abroad. Which appeal will we back? November relief needs 700 Supply, 1,000 Resources and room for 5 National Will.
TEXT_V2_CRISES_BALLOT_A_TITLE	Back Hughes
TEXT_V2_CRISES_BALLOT_A_DESC	Fund the case for compulsory overseas service. Allies: -100 Resources.
TEXT_V2_CRISES_BALLOT_A_BUTTON	Fund the appeal
TEXT_V2_CRISES_BALLOT_A_RESULT	Our appeal goes to print. Allies: -100 Resources.
TEXT_V2_CRISES_BALLOT_B_TITLE	Keep service voluntary
TEXT_V2_CRISES_BALLOT_B_DESC	Equip depots for a new call for volunteers. Allies: -200 Supply.
TEXT_V2_CRISES_BALLOT_B_BUTTON	Stock the depots
TEXT_V2_CRISES_BALLOT_B_RESULT	The depots receive their stores. Allies: -200 Supply.
TEXT_V2_CRISES_RELIEF_NAME	After the Australian vote
TEXT_V2_CRISES_RELIEF_DESC	A narrow majority rejected compulsion abroad. We have stores to spare. Families ask for help, but depot clerks want their surplus back.
TEXT_V2_CRISES_RELIEF_A_TITLE	Help the families
TEXT_V2_CRISES_RELIEF_A_DESC	Send parcels to families of volunteers. Allies: -200 Supply, +5 National Will.
TEXT_V2_CRISES_RELIEF_A_BUTTON	Send parcels
TEXT_V2_CRISES_RELIEF_A_RESULT	Parcels leave for the districts. Allies: -200 Supply, +5 National Will.
TEXT_V2_CRISES_RELIEF_B_TITLE	Return the surplus
TEXT_V2_CRISES_RELIEF_B_DESC	Release spare stores to the common reserve. Allies: +100 Supply.
TEXT_V2_CRISES_RELIEF_B_BUTTON	Return stores
TEXT_V2_CRISES_RELIEF_B_RESULT	The surplus is back in reserve. Allies: +100 Supply.
```
