# Same ground, different battles

* **Author:** OpenChamber · 15 December 2026
* **Status:** Review findings resolved in this proposal. Awaiting owner approval of direction only.
* **Scope:** Private single-player design. No mod, runtime, distribution or deployment authorised.

## Overview

**Give the player more than one job on a familiar battlefield, and a reason to choose between them during play.** Keep the slow front, the cost of commitment and the satisfaction of returning to works the player built. Change the local problem before changing the price of victory.

Imagine two returns to the same field. In one, taking the first point creates a dilemma: keep it continuously or risk losing it while pursuing the ordinary result. In another, that point is expendable but two others must be held together. A temporary loss that ends the first assignment can be recovered in the second. The player knows the rules in advance. What matters is whether the state of the fight changes which option is worth giving up.

Start with **one change of objective in the role that feels repetitive**. Find out whether the player would choose it again. Use existing layouts and situations to vary the cost, then investigate how the opponent responds. Prefer official XML and editor data for the setting, mission-local Lua for rules that change during play. Try a standalone field before touching a campaign. These are proposed directions, not claims about working features.

## The Problem

> “It's more that it's the exact same battle repeated a bunch of times. Little strategy.” — [Owner](../../OWNER-DECISIONS.md)

The priority is settled: **variety between battles and choices inside them**. Which role, decision and game mechanism contribute most is still open. More campaign incentives could make the player repeat an unwanted battle more often.

Three different constraints matter:

* **Orders are not battles.** All 16 scheduled primary **campaign** orders use `CaptureRegionStrategic`. They direct the war toward taking regions. They are not 16 tactical scripts. Of 55 secondary requirements, 36 concern destruction or research. The old `CaptureObjectTactical` example counts captures; it does not demonstrate continuous ownership. Replacing a headline or paying for a capture would not change how the field plays. [03 §§1–2](../03-code-study.md)
* **Many fronts can draw from few situations.** Twenty of 29 initially contested connections lack fixed assignments. The general pool has eleven layout pairs. All 22 entries reference the same base battle script. Templates, available forces and retained works can differ; neither repetition rates nor the cause of a particular dull fight are established. [03 §3](../03-code-study.md)
* **The opponent has alternatives on paper.** The field commander can reconsider after a setback and can choose the same point again. A repeat arrival does not reveal what it chose, what was affordable or whether movement succeeded. Static definitions are not play traces. [03 §6](../03-code-study.md)

