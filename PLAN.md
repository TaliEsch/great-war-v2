# V2 plan · 17 December 2026

**Make a campaign feel like a fight for ground, not the same reset battle for each star.** A returning player should recognize the ground they took, face different decisions and play against an opponent subject to the same rules.

This plan and [ARCHITECTURE.md](ARCHITECTURE.md) are the project overview for each new lead. Update **both when the plan or structure changes**, not at handoff. Reflect every owner decision and priority change here. [Owner decisions](OWNER-DECISIONS.md) and [SANITY](docs/SANITY.md) bind; [PROGRESS](PROGRESS.md) owns dated proof, counts and clocks. [HANDOFF](HANDOFF.md) records live work, exact builds and operational notes. The obsolete numbered checklist is in git history (`git show 8ad2e5c:PLAN.md`), not a dispatch queue.

## What to do next · Depot 1B active, AI paused

[Gameplay before tools](OWNER-DECISIONS.md#17-dec--gameplay-before-tools). Keep the lead on the next playable change and real play-tests. Idle slots are fine. Tooling must directly unblock a named mod change or failed play-test; name it in `--why`. One general tooling worker maximum. The daily meter is not a quota. [Keep the ledger short](OWNER-DECISIONS.md#17-dec--lead-housekeeping) and retire merged lead worktrees after checking private work.
[CPU boost is capped](OWNER-DECISIONS.md#17-dec--cpu-boost-cap). Allow for slower builds; keep checks out of game runs and leave temperature limits and CPU settings alone.

### 1. [Regional depot 1B](#supply-and-research--reopen-parity-questions-during-better-ai) · one commitment at Amiens

Cut the native duration request. [E28](docs/tests/E28.md) saw the two-turn name and 400 capacity in May after one payment. [W85](workers/W85.md) tests a different method: does a paid site come **before** the working depot? [P39/E29](workers/P39-contract.md) compare two empty towns and a working depot, buying only a distinct site at Amiens. Keep the opening price and capacity separate. No upgrade, no End Turn after P38’s thermal stop. Target before 18 Dec 11:25 UTC, original clock.

A visible site with zero capacity is necessary but insufficient. Before a real delayed order we still need an enforced wait, delivery without another bill, no bypass and the same rules for both buyers. Cut if there is no credible path. No free first tier or unsupported discount. No timing, balance or trial claim.

### Deep Front · flagship persistence, date method cut

**First gate met.** On the same Verdun → Thionville attack, the [×40 campaign](docs/tests/E10.md) switched A → B and the [×11 control](docs/tests/E11.md) stayed on A. Both had a May Minor Loss followed by the same June age and prior count. This supports native count selection, not a change in who holds ground. Retire the paired clocks. Never ship the global multiplier. Use campaign panels for dates, not `T0 Y? M0`.

**Required for the [Deep Front pilot](docs/designs/deep-front.md) on 19 ↔ 32.** [Owner correction](OWNER-DECISIONS.md#17-dec--same-size-slices-and-captured-trenches): equal-size playable windows, `[A | B | C] → [C | D | E]` on a qualifying push, reverse on a qualifying push back. The **only** overlap (30–40%) is the loser's former buildable zone, now the winner's buildable start. The opponent starts on entirely new ground. Captured trenches stay as found, facing the wrong way; players adapt them. [Use native grades and capture levels](OWNER-DECISIONS.md#17-dec--grade-depth-and-persistent-ground): no stock push means no movement. One slice per regional level; taking the last captures normally. Persist both sides’ works, wire, shell craters and destroyed buildings by region and depth in the campaign. Returning 1 → 2 → 1 must restore the first ground. All are pilot requirements. No same-map stand-in. [W61](workers/W61-report.md)'s line shift is a fallback only after a demonstrated, recorded native limit.

- **Same-window control passed.** [E25](docs/tests/E25.md): VALE after a hold at stock ×11 retained a player-paid trench. June’s untouched position was empty; a fresh company could occupy it without construction. This establishes usable ground, not capture, exact HP, off-window storage or a save round trip. [E24](docs/tests/E24.md) saw an occupied Advanced trench and a May push but no June. Do not repeat either Ground package. Require a fresh green preview before any confirmation and record the ordinary no-choice spy report.
- **Cut the date method, 17 Dec 21:42 UTC.** [P37b/E27](docs/tests/E27.md) and [E11](docs/tests/E11.md) reached the same June `_1916` after a push to three stars and a hold at four. Same direction, owners, age 18 and one prior: ×11 gives 29 in both. Changing the date cutoff cannot split equal inputs. [Nearest native alternative](docs/tests/selector.md#what-a-repeat-after-a-push-would-rule-out): retain the field until capture opens another approach. Not an equivalent slide or a new pilot.
- **No third Ground package.** [E20](docs/tests/E20.md) and [E24](docs/tests/E24.md) never reached the second window. The [readback and pilot wiring](ARCHITECTURE.md#deep-front) remain for a different selection method. Require a real shifted return, facing and condition, both directions and roles, AI play and extra construction Supply for a defender displaced onto undug ground. [A rebuild can look identical](docs/research/front-memory.md#a-rebuilt-trench-can-look-like-a-survivor).
- **Park the missing depth choice, not the pilot goal.** [W77](workers/W77-report.md) found no supported pre-launch choice from settled stars. Neither scripted visits nor changing a build line is a movement rule. [Standing approval](ARCHITECTURE.md#conditional-engine-fallback) is for a guarded end-of-project fallback only. No gameplay DLL now.

### 2. Better AI · paused (owner, until Gemini study)

[Owner order](OWNER-DECISIONS.md#17-dec--ai-pause): no new AI runs, research, workers or designs. The study is expected around 18 Dec 16:00 UTC. Do not access it; wait for the owner’s decision, not a timer. The second slot is reserved. Do not fill it with another mechanic or speculative map work.

[Hold](docs/tests/E21.md) and [March](docs/tests/E22.md) close the existing stock comparison. Allied HQ remained blue at three real minutes in both. In Hold both companies remained at 135 of 225. In March both had left the roster and German capture was in progress. No proof of contact at Y, destination markers or matched game time. No balance or decision-quality inference. Stock remains unchanged. [Previous evidence](docs/research/ai-study.md) and [design constraints](ARCHITECTURE.md#better-ai-and-fair-difficulty) remain on file.

## Supply and research · reopen parity questions during Better AI

[Owner research choices](OWNER-DECISIONS.md#17-dec--mechanics-and-lua-studies), not extra slots. The 1A comparison with P7 is closed; 1B is its fallback, not another slot. Do not start the AI-dependent changes during the pause. The Lua stock bug catalogue is a source index, not evidence or a parallel queue; a verified correction such as restoring the Central Powers Verdun mission is at most a milestone.

Revisit all three previous cuts below when AI thresholds can be matched, one at a time within the two slots. Prototype and test with both buyers; prior concerns are failure cases, not permanent vetoes.

[Frontline upkeep cut](docs/designs/upkeep.md): no shared pre-attack quote or confirmed once-only national debit that protects both sides’ last 100 Supply.

- **[W37 XML-only labs cut](docs/research/scale-parity.md).** The strategic buyer's literal `< 5` threshold changes the decision at ×4. Keep stock RP. A future parity attempt needs a supported AI threshold change, grant controls and the same integer scale for both buyers; never substitute fractional output.
- **[W38 Supply-priced unlocks cut](docs/research/unlock-payment.md).** No supported common pre-commit gate for RP and national Supply. Keep stock prices. Neither an Apply listener nor billing after a grant protects both buyers.
- Keep ordinary depots in player builds until tested. Keep shared debit and research proposals offline until both buyers can be tested. [P7](docs/tests/preparation.md#p7--amiens-one-order) showed immediate level I and pipeline capacity; the 0.7 delay is cut. [P5](docs/tests/preparation.md#p5--one-order-settled) proved one 0.8 purchase, not balance or AI parity. P6 did not establish a stock result. No third unchanged comparison package.
- Evaluate the [five candidates as one economy](docs/designs/campaign-v2.md#one-campaign-economy), **not** as concurrent designs. Admit the next item only after verification or an explicit cut frees a slot.

## Queue · not authorized to start

1. **Fair difficulty.** After measuring decision quality, map menu labels to actual settings before editing. Remove damage/health cheats; test allowed challenge levers separately so Hard and Very Hard stay challenging. [AI boundaries](ARCHITECTURE.md#better-ai-and-fair-difficulty) apply. Full independent review before AI implementation.
2. **Parked backlog.** Preserve the [eight campaign themes](docs/designs/campaign-v2.md) and maps. No new work on orders, crises, commitment fixtures, seasons, doctrine or map dressing during the AI pause. No scenery before the December checkpoint. Historical maps require sources and testing on both sides; no owner hand-painting.

## Evidence and maps · 17 Dec audit

[Only finished player-visible mechanics](OWNER-DECISIONS.md#17-dec--verified-mechanics-and-milestones) independently verified in the game advance the two-day clock. [PROGRESS](PROGRESS.md) separates milestones, including variant selection and surrender, from growth. No credit for a timed map swap. [New fields are data](OWNER-DECISIONS.md#17-dec--maps-as-data): extend shared map-format operations and recipes, folding field scripts into shared tools as touched. W83 consolidation paused. Freeze tools that produced a played asset until a player-visible defect is found in play.

## Delivery and quality

[Public source, protected master](OWNER-DECISIONS.md#16-dec-2040--public-source-protected-master): batch even notes and briefs in a same-repository PR. Both `gemini-review` (automatic precheck for Markdown only) and `check` must pass before `pr-merge` squashes. No bypass, direct master update or fork merge. Keep game files, builds and evidence private; no Workshop publication.

- [Fix and relaunch today](OWNER-DECISIONS.md#17-dec--fix-and-relaunch): pre-battle or pre-measurement failures (startup, permissions, warning, focus, wrong click route, runner or tester) do not count as packages or attempts. Lead fixes and redispatches the same package without escalation. Retain safety gates, the original clocks and the two-package limit for real tests.
- **Build and test more, write less.** TEST shortcuts and fixtures first. Parallelize offline builds and checks outside live play. Keep play quiet through cleanup. [Thermal rule](OWNER-DECISIONS.md#17-dec--short-loading-spikes): tolerate brief loading spikes below 95°C, not sustained heat. One short note per result, no more than one design review round, no paper cut unless clearly impossible. The runner restores saves but retains `Player_settings_*.bin` and `remotecache.vdf`; check subsequent warning, activation and restart separately and re-enable the intended mod only if the brief allows it. The ordinary photosensitivity notice may be acknowledged on either client with a normal game key or click. No other warning exception.

- [Lead autonomy](OWNER-DECISIONS.md#17-dec--lead-autonomy): decide locally, report a denied command once and continue other work. No publishing, spending or logins.
- [Dedicated desktop](OWNER-DECISIONS.md#17-dec--dedicated-desktop): agents may click, type, recover focus and replay known actions without per-input photos. Protect Steam, credentials and keys. Fixture guards are available; in-game save discovery is unverified. No repeat of the ordinary route or ambiguous fixture selection.

- At least through mid-January 2027, then until the owner is completely satisfied. No freeze or final deadline. Use the time for verification, balance and regressions, not more simultaneous features.
- [Live ledger](PROGRESS.md): two mechanics maximum including implementation and play-test. Reach real play within 48 hours of starting implementation or shrink/cut. Independently verified mechanic count must grow at least every 48 hours. No clock reset for a different method. Record missed gates and one-line cut reasons. The [roadmap](PROGRESS.md#roadmap--order-not-deadlines) is an order, not dates.
- The [first Day 3 daily](docs/tests/E6.md) ran once on Belleau, not in campaign. The 0.10 duration and 0.11 staging experiments replace its global probe. None qualifies for the trial. One integrated tagged master build daily; stage and launch via the [approved workflow](ARCHITECTURE.md#build-and-play-boundary). **22 December evening** is a verified-only owner trial unless cancelled. Keep unverified content out, not just labelled. Private offline single-player only; no publishing. The lead manages workers; a separate evaluator grades evidence, Claude audits safety, Gemini reviews exact PR tips. No self-certification.

**Trial fallback, not a release.** [Day 2](docs/tests/day2-results.md) supports two standalone skirmishes: setup-only Belleau and the Bellicourt field. Neither proves balance, campaign use or a working southern crossing. Do not reuse the old installation directions. Any new selection needs a staged master archive and independent play on the actual kit. Keep P5’s larger order out without parity, even though its [one purchase](docs/tests/E1.md) is recorded.

## Runner ownership

[Owner transfer](OWNER-DECISIONS.md#evening-16-dec-2026--lead-owns-runner-and-testing): the lead builds and maintains every runner and test tool, including future guarded installation if the conditional Deep Front fallback qualifies. Delegate scoped offline work to workers; Claude audits only. Ask Claude only about owner-only matters: publishing, spending, logins, real install writes or major direction changes. None is authorized here. No more general tooling work now. For changes a feature needs, use reviewed `tools/runner/` sources, retaining the [seven safeguards](ARCHITECTURE.md#runner-ownership-and-migration), stable external command paths and a rollback. Exercise synthetic roots before activation, never replace a live run's helpers. Grade-tool race closed below.

## Parallel tooling · not mechanic slots

[Group tools by subject](OWNER-DECISIONS.md#17-dec--group-tools-by-subject). The map tools and contracts now live under `tools/maps/`. Keep legacy private evidence ignored in place.

[Owner, 16 Dec evening](OWNER-DECISIONS.md#evening-16-dec-2026--faster-tests-alongside-features): the [predictor](docs/tests/selector.md) and both private TEST clocks are built ahead of the 18 Dec evening target. [Matched returns](docs/tests/E11.md) agreed with both predictions. No extension of feature clocks. Ten busy workers maximum, no total cap, 6 GB admission, one game via the runner. Offline whenever possible.

1. [W40](workers/W40.md): offline prediction from native XML, route, date and count; compare independent forecasts against real loads. Never invent pooled map assignments.
2. Retired [private TEST build](docs/tests/fast-return.md#private-finish-request) requests a winner with scale 1 or 2 on the first live phase only. The requested win produced a Minor Loss in P12. The [matched clocks](docs/tests/fast-return.md#matched-clocks) shorten May only, retaining normal scoring. Use normal End Turn; no supported human skip found. Keep real settlement and show the actual result. Enforce exclusion in packaging and checks. No test helper in daily, trial or release.
3. **Available: [checked macro](OWNER-DECISIONS.md#17-dec--checked-macro)** for verified splash/notice, menu, campaign start and battle access steps. Skip the notice key if the IWM thanks screen or main menu has already appeared. Use [short playback segments](docs/tests/fast-return.md#checked-route-to-battle) to reach Mod Manager, start a fresh Allied Trainee or ordinary Soldier campaign and issue one name order on the fresh May map or the [recentred June return](docs/tests/E10.md). On wallet use separate Belleau and Infantry segments to reach the loadout comparison. Leave confirmation and battle entry to P. Detect a wrong screen and stop. Validate real time saved and missed checkpoints in the next dispatched campaign; offline matching alone is not a play result. Hand new screens and the measured step to P. [Runner fixture request and route](docs/tests/fast-return.md): Only the lead-owned runner handles save transfer. P13 did not establish a unique import. Use fresh starts only for this comparison. No battle bot.
4. **Enemy HQ test closed.** [P23/E13](docs/tests/E13.md) saw the marker disappear and return. No automatic finish or confirmed destruction. Manual ceasefire, Minor Loss. P24 retired. Do not reuse the result as a clock comparison or winner request.
5. **[Two private victory tests](OWNER-DECISIONS.md#17-dec--parallel-instant-victory-tests).** [W68](workers/W68-report.md) found no evidence for a battle-only load under the existing offline launcher. Race closed: [P27/E17](workers/P27-contract.md) demonstrated [the native German surrender offer](docs/tests/fast-return.md#one-german-surrender-offer), attacker victory and settled Thionville 4→3 with Verdun unchanged. No DLL probe. Neither a splash nor a win alone suffices. No Steam or campaign edits, AI inference, daily, trial or release inclusion.
6. **[Terminal map authoring](OWNER-DECISIONS.md#17-dec--terminal-map-authoring)** · [E23](docs/tests/E23.md) observed a loaded game and movement. W72 stopped, #224 held. No smoothing research. Use existing tools for the next playable slice only; prefer written heights and one recorded editor Save As.

## Test evidence boundary

[17 Dec access](OWNER-DECISIONS.md#17-dec--project-read-access): the owner chose a global read rule rather than per-worktree configuration. No expansion of duties. Before launch both workers must demonstrate private text **and image** access per [worker rules](workers/README.md#evidence-access-before-launch).

[Owner practice](OWNER-DECISIONS.md#evening-16-dec-2026--evidence-and-recovery): both TEST leaves add [deployment text](docs/tests/fast-return.md#filtered-test-text--both-deployments) for round, date and local Supply alongside DF; record national values, owners and pending orders separately from strategic panels. Never use tactical values as national ones. P tester and E evaluator agree criteria before launch; evaluator alone checks original evidence and promotes `features.json`. Calibrate with P9/P10. Derive the PROGRESS count and 48-hour deadline from the ledger. [Reflection and handoff thresholds](AGENTS.md) apply to all workers.

**Strict tooling:** after the single formatting pass (#62) and [one cleanup](workers/W53.md) (#65), `pr-open` formats automatically and `tools/check` enforces the [full gate](ARCHITECTURE.md#automated-quality-gate) on every PR, without a baseline. Require [lean shared API docs](OWNER-DECISIONS.md#evening-16-dec-2026--lean-shared-documentation), not private boilerplate. W54 added [offline forecast controls](workers/W54-report.md), not gameplay evidence.

**Additional automatic checks:** private game-data/API validation (W49), economy properties (W50), queued nightly survivor reports (W51; no skipped nights, pause for game/editor or ≥85°C, two active hours) and dead-code/clone detection (W52). [Owner limits](OWNER-DECISIONS.md#evening-16-dec-2026--automatic-quality-checks). No architecture scripts, document limits or gitleaks.

**Owner-readable history:** every PR, including reviews reopened after fixes, needs a plain-English `--why` explaining the problem or goal. The same explanation opens the squash body on master. Git uses `.gitmessage` for interactive commits in every worktree.
