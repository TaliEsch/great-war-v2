# The second fight for the same ground

* **Author:** OpenChamber
* **Status:** Draft · private single-player strategy, not permission to build or run
* **Date:** 2026-12-15

## Overview

A new battlefield buys a first visit. The harder test is whether the player wants a second one. **Keep the ground familiar and vary what the commander can afford to neglect.** Start by finding where the player stops having to think. Then compare different ways of dividing attention on the same terrain, and different responsibilities on one unchanged field. Only extend the game if an alternative still changes a decision on replay.

Imagine returning to a sector where yesterday's works still serve their purpose. Yesterday one reserve could cover two threatened points. Today the player expects a repeat and waits. The opponent, checked once, now has another credible objective. Sending help early leaves the original position exposed; waiting may lose the other. The player can explain the change from what happened on the field. Nothing has become stronger. This is the intended experience, **not** a promise that the game remembers an opponent's last plan or that the map will change between visits.

## The Problem

The Western Front deliberately makes players revisit ground. In the campaign, regions have stars: an attacking Great Victory can remove a star, a quiet region can recover one, and lesser results can still affect National Will, the side's capacity to stay in the war. Field works can persist without giving the attacker the right to start from yesterday's furthest point. Automatic resolution skips manual battle and has separate outcome rules. A repeat visit can be a welcome return to a place the player has shaped, or an obligation to perform the same solution again.

