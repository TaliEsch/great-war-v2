# Keep one open · a defence order on a returning campaign front

> **Parked (Stage 8).** The 29 Dec freeze and 1 Jan 2027 deadline at the bottom of this draft are superseded by [PLAN.md](../../PLAN.md) and [OWNER-DECISIONS.md](../../OWNER-DECISIONS.md#evening-16-dec-2026--quality-and-time-budget) (no freeze or final deadline).

**Author:** The Great War V2 project · **Date:** 16 December 2026 · **Status:** EGM draft for independent review. Offline experiment only. No registration, observer or daily change.

## Overview

Two home points, one last affordable commitment. The first point comes under visible pressure. Do you spend there, or risk losing it briefly to save the other point? Stock play may make recovery worthwhile. This optional order does not: keep the challenged point continuously until the normal clock runs out. The order can fail in a battle you win. No change to what the game awards.

## The Problem

A campaign can send the player back to the same layout. Another capture total need not change a single decision. Stock counts ownership toward an early finish, tracks score and can transfer points during settlement. Neither a final count nor a strategic capture report distinguishes an uninterrupted defence from a successful recovery. The [strategy](../archive/designs/strategy.md) asks for a named home point, a competing claim and a real opportunity to decline. The [campaign design](campaign-v2.md) asks why **this** visit should play differently.

**Hypothesis:** on an established, previously contested front the player sometimes gives up a better final spread of control to prevent a temporary loss. Other times the first point looks secure enough to risk committing elsewhere. If ordinary play always earns the order, or the only sensible response is always the same, drop it. This tests a player preference, not a new economic incentive.

## Goals

- Ask once, in response to visible play, on one existing single-player campaign field. Require two legal competing uses of the same scarce allowance at issue. Show the exact point before the response, not a retrospective medal.
- Distinguish a witnessed loss, continuous retention and an unassessable finish. Make silence safe on unknown identity, clock, visibility or ownership. Test both defending factions against the same histories.
- Give the lead a refusal test as well as a success test. No current evidence joins all the facts needed to offer this in game.

## Non-Goals

No new victory, mission payment, region effect, campaign memory write, AI change, timer, input prompt, map export, scenery, HQ rule or replacement stock handler. No automatic battle credit, manual advantage or result inferred from a debrief. No claim that returning here recreates any particular works or prior result. No strategic-to-tactical shared state.

## Open Questions

All are **release blockers**, not options left to the prototype. Can an isolated campaign entry prove the actual ordered front, role, age and revisit before combat? Can a visible point label be matched to a unique object and can both alternatives be shown affordable and reachable in time? Are attack, loss, pause, natural timeout and every settlement boundary ordered and complete, including simultaneous changes, reload and a human ending the battle? Can the player read the order and result without losing the stock clock or choices? Until each is demonstrated, leave it off. Do not widen the field or substitute a timer if a gate fails.

## Critical User Journeys

1. **Give something up.** Given a returning defender with two home points A and B, both still owned, when A comes under visible challenge and I can still respond at either, then I see “Optional: keep A until time runs out. No recapture credit.” I may commit to A and lose B. If A remains mine through natural expiry I see “A held continuously.” This says nothing about the battle result.
2. **Take the trade.** Given the same offer, when I choose B and A goes neutral even briefly, then I see “Hold broken at A.” Recovering both does not undo it. If B instead comes under pressure first on replay, B is the named point. Another challenge cannot switch it mid-order.
3. **Stand down.** Given no confirmed revisit or only one viable home choice, when the same challenge arrives, then only stock play appears. Given an active order, when a settlement offer is declined, continue; when accepted, withdraw the unresolved order before transfers. Display “Hold not assessed” if safe. No penalty, no consolation success and no retry.

## Technical Plan

```text
proposed tactical facts (today: synthetic replay only)
    → shared Core, one Store slot per battle → orders rule
    → optional row request → fixture recorder only
stock phase, captures, timer, offers, score and settlement remain authoritative
```

Use the [V2 contract](../../mod/Data/luaversions/current/lua/V2/README.md) in a fresh offline runtime. The actual Hooks are strategic, not a tactical subscription service. The [skirmish adapter](../../mod/Data/luaversions/current/lua/MapScripts/README.md) and its Belleau and Cambrai controls stay separate. Do not add an orders operation to production Core. Future integration belongs in the lead's shared tactical boundary, never inside a mechanic.

### Evidence and missing links

Private build 17044257, paths relative to `ModTools/src`. These are static bindings, **not** observed delivery. See [fronts](campaign-fronts.md) and [stock study §§2–3,10](../03-code-study.md).

- `xml/Instances.xml:13148–13238,14294–14300` and `lua/lua/MapScripts/FAR_20x22_MAP_03.lua` (B) `900–926`: use I normal, initially side A, its Allied control variant and actual base, 1916 or 1918 terrain. Reject V1 and unverified variants. Verdun (19) → Thionville (32) and Verdun → Metz (20) share this family. Even defender 19 does not identify its attacker. Use only 19→32 with Central defending, or 32→19 with Allies defending, original owners verified. Not all combinations are known playable.
- `lua/pglua/Libs/InstanceServer/ServerTGWUtils.lua:266–286,366–369` exports `Get_Current_Defender_Strategic_Region`, `Get_Current_Front_Age`, `Get_Current_Front_Battle_Count`. No corresponding origin or last outcome here. Zero battles can mean absent. B `579–612,1927–1950` treats repeats differently and can adjust age for templates. Use raw positive age and positive previous count only, never adjusted age, date suffix or a guessed fresh state. This is a conservative revisit filter, not a unit of time or proof of damage. No prior result needed. A conflicting confirmed history vetoes attribution. Strategic reports on return cannot supply a missing tactical origin at start.
- B `134–157,201–253,356–363,486–514,1902–1919,2036–2071`: require campaign, human defender (`Get_Is_Human_Attacker()` explicitly false), distinct teams and verified player/faction mapping. After stock `GamePhaseStarted_Handler` for `GAME_PHASE_TACTICAL_BATTLE`, check the initialized main timer and enumerate valid non-HQ `ControlPointsIds` across both factions by distinct reference and current owner, not slot spelling. Require exactly two home and one or two away, all uniquely labelled; no ambiguous, missing expected or neutral starts. A/B here denote the actual home labels normalized by a verified mapping, not faction letters. Reject unsupported labels. No inference from a filename that this split exists.
- `lua/pglua/Utils/GameSignals.lua:836–874` describes `ObjectCaptureEvent`; B `2229–2256,2324–2348,2378–2477,2562–2675` handles both normal and command objects and can pause, resume or force expiry. Observe `VictoryCPCheck` **before** stock can finish. Require first unique visible enemy `Attacking` on a still-owned home with positive progress below maximum, matching ObjectID, reference, TeamID and OwningTeamID. `Reinforcing`, allied activity, HQ and away challenges cannot issue. Never disclose an unseen contact. Check `Captured` and authoritative owner transitions including neutral against `Get_Capture_Point_Owning_Team`; unresolved disagreement, invisible intervening loss risk or uncertain ordering invalidates continuity. Polling is insufficient. A paused main timer is not a frozen battlefield.
- B `2098–2150,2425–2470,2716–2829`: freeze **before** `ServerTacticalStrategicScriptEvent_Handler` accepts either AI `Choice_02_Continue` (ceasefire or surrender) or resolves the match. Surrender can assign every remaining object. `Choice_01_Continue` declines those offers. Also intercept human endings, forced timeout including all-points victory, and `MainObjectiveTimerComplete` before settlement. A callback or override value alone does not prove natural expiry. Only a positively distinguished ordinary clock exhaustion with a final live ownership check can complete a hold. Ambiguous same-instant loss/end means no success. Forward stock exactly once even when V2 fails. No second subscriber assuming registration order.

### Presentation and rollback

B `201–253` hides `designerTextGroup` and shows `gameTimerGroup`; a spare visible row is **not** proven. A future adapter needs a verified nonmodal local row independent of stock text, score and timer. Require the named label to match the map, the full condition legible before commitment, status on change only, and a readable last-live result. Use original English templates `TEXT_V2_ORDERS_HOLD`, `TEXT_V2_ORDERS_BROKEN`, `TEXT_V2_ORDERS_HELD`, `TEXT_V2_ORDERS_VOID` in journey order by meaning. Substitute only a verified label. State separately “Optional order only. No reward. Early finish: not assessed.” Check both languages of the interface and game if different; unsupported text means no order. No new XML proposed: campaign capture-count objectives cannot express this rule. If display fails, clear the row and invalidate; no retry. Removal means reverting to stock entry, not erasing any campaign data.

## Alternatives Considered

- **Stock only** costs nothing and preserves every outcome. Keep as default and control. It cannot distinguish the two possession histories; reject it as a test of continuity.
- **Fixed hold duration or end count** is simpler to display, but can reward waiting out a fresh timer or reacquiring the point at the last moment. Keep existing skirmish trials as controls, not substitutes.
- **Raid with return** asks whether to leave after a live gain and return the same participants before settlement. Strong exit decision, but a point flip proves neither identity nor return. **Linked breakthrough** asks whether to keep a first gain while taking a second; needs two reachable opposing points, absent in 2+1. **Siege relief** asks whether to divert effort to restore an isolated position before its relief window closes. Needs independently visible isolation, reconnection and a supported deadline; front age alone proves none. Defer all three rather than simulating them with counters.
- **Pay for a strategic objective** would make the choice costly to ignore. Reject: captures can be settlement transfers, automatic play has different accounting, and no verified credit or rollback path exists.

## Non-Functional Requirements

One bounded slot, constant work per normalized report, no history list, object handles, file access, free text, hidden RNG or cross-VM reads. Treat load data as untrusted. Never resume an in-flight duty on load. One candidate per battle, at most one issue and one terminal request. Disabled means no registrations, intents or visible change. A safety cancellation is not a failed defence. No measurable input lag, timer changes, extra alerts, lost offers or AI information leaks tolerated.

## Additional Resources

[Historical notes, map F and chronology](../research/forts.md) cite [IGN, Verdun nord, 21–26 February 1916](https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=GEOGRAPHICALGRIDSYSTEMS.EDUGEO.VERDUN_NORD_fronts_francais_20K&STYLE=normal&TILEMATRIXSET=PM_6_16&TILEMATRIX=16&TILECOL=33758&TILEROW=22446&FORMAT=image%2Fpng) and the [Mémorial de Verdun chronology](https://memorial-verdun.fr/fr/ressources/la-bataille-de-verdun). Distinct nearby places and later recovery motivate distinguishing holding from regaining. These are prior project readings, not evidence of a historical order, exact terrain match or game duration. The [official strategy guide](https://store.steampowered.com/news/app/2109370/view/3686800359991490101), via the stock study, distinguishes campaign stakes from point control. [Earlier paired trials](paired-objectives.md) warn that a fixed destination can dominate by construction.

## Detailed Implementation Plan

### 1 · Bound the offline rule

Create `mod/Data/luaversions/current/lua/V2/Mechanics/ordersData.lua` for the two ordered cases, accepted field names and disabled switch; `orders.lua` for the [pure mechanic interface](../../mod/Data/luaversions/current/lua/V2/Mechanics/README.md); update that folder's `README.md`. No other runtime files. Load both tables in the shared sandbox and check default refusal before enabling only a private fixture copy.

- Rule `orders`, version 1. One fresh root per battle. Use Core's fixed round, never advance to count time. Primary events `orders_start`, `orders_watch`, `orders_end`, `orders_gap`. An actual `round` advance or explicit gap closes without intent. Off-round events are filtered by Core, so the boundary must convert any discontinuity, malformed, missing or unorderable expected report to a current-round gap **before** dispatch. On load, discard the duty and forbid start until a genuinely new battle; the fixture must explicitly deliver a gap before any resumed event. Store validation alone cannot detect a gap.
- Common envelope except gap: `round`, positive integer battle `id` (1–999999), `source,dest` as `STRATEGIC_REGION_<number>`, human `side` as `Faction1_Strategic` (Allies) or `Faction2_Strategic` (Central), `payload`. Require `continuous=true` and `clock=running|paused` in payload for start/watch. `clock=expired` only for a natural end. The adapter certifies complete ordered live coverage, timer validity, intact point roster and identity on every continuous report. Unknowns are not defaults.
- Start payload: `role=defender`, `manual=true`, `campaign=true`, `verified=true` (ordered join, players, non-tutorial, valid distinct roster and labels, HUD available, no conflicting history), exact `source_owner,dest_owner`, `field` from `FAR_20x25_MAP_02_000_ALLIED` with suffix empty, `_1916` or `_1918`, raw `age,battles` integers 1–10000, `home=2`, `away=1|2`. Both homes initially owned. Unsupported start gives no offer. Boundary sends start only once and no watch after refusal.
- Watch payload: complete two-home snapshot `A,B` each `ours|theirs|neutral`. First eligible `challenge=A|B` must have `visible=true,choice=true` (visible qualified pressure above and both options still legal, affordable, reachable in time but mutually exclusive). No challenge field for ordinary observations. Decline, pause, resume and repeats are observations, not fresh starts. Before issue, any home loss or ineligible first challenge ends consideration. After issue only the locked home's first witnessed loss breaks the hold; neither switches nor recovery rearm it. Repeated identical reports are idempotent. A stale duplicate that cannot be distinguished from a reversal requires a gap.
- End: `result=timeout` requires `continuous=true`, `clock=expired`, `natural=true` and final A/B snapshot; target still ours → held, witnessed prior loss stays broken, contradictory final snapshot without earlier observed loss → void. Any other end, including unknown, withdraws a pending order without credit. Gaps, mismatched active identity or invalid observations retire the slot silently; adapter clears any row. Never interpret silence as success.
- State: empty, `armed` with battle `id` and defender `side` (one edge per side), `holding` with same fields plus `target=A|B`, or `closed` with phase only. Validate exact keys and value domains on step and restore. Ignore all after closure. Return ordered empty intents or one `orders_row` with `id=V2_orders_<battle>_<cause>`, `side,round,target`, `cause=hold|broken|held|void`, `expires=round+1` as outer bound; row lifetime never crosses the battle. No game operation, balance mutation or acknowledgement inferred from a request.

### 2 · Try to disprove the decision

Create `tools/lua/orders.lua` using `tools/lua/harness.lua` and V2 Config, Hooks.start with dummy registration, Store, Core.dispatch, Util and Log. Capture row requests only in the isolated runtime. Exercise the journeys, each eligibility refusal, both mirrors and splits, wrong edge and role, no pressure, switches, duplicate start/watch/end, ownership flips, pause, natural and forced timeout, surrender plus awarded captures, withdrawal, gaps, invalid reloads, disabled mode and clean reset. Assert ordered requests, no regional operation and no retry. Run separately with Lua 5.1 and run `tools/check` under the shared job guard. No CI or framework edits.

Record commands, counts, timing, traces and blockers in `docs/tests/orders.md`. Replay fixed common seed cases with one legal commitment to A or B, same cost and pressure per pair. Include a temporary-loss/recovery trade, opposite first target, already secure target and adverse case where ordinary end control and duty agree. Compare continuity and final ownership separately, not victory. These are authored counterexamples, not combat, route or probability estimates. Report when a policy dominates. No new simulator.

### 3 · Hand back, not activation

Write `workers/W30-report.md`. The draft and the two initial prompts in `docs/egm/goldfish/orders/` are review inputs. Hold the draft fixed through independent EGM review. No game or editor runs in this package. Lead only after review and proof of bindings: compare unmodified and disabled first, then isolated single-feature pairs in both directions on Soldier and a harder setting, record actual date, age, role, visibility, available paths, costs, response, ownership, pauses, offers, score, losses, stars and Will separately. Repeat in reverse order, include absent contacts and early finishes, compare automatic separately. Require a visible costly change and a replay reversal with both options legal, independent inspection and stock settlement intact. Cut on trivial success, dominant response, incentive to stall, hidden information, missing evidence or any changed settlement machinery. No proof by 22 December means no trial feature; freeze 29 December, final 1 January 2027 *(dates superseded 16 Dec: see [PLAN.md](../../PLAN.md))*.

*Drafted with EGM*
