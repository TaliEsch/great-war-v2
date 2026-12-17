# V2 plan · 17 December 2026

**Make a campaign feel like a fight for ground, not the same reset battle for each star.** A returning player should recognize the ground they took, face different decisions and play against an opponent subject to the same rules.

This plan and [ARCHITECTURE.md](ARCHITECTURE.md) are the project overview for each new lead. Update **both when the plan or structure changes**, not at handoff. Reflect every owner decision and priority change here. [Owner decisions](OWNER-DECISIONS.md) and [SANITY](docs/SANITY.md) bind; [PROGRESS](PROGRESS.md) owns dated proof, counts and clocks. [HANDOFF](HANDOFF.md) records live work, exact builds and operational notes. The obsolete numbered checklist is in git history (`git show 8ad2e5c:PLAN.md`), not a dispatch queue.

## What to do next · two active slots, both occupied

### 1. Deep Front · flagship persistence

**Question (0.9 diagnostic, replacing the 0.8 Supply override):** two campaign battles on the same [Verdun → Thionville route](docs/designs/campaign-fronts.md#p9--pending-attack-confirmed-on-the-receipt-build), same orientation and one map family. Can prior battle count select a different variant on the second visit? Use two existing variants as stand-ins, not a map library. Isolate count from front age and calendar progression; identify the actual loaded variant both times. See [selection and state boundaries](ARCHITECTURE.md#deep-front). The earlier receipt experiment proved the manual route, not memory. No repeat of that diagnostic.

[P10](docs/tests/deep-front.md#p10--daily-09) confirmed A, defender 32, zero prior battles, age 17 and `_1916` in May. The campaign returned with locked cards, then input stopped on a reported non-game frame before turn advance. **No second load yet.** [P11](workers/P11.md) stopped without input on two reported overview frames. That closes the ordinary two-package method. [P12](workers/P12.md) and [E2](workers/E2.md) agreed the [accelerated TEST route](docs/tests/fast-return.md). [E2](docs/tests/E2.md) confirmed a Minor Loss despite the requested win, no June, runner export but not the saved position. Do not change that contract. P13 reported an ambiguous Load list and stopped before selection. Retire forced settlement and fixture import for this test. **Next: [matched clocks](docs/tests/fast-return.md#matched-clocks)**. Both TEST kits are sealed. An unchanged live clock or an expiry without settlement ends the comparison, not the selector hypothesis. [E5](docs/tests/E5.md) confirmed P15 stopped before input: no clock or selector evidence. Do not restart P15. [E7](docs/tests/E7.md) confirmed that the [authorized ×40](workers/P17-contract.md) stalled at the warning after activation. No Loaded check or campaign. **Hold ×11.** Requested a different startup condition: [already Loaded on the first client](workers/P19-contract.md), no activation or restart. No dispatch without clearance. The comparison still requires two identified visits in each uninterrupted campaign with timed May settlement. Never splice evidence.

- **If demonstrated:** pilot one region. Keep the first encounter small. Test forward and backward movement after different outcomes, overlapping terrain, captured works and their condition, extra construction Supply for a defender displaced onto undug ground, both factions and AI play. A variant swap alone proves none of these. Track a distinctive player-built work outside stock templates: [fresh construction can reproduce the same line](docs/research/front-memory.md#a-rebuilt-trench-can-look-like-a-survivor).
- **If inconclusive:** identify the missing observation. Do not infer an engine limit from a startup stall, an unknown count or a different front. Shrink or change method within the original clock and package limit.
- **If native support fails:** record the exact XML/Lua/editor limit and game evidence, propose the closest native alternative and park the blocked feature, not the goal. [Standing approval](ARCHITECTURE.md#conditional-engine-fallback) is for a guarded end-of-project fallback only. No DLL work now.

### 2. Better AI · research only

[W39's study](docs/research/ai-study.md) compared decision methods, shipped Lua, player reports and measurement. Keep this one research line alive alongside implementation. Next establish [matched stock baselines](docs/research/ai-study.md#0--establish-controls-before-any-change), not a policy patch. [P14](workers/P14-contract.md) used an ordinary Soldier campaign on the skirmish-only 0.6 build, separate from the TEST comparison. [E4](docs/tests/E4.md) confirmed HQ loss but no demonstrated pre-loss contest at Y. Keep stock. Does a real opening occur while the existing defender is still waiting, and can that wait be observed independently of scout behaviour? Retain stock if the window or the evidence is absent. [Day 3](docs/tests/E6.md) answered a narrower question: the skirmish opponent contested A against two defenders, then took it after the observation window. That does not show which order caused it. Do not pool the roles or repeat either opening. Before a decision comparison, establish the actual AI budget after setup, not just the amount on the menu. [Offline replays](docs/research/ai-study.md#living-experiment-record) show why even pressure on both flanks and HQ cannot identify a coordinated assault by itself. One independent design review before implementation. Test one improvement at a time, from battlefield decisions to campaign choices. Counter-attacks, over-commitment responses and temperaments are examples to challenge, not rules to encode. Keep what plays best: challenging, fair and varied.

## Supply and research · reopen parity questions during Better AI

Revisit all three previous cuts below when AI thresholds can be matched, one at a time within the two slots. Prototype and test with both buyers; prior concerns are failure cases, not permanent vetoes.

[Frontline upkeep cut](docs/designs/upkeep.md): no shared pre-attack quote or confirmed once-only national debit that protects both sides’ last 100 Supply.

- **[W37 XML-only labs cut](docs/research/scale-parity.md).** The strategic buyer's literal `< 5` threshold changes the decision at ×4. Keep stock RP. A future parity attempt needs a supported AI threshold change, grant controls and the same integer scale for both buyers; never substitute fractional output.
- **[W38 Supply-priced unlocks cut](docs/research/unlock-payment.md).** No supported common pre-commit gate for RP and national Supply. Keep stock prices. Neither an Apply listener nor billing after a grant protects both buyers.
- Ordinary depots stay. [P7](docs/tests/preparation.md#p7--amiens-one-order) showed immediate level I and pipeline capacity; the 0.7 delay is cut. [P5](docs/tests/preparation.md#p5--one-order-settled) proved one 0.8 purchase, not balance or AI parity. P6 did not establish a stock result. No third unchanged comparison package.
- Evaluate the [five candidates as one economy](docs/designs/campaign-v2.md#one-campaign-economy), **not** as concurrent designs. Admit the next item only after verification or an explicit cut frees a slot.

## Queue · not authorized to start

1. **Fair difficulty.** After measuring decision quality, map menu labels to actual settings before editing. Remove damage/health cheats; test allowed challenge levers separately so Hard and Very Hard stay challenging. [AI boundaries](ARCHITECTURE.md#better-ai-and-fair-difficulty) apply. Full independent review before AI implementation.
2. **Parked backlog.** Preserve the [eight campaign themes](docs/designs/campaign-v2.md) and maps. No new work on orders, crises, commitment fixtures, seasons, doctrine or map dressing while both slots are occupied. No scenery before the December checkpoint. Historical maps require sources and testing on both sides; no owner hand-painting.

## Delivery and quality

[Public source, protected master](OWNER-DECISIONS.md#16-dec-2040--public-source-protected-master): batch even notes and briefs in a same-repository PR. Both `gemini-review` (automatic precheck for Markdown only) and `check` must pass before `pr-merge` squashes. No bypass, direct master update or fork merge. Keep game files, builds and evidence private; no Workshop publication.

- **Build and test more, write less.** TEST shortcuts and fixtures first. Parallelize offline builds and checks. One short note per result, no more than one design review round, no paper cut unless clearly impossible. The runner restores saves but retains `Player_settings_*.bin` and `remotecache.vdf`; check subsequent warning, activation and restart separately and re-enable the intended mod when needed.

- [Desktop diagnosis](OWNER-DECISIONS.md#evening-16-dec-2026--desktop-diagnosis-and-recovery): P workers inspect full-desktop frames and may retain those that explain a stall privately. Never click or type outside the foreground game. Only the runner’s `game-focus` may recover focus; require a fresh check afterwards. P11 showed the Activities overview. Fixture guards are available; in-game save discovery is unverified. After P11 cleanup and tool review, use the controlled TEST route, not another ordinary retry.

- At least through mid-January 2027, then until the owner is completely satisfied. No freeze or final deadline. Use the time for verification, balance and regressions, not more simultaneous features.
- [Live ledger](PROGRESS.md): two mechanics maximum including implementation and play-test. Reach real play within 48 hours of starting implementation or shrink/cut. Independently verified mechanic count must grow at least every 48 hours. No clock reset for a different method. Record missed gates and one-line cut reasons. The [roadmap](PROGRESS.md#roadmap--order-not-deadlines) is an order, not dates.
- One integrated tagged master build daily; stage and launch via the [approved workflow](ARCHITECTURE.md#build-and-play-boundary). **22 December evening** is a verified-only owner trial unless cancelled. Keep unverified content out, not just labelled. Private offline single-player only; no publishing. The lead manages workers; a separate evaluator grades evidence, Claude audits safety, Gemini reviews exact PR tips. No self-certification.

## Runner ownership

[Owner transfer](OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing): the lead builds and maintains every runner and test tool, including future guarded installation if the conditional Deep Front fallback qualifies. Delegate scoped offline work to workers; Claude audits only. Contact Claude for owner decisions or genuine blockers, not implementation. Move the current commands into reviewed `tools/runner/` in stages, retaining the [seven safeguards](ARCHITECTURE.md#runner-ownership-and-migration), stable external command paths and a rollback. Exercise synthetic roots before activation, never replace a live run's helpers. No current engine work.

## Parallel tooling · not mechanic slots

[Owner, 16 Dec evening](OWNER-DECISIONS.md#evening-16-dec-2026--faster-tests-alongside-features): prioritize faster evidence while both features continue. Aim for the predictor and TEST builds in about two days (18 Dec evening), without extending feature clocks. First feature use: [Deep Front return](docs/tests/fast-return.md), **not** a rerun of the unchanged P11 method. Ten busy workers maximum, no total cap, 6 GB admission, one game via the runner. Offline whenever possible.

1. [W40](workers/W40.md): offline prediction from native XML, route, date and count; compare independent forecasts against real loads. Never invent pooled map assignments.
2. Lead: [private TEST build](docs/tests/fast-return.md#private-finish-request) requests a winner with scale 1 or 2 on the first live phase only. The exact tier is unproven; this method is retired. The [matched clocks](docs/tests/fast-return.md#matched-clocks) shorten May only, retaining normal scoring. Use normal End Turn; no supported human skip found. Keep real settlement and show the actual result. Enforce exclusion in packaging and checks. No test helper in daily, trial or release.
3. [Runner fixture request and recorded route](docs/tests/fast-return.md): Only the lead-owned runner handles save transfer. Verify import visibility in-game before relying on it. Every stable route step still needs a fresh foreground checkpoint; no battle bot.

## Test evidence boundary

[17 Dec access](OWNER-DECISIONS.md#17-dec--project-read-access): the owner chose a global read rule rather than per-worktree configuration. No expansion of duties. Before launch both workers must demonstrate private text **and image** access per [worker rules](workers/README.md#evidence-access-before-launch).

[Owner practice](OWNER-DECISIONS.md#evening-16-dec-2026--evidence-and-recovery): both TEST leaves add [deployment text](docs/tests/fast-return.md#filtered-test-text--both-deployments) for round, date and local Supply alongside DF; record national values, owners and pending orders separately from strategic panels. Never use tactical values as national ones. P tester and E evaluator agree criteria before launch; evaluator alone checks original evidence and promotes `features.json`. Calibrate with P9/P10. Derive the PROGRESS count and 48-hour deadline from the ledger. [Reflection and handoff thresholds](AGENTS.md) apply to all workers.

**Strict tooling:** after the single formatting pass (#62) and [one cleanup](workers/W53.md) (#65), `pr-open` formats automatically and `tools/check` enforces the [full gate](ARCHITECTURE.md#automated-quality-gate) on every PR, without a baseline. Require [lean shared API docs](OWNER-DECISIONS.md#evening-16-dec-2026--lean-shared-documentation), not private boilerplate. Next: the controlled TEST return, with independent evaluation before any promotion.

**Additional automatic checks:** private game-data/API validation (W49), economy properties (W50), queued nightly survivor reports (W51; no skipped nights, pause for game/editor or ≥85°C, two active hours) and dead-code/clone detection (W52). [Owner limits](OWNER-DECISIONS.md#evening-16-dec-2026--automatic-quality-checks). No architecture scripts, document limits or gitleaks.

**Owner-readable history:** every PR, including reviews reopened after fixes, needs a plain-English `--why` explaining the problem or goal. The same explanation opens the squash body on master. Git uses `.gitmessage` for interactive commits in every worktree.
