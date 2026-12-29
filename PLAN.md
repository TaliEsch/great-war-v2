# V2 plan · 29 December 2026

> **[Active rules](OWNER-DECISIONS.md#active-rules).** Lead owns campaign rules, map integration, settings UI, runners and the private gameplay trials. Lead and [Maps](MAPS-HANDOFF.md) split regions. Flags owns Held Ground and battle wear within Deep Front. Gemini owns the commander, engine, client bridge and pins. Graphics owns rendering. The Coordinator clears kits. The lead assigns cores and gives the start order. Only testers launch games. No native switch retries, manual installation or publication.

**Make a campaign feel like a fight for ground, not the same reset battle for each star.** A returning player should recognize the ground they took, face different decisions and play against an opponent subject to the same rules.

This plan and [ARCHITECTURE.md](ARCHITECTURE.md) are the project overview for each new lead. Update **both when the plan or structure changes**, not at handoff. Reflect every owner decision and priority change here. [Owner decisions](OWNER-DECISIONS.md) and [SANITY](docs/SANITY.md) bind; [PROGRESS](PROGRESS.md) owns dated proof, counts and clocks. [HANDOFF](HANDOFF.md) records live work, exact builds and operational notes. The obsolete numbered checklist is in git history (`git show 8ad2e5c:PLAN.md`), not a dispatch queue.

## What to do next · persistent ground and a measurable campaign choice

**Two active mechanics:** Deep Front and Enemy Commander. Held Ground and battle wear belong to Deep Front. The [ledger](PROGRESS.md) records nine mechanics verified in play, not a verified campaign. Keep Day 10 as a separate control. For past runs, cuts and older proposals see the [28 December record](docs/archive/PLAN-dec28.md).

**Player release on hold.** Never play the two [0.22 archives](docs/FRONT.md) that can spawn the retired markers. Build only from `d4e6032b` or a descendant and check the extraction for both objects and their creation calls. The marker-free [return to Verdun](docs/tests/held-ground.md) ran through Begin. This does not clear a release.

**Book preparation on the board.** Anyone can address Prep1 or Prep2 with JOB, a unique ID, the player question, sources and constraints. They work in parallel and sleep between requests. Send each job to one chat. Prep1 usually takes campaigns and Prep2 skirmishes. Each hands back a private route, stop conditions, evidence criteria and any kit or save conflicts. Evaluators still agree the criteria independently.

**Keep both testers working.** Each prep chat ranks three useful tests for its own copy. Check existing evidence first. If blocked, take the next ready question, not a repeat. The Coordinator refreshes idle testers after three real runs. A fresh chat reads back its instructions and inherits no start order.

For [paired play](docs/SANITY.md#side-job), either isolated copy may start first. A second start requires verified isolation, an explicit settled report and enough free memory. Stagger loads, restarts and exits. Keep Copy 2 to isolated skirmishes. Record each handback and check restoration before reuse.

**Next change to dispatch.** Replace the wait that ended [P251d](docs/tests/aisne.md#waiting-for-permission--p251d). After the guards change, each prep chat will give its own tester a single start order and reserve quiet loads automatically. Until then, keep the lead’s GO and window acknowledgements. Never transfer a bound job between issuers.

**Before play:** Any agent can book a free tester. Agree criteria before launch, prepare engine files before sealing and rehearse with recorded data, including partial refusals. Prep1 checks and clears Copy 1. Prep2 checks and clears Copy 2. Send only an actual job to its tester, not kit checks or grades. Separate loads, retain the two-copy limit and [retest only what is missing](docs/SANITY.md#new-runs). Name the save before a risky step in both plan and GO. For capture, use `P` plus the run number **without** its letter, a dash and the [label](tools/runner/README.md). For example, for P234b use `P234-RELAY`. Do not put a new name in `kept-saves.txt`. The runner registers the save after sealing it. Only a load needs an existing entry. A passed check is not permission to launch.

### 1. Deep Front · load the battlefield the players earned

**[P244a](docs/tests/held-ground.md#p244a--metz-to-verdun-28-december) showed the heading beside the limit.** In [P241a](docs/tests/sector-preview.md) Load was grey because the checkpoint came from Held Ground TEST. P241b continued that series with its original name and version, current campaign rules and no prepared works. Before *every* carryover load, match the registered backup's original package identity to the new package before sealing. Never rename a player build to pass the check or override the warning.

1. Verdun showed **Attacking Verdun: Bois des Caures** on deployment. In [the defence of Signal](docs/tests/signal.md) the deployment showed **Defending Châtillon-sur-Marne: Signal**. A star was lost but the June panel showed no date. The June heat map scored the region. That cannot prove that the panel received a complete reply or had space for the label. The panel now tries a shorter tentative date only where a full line will not fit. This change has not been seen in play. Compare a damaged region with a full neighbour during normal play. Never invent a star date on reload. Native previews and reports still need the names.
2. The **whole protected sector** showed in P241b. Outside both circles the client stopped a real order without charging Supply. An allowed trench cost two. No server veto claim. Keep the sector, the click beyond the old 2,200 radius and Supply before and after together in the evidence. Do not replay passed steps.
3. Keep playing for a normal reason. Record field, depth, side, surviving damage and what the player paid for. Check the actual destination before building. A wrong map is a stop, not permission to change depth. Do not book another visit just for a heading, a setting or a second win.

**When a held flag fills.** At [Verdun](docs/tests/held-ground.md#the-fourth-company) the fifth company cost Supply but went back to HQ. Check for **4/4** at the fourth company if a player fills their only held flag in an ordinary deployment. Do not buy a fifth for the test.

**Cease Fire after recapture.** At Verdun both armies had recovered their home flags by the time the player could stop. The decision cleared both old away flags. If away flags survive a later cease-fire, compare the decision with the return. No repeat visit.

**Check an update during the final campaign.** Use a disposable save from an earlier *player* version, not a TEST campaign. With separate clearance for this exception, record the versions, the disabled Load button and the game’s mismatch checkbox. Try the override once. Compare the turn, balances, orders and surviving works before and after continuing. No extra launch now. The [Held Ground return](docs/tests/sector-preview.md) must match the saved mod exactly and cannot prove player upgrades.

**What survives.** Keep the latest closing state of every battlefield on each front, through ties and fights elsewhere. Reconcile the shared strip with later orders. Keep paid upgrades, facing, wire, damage and rear works without reviving wrecks. Restore readable parts. If none are usable, let stock fill, then supply a default line if empty. Log every fallback and compare the result with the player’s orders, not a raw object count. [Standing rules](ARCHITECTURE.md#deep-front).

**Check every sequence offline.** [Marker checks](workers/W97-report.md) passed with the saved book. All wins, ties and losses up to six battles, both directions, depths 1–3, saves and manual loads between, plus auto-resolve. Include D1 → D2 → D3 → D2 → D1. Use actual rows from both armies. Alternate attacking neighbours, swap roles and vary battle numbers independently of the works. Check same-depth native holds and the fallback ladder. No separate second-win launch.

**Grow the front by whole regions.** [0.31](docs/FRONT.md) fixes 74 fields in 28 regions. Saint-Avold, Montmirail, Strasbourg and Freiburg lie behind the opening front. Next: Lunéville, Épinal and Ypres. Split regions evenly with Maps. Maps owns shared tools, lead integrates the exports. Use one isolated editor by booking only. Ordinary checks can continue. Tali allows a settled game alongside it after guard review. Until then, separate them. No manual repairs. Preserve native draws and forts, fixed HQs regardless of attacking neighbour and paid firing lanes. Keep the final 59 maps for last. Resolve campaign storage before exceeding 64 regions.

- Check [each join](docs/designs/map-layout.md#checklist-before-the-map-editor), inherited course and endpoint against the actual ground, not only the minimap. A stream may start inland. Keep both reserves reachable, capture flags dry and open on their original side, reachable from both directions and ≥5,000 units from both HQs. Check the final control layer including archive edits, across years and seasons. Trees and fords may enter a capture circle.
- Keep campaign IDs one-based. Start with deployment and paid trench clearance, routes and defensible approaches. Compare stock distances and rank sites by terrain and travel. Check full-size woodland views and automated tests. On fields more than half wooded, check the middle of the final render. Send the Coordinator any below 9% blocking wood or with a closed lane. Show blocking woods in dark green and open trees in light green. Check every field offline. At the end sample by size and terrain, fighting a few complete battles. A mechanic needs one battlefield, not a tour. AI siting is separate.

**Choose striking ground without adding fields.** Both Arras fields use the real Vimy ridge. Keep its steep eastern face and the normal paid trench limits. Keep the Loos battlefield across the join at Labuissière: Loos-en-Gohelle at d0, the Double Crassier at d1. Put the Vauquois crest at Sainte-Menehould d1. Keep Kemmelberg between Wulvergem and Loker. Plan the Yser at Dunkirk d1–2. Keep Passchendaele at Ypres and Bois des Caures at Verdun. Skip Messines and Les Éparges. For Colmar d1 use the summit of Hartmannswillerkopf (Vieil Armand), not Osenbach. Survey 6 follows the 75° descent to Alsace at 1.2–1.3 vertical units per metre. Keep the stock join and traversable slopes clear. Check camera and trench placement on a combined visit. If play suffers, try Le Linge before Steinbach.

**Dunkirk stays on paper.** The Yser needs one ford rule for all depths: accept water lying wholly on captured ground only when both maps agree. Keep both reserves passable. Finish the Colmar summit pair before the Yser.

**Keep the marks of earlier fighting.** Tali approved the [battle wear plan](ARCHITECTURE.md#deep-front) on 27 Dec. The server refusal, campaign settings and shared client host are in place. The [private Bellicourt look](docs/tests/scars-look.md) stopped on the loading screen. The last server entry names the first experimental shell mark. On [River and Fields](docs/tests/scars-look-stock.md) one ordinary deployment view showed torn turf next to grass and dead trees next to live wood. Tali chose that first view on 28 Dec. Save the areas fought over and show churned ground and broken woods on return. Put single shell holes only at the edges. The gun trial ended early. Check the lifetime of the marks in a later battle, not another drill. Use the game’s own ground marks and models by name before drawing anything new. No AI art or copies of the game’s files. Keep seasonal exports on hold. A shattered wood may look different, but its cover, visibility, movement and boundaries stay unchanged. Do not save every shell hole or body. Show Tali the fallen, wrecks and crosses separately before building any of them. Where men fell in numbers, such as at wire or a trench lip, small groups or piles of bodies and blood on the ground are fine within the performance budget. Leave stock effects alone. Add no explicit gore or close-up detail invisible from the command view. Use the approved wooden cross and, if needed, a low mound. No coffins. Place crosses beside or behind a side’s own trenches, not between standing lines. Only show them on former no man’s land once the front has moved past it and the ground has been cleared. Use one realistic treatment, with a detail limit only for performance.

**Next return.** Record a hit only where the game reports it landed. Neither a gun’s target nor the creation of an effect locates the impact. After settlement, match the affected cells on the same battlefield. Check that an old ticket cannot mark another field and that paid works and flag ownership survive either way. Compare churned and untouched ground in one ordinary view. A list of places to draw is not a picture.

### Better AI and fair difficulty

**Gemini owns stock replacements and records the reason for each.** Tackle passivity in campaign battles the AI **starts**. When attacked it may defend, fall back or recapture. Use scouting and visible works to time affordable suppression; no knowledge through fog by default. Losses buying ground are acceptable. Call off stalled, costly attacks, hold and rebuild. Skirmish is a quick test bed, not the goal. Use calibrated simulator comparisons across eras plus actual campaign evidence. The earlier P124b sample stays closed.

[Campaign evidence](docs/tests/enemy-commander.md) covers attack, capture, construction and defence, not balance or abilities. Check painted cover (25% outside trenches), capture and attack timing on appropriate ground. At MAP_04 or MAP_05 check rain with mud before adjusting either slow. On the first winter crossing compare speed and the muddy sign for both sides, then watch for the spring thaw. No special launch.

**Difficulty and settings.** Decision quality stays at full strength on every preset. Keep stock bonuses (none on Normal). Allow explicit overrides, including health and damage. Extra Supply and full vision default off. In [P234b](docs/tests/ai-cheats.md) the Veteran AI received the Supply increase and shortened its reinforcement interval. No extra company was observed. The player build now includes the page for both armies. In [P236a](docs/tests/first-defence.md) the campaign kept both choices made during battle. That proves persistence, not a change in what the enemy received. For bonus effects require applied values, not just ticks or requests. A manual load remains a separate case.

**Can a player turn off the Elite infantry bonuses during a battle?** At [Soissons](docs/tests/aisne.md) the French infantry arrived after tactical settings loaded. The effects now ask the game to look again. Of [five starts](docs/tests/aisne.md#before-the-attack-from-verdun--p251a-and-p251b), only the third reached the opening map. None reached a fight. On the next Allied attack from Verdun, keep the German defaults through the first rifle exchanges. Then, if safe, switch both to Off (Fair). Compare German soldiers created under the defaults with matching soldiers created after both changes. Measure health and outgoing rifle damage separately. First show that Elite gave a bonus. Without that, ordinary values afterwards cannot show removal. Do not wait for more targets or repeat a battle. This comparison cannot settle whether +50% works on Soldier.

**Specialists.** Use live abilities and registered traits. Leave sniper overwatch off. On an appropriate visit note visible tank targeting, counterattack leaders and anti-aircraft positioning. No extra wait or launch. The simulation did not prove a general gain.

**One commander, no dependency.** Over the Top is optional. Preserve its balance and company limits when active. Use the running unit’s actual range, speed, weapon and cost where available. Keep only missing abilities in a small trait table. A weapons company should cover the assault from a trench or from range, not lead it. Do not pull a company already firing out of cover because of a label. Keep unknown units usable. Test both load orders and prove that without Over the Top the same V2 campaign, limits and AI still run. The Coordinator reviews the detection and file list before any optional changes. Never merge `w/ott-compat`.

## Campaign choices to check together

**Play the combination.** Check the campaign choices below with the new commander; finish with an unscripted full campaign. Neither map bakes nor adding a tested component to the archive proves combined play. Keep the Day 10 control distinct. On the German side, watch for the [two final objectives](docs/FRONT.md#campaign--objectives-on-both-sides) in normal play. After Bar-le-Duc, look for Verdun rather than a mission to take Labuissière. Record active missions and the last offer before judging a missing one. In a fresh Allied 1916 campaign, losing a Belgian region now counts against liberation and Stolen Marks cannot be offered. In both non-Endless 1916 campaigns, turn 43 is the last chance to draw Buying Happiness. Look for these changes when they arise, not in separate tests.

Watch the combined research screen, scouting, wet-ground siting, Bread for Amiens and missions. After Amiens look for Labuissière. Record choices, costs and effects, not another isolated purchase. Keep unit experience for later.

### 2. Rail logistics · Volunteer railheads

Check the corps destination and the move it saves. [Volunteers](docs/tests/E92.md) did not prove a supply network. Ration Sidings stays cut.

### Lessons and doctrine · Field Trials

Check the choice between fielding two regular companies for research and holding them back. Keep the [reward](docs/tests/E89.md) distinct from being able to afford an upgrade.

### Commissioning a depot

Closed, along with the upkeep test and the unmatched reserve sample. Preserve the [earlier controls](docs/archive/PLAN-archive.md). No launch authority.

## Options and private trials

**Delivery.** Keep gameplay options under Options → Mods. DLL choices belong in a separate **DLL MODS** tab in the Mod Manager. Match the stock Mods page layout, ticks, buttons and dialogs. Compare the two pages at the same scale. V2 is built in. No tick, warning or restart is needed for it. Other mods start off. On enabling one, explain that its maker’s code runs on the player’s PC. Offer Confirm, Cancel and “Do not show this again”. Cancel leaves the mod off. Show which changes await a restart. Signed setup is the only master switch. No agent installation or Workshop access.

Keep Options → Mods in the campaign. Keep DLL MODS out of player builds. [P239c](docs/tests/dll-loader.md) showed the whole warning, Cancel left Hello off and General could turn the test off again. Keep the tabs above the window as in P239c, per Tali on 28 Dec. Review cosmetic changes incidentally, not in another dedicated game. Only show a return date after a fresh campaign update. Do not change the rule.

Try five changes separately before including any in a player build:

1. [Legion Sappers](docs/tests/sappers.md) received the final grenade range upgrade in P242a. Keep that one change, not the test grant. No dedicated throw trial.
2. [Winter fog](docs/tests/winter-fog.md) drew 11 markers in P245a. No clicked region showed Heavy Fog. On an ordinary winter turn, use a full map refresh to find the tooltip. Check balloon restrictions only in an eligible battle. No repeat.
3. In [P246a](docs/tests/trench-shock.md#p246a--ridgeline-28-december) one British Raider company dealt 4.4 points of direct morale damage. The Bavarians dealt none back. Keep the trial separate from any decision on balance.
4. [P248a](docs/tests/rain-showers.md#p248a--river-and-fields-29-december) showed rain over the barn. Reviewers disagreed on the dry spell. Keep the trial private: the game did not name the active weather pattern. No repeat.
5. [P249a](docs/tests/indian-crews.md) gave an Indian corps both Indian gun types. Check the men and the reload at close range before judging the models. Keep the guns out of campaign.

**Optional DirectX 12 graphics.** Natural light and sharp ground first, contact shadows second, then the shared base for new FSR and DLSS. Leave DirectX 11 and the stock look untouched. No film look or new textures.

**[P243c](docs/tests/graphics-dx12.md) showed both looks on the same summer field.** Neutral daylight cooled the amber light. Warm kept it. Both reversed when the renderer switched back to stock. This time daylight white balance ran for Neutral. After seeing the originals, Tali confirmed Warm as the default and Neutral daylight as an option. Only show the choice in Options → Mods when the graphics client can switch. Do not ship the comparison timer.

**[P243d](docs/tests/graphics-dx12.md#p243d-2026-12-29) · no restart to change the light.** The player could switch both ways in Options → Mods without leaving deployment. Both saved choices returned on the field before opening Options at the next start. The first shader swap during loading came before the first recorded daylight correction. Do not promise a corrected first frame. Keep the graphics add-on separate from the campaign.

**28 December · private trials.** Tali approved graphics work in a separate add-on project. Keep it out of the current campaign test. The GTX 1660 SUPER is the minimum tier and the test card. Plan a separate RTX 5080 level with full-resolution shadows, ray-traced sunlight and reflections, and DLSS. We cannot verify hardware ray tracing or DLSS here. Keep the first two releases in order. Immediately after the second, try motion vectors, jitter and the picture before tone mapping offline for both FSR and DLSS. Once motion vectors work, follow the [vendor file conditions](OWNER-DECISIONS.md#active-rules). Fall back to FSR where DLSS cannot run. No frame generation. Label each comparison with resolution and detail settings.

**Presentation.** The intro film is parked until Tali reopens it; preserve both cuts. Loading screens, the first-turn note, credits and music are separate. Use only permitted footage, images and recordings, never AI-generated media or pictures of dead, wounded or carried people. See [owner decisions](OWNER-DECISIONS.md#active-rules).

## Queue · not authorized to start

1. **Beyond the current settings work.** Do not introduce new difficulty scales or alter the stock presets. See [the active plan](#better-ai-and-fair-difficulty).
2. **Parked backlog.** Preserve the [eight campaign themes](docs/designs/campaign-v2.md) and maps. No new work on orders, other crises, commitment fixtures, other seasonal rules or map dressing while both slots are occupied. Keep scenery behind campaign mechanics. Historical maps require sources and testing on both sides; no owner hand-painting.

## Delivery and quality

[Public source, protected master](OWNER-DECISIONS.md#16-dec-2040--public-source-protected-master): batch even notes and briefs in a same-repository PR. Both `gemini-review` (automatic precheck for Markdown only) and `check` must pass before `pr-merge` squashes. No bypass, direct master update or fork merge. Keep game files, builds and evidence private; no Workshop publication.

Before a [relaunch](OWNER-DECISIONS.md#17-dec--fix-and-relaunch) check the stop for repeated setup failures. Rehearse fixes and track first-step success (target nine in ten). Require three consecutive clean starts on real Deep Front runs before adopting a shortcut. Use [checked routes](docs/tests/fast-return.md) only with a separate release. Check final settings and handoff. Stop on the wrong screen. Manual takeover only at an agreed visual mismatch before input. Leave new screens and measured steps to the tester. No battle bot.

- **Build and test more, write less.** TEST shortcuts and fixtures first. Parallelize offline builds and checks outside live play. Keep play quiet through cleanup. [Thermal rule](OWNER-DECISIONS.md#17-dec--short-loading-spikes): tolerate brief loading spikes below 95°C, not sustained heat. One short note per result, no more than one design review round, no paper cut unless clearly impossible. The runner restores saves but retains `Player_settings_*.bin` and `remotecache.vdf`; check subsequent warning, activation and restart separately and re-enable the intended mod only if the brief allows it. The owner permits an ordinary photosensitivity acknowledgement, but follow the actual contract: [P119](workers/P119-contract.md) requires passive checks only. No other warning exception.

- [Lead autonomy](OWNER-DECISIONS.md#17-dec--lead-autonomy): decide locally, report a denied command once and continue other work. No publishing, spending or logins.
- [Dedicated desktop](OWNER-DECISIONS.md#17-dec--dedicated-desktop): agents may click, type, recover focus and replay known actions without per-input photos. Protect Steam, credentials and keys. Only use an intact listed fixture on an approved load. P233e demonstrated the Verdun checkpoint, not arbitrary save discovery. No repeat of the ordinary route or ambiguous fixture selection.

- At least through mid-January 2027, then until the owner is completely satisfied. No freeze or final deadline. Use the time for verification, balance and regressions, not more simultaneous features.
- [Live ledger](PROGRESS.md): use [SANITY](docs/SANITY.md) for active slots, tooling limits and early tests. Keep the original implementation date. Growth is informational. Record missed gates and one-line cut reasons. The [roadmap](PROGRESS.md#roadmap--order-not-deadlines) is an order, not dates.

One integrated tagged master build daily via the [approved workflow](ARCHITECTURE.md#build-and-play-boundary). Private offline single-player only. The 22 December trial was cancelled, not the daily checks. The lead manages workers. The Coordinator audits safety. No self-certification. [Standalone skirmishes](docs/SKIRMISH.md) need independent play on the staged selection. Match command flags, not screen left. Use Destruction Level: Early War. No old installation steps or larger orders without parity.

[Gameplay before tools](OWNER-DECISIONS.md#17-dec--gameplay-before-tools). Keep the lead on the next playable change and real play-tests. Idle slots are fine. Tooling must directly unblock a named mod change or failed play-test; name it in `--why`. One general tooling worker maximum. The daily meter is not a quota. [Keep the ledger short](OWNER-DECISIONS.md#17-dec--lead-housekeeping) and retire merged lead worktrees after checking private work.
[C/C++ checks](tools/lint/README.md) now apply to the existing map helper and to any future engine work. Never package a [loader](workers/W90.md) in a mod archive. Only the guarded runner may install it temporarily. No agent Steam changes. Option B is conditional, not a response to silence.
[CPU boost is capped](OWNER-DECISIONS.md#17-dec--cpu-boost-cap). Leave temperature limits and CPU settings alone. [23 Dec update](OWNER-DECISIONS.md#active-rules): builds, checks and reviews at nice 19 on up to four workers. The [current rota](HANDOFF.md) is stricter: at most three single-core jobs and no heavy work during loads. No renders; keep offline work small when both games are running.

Freeze tools once an asset loads and plays. Reopen only for a player-visible defect found in play. Use the heavy scheduler, explicit handbacks and separate Wine windows. Only guarded testers touch the game. Keep needed work and receipts out of temporary storage.

## Runner ownership

**[Secluded Copse](docs/tests/secluded-copse.md) stopped during loading.** Both guards have since been independently checked. Keep separate clearance and start orders. Allow for [setup and exit](docs/tests/secluded-copse.md#ridgeline--p259a) before committing troops. For both testers, remind at 45 seconds without progress, investigate at 120 and close at 225. An explicit emergency stops play immediately. No repeat of P255a.

Lead owns the guards; testers own the controls. Use guarded manual inputs only. A playback refusal in P249a sent no input, but the tester continued. A refused helper means STOP, never a switch to manual recovery. On an error dialog or unexpected exit, log and flush `STOP` immediately. Do not dismiss the dialog or take another picture. The updated copy 1 guard also reacts to the words `crash` and `crashed`, even in a denial. Use `paused` for a question. Copy 2 retains its lower heat stop with copy 1 active (88°C instead of 92°C alone). The 25 Dec startup ruling permits the game’s own CommandLine.txt and NOSTEAM switch in guarded game copies, not program edits or bypassing licence checks. Keep Steam offline. Remove temporary copy-1 startup settings after the batch through the approved runner. Permission to design this does not authorize manual access. See [runner boundaries](ARCHITECTURE.md#runner-ownership-and-migration).

## Test evidence boundary

[17 Dec access](OWNER-DECISIONS.md#17-dec--project-read-access): the owner chose a global read rule rather than per-worktree configuration. No expansion of duties. Before launch both workers must demonstrate private text **and image** access per [worker rules](workers/README.md#evidence-access-before-launch).

[Owner practice](OWNER-DECISIONS.md#evening-16-dec-2026--evidence-and-recovery): both TEST leaves add [deployment text](docs/tests/fast-return.md#filtered-test-text--both-deployments) for round, date and local Supply alongside DF; record national values, owners and pending orders separately from strategic panels. Never use tactical values as national ones. P tester and E evaluator agree criteria before launch; evaluator alone checks original evidence and promotes `features.json`. Calibrate with P9/P10. Derive the PROGRESS count and 48-hour deadline from the ledger. [Reflection and handoff thresholds](AGENTS.md) apply to all workers.

**Strict tooling:** after the single formatting pass (#62) and [one cleanup](workers/W53.md) (#65), `pr-open` formats automatically and `tools/check` enforces the [full gate](ARCHITECTURE.md#automated-quality-gate) on every PR, without a baseline. Require [lean shared API docs](OWNER-DECISIONS.md#evening-16-dec-2026--lean-shared-documentation), not private boilerplate. W54 added [offline forecast controls](workers/W54-report.md), not gameplay evidence.

**Additional automatic checks:** private game-data/API validation (W49), economy properties (W50), queued nightly survivor reports (W51; no skipped nights, pause for game/editor or ≥85°C, two active hours) and dead-code/clone detection (W52). [Owner limits](OWNER-DECISIONS.md#evening-16-dec-2026--automatic-quality-checks). No architecture scripts, document limits or gitleaks.

**Owner-readable history:** every PR, including reviews reopened after fixes, needs a plain-English `--why` explaining the problem or goal. The same explanation opens the squash body on master. Git uses `.gitmessage` for interactive commits in every worktree.