The [68 selected accounts](../02-design-strategy.md#second-pass--what-survived-the-patches) include 17 tagged “Same solution / shallow repertoire”, 14 “Orders / feedback / convenience”, 13 “AI behaviour / privilege” and 13 “Little effect / resets”. Tags overlap; these are not population rates. One player tired of repeated attacks even with easier conquest but remembered a defence fondly. An interesting defence cannot demonstrate that attacks are fixed.

## Goals

* Give the same role different jobs: acquiring, retaining, regaining, choosing between places and changing responsibility after success. Make the distinction visible in what counts as success or failure, not just in text.
* Preserve informed choice. The player can name two feasible uses of a limited commitment, what was lost and why the alternative could make sense next time.
* Protect the game's balance and character. Keep ordinary victory, defeat, clock, costs, force and research limits, assistance, regional stars and National Will (capacity to stay in the war). Test for indirect advantages as well as numerical changes.
* Select **one** next design, an existing way to play, or a reason to stop. A short personal comparison does not certify a mod.

### What counts as an improvement

**Breadth** means the player makes a different trade-off under another objective or layout, even after learning both. **Depth** means that on the *same* layout with the *same* objective, a visible change of circumstances makes a previous choice worth refusing. Two fields with one memorised answer apiece can show breadth, never depth. A player can anticipate a difficult decision and still enjoy it. A surprise, extra clicks, a stronger opponent or a new opening alone do not qualify.

Require a post-contact choice and a replay preference tied to the original complaint. Record preparation and genuine changes of mind separately. If the better situation already exists and is merely hard to find, recommend access to it before adding rules. Do not promote a campaign change from skirmish evidence alone.

## Non-Goals

No new economy, faster conquest, forced manual play, global difficulty increase, guaranteed counterattack, procedurally rebuilt front on return or campaign overhaul. No promise of territory carried across battles. No multiplayer, native inspection or injection, save editing, new persistent store, external service or distribution. A blocked official route is a reason to stop, not permission to bypass it.

## Open Questions

* Which repeatable decision does the player want back, in attack or defence? Does a worthwhile stock counterexample already occur in that role?
* Are both authored Belgian variants available and identifiable in a comparable single-player mode? Why is one absent from general campaign selection? Definitions do not answer either question.
* Can a local objective distinguish live ownership from settlement awards and remain intelligible when a fight ends early? Can the opposing commander contest it with existing means? If either answer is unknown, keep the proposal out of campaign play.

## Critical User Journeys

### Attack: success changes the job

**Given** a familiar attack where the first gain normally settles the plan, **when** the player gains the first non-headquarters point in live play, **then** its continued possession becomes an optional responsibility. Keeping it ties up an option elsewhere. A loss and recapture fails that responsibility but need not lose the battle. On a return the player should sometimes prefer to abandon the responsibility.

### Defence: two claims on one commitment

**Given** two initially owned points and one scarce commitment, **when** both claims compete, **then** the player must decide whether keeping a designated point continuously is worth forgoing another opportunity. A point never challenged tests nothing. This is simultaneous responsibility, not evidence for the attacking transition.

### Return: a different answer on the same field

**Given** the same job and known terrain, **when** the opponent pursues another eligible point or different works remain usable, **then** compare the decision to the last visit. Did the player actually decline the previously sensible option for a visible reason? Keep the layout fixed. No claim that the AI remembers an earlier battle.

### A battle the player would rather skip

**Given** ordinary play already meets the local condition for free, **when** the only attraction is an additional payout or a more attractive description, **then** discard that objective as a tactical improvement. Normal automatic resolution remains available without penalty.

## Technical Plan

```text
campaign chooses field and forces → instance sets layout and starting state
                                      ↓
                         live play ↔ existing field commander
                             │                   │
               local objective observes          └─ normal decision cycle
               live state, reports once
                             │
                 stock battle result → stock campaign settlement
```

**Objective** means what the player is trying to accomplish locally. **Layout** means the whole playable field package. The Belgian *linked* and *split* versions use different arrangements of control points on the same terrain; object, movement and template data also differ. Their labels do not prove shared ownership or a particular route. **Situation** means the state in which the job is attempted. **Enemy behaviour** means the response to that state. Change one at a time before combining them.

There is a shipped precedent for changing jobs. Historical Verdun asks the player to **take C → hold C → hold C while gaining B → defend both**. Timers, resources and opposition also change. It is a reference for staging, not a controlled test or proof of campaign compatibility. [03 §10](../03-code-study.md#10--follow-up-leads-from-the-brainstorm)

### Ranked roadmap

The first three steps are **one matched study**, not three compulsory series. The next rows rank possible investments, not a bundle. A result only advances its own branch. S = one bounded case, M = a short comparison or local change, L = multiple situations or systems. Effort is **pilot / wider validation**. Risk is to play balance, not the price of writing a file.

| Rank · problem | First intervention and boundary | Effort · risk | Continue only if… |
|---|---|---|---|
| **1 · Same routine** | Identify the repeated decision in the player's usual role and one possible exception. Stock only. | S / — · none | A player names the decision missing in a specific battle. |
| **2 · Too few jobs** | Compare ordinary play with one voluntary local objective on a fixed field. If the stated problem is the arrangement of points instead, compare layouts at the same objective. Stock only. | S / — · none | The matched role exposes two feasible choices after contact. |
| **3 · Novelty wears off** | Repeat the pair in reverse order. Compare the player's reasons as well as actions. Stock only. | S / — · none | The player prefers the replay for the identified reason. Distinguish breadth from depth. |
| 4 · Need an isolated field | Register one identifiable standalone instance through official XML, using unchanged local references. No new rules. | S / M · low | Menu and simulation identify the same instance, stock behaviour returns on disable, no unrelated changes. |
| 5 · Capture is the only job that matters | One standalone objective from the shortlist below. XML for presentation where supported; map Lua for ownership history. | M / L · medium | The stated rule, including refusal and failure, survives early endings and still produces a choice on replay. |
| 6 · Every place asks the same thing | Compare existing linked/split instance packages through XML before authoring another field. | M / L · medium | Both sides can play both orientations. The portfolio gains a different viable plan, not just a different picture. |
| 7 · Repeated opening state | One matched pair of existing, date-legal setups. Data first; editor and template Lua only if needed later. | M / L · medium | The change affects a decision after contact, not just deployment or raw strength. |
| 8 · Familiar enemy response | Establish the current commander's choices; then consider one local Lua policy change in the implicated role. | M / L · high | A legal alternative is chosen and carried out without extra means, automatic switching or predictable inactivity. |
| 9 · Good battles are rare | Compose independently proven objective, layout and situation into a small selectable scenario set. XML plus local Lua. | L / L · medium | Each combination has a tested opponent response and failure path. Remove dominated or redundant combinations. |
| 10 · Variety doesn't reach the war | One fresh campaign connection, first as a data-only layout test. Later consider a separate Lua assignment. | M / L · high | Depth survives a same-front return; no change to unrelated fronts, automatic settlement, rewards or load safety. |
| 11 · Same theatre priorities | Separately examine regional defence orders, existing secondary selection, recovery and theatre AI vetoes. Campaign XML then Lua. | L / L · high | The altered campaign choice produces a different playable situation without shortening the useful war. |

### Objective shortlist

These are alternatives for **one** field, not extra chores layered together. Use ordinary visible control points and the normal end of play. No new score currency. The first two get priority by role. The others test different kinds of decision if retention becomes another routine.

| Job | What would count | Decision and counterexample |
|---|---|---|
| **Consolidate** · attack | After the first live gain, keep that point continuously to the last live state. | Maintain the gain or pursue another opportunity. Drop if the first gain always ends play. |
| **Keep one open** · defence | Retain a named starting point without interruption while the normal battle continues. | Give up a competing claim or accept a temporary loss. Drop if ordinary play always satisfies it. |
| **Restore a pair** | After losing one of two named points, own both together at the end. Recapture counts. | Recover now or leave recovery until later. No loss means no recovery test; reject incentives to manufacture a loss. |
| **Choose the relief** | Choose one of two eligible points at a visible phase change; only that one counts for retention. | Protect the easier commitment or the one most relevant to the normal outcome. Requires a proven choice interface and a meaningful cost; reject a free choice of the already safe point. |
| **Limited occupation** | Gain and retain one designated point for a visible, bounded interval during normal play; no need to clear the whole field. | Stay committed or release scarce capacity. No early win or payout. Reject if the timer rewards waiting rather than a decision. |

**Two later jobs that do not score possession.** A **relief rotation** asks whether to withdraw a depleted formation from the action before the normal end or keep its contribution. Only explore this if an eligible formation, a genuine replacement and a completed withdrawal are observable; disallow an immediate exit that avoids every decision. A **reserve commitment** offers a single optional reinforcement opportunity from an existing, paid allowance in either of two visible phases. Taking it early forfeits the later option; declining both must remain legal. No free units, altered normal reinforcement rights or duplicate charge. These need separately proven identity, availability, accounting and interface hooks. If those fail, drop them rather than fake a benefit with text. Neither is needed for the first field.

**A worked reversal.** Under Consolidate, the player commits the last available reserve to a newly gained point and gives up a second opportunity. On the next attempt the same point is already secure, so that commitment goes elsewhere. That is a possible depth signal only if both options were live and the state difference mattered. Switching to Restore a pair and accepting a temporary loss instead shows breadth. Repeating the same clicks under a new caption shows neither.

**Data before Lua.** Use the documented `Data/XML/ModConfig.xml` and targeted instance additions, not a wholesale base-file replacement. Require proof of the exact definition loaded by both presentation and single-player simulation, a clean unchanged comparison and a disabled comparison. A menu title alone is insufficient. If registration cannot be isolated or proven, stop. This proof is required for the chosen field before a script change, not an excuse to build unrelated tooling. [01 · Loader and field hooks](../01-modding-map.md)

**Local rules only.** In a separately approved scenario, associate an existing field script with just that instance before proposing any new behaviour. Trace `VictoryCPCheck`, `ServerTacticalStrategicScriptEvent_Handler` and `MainObjectiveTimerComplete` in the wired `FAR_20x22_MAP_03.lua`, and the Verdun phase example. Confirm that authoritative live ownership and the start of settlement are distinguishable. The proposed local rule moves from inactive to eligible to one final result. A witnessed loss ends continuous retention; ignored or duplicated notifications must not restart it. Freeze at the last live state, before surrender can award the remaining points. If ordering is ambiguous, disable the rule rather than infer success. Check simultaneous captures, missed triggers, repeated notifications, timer expiry, offers accepted and declined, surrender, no transition and restart. Verify the player sees the active condition and its result; an objective pane is not the victory calculation. Never replace stock scoring or write strategic rewards. [03 §2](../03-code-study.md#2--why-a-won-battle-can-feel-like-a-draw)

### Layouts and situations

Start with the full Belgian package comparison, not a new terrain generator. An isolated XML selection cannot itself create new routes. Later, if both existing packages collapse to the same routine, consider one editor-authored control arrangement on familiar terrain. Treat terrain, objects, movement data, markers, starting works, minimap, orientation and AI templates as one compatibility unit. Reject on an inaccessible required point or a working position for only one side. A different picture or wear stage is not evidence of a different problem.

On a fixed package try **fresh versus previously worked ground**, **the same role with different legal capabilities at comparable cost**, or **one vs two simultaneous demands on the same allowance**. Test each separately. First identify actual retained works, actual capability use or an observable conflict. Don't simulate persistence by rerolling a field or infer a mechanical weather effect from the sky. Compare 1914 with 1916 only as an access clue: both sides' rosters, technology and pressures change. A naturally occurring state difference is evidence to investigate, not a controlled cause.

### Enemy behaviour

For a **human defender** seeing the same response after a setback, first separate target selection, commitment and visible arrival. If later authorised, trace the existing `OffenseManager.Director` repulse path and `GetPriorityTargets` result at its normal decision. Reuse one evaluation; a second can consume randomness. Only consider changing the tie choice between distinct, already eligible, equal-scored candidates with the previous target still among them. Keep a possible repeat and all ordinary checks. If such ties never matter, reject this proposal rather than silently widening it.

For a **human attacker** facing the same defence, investigate `DefenseUpdate`, `RequestAssets` and the defensive branch's wait, eligibility and return decisions. Determine whether two competing points ever qualify and whether resources are actually available. If they do, compare the existing priority with one alternative ordering of those already eligible requests. Don't import the attacking policy, add money, change the defence floor or trigger a compulsory response. Preserve fallback, rush, ceasefire and surrender paths. If the role, decision or mission scope cannot be isolated, stop. [03 §6](../03-code-study.md)

For either role compare choices, arrivals, response time, spending, losses and the player's next decision. A change that merely wins more often, repeats a different script or exploits hidden information fails. A campaign-specific profile must be investigated in that mode; a skirmish is not a proxy for its code path.

### Campaign work comes last

**Carry a proven situation into a new war, not a different map into an old battle.** Hazebrouck–Lille (57↔43) is an occupied, initially unassigned candidate in both starts. Compare ordinary random assignment against separate fresh linked and split bindings. Verify reciprocal markers and replacement rather than append. The split version is excluded from the normal pool for unknown reasons. Stop immediately on a duplicate connection, wrong instance or orientation, blocked access, unexpected changes elsewhere or failure to retain the same field on return. A binding can spread breadth across fronts, not generate depth by itself. [03 §10](../03-code-study.md#10--follow-up-leads-from-the-brainstorm)

**Broaden orders only if the fight changes.** A regional defence assignment rather than capture could direct attention to holding an existing front. Verify `DefendRegionStrategic` recognition, target ownership, expiry, both factions and manual/automatic credit before proposing a new scheduled ID. XML describes a condition; campaign Lua schedules it. Do not repurpose a live ID, silently substitute an easier paid task or infer retention from capture. Competing treasury expenditures are a strategic choice, not a reason to stop a battle unless continuing measurably removes the later option. Trace theatre vetoes before changing campaign aggression.

**Two lower-priority questions, neither part of the first study:**

* Did the last battle alter the next choice? Require two observed runs from matching initial side, start, turn, connection, direction, layout, resources, works, forces and settings. Compare retention versus loss at the last live moment with the same battle verdict and resolution mode. Account for intervening costs, grants and other actions. Require a documented difference in the next legal option or its price attributable to that distinction. Missing counterpart, hidden write or confound → unknown, not a promised follow-up.
* Was a particular staff trade misunderstood? Only if separately requested for that complaint, observe the first identifiable Central `EVENT_CHOICE_F2_03` (eligible rounds 6–27; 1914 begins at 1, 1916 at 18). Before selection record both displayed options, unaided expected recipient and changes, then restate only displayed terms and ask again. Record selection and observed ledger separately. An offer unseen is absent; one missed before prediction is unknown. Neither a clearer trade nor a changed next turn demonstrates better tactical play.

## Alternatives Considered

Author's decisions for this proposal:

| Alternative | Benefit | Disposition |
|---|---|---|
| Existing modes only | Immediate, reversible | Retain if a preferred stock situation is accessible; one favourite defence does not answer a complaint about attacks. |
| Replace a scheduled order with a paid capture | Clear encouragement to fight | Reject: different effort, ambiguous recapture and surrender credit, potential advantage over automatic resolution. |
| Staff text or a rear reserve swap first | Cheap variation | Defer text to proven confusion. Reject the swap: outside capitals and contested regions there is one occupied Allied rear location and none on the Central side in either start. |
| Large content pack or new research tree | More first encounters | Defer until distinct jobs survive familiarity. Every new combination adds compatibility checks. |
| Move deployment lines or script a campaign chain | Stronger continuity | Defer: possession, valid placement, automatic outcomes, identity and restoration are unresolved. |
| One-star conquest, wholesale AI rewrite or random personalities | Faster progress or obvious variation | Reject: compresses the useful research window or substitutes noise and balance drift for decisions. |

## Non-Functional Requirements

* **Private and reversible.** No owner storage, account, cloud or Workshop access. Only original notes in git. One configuration per run; each changed campaign starts fresh and stays tied to that build and configuration. Reject mismatched loads. Roll back by disabling the change and starting clean, never editing or downgrading a save.
* **Validation, not initial screening.** Before wider use verify both sides, both roles, relevant orientations and dated variants. For campaign work include both starts, a same-direction return, an unrelated connection, a clean disabled control, uninterrupted versus supported same-configuration reload and active, expired and completed states. Compare manual and automatic outcomes against their own stock baselines. Reject duplicate credit, lost progress or unverified persistence.
* **Balance and responsiveness.** Compare repeated stock and changed cases under low and high pressure at Soldier, then separately on a harder setting. Track actual supply, replacements, fatigue, spending, losses, opportunity cost, timing, stars, Will and war length as applicable. Reject free resources, a new dominant routine, repeatable one-sided drift outside the stock experience or a shortened window for later choices. Stop on input loss, stalls, crashes or unexplained growth. No second scheduler or new polling loop. A small sample cannot establish parity.

## Future Improvements

The [18 comparisons and historical sources](../02-design-strategy.md#borrow-the-decision-not-the-setting) suggest ways to vary local aims on a slow front. These are separate possibilities, not a commitment to build a generator.

* **Choose which local success to keep.** Treat one commitment as having two mutually exclusive uses, as a card does in *Paths of Glory*. Combine *Tannenberg*'s distinct places with *Verdun*'s reversal of initiative. Drop any pairing with an always-safe choice.
* **Change the situation, not the rules midway without warning.** Borrow *XCOM*'s combinations and *FTL*'s changing opportunity costs. Offer a small curated set of objective–field pairs, announce the condition before commitment and exclude incompatible states. A new name on the same solution does not count.
* **Make preparation visible in the fight.** Use the contrasting roles of *Gates of Hell* forces and the consequences of earlier preparation in *Hearts of Iron*. Compare what a genuinely available option displaces during play. No free unlocks or accelerated chronology.
* **Hand a familiar field to another formation.** Link *Close Combat*'s continuity to the changes of viewpoint in *Battlefield 1*. Describe only verifiable works or restrictions. If a handover changes no decision, classify it as atmosphere.
* **Give two fronts a claim on one formation.** Carry a *Total War* commitment across layers with *Unity of Command*'s support limits. Check whether either resulting field presents a different playable problem. If both demands can always be met, leave it out.

## Additional Resources

[Brief](../../BRIEF.md) · [Owner decisions](../../OWNER-DECISIONS.md) · [01 · Official routes and limits](../01-modding-map.md) · [02 · Evidence and comparisons](../02-design-strategy.md) · [03 · Source study](../03-code-study.md). The battle-first ranking here supersedes the earlier research proposals.

## Detailed Implementation Plan

This plan describes the **first decision only**, not a mod. After separate study approval, create `docs/research/decision-trials.md` with `Scope`, `Access`, `Baseline`, `Comparison`, `Decision` in that order. If the file exists, stop without modifying it. This is the only repository write; commit only original observations, no personal identifiers, game files, dialogue, logs or screenshots. No setup, build, tooling or other edits. Any later experiment needs its own design and permission.

### Access and interruption

Before each session require explicit runtime permission and independent confirmation from the environment operator that the complete private `work/game` copy is isolated from real Documents, profiles, settings, saves, Steam session, cloud and Workshop. The present source-study copy is incomplete. Require legitimate offline single-player operation, no concurrent owner play, and confirmation of the [brief's](../../BRIEF.md) local AI service states: Inkling (local llama) stopped, Qwen left running. Record confirmation, not credentials. Verify **Steam build 17044257** against the approved private copy's provenance record before each run. No record, mismatch, change or uncertainty → blocked. Never consult the real installation or user paths to verify a gap, change services or repair the environment here.

A crash, online/profile prompt, loss of approval, build drift or any doubt about isolation overrides every other outcome. Stop immediately, mark the interrupted run and remaining work `blocked`, retain only safe earlier notes as descriptive, and withdraw any recommendation. No retry. Ordinary missing menu options are comparison limitations, not safety incidents.

### Choose the comparison

1. Ask the returning player: “Which battle would you least want to repeat, and what choice, if any, has become automatic?” Record their usual faction, year, role, example, decision and a possible stock exception. Ask which **one** aspect they most want changed: objective, layout, starting situation, enemy response or other. Record secondary complaints separately. Read the collection and status rules below before any encounter. No tactical complaint → retain stock. Unsure, conflicting priorities without a first choice or missing role → inconclusive. Never choose a role for the player.
2. In one fresh stock campaign of that faction and start observe up to four player turns or two manual battles, whichever comes first. Use English, Soldier, tutorial off, default time and economy, no mods. No forced attacks, offers, reloads or fishing for an encounter. Note skipped/automatic encounters but never treat them as manual evidence. The first manual battle **once in this study** is unprompted; label recollections retrospective. For each completed battle ask: “What, if anything, would you change? Was that same decision routine here? Would you willingly replay it without a bonus? Why?” Record yes/no/unsure for the last two questions. Seek a same-role counterexample if it occurs within the cap.
3. After the baseline, ask whether an accessible stock exception resolves the complaint. If two same-role cases occurred, ask which the player prefers and why. Use the first completed, observable, same-role case where the player confirms the named routine and wants it changed for the stated reason. A retrospective example can identify a complaint but never count as a prospective comparison. If the player explicitly says an accessible exception already solves it, recommend that stock option for that role and stop. Otherwise, if none matches, use the first applicable exit: no role seen → absent; failed input preventing judgement → controls investigation only; missing observation, unsure or inconsistent accounts → inconclusive; otherwise retain stock for this sample. An enjoyable exception alone does not settle the complaint.
4. For **objective** or **layout**, run only the matching comparison below, same player, faction and role. For **starting situation**, record the relevant difference between two same-role cases if visible and request a matched stock situation comparison only if the player prefers the exception for that difference; otherwise defer. For **enemy response**, request a role-specific feasibility trace only if both same-role cases show the same visible response after the same kind of setback and the player declines both replays for that reason. Record the visible action and timing, never infer the internal cause. Otherwise defer. For **other**, isolate feedback issues or defer; settlement and staff work cannot displace a tactical investigation.

### Collect the evidence in order

One numbered row per attempt. Record phase, sequence, mode, side, role, turn or setup, field, first visit/return, controls below, elapsed minutes, ending (including timer, offer and response, surrender), ordinary verdict, replay answer and reason. Use `U` for hidden or unrecorded fields and `—` for inapplicable ones. Only the matched skirmishes decide the objective or layout comparison; keep the campaign example separate.

* Before deployment in each prompted battle record the expected demand, intended response and alternative. At first visible contact record current demand and intention. Record each subsequent change with game time and visible reason until live play ends. No claim about predictions before selection or an earliest stable forecast. A missing forecast makes revision unknown, not a retrospective prediction. A revision requires a previously recorded plan followed by a different action for a visible reason.
* During play, without prompting the unprompted player, record the first decision about the identified routine after contact: visible state, two actions possible then, actual commitment and which option it prevented at that time. Record an explicit absence if neither option had a cost. A failed command, new deployment alone or following an instruction without conflict does not count. Knowing what to do in advance is allowed.
* After each run ask the same questions as the baseline. After each pair ask “Which would you choose to play again: the first, the second, neither, or unsure? What made the difference?” Record the player's choice, whether the reason addresses the identified routine and any contrary evidence. Do not supply the explanation. An easier win alone does not qualify.

### Objective comparison

Use a fixed identifiable single-player skirmish field. Prefer the linked Belgian package if available; otherwise use the first eligible stock field by displayed English name (tie: visible ID). The same visible identifier must uniquely distinguish it on every run. Require at least two labelled non-headquarters control points shown as capturable and initially on the defending side, with observable ownership. Unknown identity or no eligible field → blocked for this comparison only. No Belgian identity is required for the fallback.

Play ordinary, voluntary, voluntary, ordinary. Keep normal victory in all runs. **Attack:** explain before deployment that on the first live gain of an enemy non-headquarters point, the player should retain it continuously while pursuing the normal result. Break simultaneous ties by ascending displayed label. **Defence:** from the start retain the first initially owned non-headquarters point by displayed label while pursuing the normal result. No extra instruction in ordinary play. Record the equivalent point and onset in the ordinary runs. If the attack points differ across runs, report the difference; no matched claim about a particular point.

Record live ownership until the last observable moment before settlement. A witnessed loss fails the duty even after recapture. A gap without witnessed loss makes duty unknown. A settlement award cannot start or complete it. Require a visible competing demand during a challenge to the relevant point in both voluntary runs: the display shows enemy contest of that point while another legal commitment is open elsewhere. In attack require a live gain in the ordinary runs too. No required onset, challenge or competing demand → absent. Both duty success and witnessed failure permit a decision to count; unknown duty does not. After the final ordinary replay ask whether the voluntary rule was still treated as binding. Yes → invalid; unsure → unknown. Never interpret a defence as evidence for the attack transition.

### Layout comparison

Use only positively identified Belgian skirmishes: linked `FAR_20x25_MAP_03_V1` and split `FAR_20x25_MAP_03`. Require a visible identifier or documented unique menu match; similar terrain is insufficient. Play linked, split, split, linked under ordinary objectives. If either version is unavailable, block only this contrast. Do not unlock it or substitute a different question. Record differences intrinsic to the packages, including points, routes and starting works. Neither version wins by being available alone.

### Exposure and status

For either series start fresh each time. Use the same displayed defaults for single-player skirmish, Soldier where offered, no mods. Require matching role, factions, orientation, starting roster, allowance, clock, weather, difficulty and ordinary rules. Match the field and initial point arrangement for the objective comparison. Record actual settings, not assumed equivalence with campaign. Never require access to private AI state.

For the baseline, record completed, missed or interrupted encounters and the reason; apply the following exposure rules only to the matched series. A qualifying exposure is a completed, matched attempt with visible contact, an opportunity to observe the named routine, applicable objective evidence and a recorded player response. A visible conflict with no costly decision is usable negative evidence. Classify each run once, in this order:

1. `blocked` — access or identity unavailable, or a global stop as above.
2. `invalid` — visible mismatch, interruption, retained instruction or an explicit in-game failure preventing the required action. Record precisely what failed. Reject the comparison, not the map universally.
3. `unknown` — a required control or decision fact is hidden, required ownership uncertain, or inactivity unexplained. An unused route does not prove blockage; waiting does not establish an AI stall.
4. `absent` — play is observable but the required situation never arises.
5. `observed` — qualifying exposure, including an observed lack of sacrifice.

End the series at the first non-observed run. Mark unattempted runs skipped with the reason. No replacement or reroll. Pair 1 is runs 1–2, pair 2 runs 3–4. Both members must qualify; an interrupted first exposure cannot be replaced by a later success. An ineligible run makes the series inconclusive, never a measured failure. A skipped contrast cannot trigger an enemy or campaign fallback.

### Decision rules

Global blocks override all decisions. Otherwise honour the baseline exits first. For the single selected series use the first matching row. A second contrast in the same study is outside scope; discard it from the decision. A blocked layout comparison has no bearing on a separately selected fixed-field objective comparison.

| Evidence | Single disposition |
|---|---|
| Fewer than four qualifying exposures, missing answer, `unsure` on decisive preference/replay, or different answers between pairs after mapping first/second to conditions (including neither in only one pair) | Inconclusive. No promotion. |
| Explicit “neither” twice, or the same preferred condition fails the test below | Measured negative for this change. Retain stock. |
| Ordinary objective or linked layout preferred in both pairs and passes | Recommend that existing setup for this role. No change request. |
| Voluntary objective or split layout preferred in both pairs and passes, but breadth only | Recommend the demonstrated voluntary variant or selectable stock field. No claim about depth on return. |
| Voluntary objective preferred in both pairs and passes with depth | Request a standalone design for exactly that role and rule, data proof first. |
| Split preferred in both pairs and passes with depth | Request one isolated data-only field comparison. No campaign binding yet. |

**Preference test.** Compare conditions, not run numbers. On the repeat of the preferred condition the player answers yes to replay and attributes the preference to the named problem. Require the recorded two feasible options, actual cost and a different post-contact trade-off from the other condition in pair 2. A clear no, unrelated reason or same routine fails. For **depth**, additionally require that between the two exposures to the preferred condition, the same decision at the same place under the same objective was resolved differently because of a recorded visible state difference. Without this additional evidence report breadth only. Even depth here is a lead, not proof of sustained improvement.

### Always report

For every disposition give the reason, strongest competing explanation, what evidence would reverse it and what remains unobserved. Reconcile numbered attempts by status, skipped cases, minutes, answers and contradictions. Check that each pair uses the same role, all claimed decisions have an observable cost and no conclusion crosses modes. No automatic follow-up.

Record checks: unavailable split → no layout verdict; linked alone available → still eligible for a separately selected objective test; failed voluntary retention with a witnessed trade-off → eligible; unseen loss → unknown; no challenge → absent; first attempt interrupted → no repeat; two fixed solutions → breadth at most; preferred ordinary replay → stock if it passes; safety loss after a positive result → blocked. Staff offers, later-start benefits and prediction changes cannot override these rules.

*Drafted with EGM*