The [68 accounts](../02-design-strategy.md#second-pass--what-survived-the-patches) include 17 about a shallow repertoire, 14 about orders or feedback, 13 about the computer opponent and 13 about weak consequences. Overlapping, deliberately selected reports, not prevalence. One player tired of repeated assaults even after reducing the star requirement remembers a defence fondly. Another enjoys the repetition. A longer campaign could make the owner's complaint worse.

The [shipped definitions and scripts](../03-code-study.md) narrow the search. Sixteen scheduled primary orders all ask for region capture. Of 55 requirements in the secondary pool, 36 involve destruction or research. Only four hard choices per side can enter the normal schedule. Twenty opening contested connections lack fixed assignments; the general pool has eleven paired layouts. The opponent already revisits targets and has real spending and reserve limits, but can also receive help during setup. These are possibilities and constraints, **not** observed frequencies, proof of unfairness or a diagnosis of the owner's experience.

## Goals

* Find out whether predictability begins at campaign selection, deployment, first contact or only after settlement. Give a later unmodified start a chance to solve the problem.
* Find one repeatable situation in which the player changes a meaningful commitment after contact, can name the forgone alternative and would willingly play again without extra payment. If the problem is the aftermath, find a choice on the next turn that really differs because of what happened.
* Keep the setting and the price of a decision: slow territorial progress, local wear, scarce supply, recovery time, coalition demands, technology arriving in its period. Preserve stock numbers and check outcomes as well as numbers. An easier win is not a success criterion.
* Return one ranked next experiment, a stock recommendation, or a documented reason to stop. A negative comparison is useful. The first deliverable is evidence for that decision, not a release.

## Non-Goals

No blanket increase in aggression, rewards, unlocks, clock or conquest speed. No extra obligation to play manually, new economy, guaranteed historical outcome, moving deployment boundary, replacement save system or promise of an expansion. No multiplayer, native inspection or injection, distribution or game assets in git. No mod building, installation or launch in this drafting phase.

## Open Questions

* **Owner experience:** When did the rest of two remembered fights become predictable? Would a different purpose make either worth replaying? Already relayed; the draft does not assume an answer.
* **Access:** Are both Belgian layouts selectable with comparable settings, and can a fresh campaign prove which one it loaded? A definition is not a menu entry. If unavailable, record that barrier rather than attributing a result to layout.
* **Causality:** Can a player observe an alternative threat, the cost of refusing it and the consequence? If the game hides an essential fact, report an unknown. Don't compensate with a fictional briefing or information the opponent shouldn't have.

## Critical User Journeys (CUJs)

### 1 · Discover that the game already has the answer

* **Given** a player who tires of early assaults before research pays off,
* **When** the player tries the unmodified 1916 start, uses a newly available option and returns to a familiar front,
* **Then** record the plan it displaced, whether a later visit still demands a choice and whether the player wants another. If so, recommend that start for this player. More unlocked icons with the same plan don't qualify.

### 2 · One reserve, two claims

* **Given** comparable single-player skirmishes on two versions of the same terrain, with normal goals and the same player role,
* **When** the player sees where the first commitment leaves a gap,
* **Then** look for a different, costly response after contact even on the second play of each version. If the opponent merely gets stuck on one layout, reject it. A future campaign would choose one version for a new front and keep it, not alternate on return.

### 3 · Relief without a reward

* **Given** one fixed defensive setup and a point already held at the start,
* **When** the player tries to keep that point throughout the fight while still pursuing the ordinary result,
* **Then** distinguish this voluntary intention from the game's judgement. A loss and recapture fails the intention even if the game awards victory; an unobserved transfer is unknown. If ordinary play protects it without giving anything up, drop the task. No extra credit, changed star or promised reinforcement.

### 4 · A fine battle, a disappointing return

* **Given** a player who enjoyed the battle but thinks nothing changed,
* **When** the campaign resumes,
* **Then** separate recorded order progress, battle result, Will and region changes, then inspect the next real option and any retained works. Count a choice only if its cost or availability differs. If the player understood everything and still wants to occupy captured ground, say that neither a new caption nor a second job provides that.

## Technical Plan (Architecture)

### Keep one owner for each decision

The campaign chooses a front and available forces. A battle instance defines the playable field, including its objectives, movement constraints and starting layouts. The field commander runs the opponent's local decisions. The campaign, not a scenario message, owns strategic consequences. The first comparison adds **only a human observation record** alongside this chain. Subsequent changes use the game's official XML data first, then its embedded Lua scripts if a decision must change at run time. No new service or game interface.

```text
campaign state → front and forces → field setup → play → result → next turn
                     │                   │          │        │        │
                     └────────── player observations only ────────────┘
                                             ↓
                           which decision actually changed?
           access / friction    space    responsibility    response    aftermath
                stock          data      scenario test     field Lua   campaign test
```

**What varies matters.** Across fresh runs, compare two whole layout packages on one terrain. They also differ in movement and setup, so don't claim point spacing alone caused the result. Within a campaign, keep the same connection, direction and layout. See whether retained works, local wear and available reserves give a new use to the same place. Compare purpose separately, on one layout. The historical Verdun scenario changes from taking a point to holding it and gaining another. It demonstrates a change of responsibility, but also changes timing, resources and opposition. Use it as a reference, not a control.

### Ranked roadmap

Effort is relative: **S** one existing case, **M** repeated comparisons or a bounded change, **L** multiple systems or persistent state. Risk means potential to distort play, not development effort. The first three are the proposed next study. Later rows are alternatives requiring their own approval and design; do not implement the table as a package.

| Rank · player problem | Intervention and boundary | Effort · risk | Test that decides whether to continue |
|---|---|---|---|
| **1 · Where does play go stale?** | Unmodified early and late campaign, attack, defence and return. Compare with historical Verdun. | M · none to rules | Record the earliest reliable prediction, actual reversal and willingness to replay. Separate failure to issue an order from having nothing to decide. |
| **2 · Same opening** | Unmodified Belgian linked versus split skirmish layouts. Same terrain, different demands on the player. | M · none to rules | Repeat in reverse order. A distinct deployment alone isn't a mid-battle change. Reject an inaccessible or broken comparison. |
| **3 · Same job** | Fixed-layout ordinary defence versus voluntary relief duty. If the field is already engaging, trace one stock post-battle choice instead. | M · none to rules | Repeat with and without the duty. Require a real sacrifice and voluntary replay, or a verified next-turn constraint. Stop if only the label changes. |
| **4 · Good situations too rare** | **Data only.** Bind the two layouts in separate fresh campaigns to Hazebrouck–Lille. If misunderstanding alone dominates, test one staff description instead. | M · high for layout, low for text | Compare against unmodified and disabled controls. Verify both directions, off-target fronts and repeat visits. Text must improve prediction without changing either result. |
| **5 · The second wave is predictable** | **Field Lua.** After a repulse, let a comparable alternative compete at the next normal selection. | M · high | Measure repeat targets, arrivals, player responses and cost. Reject automatic switching, paralysis or gains driven by spending. |
| **6 · Defending after success is more interesting than clearing** | **Standalone scenario, data + Lua.** Change responsibility once, from securing a point to retaining it while the ordinary battle continues. | L · medium outside campaign | Try early loss, recovery, no threat, timeout and refusal to divert. Require credible alternatives after the player knows the sequence. |
| **7 · Same campaign priorities** | **Campaign Lua.** Change selection among already legal secondary orders; use existing research and opportunity costs. | M · high | Compare offers actually seen, displaced orders, time occupied, economic effects and next commitments, not pool size. |
| **8 · Yesterday doesn't matter** | **Campaign data + Lua.** One follow-up tied to a verifiable existing result or condition. | L · high | Two otherwise comparable histories must yield different legal options for a stated reason. Test automatic resolution, reload and expiry. No reliable distinction means no historical claim. |
| **9 · Theatre stalls or collapses** | **Strategic Lua investigation.** Trace why planned attacks are abandoned and how staging competes with defence before changing one priority. | L · high | Separate a reasonable wait from a veto or bad order. Compare inactivity, donor weakness, spending, war length and time to first use of late options. |

### What would earn a mod?

**Space.** The first data candidate binds one currently unpinned, occupied connection on both sides of the line. Compare a fixed linked version with a fixed split version; keep a third, ordinary campaign to detect the effect of pinning itself. The split version is absent from the general rotation for an unknown reason. A successful binding is a way to test it, not a reason to put it everywhere. Require a confirmed instance, reciprocal entry positions, valid routes, normal setup, dated variants, a return with the same works where expected and no unintended change to other assignments. Reject if the loader can only append a duplicate connection. Never replace an entire global pool for this trial.

**Understanding.** If the player cannot predict a real staff decision, start with the Central choice offering 400 supply or 10 Will. Preserve period context, both numbers, beneficiaries and outcome panes. Test an explanation outside the game before touching text. Only change an isolated description if the original is misleading and players can encounter it. This offer can be crowded out. An unseen offer tells us nothing about its wording. A clear choice that always has one best answer is a design problem, not a writing problem.

**Response.** If repeated credible attacks are the issue, prefer one change inside the existing field commander's selection over a new director. Compare normal reselection with a modest preference against the just-repulsed target **only when another legal point is already competitive**. Use the current evaluation once, keep a possible repeat, and leave lone targets, rushes, defence, spending checks, ceasefire and surrender alone. First establish that the opponent selected the same point twice rather than simply failing to reach another. If scope, eligibility or the comparison cannot be established, do not change it. No memory across battles.

**A reason to stop.** A bonus already earned at capture is common to both stopping and continuing. A better question is what another commitment rules out. For example, an already active intelligence assignment might compete with a different expenditure. Check the actual debited balance, deadline and alternatives first. A strategic treasury, a supply stock and the field allowance are not the same account. Test when both uses are affordable and when only one is. If both can always be done, there is no dilemma. Never promise that a particular event will be drawn.

**Order of investment.** A positive result for responsibility rather than layout moves the standalone scenario ahead of the opponent change. A problem only at settlement skips both. A script candidate still requires a reversible, relevant data-only proof first: load the unchanged field or event through the intended official path, identify it positively, then disable and reproduce stock on a fresh start. An unrelated text edit doesn't qualify. Test one change at a time. Combining two winners is another proposal, not a default.

## Alternatives Considered

| Alternative | Benefit | Cost and disposition |
|---|---|---|
| Recommend stock only now | Immediate, no compatibility burden | Rejected by author as an assumption: a late start might only postpone repetition. Retain it as a possible outcome after a return visit. |
| Pay for local capture in place of a scheduled task | Visible short objective without a new victory system | Rejected by author: credit might include recapture or points assigned on surrender. Replacing a five-turn task changes effort and payments; automatic parity is unknown. |
| Lead with staff flavour and swap rear reserves | Cheap variation between starts | Rejected by author: clear wording doesn't change a choice. Outside capitals and contested regions, each start has one occupied Allied rear region and no Central one. The proposed two-way swap isn't available. |
| Produce a catalogue of maps, stories, units and research first | More first encounters | Rejected by author: each multiplies checks across factions, years and layouts before we know whether the second encounter improves. Reconsider if existing varied situations work but are too rare. |
| Carry a tactical line forward or write a chain of missions | Strong memory of particular ground | Rejected by author for now: final possession, persistent identity, valid deployment, interrupted chains and automatic outcomes are unverified. A report is not possession. |
| One-star conquest, wholesale opponent rewrite or random personalities | Faster progress or conspicuous change | Rejected by author: less time for late options, uncontrolled changes in cost and no assurance that the player can interpret or respond to a different decision. |

## Non-Functional Requirements

* **Private by construction.** Only owner-authorised single-player work. The current private copy contains study material, not a runnable isolated environment. Copying a program does not isolate Documents, settings, saves, account, cloud or subscriptions. Require a separately approved, isolated setup before any future play. No connection to the owner's storage, platform session or Workshop. No uploads, spending, native work or protection bypass. If isolation cannot be established, stop. Only original notes enter git.
* **Compatibility.** One verified game build (Steam 17044257), one configuration, one new campaign. No conversion or mismatched load. A future experiment needs proof of what loaded on both presentation and simulation sides. Compare uninterrupted play with a same-version private reload at supported campaign boundaries, including unread, active, expired and completed orders where applicable. Reject duplicate payouts, altered progress, lost assignments or changed history. Retire that campaign with its configuration. Roll back by disabling the change and starting clean, never by editing or downgrading a save.
* **Balance.** Preserve costs, force limits, tech, AI assistance, clock, scoring, Will and stars. Compare both factions and both starts at Soldier before claiming support; recheck a harder setting separately. Check manual versus automatic outcomes against their **own** baselines, never demand identical results. Track access, income, replacements, spending, fatigue, occupied turns, progress and war length. Reject free resources, extra opportunities, dominant routines or one-sided gains. If behaviour alone shifts these consistently outside repeated stock experience, stop for a new balance decision; a tiny sample cannot certify parity.
* **Cost and scope.** No new polling loop, second scheduler, persistent side file or logging requirement. Future changes must fit an existing update or event. Compare setup, turn and battle responsiveness with the same stock case. Stop on a repeatable stall, load failure, unexplained growth or lost input. Don't infer performance or coverage across maps from one sector.

### Additional Resources

* [Project brief](../../BRIEF.md) and [owner decisions](../../OWNER-DECISIONS.md) — scope and limits. Reading authorisation is not runtime, release or implementation approval.
* [01 · Modding map](../01-modding-map.md) — terms, official paths, loading, storage and unresolved interfaces.
* [02 · Evidence, patch history and 18 comparisons](../02-design-strategy.md) — the original ranking predates source inspection. This draft supersedes it for planning.
* [03 · Code study](../03-code-study.md) — §§1–6 describe shipped behaviour and limits; §§8–10 connect reports to mechanisms, rejected ideas and specific test cases.

### Future Improvements

These are directions to compare **after** a repeatable result, not additions to the first study. Historical fit means varying local aims and competing demands on a slow front, not importing the tempo of a different war.

* **A season of operations.** Combine Total War's commitment across layers, Unity of Command's contested support and Paths of Glory's mutually exclusive uses. One formation could relieve a worn sector or support a neighbouring effort before stars recover. Test two adjacent demands with one genuinely mobile formation; reject if both can be satisfied in time. Keep ordinary movement and recovery.
* **Different careers through the same war.** Borrow Darkest Hour's short starts, Hearts of Iron's preparedness and Gates of Hell's force composition. Ask how often a newly available capability changes the next legal operation before Will ends the campaign. Compare a prepared and an unprepared force at the same date. Avoid free equipment, a new research tree or an unsupported new start date.
* **A front with a memory.** Combine Close Combat's continuing formations, Panzer Corps' future cost and Battlefield 1's shifting viewpoints. An outgoing staff report can describe what a relief formation actually inherits. Compare equally worn fields with different surviving works. If identity is uncertain, describe today's conditions only. If the briefing makes no difference to play, call it atmosphere.
* **A finite commander's attention.** Combine competing staff demands in Decisive Campaigns and Victoria with the situational choices of FTL and Battle Brothers. One expiring, research-eligible task might displace familiar work without adding new slots. Compare take-up, expiry and actual trade-offs under different budgets. A compulsory best choice defeats the idea.
* **A family of local problems.** Combine XCOM's changes of purpose, Tannenberg's distinct places and Verdun's reversals. Try relief, consolidation and divided responsibility separately on vetted layouts before recombining them. Reject any pairing that depends on inaccessible ground or simply gives the player another timer to watch.

## Detailed Implementation Plan

**Boundary.** This is the plan for the first decision, not instructions to build a mod. It covers ranks 1–3 and the decision to request, defer or reject one follow-up. Ranks 4–9 need separate specifications. No runtime or implementation is authorised by this draft. The study can end with an access limitation, including before the first run. Do not set up a runtime as part of this plan.

### Target files to create or modify

1. **Create `docs/research/decision-trials.md`** only on approval of the study. One human-authored Markdown record for configuration, observations and the decision. Append each phase there; if it already exists, stop rather than overwrite. Sections, in order: `Scope`, `Access`, `Campaign`, `Space`, `Responsibility or aftermath`, `Decision`. Use the fields and explicit status codes below so an unavailable comparison cannot become a negative result. No other repository creates, modifications, deletions, dependencies or build products. No game data, saves, logs, images, identifiers of people or copied dialogue in the record. Commit the notes only.

### Verification plan and execution order

**0 · Prerequisites and record format.** The study operator records the build, English language, unmodified single-player mode, Soldier difficulty where offered, default time and economic settings, no active mods, tutorial off, and the same returning player throughout. Record defaults actually displayed, date and mode for each group. Don't equate a named setting across modes with identical behaviour. Use `U` for unknown observations, `blocked` for missing prerequisites, `invalid` for a broken comparison, `absent` for a sought situation not encountered by the limit, `observed` for usable observations. A run that ends early still gets a row and reason.

Before any play, require explicit runtime approval and independent confirmation of a complete private `work/game` copy, isolated writable storage, no access to real user paths, Steam session, cloud or Workshop, no owner play in progress, Inkling stopped and Qwen left on. Require offline single-player to work legitimately in that environment. This plan neither creates that environment nor changes services. Missing or uncertain prerequisite → write `blocked` and the reason, skip all runtime phases and proceed to step 4. Never use the real install to fill a gap. Do not look for real saves to verify separation.

For each encounter use one numbered entry with these fields:

* **Before:** group and sequence, side, start, turn, location and direction, first visit or return, human role, mode, layout, weather, clock, available forces and reserve, relevant research, field allowance, starting point owners, visible works, mission and deadline. Separate treasury, strategic supply, local capacity, fatigue, regional stars and both Will values. Mark fields that do not apply `—`.
* **Forecast:** likely next demand (where and what), intended commitment and alternative. For the first unprompted campaign battle ask nothing until afterwards; label its recollection retrospective and exclude it from forecast counts. Subsequently ask before deployment, then at first observable contact whether the prediction changed. Never reveal a scripted trigger or the opponent's private state.
* **Play:** first unexpected visible event after contact, game time, planned versus actual commitment and what became unavailable. Distinguish a new threat, response to a setback, voluntary goal, misunderstood feedback, unavailable action, failed input and no change. Log a repeated demand only when its destination and arrival are visible; reasons inside the opponent remain unknown. Mark path failure, empty opposition and interruptions separately.
* **After:** point ownership before settlement if visible, how play ended (time, offer and response, surrender or other), game result, voluntary duty separately, order progress, expenditures, losses, fatigue, stars, Will, next affordable action and next visit's works when observed. Record displayed pre/post values, not an inferred award. Ask, before suggesting explanations: “When did you know how this would go?”, “What did you give up?” and “Would you choose to play this again without a bonus, and why?” Record yes/no/unsure and paraphrase the reason. Include elapsed player minutes, even when no useful situation occurred.

A **costly revision** requires a recorded prior plan, a visible post-contact reason, a different action actually taken and a named alternative no longer available at that time because of the commitment. A changed prediction without action, a different starting placement, an order that failed, and following the instruction without a conflict score zero. If a required fact is hidden, mark `U`, not zero. A **repeat signal** requires such a revision on the second exposure to the candidate, a reason connected to its distinguishing feature, a stated willingness to replay and a different commitment from its matched ordinary case. Report all cases, not only successes. This is a personal screening rule, not a population estimate.

**1 · Locate the problem (`Campaign`).** Use fresh unmodified campaigns in order: Allied 1914, Allied 1916, Central 1916, Central 1914. In each, observe at most four player turns or three manual battles, whichever comes first. Use the player's ordinary choices, don't force an attack, prolong the war or reload for a desired offer. Record declined and automatically resolved opportunities separately. Seek an attack, defence and same-connection same-direction return; report missing cases per start and side. Note the first actual use of a later option and what it replaced. Then observe one stock Historical Verdun attempt, stopping at battle end or the first transition from holding one point to pursuing another. Record simultaneous changes of timer, resources and opposition. No transition means `absent`, not proof against changing purpose.

Classify each usable forecast by the earliest stage at which the predicted demand and commitment held through the remainder: before choosing battle, deployment, contact or later; record `unsettled` if revised again. Record an aftermath complaint separately. Use the following order for routing:

1. If progression is the only complaint and both later starts show a newly used option displacing a plan, a costly revision on a return and willingness to replay, recommend stock 1916 and stop. One side alone warrants only a side-specific observation.
2. If failed commands or unclear feedback prevent judging the choices in every prospective encounter, stop for a control/clarity investigation. Don't count it as predictable play.
3. If at least two prospective battles are worth replaying and the only stated dissatisfaction is what remains afterwards, skip space and use step 3B. Otherwise run steps 2 and 3A. If no prospective encounter is usable, these are exploratory only; no campaign change can advance.

**2 · Separate layout from novelty (`Space`).** In single-player skirmish look for both Belgian definitions from [03 §10](../03-code-study.md#10--follow-up-leads-from-the-brainstorm): `FAR_20x25_MAP_03_V1` (linked, L) and `FAR_20x25_MAP_03` (split, S). Require an unambiguous visible identifier or unique documented menu-to-instance match; a similar picture is not enough. Record the evidence. If either is unavailable, mark that pair `blocked`. Still test 3A on L if independently identified. Do not unlock content or edit data.

Use the Allied player defending, Central computer attacking, default roster and settings. Hold terrain orientation, starting forces, budget, clock, weather and ordinary rules constant. Record differences intrinsic to each layout including control objects, routes and starting works. Play L, S, S, L, resetting to a fresh skirmish each time. Compare the first two and last two separately. Treat a role, roster or setting mismatch as `invalid`; don't silently reroll. Reject any layout with a blocked route to a required point or a stalled opponent. An unexplained lack of contact is inconclusive. A space signal requires the repeat signal on S versus the second L and an identifiable competing use of a limited commitment arising from the different layout. If L alone works, recommend the existing linked setup, not a split campaign test. This comparison does not establish that a skirmish uses the campaign opponent.

**3A · Change only the responsibility (`Responsibility or aftermath`).** Use fresh L skirmishes with the same constraints as step 2. Require at least two owned non-headquarters control points with visible identifiers and observable ownership. Fix the first by ascending displayed label before the series. Run ordinary, relief, relief, ordinary. For relief only, ask the player to keep that point continuously until normal settlement without abandoning the normal result. No payment or change to victory. Check ownership through the last observable moment before settlement, not points awarded on surrender. A witnessed loss fails the duty even on recapture. Gaps in observation without a witnessed loss make duty unknown. If the point is never threatened, record `absent` for the conflict. Compare both pairs; require a repeat signal on relief versus the last ordinary defence. Note if the final ordinary attempt retained the imposed intention; if so the comparison is contaminated and cannot advance. Do not substitute the historical scenario for a missing control.

**3B · Trace the aftermath instead.** Use the campaign record from step 1, not a new campaign. Follow the first prospective manual battle with a recorded next turn. Compare the last observed pre-battle and first post-battle balances, order progress, legal alternatives and visible changes on return. List intervening grants, costs and turn effects. If they cannot be separated, mark causation `U`. Trace the first visible staff trade if present. The Central offer `EVENT_CHOICE_F2_03` is eligible in rounds 6–27, not guaranteed; don't hunt it by reloading. Require the actual pane, both alternatives and an independently recorded prediction before selection. Check the recipient and observed result against the selected option; never infer the other outcome. Record an expired offer separately from refusal. An incorrect forecast with understandable choices **after** a plain restatement is a clarity lead. A legible but uninteresting choice is not. If no qualifying offer or next turn was recorded, mark that check `absent`.

**4 · Decide (`Decision`).** Count attempted, usable, blocked, invalid, absent and unknown observations separately by comparison. List forecast stage, revisions, replay answers and contradictory cases by side. State how many turns and minutes it took to see each opportunity. Apply the first applicable rule:

1. Safety or scope block → no runtime recommendation until resolved. Preserve step 1's early stops. Missing controls → no claim for that contrast. No usable prospective campaign baseline → no change request.
2. Aftermath route → request the description comparison only for the verified clarity lead above; otherwise request a follow-up feasibility study only if an engaging fight left a stated unmet consequence and an observable distinction between histories. Without that distinction, document the missing evidence and stop.
3. Space signal → request rank 4's paired data study. If both contrasts succeed, record responsibility as the runner-up; do not combine them. Responsibility alone → request a standalone mission design, data proof first. No signal in either → request a field-selection trace only if two prospective campaign defences show the same unchallenged plan against repeated arrivals after a setback and the player declines a replay for that reason. Otherwise defer.
4. Record the strongest rival explanation and what observation would reverse the decision. No follow-up starts automatically. The targeted campaign comparison would still require both starting years, both human sides, both attack directions, same-front return, an unrelated connection, a clean disabled case and a same-configuration reload. A result in one Allied skirmish cannot authorise a campaign rollout.

**Record checks.** Before accepting the notes, trace one entry back through each required field per attempted group, reconcile counts with the numbered entries and account for every skipped group. Check the rule with these examples: different opening only → no revision; loss then recapture → failed duty regardless of victory; hidden transfer → unknown duty; refusal versus timeout → separate endings; stock 1916 solves only one side → no general recommendation; both signals → space only; inaccessible variants → no layout verdict; unresolved storage → no play. No build, automated game tests or new tooling are part of this plan.

*Drafted with EGM*
