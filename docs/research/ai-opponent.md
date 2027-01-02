# A better opponent · evidence and queued research

> **Historical 16 Dec intake brief for W39.** Retained in place for standing links from `OWNER-DECISIONS.md` and `ARCHITECTURE.md`; start with the living canonical AI study in [docs/research/ai-study.md](ai-study.md).

**16 December 2026 · research admitted, not implementation or a gameplay result.** [Owner direction](../archive/owner-decisions-2026.md#evening-16-dec-2026--fair-difficulty-and-better-ai) · [ledger](../../PROGRESS.md) · [stock code study](../03-code-study.md#6--field-commander-why-waves-waits-and-surprising-reserves-coexist). Deep Front stays first. This records the input to [W39](../../workers/W39.md); it is not permission to launch a test, start parallel designs or replace the stock AI.

**One illustrative player question:** after taking a position, can I safely send everybody on, or do I need to consolidate? The owner rarely sees the AI contest a fresh gain. In the other role the owner expects a coordinated push, not a succession of isolated companies. The test of improvement is a different decision for the player at the **same** budget, not more enemy bodies or a higher casualty multiplier.

## Evidence, including disagreement

Public pages checked 16 Dec. These are reports from different versions, factions, modes and settings, not a representative sample or measurements on today's build.

- [Steam: Why is it mixed?](https://steamcommunity.com/app/2109370/discussions/0/552359350148056692/) reports predictable frontal defences vulnerable to flanking, too few attackers together, unsupported infantry despite apparent support in range and more aggressive skirmish opponents. One player sees little counterplay; another describes counterattacks that arrive as unsupported waves. **Count attempts and useful recoveries separately.** The same discussion reports long pauses after losses, little reinforcement of repeatedly attacked regions or a threatened last connection, and difficulty that feels like extra resources rather than better choices.
- [Steam: Highest Difficulty And AI is Passive](https://steamcommunity.com/app/2109370/discussions/0/6637787280770723132/) includes ignored empty hexes and attacks against two or three corps but apparent reluctance around four or more. Another account describes nine attacking seven. Treat weak prioritization and under-manned fronts as hypotheses. Compare legal, affordable opportunities with refusals; do not encode a four-corps rule.
- [Bret Devereaux, A Gain of Inches, 5 May 2023](https://acoup.blog/2023/05/05/collections-the-great-war-western-front-a-gain-of-inches/) describes effective coordination **sometimes** and strikingly uneven assault quality. [Wccftech review](https://wccftech.com/review/the-great-war-western-front-review/) also credits the AI, but notes map-edge movement, pathfinding and apparent knowledge through fog. The owner accepts visibility as a lever. Hold information constant in decision tests; do not call superior information better judgement.
- [Steam: reported failed gas ability](https://steamcommunity.com/app/2109370/discussions/0/3952532399700861512/) describes an apparent attempt without a visible effect. An event name, a request and an effect are three different observations. This is not evidence that the feature was deleted or a request to add it.
- **Patch attribution:** [1.1.2, 18 May](https://store.steampowered.com/news/app/2109370/view/6083844525389786063) says more strategic depots in **new campaigns**. The explicit **2–6 per turn, if funded, depending on difficulty** is in [2.0.0, 28 June](https://store.steampowered.com/news/app/2109370/view/3669919470492292030), not the earlier note (private `work/web/n13.body:7`, `n9.body:119`). Neither promises a particular observed count in a given turn.

## What the shipped Lua actually exposes

Static inspection only. Paths relative to `ModTools/src/lua/`: **A** = `lua/AI/`, **M** = `pglua/AI/`. No game files are part of this document.

| Question | Evidence | Consequence for the test |
|---|---|---|
| Are the modes equivalent? | `A/TGWAI.lua` (1,487 lines), 68–104, 678–718, 795–814: campaign chooses `data/ATTACK` or `DEFEND`, including `_ALLIES`. Skirmish begins with `DefaultData` pending further data; one ratio-based posture switch explicitly excludes campaign. | Record actual mode and role. Never transfer a skirmish result to campaign. |
| Is there already a response to loss? | `A/data/ATTACK.lua` and `DEFEND.lua:161–194` expose stance, rally, trench upgrades, retreat, tanks and, in attack, undermining. `EVENT_LIBRARY.lua:333–395` listens to **Attacking** on owned points. `M/EventManager.lua:716–766` separately recognizes **Captured**. `M/OffenseManager.lua:502–589,1611–1757` already has a defensive ambush path and considers lost points. | No dedicated immediate post-loss recovery event identified in the ordinary profiles. That does **not** mean defenders never attack. Measure ordinary defence, an existing ambush and a new response separately. A trench is not necessarily a capture point. |
| Where is coordination decided? | `A/data/EVENT_LIBRARY.lua:700–1007` includes rally, attack, bombardment and dispersion; both profiles also reference defence adjustment, counter-battery, balloons and air. `M/DefenseManager.lua:558–572` limits releasable assets. `M/OffenseManager.lua:783–865,1082–1228` separates rally from commitment. | A listed event proves neither eligibility nor execution. A reserve is not a free unit. Check eligibility, actual commitment and the position left behind. |
| Does absence of a named event prove absence of an ability? | No. `M/EventManager.lua:1034–1092` delegates requests. `M/AbilityManager.lua:160–354,468–738` contains technology-gated smoke and gas choices and separate execution checks. `A/data/FAR_HSTY_1916_BTTL_VERDUN00_data.lua:238–320,657–699` has explicit scenario events. | Shared manager logic and scripted historical events are different. Neither establishes reliable ordinary campaign use. Record visible effects separately from requests; unknown if obscured. |
| Why might a front go quiet? | `A/TGWStrategicAI.lua` (3,107 lines), 1139–1196, 1269–1618, 1642–1838, 2456–2648: plans, opportunities, movement, weather, affordability and permission checks already exist. `1839–1936` considers planned sources and threatened fronts. The defensive loop tests `buildTotal > 2 + difficulty` **after** success; it counts structures, not necessarily depots. `2391–2412` has a separate Supply conversion path. | Check legal alternatives, resources, exposure and movement constraints before blaming passivity. Measure actual purchases and settlements, not the patch-note target or local bookkeeping. |

## Research worker · only at AI admission

**Admitted after the Supply audit.** The [roadmap](../../PROGRESS.md#roadmap--order-not-deadlines) calls for **one dedicated research worker**, [W39](../../workers/W39.md), before any policy work. This existing note and the historical W29 card are inputs, not that study. No AI code or third slot is implied.

The worker's first deliverable is a sourced study in `docs/research/` with concrete options for this game's Lua, not a generic algorithm list. Cover:

- Strategy, RTS and wargame techniques: utility scoring, hierarchical task networks (HTN), goal-oriented action planning (GOAP), influence maps, commander and doctrine layers, variation, personalities and difficulty without stat cheats. Compare their information and update needs, runtime cost, stability, explainability and failure modes. Include improving an existing manager rather than assuming replacement.
- This game: revisit the sources and contrary claims above, separate build, mode and difficulty, and trace actual Lua decision points. For each plausible option identify observable inputs, supported actions, constraints, fallback and the smallest experiment that could reject it. State what the engine does **not** expose.
- Measuring quality: propose reproducible stock controls, player-facing dilemmas, fair comparisons at equal resources and ways to detect exploitable repetition, pointless variety, inactivity, cost and regressions. Separate observed behaviour, player experience and inferred intent. Explain what sample sizes and evidence can support each conclusion.

**Ongoing thread:** after the initial report, continue the research alongside AI implementation. For each experiment update the study with the hypothesis, comparison, adverse cases, player feedback, measured result and keep/change/drop decision. Research should guide the next small test, not grow into a second implementation stream. Full independent AI review precedes code. Use the shared runtime, not copied stock managers. Bring any evidenced engine-only limit to Claude first; Deep Front's conditional approval does not cover AI.

## Experiment ideas, not specifications

The [owner's clarification](../archive/owner-decisions-2026.md#evening-16-dec-2026--ai-examples-and-research-sequence) sets the goal: **challenging, fair, varied play**. The examples below are questions for the study. There is no required response menu, trigger, threshold, temperament system or preferred frequency. Keep a simpler policy, including stock behaviour, if it plays better. Never award credit for implementing a named idea.

### Matched stock comparisons

[Lead reading of earlier frames](../tests/ai-observation.md): a paused objective timer can hide real movement. Distinguish an ineligible episode, an unobserved response and an observed nonresponse.

Possible fixtures are [Bellicourt](../tests/day2-results.md#p1--1024-utc--field-pass-y-interrupted) with the AI attacking and the [P9 campaign route](../designs/campaign-fronts.md#p9--manual-battle-and-campaign-return) with it defending. These are setup leads, not matched baselines. Compare each within its own mode, not against the other. Pin build, side, difficulty, era, weather, objectives, budget, vision, starting positions, speed and observation window. Vary one thing. Keep nonresponses and failed attempts. No assumption of identical randomness.

| Question | Candidate observations, with frame references |
|---|---|
| Did the player face a meaningful choice? | Decisions to continue or consolidate, objective retention, cost, outcome, repeated exploitation and feedback. Wins or activity alone are insufficient. |
| Is an assault coordinated? | Time to first confirmed trench occupancy change vs point capture, visible support before the advance, share of eligible companies in the busiest sector, follow-up after a gain. Report visible counts only if the denominator is hidden. |
| How does the opponent react? | Opportunity, decision if observable, start time, destination, cost, retention, losses elsewhere. Distinguish stock ambushes, standing defence and new movement. A request is not a result. |
| Does the campaign adapt? | Legal and affordable opportunities, donor and recipient strength, time to reinforce, connections held, idle turns, real Supply payments and depot use. Unknown under fog is not a refusal. |

#### Required over-commitment comparison

Keep the owner's example as a **measurement scenario**, not an expected AI response. Compare a one-sided player push leaving the other flank thin with an evenly held control and its mirror. Include runs where the player presses on and where the player pulls back. Keep resources fixed. Record whether, when and where a response occurs, how often each kind occurs, effects on both flanks and what the player could do about it. Count distinct opportunities, not frames. Report sample size, interrupted cases, other responses and unknowns. A position held without a counter-attack can be good play.

### Candidate behaviours to challenge

- **Whole-front decisions.** Would trying to hold the threatened side, challenging an exposed opposite flank or recovering a recent loss create a better dilemma? Those are possible descriptions of observed play, not an exhaustive or compulsory set of actions. A player recall may change the opportunity. Never turn a particular asset count into an automatic response.
- **Variety.** Compare consistent decisions with alternatives such as bounded variation or commander styles. Does the player notice different but credible opponents, or merely noise? No prescribed personality categories or weights. If used, variation must be explainable and reproducible from recorded inputs, with no hidden random draws or extra resources.
- **Coordination and campaign judgement.** Test whether changes to concentration, timing or follow-up improve play without needless losses. In the campaign, consider reinforcement, threatened connections, recovery from failed attacks and use of weak opportunities. Respect Supply and verified Deep Front rules on both sides.

For any policy, distinguish eligible actions, reasons for choosing or declining, actual execution and outcome in bounded, non-personal traces where available. No access to private logs is assumed. Do not claim a motive from movement alone. Repeat comparisons before generalizing and drop changes that merely raise win rate through extra resources or predictable exploits.

### Fair difficulty last

Map actual menu labels to campaign and battle settings before any changes; [the preliminary table](../03-code-study.md#5--what-difficulty-and-research-actually-change) does not establish which tactical XML is live. Remove combat-stat advantages. Test the [owner's acceptable levers](../archive/owner-decisions-2026.md#evening-16-dec-2026--fair-difficulty-and-better-ai) separately from decision quality. Keep Hard and Very Hard challenging without changing player damage or health to manufacture difficulty.
