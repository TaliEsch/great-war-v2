# Owner decisions

## Active rules

- **26 Dec · Tali, ~10:05 UTC. Persistent flag capture (Held Ground) un-parked.** “If you capture one of the flags in a battle and it ends before you capture the HQ the next battle starts with you owning that flag. Though with balance restrictions on the amount of units you can spawn around that flag. And the advanced spawn point disabled for the first minutes of the battle. This work should be done by a new orchestrator neon chat.” Supersedes the 18 Dec “Held Ground: park it” and the ARCHITECTURE “Held Ground stays off” note. A new Gemini chat, Flags (account 1, `flags-live`), builds it on the Deep Front carry-over and storage, starting from the 17 Dec holdover study; its plan comes to Claude before any code. At ~10:30, asked which limit “Do at most 4 please” meant, Tali chose **at most 4 infantry companies, no tanks** around a carried flag (the study suggested 2).
- **26 Dec · Tali, ~10:05 UTC. DLL list on the mod settings page.** “Our DLL should start enabled in the settings menu, all others start disabled. When you tick a DLL it should popup a modal warning about the risks of DLL based mods. With a checkbox saying do not show this again and the main button being Confirm. Secondary Cancel.” Our own DLL is listed and starts on; every other Workshop DLL mod starts off. Ticking one on opens the warning in the stock dialog style; Cancel leaves it off; “Do not show this again” plus Confirm skips the warning afterwards. Unticking needs no warning. The installer stays the master switch, with no in-game master switch.
- **26 Dec · Tali, ~08:50 UTC. Copy 2 heat stop.** Asked whether copy 2 may stop at 92 °C like copy 1 when it runs alone: “92 is fine.” Copy 2 now closes after about 10 seconds at ≥92 °C when it runs alone, and keeps ≥88 °C while a copy 1 run is active. This updates the heat figure in the 23 Dec copy 2 rule below; its memory and time limits are unchanged.
- **25 Dec · Tali, ~22:00–22:15 UTC. Two more Gemini chats; testers open to all; Workshop DLL loader approved.** “Please create a parallel Gemini Neon high agent and start it working on the DLL work specifically the settings page and the DLL loader that is keel adjacent. If it doesn't know something fall back to how keel does it.” Then: “…DLL loader for other mods that may provide a DLL via the workshop. We have approval for those.” So the settings page and the loader for Workshop mods that bring their own DLL are approved and start now (no longer far future), built by **Neon** (Gemini Neon High). Where a detail is unknown, do what Keel does in Sea Power. Earlier rulings stand: the installer is the master switch, per-mod toggles default off, a restart button writes the load list. “Please also create one more Gemini agent to fix any simulator issues. Shut it down when you think it's done.” That is **Simfix**; Claude stops it when its calibration table is in. “All Gemini chats and in fact any chat should be good to push and schedule tests with the testers.” Any agent chat may give Tester1 or Tester2 a job once the copy is free. Claude still does the one kit check before a copy-1 run. “Ensure we're not bloating instructions again.” New agent guides stay under the lean-reading limits and name sections, not whole documents. Tali, ~22:15: “Note the settings and loading for DLL mods should be integrated into the base game ui so it doesn't feel alien.” The settings page and the per-mod DLL toggles live inside the game's own screens (e.g. a tab in the stock Options screen) with the game's own widgets and style, never a separate or custom-looking window.
- **25 Dec · Tali, ~17:05 UTC. Calling off a failed attack.** “It also does not need to completely destroy itself attacking if an attack clearly goes wrong it can switch to hold.” When an attack is clearly failing (heavy losses with no ground gained, waves stalled), the AI stops feeding it, switches to holding what it has, and may attack again later once it has rebuilt strength. This sits with the accepted cost of a real offensive above: losses that buy ground are fine, losses that buy nothing are not.
- **25 Dec · Tali, ~17:00 UTC. When the AI must attack.** “In battles where the player is attacking it does not need to attack.” When the player is the attacker, the AI defends (holding, falling back and counterattacking to retake lost ground stay part of defence) and need not launch its own offensive. Passivity is judged only in campaign battles the AI starts. Tali, ~17:10 UTC: “Skirmish is not really our concern.” The AI is built and judged for campaign battles; Skirmish is only a quick test bed and its behaviour there is not a goal.
- **25 Dec · Tali, ~17:00 UTC. Attack losses.** Asked whether the AI may trade more lives for more ground, like a real WW1 offensive (Stage 2 simulator A/B: far more ground taken, about 4.5 to 6.5 more own companies lost than stock): “Of course it's required.” So higher AI losses when it attacks and takes ground are accepted and are NOT a gate; STAGE2-SPEC step 3's losses-non-inferior rule is dropped. Wasteful losses (wounded not pulled back, fire support stopping early) are still tuned in Stage 3 as good play.
- **25 Dec · Tali, ~12:55–13:05 UTC. Difficulty and AI cheats.** “We will allow giving the AI cheats when it comes to settings but that won't be the default.” Then: “Keep those settings for hard very hard etc. but that should be all the difficulty changes.” So the stock difficulty bonuses (gold, supply, health and damage for each side, Very Easy to Very Hard) stay exactly as they are and are the ONLY thing difficulty changes. Our AI plays at full strength at every difficulty: no difficulty-based slowing, inaccuracy or smaller waves, and the stock AI limits that scale with difficulty go with the self-limit work. AI cheats of any kind (health and damage included) are allowed; this replaces the 21 Dec ban on combat-stat cheats. Then: “We should let the difficulty govern the default cheats for the AI. But also allow explicitly toggling stuff on or off in our mod settings.” So each difficulty is a preset: the stock bonuses for that level are its default cheats (none on Normal), and the mod settings page can switch each cheat on or off explicitly, overriding the preset. Extra AI supply and free vision default off at every level unless Tali sets otherwise. Build this with the custom settings menu, not before (“Leave that work for when we get around to implementing the custom settings menu”).
- **25 Dec · Tali, ~10:35–10:45 UTC. Bombers and the stock AI.** Bomber accuracy: “Do the recommended”, i.e. scatter 900 with 3 dice on both bombing abilities, damage, cost, fuel and anti-air unchanged. Stock AI: on whether to disable the base AI for ours, “Kay give the ai chat that authority”. The AI builder (Gemini) decides without asking which stock AI routines to keep, take over or switch off, through the wrapper where it works, and records each decision and its reason in AI-ROADMAP. Hard limits, offline tests, PR review and the kit check before each run stay.
- **25 Dec · Tali, ~09:30–10:20 UTC. Better AI direction.** The main complaints are the stock bugs and passiveness, in battles and on the campaign map; “let's fix battles first”. The AI uses enemy works visible through fog to plan suppression before attacking, “or scouting”. A/B tests at scale use the simulator plus unattended real battles; testing across eras (“early war doesn't have tanks”) is “fine if that's just done in the sim”. Ideas passed along, not hard rules (“Please keep these as ideas passed along rather than hard instructions”): time suppression to land as the infantry come into range of its target; pick the fire support that does the job for the least Supply (“heavy artillery will kill but costs a lot of supply. Light artillery just suppresses but can be good enough”); let personas partly favour a strike type (“one prefers heavy artillery one bombers”) while still leaning to the best option. The AI builder weighs these and records what it takes. Bombers get less accurate, brought forward now: “We need to nerf bomber accuracy”. Shell holes wait for the persistence work.
- **25 Dec · Tali, ~09:40 UTC. Game folder files and starting without Steam.** On my note that test runs may not put a settings file into the game's own folder or start the game without Steam: “This is all allowed I checked.” So test runs may place the game's own start-up file (CommandLine.txt) in a game copy's folder, and may use the game's own NOSTEAM switch; Steam launch options were already allowed (20 Dec). Still: never change the game's program files, never work around a licence or ownership check (if the game refuses to start, stop), keep Steam offline, and remove a start-up file or option from copy 1 after each test batch so Tali's own play is unchanged. Runner safety rules that forbid game-folder writes change only through a reviewed PR.
- **25 Dec · Tali, ~09:15 UTC. Mod settings and DLL loader.** “The DLL can be required for our mod to function that's absolutely fine and I don't see a need to split our setup between the DLL portion and non DLL portion. Enabling the DLL could control enabling the whole mod.” / “The switches exist within the ingame ui. When you have changes to what's loaded you are prompted to restart the game via clicking a button. That writes to a file which tells it which DLLs to load on next startup.” Then, ~09:25: “The master switch is enabled by the setup tool please. With that being installed it is innately turned on. Unless you rerun the installer and remove it. Mods are different.” So: one setup, the add-on DLL is part of the mod. The MASTER switch is the signed setup tool: installed = on, rerun the installer and remove it = off. “There is no in game master switch or representation of it”: no in-game switch, status line or page for it. The in-game page is “just toggles for mods”. The PER-MOD DLL switches are on an in-game page; a change prompts a restart button that writes the load list for the next start. Settings may be kept by the add-on in its own file (never the profile or saves). Still only via the signed installer, never a Lua sandbox escape.
- **25 Dec · Tali, ~08:15 UTC.** “Could you add a note to ensure the river is joined up when it should be.” Rivers and streams join up like roads: [map checklist item 11](docs/designs/map-layout.md#checklist-before-the-map-editor). Check the maps already saved too.
- **25 Dec · Tali, ~07:3x–07:45 UTC.** While the lead is out of usage (back 26 Dec), Gemini does AI work and map work waits for the lead. Gemini's order: (1) the new AI, (2) a generic mod settings page any mod can hook into, (3) a DLL loader on an extra page of that settings page: DLL loading off until enabled there, then each DLL mod enabled on its own. A read-only look and a short plan, checked by Claude, come before any build of (2) or (3).
- **24 Dec · Tali, 19:3x UTC.** “Okay we're hardcoding maps to regions fyi” / “They will always be the same btw like even in a different campaign” / “Right well it does change for variants like year or season.” Each region and depth has ONE fixed battlefield, the same in every campaign and for either side. Its year and season variants (1914, 1915–16, 1917–18, seasons) are versions of that same battlefield and are used as the campaign date requires; a campaign never swaps in another region's or another map. Extends the [18 Dec fixed regional maps](docs/designs/deep-front.md#production-plan) rule.
- **24 Dec · Claude, 17:15–17:32 UTC.** G5–G7 (Verdun d0, Meaux d1, Metz d1–2) were load and look checks; on Meaux the AI, not a player, crossed the map. Claude accepted them only as the gate to start full map production. The proving-maps gate for play stays open: campaign arrival and deployment on our own maps (Verdun d0 first, once depth 1 opens), then all maps in game at the very end (Tali 22 Dec).
- **24 Dec · Tali, ~17:35 UTC.** “Full map making can be done by the lead instead of Gemini. We keep AI work which is now on the table for Gemini and further DLL work.” The lead makes the proving maps, land survey stage 4 and the full set; Claude organises and checks. Map making no longer waits for the Gemini reset; the proving-maps gate stays. The enemy commander and all AI work are Gemini's lane beside DLL work, still side by side with the maps: plan now, build after the Gemini resets (26 Dec). The lead finishes only its open #704 and supplies campaign hooks.
- **24 Dec · Tali, ~17:25 UTC.** “Can we not do 4 now?” Other campaign work starts now beside the `carry.lua` split: mechanics proved only in TEST go into the normal build, MUST first (battle variety, home-front delayed consequences, offensive preparation), then seasons and mud, rail and doctrine. Build and check offline now; batch game checks per launch while Gemini saves allowance. Unit experience stays after the planned work.
- **24 Dec · Tali via Claude, ~17:10 UTC.** Deep Front is done when the normal build with it for both 1916 campaigns merges. Offline check of the extracted ZIP only, no game run; the final full play-through exercises it.

- **24 Dec · Tali, 14:49 UTC.** “You don't need to both check the test kit.” One check of a sealed kit before a run: Claude's. Gemini does no separate kit or seal verification. Gemini's engine prebuild and Wine checks, the runner's own checks and the after-run grading by Gemini and Claude stay.

- **24 Dec · Tali via Claude, 13:57 UTC.** “It's not much of a safeguard if it's hurting more than helping.” Any intact kept save with any sealed kit under [the runner](tools/runner/README.md). Log old and new kit and engine hashes. The mod reports readable records. No compatibility permit. Keep current ZIP and engine pins, save integrity, isolation, exclusive runs, time and temperature limits and restoration. Say what harm a new check prevents. If it only costs a few minutes, log instead of refusing.

- **24 Dec · Claude, 13:53–54 UTC.** One short [June check](docs/tests/march.md#p218d--check-the-new-decision-only) before player integration because the decision to restore is changing. No replay of passed parts. Import the two old records in the TEST kit only. Prove it offline, finish sequence checks, then seal. Guard changes and launch need separate clearance. No fresh campaign.

- **24 Dec · Tali via Claude, 13:35–36 UTC.** “We can create our own fallbacks if no trenches are produced.” Restore the last closing record for the actual region and depth. Log the battle count; never refuse a return because of it. A repeat at the same depth stays native. On the field use the latest valid record, then its readable parts, then stock fill if no usable record, then our own default line if still empty. Log each step. Keep field, side, placement and custody checks. Auto-resolve changes control, not works. Test alternating approaches and swapped roles too. Offline only.

- **24 Dec · Claude, 13:06 UTC.** After display fixes: “Every battlefield of a front segment keeps its last closing state until it is fought on again, however many battles, ties or other depths lie in between.” Test **every** win/tie/loss sequence through six battles offline, depths 1–3, both sides, save and manual load between battles, plus auto-resolve. Include D1 → D2 → D3 → D2 → D1. If state does not fit, identify the simplest storage that does. **Superseded by 24 Dec 13:35:** Log incomplete evidence and leave stock. No launch planned. Decide after design whether a short check from a save adds evidence.

- **24 Dec · Tali via Claude, 13:03–04 UTC.** A second victory uses the same mechanism. **No dedicated run.** **Selector details superseded by 24 Dec 13:35.** In offline checks the one-destination results stay byte-identical. Where both recovery (D1) and advance (D3) qualify, match at most one and consume both. A tie (D2) must match neither: keep native recreation, then re-arm both at the next count. Check tie → win, tie → loss and tie → tie → win. Observe incidentally in later play, by the full campaign at latest.
- **24 Dec · Claude, 13:01 UTC.** [P218c](docs/tests/march.md#24-dec--p218c) closes the return check. No more game tests for this chain. Count a verified same-site, same-facing, same-side AI upgrade as restored, not a gap. Correct deployment notices. Gemini owns the engine alternatives, lead the Lua. Finish offline checks before bringing Deep Front into the normal build. This is not a release or host change.

- **24 Dec · Claude, 11:40–50 UTC.** [P218b](docs/tests/march.md#24-dec--p218b) kept June. **Superseded by 24 Dec 13:57:** A later March kit may load it only with separate clearance and a single-use approval binding the old proof, same build, campaign, format, identity and engine. Print both hashes and differences. **Superseded by 24 Dec 12:18:** use a fresh campaign if the guard is not ready at seal. P218c must load June. On a verified return place the saved line before stock filling. No double placement or revived losses. Keep stock fort guns. Leave the first visit and a refusal before the first write unchanged. Rehearse all single refusals and the pair.

- **24 Dec · Tali via Claude, 10:45 UTC.** [Retest only missing parts](docs/tests/march.md). The June map change, clearing and campaign route passed P218a. Log them normally. Repeat May once because P218a kept no usable save. Keep `P218-B-MARCH` under the guard after the June battle. Require separate clearance to use a compatible checkpoint.
- When a ruling changes, mark the old one `Superseded by <date>` instead of deleting it, and the same day search the repo for its old number or wording.
- **24 Dec · Tali, 12:18 UTC.** “Retests should only cover that retest part.” What has passed is not played or graded again. A longer run keeps a named save before each part that can fail; the retest loads the newest one. Replay earlier parts only if no usable save exists.
- **24 Dec · Tali via Claude, 08:59 UTC.** Every game run may take up to 120 minutes ([runner](tools/runner/README.md)). Short targets stay; no change to heat, memory, stall, silence or STOP guards.
- **24 Dec · Claude, 08:35 UTC.** [The three-battle march](docs/tests/march.md): aim for 40 minutes. Give Tester1 a minimap reference for the nearest eligible work to Allied HQ and its return position, without choosing on the player's behalf.
- **24 Dec · Tali via Claude, 08:27 UTC.** [Save time before a campaign run](docs/SANITY.md#new-runs): Gemini prepares and verifies settled engine files before the ZIP seal, lead rehearses the whole chain offline with real recorded data, and one unsupported work is logged and left out, not grounds to discard the field.

- **24 Dec · Claude, 07:47–48 UTC.** On capture leave out gun, mortar, anti-air, balloon and reserve bunker positions, log each and prune their joints without losing the surrounding trenches. Record known skipped works; never revive them. **Superseded by 24 Dec 13:35:** Refuse unexplained landing gaps.
- **24 Dec · Tali via Claude, 07:08–11 UTC.** One side in play per player rule. Use real names and rows from both armies offline. No mirrored runs, no second shelled maps and no scripted crater creation. [P216](docs/tests/first-return.md#24-dec--p216) settled hold, save and reload. One Allied game for push, the card and recapture, graded separately in the same log. Rehearse the whole chain offline. Use compatible kept saves, never convert or overwrite. Take one named checkpoint after the second battle. No restart in the chain. After a stop, resume the newest compatible save only when cleared.
- End fights for setup only, after checking the opening and allowing real fighting. One separate result-only TEST helper, disclosed in the grade, never in player code. No changes to works, history, money or orders. Observe damage and a third month incidentally. Switch on in the ordinary build only after the player checks pass. One unscripted campaign **after all mechanics**, not a Deep Front gate. This supersedes earlier plans below.
- **24 Dec · Claude, 07:10 UTC.** [Day 10](PROGRESS.md) passed hidden on copy 1. Tester1 and Tester2 may play side by side once settled. Keep their loads quiet and separate. Independent Gemini and Claude grades. No new game just to test replay or concurrent play.
- **24 Dec · Tali via Claude, 07:23–25 UTC.** [Authors check their own changes](docs/SANITY.md). One local full test on the integrated branch before submission, not two more at merge. Review and CI in parallel. The bot uses the same guarded squash when the exact tip is approved without high or medium findings and `check` is green. Lead inspects shared interfaces and pins master before sealing a kit. Split independent gameplay work.
- **24 Dec · Claude, 06:26 UTC, lead release.** Gate and switch #619 first while #642 is being repaired. Only the independently checked nine helpers, both games stock, all three locks, rollback and hash read-back. Tester1 plays copy 1 and Tester2 copy 2. Gemini and Claude grade. Keep loading windows quiet and separate. Once loaded, reviews, merges and one-core checks can continue. Use real log facts in replays, give each refusal a reason, and keep good records if one work is unreadable. After Deep Front: maps and the enemy commander side by side, then other campaign features, then the full play-through. (**Superseded by 24 Dec ~17:25 and ~17:35**: other campaign work starts now; the lead makes the maps, Gemini the enemy commander.)

- **24 Dec · Claude, 05:55–06:00 UTC.** [P216](docs/tests/first-return.md#24-dec--p216) passed the first player return. A same-site Basic upgraded to Advanced during deployment is still the same work. Check side and facing and log the upgrade. Continue recording the field. No claim for damage, July or the Allied player. Finish this fix and the near-wreck check, then the player choice, then copy 1 isolation. P217a is the ordinary Day 10 check on the hidden screen, 30 minutes, no DLL. Review the push and count-bound engine work offline, not as permission to play.

- **24 Dec · Claude, 04:57–05:03 UTC.** No June on P215a. Retry May after checking the real mix of works. For players, one unreadable work must not lose the rest. Log phase, reason, type and ID. Leave that work and its contacts out, require both commands, and count gun companies outside the census. They are units, not ground.

- **24 Dec · Claude, 02:18 and 02:42 UTC.** [Sealed runs](tools/runner/README.md): one named manual capture and in-place verification under the same kit; no per-run time exceptions. Keep the old start through the first Deep Front return. Switch Copy 1 to isolation immediately afterwards; first job Day 10, 30 minutes, no DLL. Approval of source alone neither stages nor starts anything.
- **24 Dec · Claude, 03:09 UTC.** G6 closed Meaux. G7 was a deployment look at Metz. At 03:43 UTC Claude left both joins open: get a view on the next relevant visit, no dedicated run. No walking orders. No further maps before 26 Dec (**superseded by 24 Dec ~17:35**: the lead makes the maps now). Keep the player return first.

- **24 Dec · Claude, 01:52–02:16 UTC.** Combine the first player checks. [May to June](docs/tests/first-return.md) at Ornes, no prescribed deployment. Auto-resolve unrelated forced fights. Record June before any new orders. G5 showed Verdun and Meaux by eye, not proof of movement. Check the Meaux stream independently. No craters in the player version.

- **24 Dec · Claude, 01:34 UTC.** G4 crashed on Bezonvaux before either small map. Cause unknown. No scripted crater creation in any build pending investigation. Check stock creation offline. G5 checks only Verdun D0 and Meaux D1. Steps 1, 2 and 4 continue.

- **24 Dec · Claude, 00:00–01:09 UTC.** [Deep Front for players](PLAN.md#what-to-do-next--persistent-ground-and-a-measurable-campaign-choice) first. The mechanism is proven, the player version is being built. Archive both sides on Bezonvaux and Ornes. Bind to real progress and campaign saves in both directions. Then deployment choices on a simple stock card and persistent craters, then one unscripted campaign. At most one game run per step. Auto-resolve changes control only. Unknown history: log it and leave the stock field alone. Wire, ruins and seasons later. Retire only controls these steps replace or do not need.
- **24 Dec · Claude, 00:37 and 01:04 UTC.** [P211b](docs/tests/holdline.md#24-dec--p211b) passed the paid turn, garrison and damage through closing. P211c closed the campaign without proof of a hold, save or July return. Check these for real in step 1. No dependence on an exact garrison, HQ slot or tactical HQ owner.

- **23 Dec · Claude, 19:56 and 20:19 UTC.** [P210, now P212](docs/tests/occupation.md), and both legs of [P211](docs/tests/holdline.md) use copy 1 first. Do not activate isolation between them. After P211 comes down, check isolation on the next ordinary job. No dedicated rehearsal. Test a hold, listed save, restart and the chosen facing together. Allow native healing on a hold. Keep seasons, within-season push, other approaches, wire and ruins for the final map checks.
- **23 Dec · Tali via Claude, 18:09 and 18:30 UTC.** G2 road curves accepted. The attempted stock ground colours look like camouflage and are rejected. Suspend points 2–4 of the map-look rules pending the new ground and relief check. No editor saves of the rejected version. Superseded 24 Dec: new points 2 to 4 in docs/designs/map-layout.md (#674).

- **23 Dec · Tali via Claude, 17:32 UTC.** [M5 verified by owner decision](docs/tests/about-face.md#23-dec--result): P202b paid campaign turn and P201c manned skirmish. No P202c. Watch for the manned Begin and closing census in the next campaign with the player control. The five milestones are not a full Deep Front pass. After isolation, combine the player turn, garrison and battle craters in campaign, then retire the spent controls.
- **23 Dec · Tali via Claude, 17:25–28 UTC.** Match the base game. Keep the stock-colour ground, not the richer alternative. Smooth roads and wheel ruts before comparing both fields in play. Then vary relief and rebake movement. Turn each look fault into a check for later maps.
- **23 Dec · Tali via Claude, 17:16 UTC.** [One period map](docs/designs/map-layout.md#checklist-before-the-map-editor) suffices. Keep main roads, villages and big woods recognisable, shapes natural, joins exact, and stock field and attack side right. No metre limits or rework for small differences. Play wins over historical precision.
- **23 Dec · Tali via Claude, 16:33–34 and 17:03 UTC.** After P202 and P201c close and the temporary helpers come out, isolate the start of copy 1 like copy 2. Gemini prepares the separate change. Remove only the requirement for Steam’s own launch record, with no substitute. Keep Steam offline and all other safeguards. Require a hidden screen at the current size and settings for runner capture, input, replay and the play-tester. Keep the freeze marker and relaunch rules. Count ordinary starts, no trial batch. No simultaneous loads. Prove the new order with copy 2 already at the menu and copy 1 entering a skirmish, then check settings and saves. Until then copy 1 starts first.

- **23 Dec · Tali via Claude, 13:25–13:50 UTC.** [No warm-ups](docs/SANITY.md#new-runs). P134 cut. Go straight to [M4](docs/tests/verdun.md), including the forced win and retained manual save. Run the disposable M5 turn in parallel on the isolated second copy. Campaign turn after M4. Claude checks, Tester1 and Tester2 play their own copies.
- **23 Dec · Tali via Claude, 12:43 UTC.** [Lighter testing](docs/SANITY.md#new-runs): one scripted preflight for ordinary tests. No separate header review or release message. Keep Claude’s check for the five milestones. Record incidental misses and continue. Combine independent measurements, grade separately. Stock tries on the isolated second copy are ungraded. No safety exception.
- **23 Dec · Tali via Claude, 12:33 UTC.** Keep sealed manual test saves on disk between starts so the game still lists them. Capture a new name only, keep a sealed backup, check the exact name and SHA before loading, and retire by name only through the locked guard. Never clear the folder, restore over another game, touch owner saves, change Steam’s list or run two branches of a campaign. Settings and remotecache still carry over. Prove an intervening unrelated start, exit and real reload before relying on it.
- **23 Dec · P132 listing update.** Claude confirmed intervening starts preserved a registered test save in place. Supersedes the ban on an intervening start for this kept path only. Still refuse an absent, grey or mismatched load. No unguarded copy or listing change.
- **23 Dec · Tali via Claude, 11:28 UTC.** No play-test may depend on winning a battle unless the fight itself is being tested. Force setup victories in private TEST kits. Keep ordinary settlement and verify the outcome before continuing.

- **23 Dec · Tali via Claude, 08:49 UTC.** Enemy trench siting, including reserve lines on carried ground and whether the AI may choose its own spots, is parked until the AI work resumes. No map or Deep Front gate.
- **23 Dec · Tali via Claude, 15:09–15:10 UTC, superseding 13:50.** Only the [isolated skirmish or stock side job](docs/SANITY.md#side-job) on copy 2 may overlap a campaign. No simultaneous loads. Battles may overlap including graded M4; use game ticks, rows and health, not wall time. Pause copy 2 for stutter or missed clicks on copy 1. Copy 2 closes for about 10 seconds of any of: <700 MB available, <2.5 GB with actual memory stalls or swap almost full, or ≥88°C (≥92°C when copy 2 runs alone, 26 Dec). Same time cap. Run checks, reviews and builds at nice 19 with at most four workers, no renders. Keep offline work small with two games open.
- **22 Dec · Tali via Claude, 10:25 UTC. Deep Front first.** It has first call on game time once the final upkeep run (P127c) releases. Each milestone meets the 48-hour growth rule once, when an independent evaluator passes it in the game: (1) a whole trench network moves with its links, facing and damage; (2) a full battle on Ornes with reinforcements and a working opponent; (3) Bezonvaux → Ornes → Bezonvaux restores every work; (4) a push back, and the other side attacking; (5) a paid turn of a captured trench. Milestones are not mechanics: the 14 count rises only when Deep Front passes as a whole. Nothing earlier counts retroactively, and no gate is lowered.
- **22 Dec · Tali via Claude, 17:25 UTC. Wire and craters, simpler.** These replace the wire and exact-crater parts of the 17 and 18 Dec rulings.
  - Captured barbed wire does not carry to the next depth: the attackers cut and flattened it. Wire left behind on the earlier map is still there on return.
  - Shell craters need not be exact. Scatter believable ones where the fighting was, in the same places on every visit. This is the last Deep Front task, after the five milestones. No extra DLL hook for exact craters.
  - Trenches, links, facing, damage and ruined buildings are unchanged.
- **22 Dec · Tali via Claude, 17:20 UTC. Sense checks.** Before building or testing something, ask whether it would happen in the war, whether a player would notice and what the simplest version loses. Prefer the simplest version that stays true to the war. Milestone, evidence and safety rules stay. Applied so far: one good layout per map, a second only if the first fails a check; three clean Deep Front starts in a row replace the separate start rehearsals (P128/E118).
- **22 Dec · Tali via Claude, 17:26 UTC. No deadline.** "There is no deadline don't worry and obsess over it." The 48-hour growth count, including its mention in the Deep Front entry below and in older entries, is information only: no warnings, no report to Tali, no rushed run. Testing a new idea in the game early still stands. Milestones and pass criteria are unchanged.
- **22 Dec · Tali via Claude, 17:05 UTC. Emplacements are lost on capture.** A force falling back destroys its machine-gun, mortar and balloon positions. Only its firing trenches, communications and HQ carry over, with their damage and the links among them. A destroyed emplacement does not return when that side comes back (Claude's reading, open to correction). Trenches left behind do. The winner's own works are unaffected. Milestone 1 uses this rule, with a sample floor of 30 works including the HQ, 25 joints and one work with three.
- **22 Dec · Tali via Claude, 10:20 UTC. Repeated setup failures, all tests.** After two setup failures of the same kind, no third run until the cause is fixed and rehearsed. Since 12:27 Claude may lift this stop without asking, for example for the random startup freeze, and logs why. Pass criteria and safety guards stay.
- **22 Dec · Tali via Claude, 11:20–13:10 UTC. DLL files, review and release.**
  - The DLL's own settings files (`*.spec` with function locations and short check bytes, and `*.maps`) may be public and ship with the installer. Tali reports having checked this. Nothing else from the game: no archive key, stock files, other binary extracts or engine notes. This is the only exception to the extracts ban.
  - For DLL runs, a changed file is reviewed once by a session that did not write it, staged hashes match the reviewed files, and `speccheck` runs at staging. Unchanged files need nothing. It must not slow development.
  - Installer source goes through normal review. Built DLLs and installer may go in an untagged **draft** release, marked as an unsigned test build. No tag or public release until Tali says so.
  - Mostly Lua. Code belongs in the DLL only where it must, such as before the battle's Lua starts, with the reason noted. Hooks stay generic for other mods.
  - Crash reports to Petroglyph are **off** (`CRASHSERVER=disabled` in the Steam launch options). This replaces the 20 Dec acceptance.
- **22 Dec · Tali via Claude, 09:36–09:45 UTC.** Bezonvaux → Ornes moves **560 rows** (22,400 units, three steps), not 440 or 600. The same [map layout](docs/designs/map-layout.md) applies to every Depth 1+ map: captured HQ near its back edge, equal 4 v 4 entrances (two back, one on each side in front of the flag, never in no man's land, and flags never move to make room; changed from 5 v 5 at 10:00), two or three flags per side, a full no-build strip on all four edges with the side ones widened to the last trench position. Captured works under the back strip stay behind (this narrows the 20 Dec "nothing is lost to ground fit" line), but must be restored exactly on return to the earlier map, attacker flags closer to no man’s land. Depth 0 carries nothing in. This supersedes the 30–40% overlap for new maps. Never slice a captured work. Offline first, lead review before any bake.
- [21 Dec](#21-dec--generic-engine-hooks): put gameplay decisions in Lua and data, not in the engine hooks. Preserve tested pins.
- **22 Dec · Claude, 07:56 UTC.** [U2](docs/tests/longwy.md) **Verdun → Longwy replaces Soissons**. Show Longwy (128 Allied / 136 German) against Metz (120 each). Only the 19 → 85 leaf may have the disclosed TEST surrender offer. It makes the dearer choice easier. No comparison of attack value or credit for combat, AI or balance from the shortcut. Require a single display, actual transfer, both changed payments once and a reload. Independent agreement before seal.
- **22 Dec · Claude, 04:24 and 05:30 UTC.** Deep Front first. The [limited AI sample](#21-dec--better-ai-in-slot-2) ended without reserve order-to-arrival proof. No matched games. Depot commissioning closed. Slot 2: [frontline upkeep](PLAN.md#what-to-do-next--persistent-ground-and-a-measurable-campaign-choice), exposed towns only, quote before commitment, same rule for both sides. Before any seal: demonstrate once-only subtraction and reload behaviour offline, protect AI attack and purchase thresholds, identify independent balance evidence for both sides, and define the second package’s player choice. No credit for a payment alone. No relaxed deadline gates.
- [21 Dec](#21-dec--better-ai-in-slot-2): extra AI Supply and free AI vision become player toggles, default off.
- [20 Dec afternoon](#20-dec--owner-rulings-afternoon): Deep Front carries only the defender's Strip C works onto shared ground, so deeper maps must keep C clear (no ground-fit loss). DLL carry-over blocks approved after the map swap. Owner-only builds may include the DLL. Better AI and simulator run as open-ended Gemini loops; language models only test our own AI offline. Superseded 21 Dec: the Better AI and simulator loops are stopped ([21 Dec](#21-dec--better-ai-in-slot-2)).
- [20 Dec decision](#20-dec--field-switch-and-lua-bridge): **S1 consumed: [P103b/E93](docs/tests/E93.md) reached the new terrain but lost the opponent. No native retries.** Owner confirmed the setting. [P104c](#20-dec--owner-rulings-afternoon) passed Step 0. Entry frozen; Gemini owns extension tests. No agent Steam changes or registry edits. Cut features may use the Lua bridge only after it passes in game.
- [19 Dec](#19-dec--campaign-first): [Deep Front first](docs/designs/deep-front.md#production-plan), one map per region and native capture level, then season. Only [strip C](#17-dec--same-size-slices-and-captured-trenches) overlaps. Preserve facing, damage and [history](#17-dec--grade-depth-and-persistent-ground); pay to turn captured works or leave them. Held Ground not a substitute for a slide. [Engine safeguards](ARCHITECTURE.md#conditional-engine-fallback) apply. Slot 2: [Bread for Amiens verified](docs/tests/E104.md); no second crisis assigned. Park Better AI until last (superseded 24 Dec: after Deep Front, side by side with the maps).
- [Two mechanics maximum](docs/SANITY.md). Build small, one design round, two packages then ship, cut or change method. Real test within 48 hours or shrink/cut. Show the [verified mechanic count](#17-dec--verified-mechanics-and-milestones) for information, with no growth deadline (22 Dec). Update [both overviews](#evening-16-dec-2026--living-project-overview) and [ledger](PROGRESS.md).
- [Daily integrated build](#evening-16-dec-2026--quality-and-time-budget); 22 Dec trial build **cancelled** (owner 20 Dec). At least through mid-January, no freeze or deadline. [Gameplay before tools](#17-dec--gameplay-before-tools). Freeze successful asset tools. [Maps are data](#17-dec--maps-as-data). ≤10 busy workers, 6 GB free admission.
- [P plays, independent evaluator alone grades and promotes](#evening-16-dec-2026--evidence-and-recovery). Agree before launch. [Guarded](#evening-16-dec-2026--lead-owns-runner-and-testing) offline single-player, one game or editor. Restore saves; remove mod. No manual profile/install access, Steam changes, secrets, spending, publishing or TEST in player builds.
- [Abort](#17-dec--short-loading-spikes) on Tctl ≥95°C, ≥92°C continuously for 10 seconds or missing, ambiguous or invalid readings. No CPU changes. [STOP closes now](#18-dec--close-immediately-on-stop). [Fix premeasurement stops](#17-dec--fix-and-relaunch) and relaunch safely the same day. [Reflect](AGENTS.md) after 20 stalled actions or 8 coding failures.
- [Protected master](#16-dec-2040--public-source-protected-master). Same-repo PR even for notes. [Plain reason](#evening-16-dec-2026--explain-why), one full local check by the author, exact-tip review and CI green, squash only.
- Four finished one-off entries (23 Dec P212 orders, start rehearsal, startup comparison) moved unchanged to [owner-history](docs/archive/owner-history.md#finished-one-off-entries-moved-from-active-rules--24-dec-2026).

## Reference

[Superseded instructions](docs/archive/owner-history.md) are history only. The [current schedule](#evening-16-dec-2026--quality-and-time-budget) and [public PR policy](#16-dec-2040--public-source-protected-master) override dates and Git instructions in Claude's original record.

- 2026-12-15: The owner states they have authorisation for modding use of The Great War: Western Front. Agents may
  read the game's own XML/Lua/data files for modding work (private, single-player). Still: nothing
  published, no multiplayer/anti-cheat, no game files committed to git.
- 2026-12-15: Explore widely. The owner asked for agents to "really suggest and explore what's possible", with
  Total War and others as inspiration. The working hypothesis is one input, not a limit: reviewers may
  propose bigger directions (AI behaviour, campaign events, persistent consequences, new battle types, maps,
  Lua systems). DLL/native injection stays a last resort (EULA reverse-engineering clause), only if the
  official XML/Lua surface can't do something important.
- 2026-12-15, owner's answer to zoom_out's question ("when did you know how the battle would go?"): "It's more
  that it's the exact same battle repeated a bunch of times. Little strategy." So the main problem is
  sameness of the battles themselves (same fight over and over, few real tactical choices), not mainly
  campaign-layer reasons to fight. Weight battle variety and in-battle decisions accordingly.

- 2026-12-15: **Everything well researched.** Maps must be historically grounded (real terrain, rivers,
  woods, villages, rail, elevation, trench lines and forts from period maps/sources), fit their region, and be
  **balanced and interesting** (both sides get real choices; no dominant route; tested from both sides and
  vs. the AI). Cite sources per map and feature in docs/.
- 2026-12-15: If OpenAI/Astra usage runs low before the deadline, Claude moves work packages to Gemini (agy) so the week isn't lost. Keep work packages self-contained (workers/<id>.md) so any agent can pick them up.

## 21 Dec · Generic engine hooks

- Owner via Codex: expose generic engine operations for Lua. Restoration, depth and map assignment are gameplay decisions: keep them in Lua and data. See the [boundary audit](ARCHITECTURE.md#deep-front). Preserve the tested pins. This changes neither the deployment rules nor who owns engine work.

## 21 Dec · Better AI in slot 2

- **18:29 UTC, owner via Codex:** lead schedules and follows through. Supersede the hold below for [P123/E113](workers/P123-contract.md) next available slot. Check the repaired commander on French Woods independently. Only after verified activation plan campaign defence and reload separately. Compare the P122 regions lookup with working controls before another depot start. No study loop, yield-ground changes or Supply clamp.
- **Objectives:** calibrate placement once at Ornes against stock maps. Reuse route, claim and clearance checks, rank by terrain, approaches and travel distance and flag only exceptions on later fields.

- **After P121, owner via Codex:** put the tested-base [wire and capture fixes](docs/tests/ai-measure.md#offline-corrections), then activation, fallback and TEST diagnostics through normal review and merge. Show the Lua changes themselves. Do not commit the private inputs, evidence or stock code. Keep the later yield-ground work separate. No skirmish Supply clamp, second launch, study loop or promotion.

- Owner via Claude: the Gemini Better AI and simulator loops are stopped (13 and 19 rounds, every review asked for more, nothing reached the game). One closing study each replaces them: `gq-ai-consolidate` and `gq-sim-consolidate`.
- When `gq-ai-consolidate` delivers `work/LEAD-BRIEF.md`, the lead may use mechanic slot 2 for that one in-game AI test, without waiting for Deep Front. This supersedes [parked until last](#19-dec--campaign-first) for this test only.
- Deep Front keeps first claim on game time. The normal P/E contract, guarded runs and independent grading apply; offline results never count.
- **Giving ground is personality.** The defence must not hold forward positions at any cost. Each persona has its own willingness to fall back to the next line, and every persona yields sooner when its reserves are low (and holds longer, then counterattacks, when they are high). Never retreat into nothing.
- **Giving ground is a scale.** It need not be a full retreat. First stop sending new units into a losing position while its garrison fights on; then a fighting withdrawal, where some hold and cover the others; a full move to the next prepared line comes last. Personality, reserves and losses decide how far and how fast.
- **Reasonable AI cheats as player options.** Two optional AI advantages, each switchable by the player when starting a campaign, default off: extra AI Supply (a percentage bonus) and free vision (the AI sees all player units). Combat-stat cheats were forbidden until [25 Dec](#active-rules): now any cheat may be an optional setting, default off. Every persona must also play correctly with vision off. This refines the [fair-difficulty levers](#evening-16-dec-2026--ai-examples-and-research-sequence).

## 18 Dec · individual battlefields and captured works

- **18 Dec · [Deep Front first](docs/tests/deep-front.md#one-battlefield-per-capture-level)** supersedes any single-map reading: one separate map file and battle per native capture level (10 levels = 10 maps), chosen by campaign progress, not variants or pieces of one long map; match the [overlap](#17-dec--same-size-slices-and-captured-trenches) visually and carry trenches, works, craters and damage across maps. Home Front waits. [Native pushes only](#17-dec--grade-depth-and-persistent-ground); preserve actual works and damage by depth. [No gameplay DLL now](#evening-16-dec-2026--deep-front-sliding-battlefield).
- **18 Dec · [Captured works](docs/designs/deep-front.md#native-progress-and-durable-ground):** only strip C carries forward. Keep the original facing and damage, with separate trench histories per region and depth. The player can pay to turn a captured work around or leave it and build new works. Never turn it automatically.
- **18 Dec · [Fixed regional maps](docs/designs/deep-front.md#production-plan):** hard-code one battlefield per region and native push depth, then apply stock seasonal variation to that same map. Plan mass production from the map study; no batch build yet.

## 20 Dec · owner rulings (afternoon)

**Step 3 result via Claude, 20 Dec.** P107e/f passed the full-restart test: the small value and 128 separate rows of 128 bytes each returned exactly. Build Deep Front campaign storage with short rows, at most 253 bytes per saved string. The shared Store keeps the stricter 128-byte cap. This proves storage only, not trenches. Prepare the carry-over TEST ZIP when Gemini confirms readiness.

**Growth direction via Claude, 20 Dec evening.** A single placed trench does not verify Deep Front. Following the 22:18 UTC warning, use slot 2 for the smallest verifiable ledger mechanic without slowing C3–C6. Home Front is the agreed fallback. Record the choice in [PROGRESS](PROGRESS.md#active-slots) by 21 Dec 12:00 UTC. Report the real count either way. This supersedes the hold below, not the evidence gates.

**Step 2 result via Claude, 20 Dec.** P106b passed the substitution check. On Verdun → Metz, depth 2 loaded the stock 1918 terrain instead of 1916. Both sides were present and the battle settled back to campaign. Gemini ran it; Claude confirmed against the game logs and screenshots. A stand-in tests selection, not an earned advance or carried works. Home Front stays on hold. Next: a real second map and its table row. Tell Claude by 21 Dec 12:00 UTC if the 22 Dec 08:47 UTC growth gate is at risk.

**Owner via Claude, 11:45–13:00 UTC.** Written down so the owner does not have to repeat them.

- **Carry-over is Strip C only, and nothing is lost to ground fit.** Map N `[A|B|C]` becomes map N+1 `[C|D|E]`; C is shared ground. Only the defender's C works carry over, never the attacker's pushed-forward works. The attacker may pay per trench to turn it. Any "collision" of carried works is a map-building fault: each deeper map keeps C as an exact copy of the previous map's C, puts the new side's HQ, spawn and exits on positions already in C (for example the captured HQ site), has no stock pre-placed works inside C, and the bake check requires 0 colliding carried works.
- **The DLL can do whatever the engine does.** Limits are effort, client sync, save/load and game updates, not possibility. Carry-over building blocks (place, owner, facing, damage, turn) are approved under the DLL decision once the map swap (Step 2) works. Three-layer rule and no sandbox escape still apply.
- **Fallback B approved:** if the Steam launch option does not load the loader, a per-game DLL override inside the game's Wine prefix, guarded, with exact restore after each run.
- **Builds:** the 22 Dec trial build is cancelled. A build only the owner plays may include the DLL through the guarded local install; signing matters only for player releases. Never put the DLL inside the Workshop mod package.
- **Better AI goal:** challenging, varied and fair. Several genuinely good strategies, personas chosen from the situation and a seed, controlled randomness, lessons from other strategy games, no cheating beyond the fair-difficulty rules. Research runs as an open-ended Gemini loop with an independent Gemini review before it counts as done. Lead implementation stays parked until the owner resumes it.
- **Language models never ship in the game.** They are used offline only, to test our own AI (exploit-hunting sparring partner) and to help design personas.
- **Gemini is not a blocker.** Use it freely; fix weak tools (such as the simulator) rather than accept them. The simulator now has its own fidelity loop.
- **WhatsApp:** only the Deep Front map-swap (Step 2) result.
- **Division of labour on Deep Front (20 Dec, ~14:00).** Gemini writes the DLL/engine patches; Claude reviews each and opens a `claude/` PR; the lead reviews those PRs, runs the guarded Step runs, and implements the Lua/XML side itself (depth tables and region data, the rules deciding when a deeper map applies, carry-over rules, and the deeper-map authoring rule that keeps strip C clear). The three-layer rule still governs: C++ provides primitives, Lua holds the rules.
- **Step 0 verified & proxy entry frozen (20 Dec, ~14:16 UTC).** `P104c` passed Step 0 (`dllcheck.py`: `VERDICT: PASS`, revision `a78e1ce`, 2/2 server starts, `host=1 module=1 entry=1 marker=1`, clean withdrawal and restore). `engine/version.cpp` and `engine/version.def` are **frozen** — do not edit them for Steps 1–2 or future features; all new engine primitives and hooks belong in `TGWV2Host.dll` and feature modules (`TGWV2_DeepFront.dll`, etc.).
- **Guarded DLL Step runner (20 Dec, ~14:16 UTC).** Gemini (`agy`) runs the guarded DLL Step tests (`P104c`, Step 1, Step 2) through `../real-game-run` under `game.lock` and `../RUNNER-SAFETY.md`, while the OpenCode lead keeps owning Lua/XML, map data, Strip C, and non-DLL play-tests.
- **Gemini owns the DLL track end to end (20 Dec, ~14:29 UTC).** This supersedes the DLL review and merge roles in the division of labour above. Gemini (the owner's Antigravity session) reviews flagged DLL study patches, opens and merges `claude/dll-*` PRs once `gemini-review` and CI pass, extends the guarded runner for Step 1, Step 2 and carry-over under `game.lock` and `../RUNNER-SAFETY.md`, runs those guarded tests and grades them with `dllcheck.py`. Claude keeps the safety net, lead oversight and non-DLL studies, and receives short verdicts only. The lead keeps the Lua/XML side. The loader entry freeze and the ban on engine extracts in this public repo still apply.
- **Claude carries messages between the lead and Gemini (20 Dec, ~16:00 UTC).** The owner made Claude the go-between. Requests, answers and the list of available hooks live in the private `../DLL-HANDOFF.md`. Claude tells the lead when a hook merges or passes in-game. The owner also requires trenches of each depth level to survive a save: Deep Front is not verified until a guarded run shows them return correctly after a full restart, on the same depth and the shared strip, and stay out of other saves.

## 20 Dec · field switch and Lua bridge

**Owner via Claude, 10:04 UTC.** `[RUNS OK]`. The owner set and verified option A, Steam still offline. Step 0 may run after guarded setup. Tell Claude when it starts.

**Owner via Claude, ~10:02 UTC.** Hold all runs during owner setup until Claude sends `[RUNS OK]`. Offline work continues.

**Owner via Claude, ~10:00 UTC.** [S1 failed for Deep Front](docs/tests/E93.md): the field changed, but the second battle had no German AI and the wrong Supply. **Go DLL.** Finish the guarded setup and run Step 0 as soon as ready. Notify Claude when ready so the owner can set the launch option **first**. No more native switch runs. A side study of the missing AI is information only.

**Owner via Claude, 09:4x UTC.** P103 stopped in setup. Rerun S1 now as **P103b**, same sealed kit, no new design or review round. Schedule away from suspected desktop interruptions (cause unknown). Keep the independent agreement and safety gates. Report immediately. No further switch authorized.

**Owner via Claude, ~09:35 UTC.** Use option A of the Proton loading study. When DLL Step 0 is due, ask Claude for the **owner** to set the Steam launch option `WINEDLLOVERRIDES="version=n,b" %command%`. The owner alone does this. No tooling edits to the prefix or `user.reg`. This supersedes the earlier loading choice only. No change to crash reporting, offline play, installation guards or the Step 0 gate.

**Owner via Claude, ~09:15 UTC.** Deep Front now runs **both routes in parallel as one mechanic**. Finish and run S1 as below. Start DLL setup now: adopt the private Deep Front prototype engine and tools based on the cleaned loader. The lead builds runner-only install and removal with **byte-identical restoration**. This supersedes the wait on setup, not the play gate: **do not run DLL Step 0 unless S1 fails or the owner directs it**. A missing cue or a setup stop is not a failed switch. Await Claude’s Proton loading study. No Steam or launch-option changes. No sandbox escape. Never put DLLs in git or a mod ZIP. Nothing published. All [guard rules](ARCHITECTURE.md#conditional-engine-fallback) remain.

**Owner via Claude, 08:3x UTC.** Finish the run already under way (P102d). [S1](workers/P103-contract.md), the post-load switch from the switch-after-load study, is the **next game run, as soon as possible**. Report the result immediately so the owner can decide whether Deep Front goes to a DLL. No more native switch retries after S1 until the owner decides. This supersedes route discretion below, automatic retry and any automatic move to engine work under the [earlier condition](#19-dec--deep-front-engine-condition). Even a setup stop must be reported separately from an actual failed switch.

**Owner via Claude, ~08:30 UTC.** This supersedes the [earlier hold](#20-dec--ordinary-runs-cleared). The owner accepts automatic crash-report uploads to Petroglyph. **No launch-option change.** (Superseded 22 Dec: reports off.) The lead chooses which field-switch route to test. Keep Steam offline and retain every [runner safeguard](#evening-16-dec-2026--lead-owns-runner-and-testing), including immediate closure on a crash. No following links or inspecting dumps.

**Cut features may use the Lua bridge once it passes its in-game test.** This is permission to use the proven bridge, not to start the [conditional engine fallback](#19-dec--deep-front-engine-condition) early. No sandbox escape. Keep the three-layer rule. Ship only via the signed installer. No publication or manual installation is authorized.

## 20 Dec · ordinary runs cleared

**Claude for the owner, 01:57 UTC.** After [P96](workers/P96-report.md), the game’s own crash reporter sent about 11 MB to Petroglyph. Steam stayed offline. No account or credential risk identified. Ordinary guarded runs and daily checks may resume. Keep the same offline, privacy, cleanup and evidence safeguards.

**Superseded at ~08:30 UTC:** Keep the crash-prone field switch on hold, including [P98](workers/P98-contract.md). The owner will consider automatic uploads and the `CRASHSERVER=` option around 08:00 UTC. Time alone does not clear this hold. Only the owner may change launch options. Do not repin P96 or infer authorization for engine work.

## 19 Dec · MPL-2.0 licence

**Owner via Claude, ~23:00 UTC.** The project's own code and data are licensed under **MPL-2.0** ([LICENSE](LICENSE), [scope](NOTICE.md)). The game itself and anything derived from its files are not covered. Third-party code keeps its own licence beside it. This adds a licence only; it does not authorise publishing, releases or Workshop uploads.

## 19 Dec · Deep Front engine condition

**Owner priority via Claude, 19 Dec evening.** Claude checked the new routes study. Next Deep Front run after P95: **Probe 1**, tactical `Switch_Instance` after a normal campaign Engage. If it fails with **both** faction-remap variants (explicit and omitted), go to the DLL route now for map selection. A setup stop or missing evidence is not a failure of that route. All guard requirements still apply.

**Owner via Claude, 18:45 UTC.** Tonight’s Gemini study looks for untried ways to select a battlefield by depth. **Only if Claude verifies that the study concludes depth selection needs engine work**, the lead may build the **full Deep Front feature** with a DLL module now, without waiting for project end. This supersedes the narrower timing and scope below if the condition is met. Until then continue native work. Neither a study alone nor the existing date and fixed-map failures trigger early permission. Everything else remains Lua/XML unless separately directed below.

**Owner via Claude, ~19:00 UTC.** Every feature we cut now gets a Gemini study. Native routes always come first. Claude will send any useful native route as a note. Only if Claude verifies a study showing engine work is the **only** way may Claude direct the lead to build that feature as a small module in **one shared guarded DLL host**. A cut, a study or even verification alone is not that direction for other features. Deep Front stays first.

**Owner via Claude, 19 Dec.** Future engine code must pass the [C/C++ gate](tools/lint/README.md) in #400. No Steam launch option or Proton prefix changes by the lead. This is not permission to start the host.

All [conditional engine fallback guards](ARCHITECTURE.md#conditional-engine-fallback) still apply. No manual installation or profile access, publishing, multiplayer or permission for an AI DLL.

## 19 Dec · campaign first

- Owner via Claude: supersedes “Better AI resumes”. Park it until the end, not cut; preserve [entry evidence](docs/tests/duty.md), finish only an open PR. Keep Deep Front first and choose the cheapest measurable campaign mechanic for [growth](PROGRESS.md) by 20 Dec 07:17 UTC. Superseded 24 Dec: after Deep Front the enemy commander runs side by side with the maps.
- [Faster tests](docs/tests/fast-return.md): list yes/no questions first, log the checked values, script the route with timed checks and a hand fallback, and assess saves and speed. Allow panels to settle without weakening screen checks.
- [Shorter startup](docs/SANITY.md): read the summaries and relevant detail, archive superseded rules and apply the four decision questions.

## 16 Dec 2026 · owner decisions as recorded by Claude (owner's safety net; only Claude edits this section)

- **Priority = campaign experience**, which includes the battles fought inside the campaign.
- **All 8 campaign mechanics are in scope:** hard choices with lasting consequences; multi-turn offensive preparation (shells, mining/tunnelling, reserves); **persistence between battles (headline feature: the devs promised it as a selling point but never explored it)**; seasons and mud; doctrine learned from battle experience; rail logistics and supply; smarter AI (reserves, counter-attacks, no repeated failed attacks); battle variety (raids, holds, breakthroughs, sieges).
- **Deadline extended to 2027-01-01.** Owner trial build 22 Dec evening; feature freeze 29 Dec evening; 30-31 Dec integration and testing.
- **Bourlon woods:** write the woodland directly into the map files with our own tool; fallback = better editor automation. The owner does not hand-paint.
- **Game runs allowed** (owner: "please start the game if you need"). Steam is in offline mode and Steam Cloud is off for this game.
- **No code spaghetti:** clear maintainable architecture, shared helpers and utilities, no disconnected code paths (see ARCHITECTURE.md, docs/SANITY.md).
- **Roles:** the lead manages its workers. Claude is the owner's safety net above the lead (audits, rules, safety), not a worker manager. **Gemini does independent code review** of every worker branch before merge and of the lead's own master commits daily (reviews in ../reviews/).
- **Fresh lead session every day** from written handoff notes (HANDOFF.md), to avoid long-session drift.
- Git: private remote TaliEsch/great-war-v2, pushed automatically. Never publish anything without the owner.

### 16 Dec 2026 (later) · play-testing in the game (recorded by Claude)
- **Agents play-test V2 in the game on this machine** through Steam (offline). Owner: "It's really not a massive issue, messing with my game for now." Campaign play is allowed.
- Use `../real-game-run` (with `--mod`) plus `../game-shot`, `../game-click`, `../game-key`. Run each play-test in a play-test worker, not in the lead chat (owner, 16 Dec: "use a subagent each time to avoid blocking the main chat"). If Astra cannot do it, Claude can hand it to Gemini.
- The separate launcher (`twwf-play`) is **parked** (owner, 16 Dec): real-game-run is the play-test tool; effort goes to the mod.
- **Map scenery (trees, buildings, props) comes after the 22 Dec trial** (owner, 16 Dec). The trial maps may look bare; gameplay and campaign mechanics come first.

## 16 Dec 2026 · owner reopens the 0.7 regional depot test (recorded by lead at owner's request)

[Archived decision](docs/archive/owner-history.md#16-dec-2026--owner-reopens-the-07-regional-depot-test-recorded-by-lead-at-owners-request). No current dispatch.

## 16 Dec 2026 · research investment proposal and balance correction (recorded by lead at owner's request)

- **Queue for design review after persistence and the depot test.** The owner wants a meaningful campaign research decision, not a promise to ship both changes. Compare a buildable regional laboratory earning Research Points (RP), Supply charged to unlock technologies, both as one loop and unchanged play. Claude recommends labs first, then tune unlock costs against their extra points. **Anything shipped must be balanced.** No priority or milestone change.
- Labs should cost Gold, take time, give a small capped benefit and be exposed to capture. On a **1 RP/turn** base, another +1 every turn **doubles** ordinary income; do not call that a small bonus. Consider (1) rescaling base income to 4 and every unlock point cost ×4 for the same underlying pace, then +1 from a lab (25% of base), (2) fractional income only if the engine retains fractions, (3) a shared cap across labs and (4) high cost, front-line siting and loss through capture or damage. Claude favours (1) with elements of (4). Review these together, not as fixed tuning.
- Check AI parity first, including construction and how the AI obtains and spends Supply. Same rules for both sides. Keep campaign research pace close to stock. A tier-scaled unlock price must compete with operations but never take the Supply needed to attack. The stock attack fee is 100. No hidden post-unlock charges, balance by assumption or player-only workaround. See the [design review draft](docs/designs/research.md).

### Later 16 Dec · binding choice: rescale research (option 1)

- The owner chose **integer rescaling**, not a choice still open to review. Use one common factor for base RP income and **every** technology's `UnlockPointCost`, starting RP, one-off and recurring event/technology RP awards (including `BonusResearchPoints` and `GainResearchPoints`), other point amounts and AI research thresholds. Preserve stock research timing without labs for both human and AI. Keep zero costs zero, percentages unchanged and existing unlocks intact.
- Begin measurement around **×4**; the lead chooses the final factor from measured results. Each eligible lab adds **+1 in the new units**, not +1 old RP. Evaluate caps, exposure and costs alongside this; neither fractional production nor an unscaled +1 is a fallback. If scale parity cannot be shown, hold labs. The Supply charge is a separate design question, not automatically approved. Priority and verification requirements above stand.

## Afternoon decisions · 16 Dec 2026 · current schedule and scope

Recorded by the lead at the owner's request. These decisions supersede conflicting dates, plans, worker prompts and earlier notes above. They do not expand runtime permissions.

- **No final deadline.** The 29 Dec feature freeze, 30–31 Dec integration-only window and 1 Jan 2027 deadline no longer bind. Keep the integrated daily build. The **22 Dec evening owner trial** remains a progress checkpoint, not a release deadline; the owner may cancel it.
- **Persistence between battles is the headline and first priority.** P2 (closed before Loaded; no repeat authorized), then the authorized P7 depot test, come first. After those, choose the next two candidates by expected value, subject to the [binding two-mechanic and two-day limits](docs/SANITY.md). No new mechanic starts design until an active one is verified in-game or cut. Reach a real test within two days of starting implementation or shrink to a testable slice or cut. The verified mechanic count must grow at least every two days; Claude flags any stall to the owner.
- **One Supply and research economy.** Explore all five candidates below and balance the retained combination, not five independent additions. A cut is a good outcome when warranted; record a one-line reason for each. These are options to evaluate, not five concurrent designs or promises to ship.
  1. Regional Supply Depot I: test 0.7 fairly, including debit, delay and delivery in one region.
  2. Larger Supply orders: 0.8 has one verified transaction. Compare against stock; decide if the larger order belongs alongside the depot or should be replaced.
  3. Buildable, costly, vulnerable labs: keep the [chosen common RP scale](#later-16-dec--binding-choice-rescale-research-option-1), initially around ×4. Each lab contributes +1 new unit; preserve stock pace without labs and stay close to stock with them.
  4. A Supply cost for unlocking technologies that competes with attacks, without locking the player out of operations.
  5. Frontline upkeep for held land to represent stretched supply lines and slow snowballing. Evaluate Claude's suggestions: small charges on exposed or remote regions, not quiet rear areas; consider `FactionSupplyLineRegionsMap`, local depot relief and a visible pre-attack estimate. Capture should remain rewarding. These are review options, not fixed formulas.
- **Balance is mandatory.** Check `TGWStrategicAI` Supply handling first. Apply the same rules to the AI and player. Test purchases, supply lines and depot benefits against the 100-Supply attack fee, upkeep and research together. Reject campaign stalls, runaway research or one-sided rules. No promotion on a single transaction alone.

## Evening 16 Dec 2026 · Deep Front (sliding battlefield)

- **Flagship persistence, not a third mechanic.** Capturing ground must not mean replaying a reset battlefield once per star. A region should have one deep, continuous battlefield, with overlapping slices corresponding to its capture levels. Show a small, simple first slice. Attacker victories move the next engagement one slice toward the defender's rear/base; defender victories push it back. Captured trenches should become the new front and old no-man's-land the rear. The owner accepts the cost of shifted custom maps if this works.
- Keep both sides and the AI viable. A defender forced onto undug ground needs bonus Supply for new trenches. Investigate surviving upgrades, destruction, digging in over time and stretched Supply lines later, not in the first test. No assumption that stock stars equal battle count or that taking a point transfers its trenches.
- **First gate: one smallest in-game test**, two variants of one map only. Can the second campaign battle on the same front select a different variant because of battle count? Only after success consider **one** full deep region pilot. Do not build a map library first. The old receipt experiment is not a prerequisite. The existing persistence clock and two design slots stand.
- **Do not drop Deep Front if native modding fails.** See [19 Dec](#19-dec--deep-front-engine-condition) for the conditional exception. Record the precise XML/Lua/editor limitation, observed engine behaviour and evidence; distinguish an inconclusive test. Propose the closest feasible native alternative, then park the blocked part for an **end-of-project** engine-level/DLL reconsideration. No DLL work now. The following standing approval supersedes the earlier requirement for a new decision. It does not change the native-first order or authorize work on the fallback now.
- **Standing owner approval, 16 Dec evening:** if the two-slice mod-system test demonstrates the need and the evidence is recorded, the owner approves the Deep Front DLL/engine-level route without another owner decision. At that point the lead builds the guarded install/remove step in the lead-owned runner. Only that guard may place or remove a DLL: backup, verify installation, always remove after the run, never by hand or left installed. Offline single-player only, never multiplayer or published. Re-check after every game update. The same independent review, testing and anti-stall rules apply. No change to permissions for other features or to profile protections.

## Evening 16 Dec 2026 · fair difficulty and better AI

Read the [later clarification](#evening-16-dec-2026--ai-examples-and-research-sequence) first: the behaviours below are examples, not specifications. Both are in V2 scope, queued behind the two active slots. Do not open a third design. AI parity for Deep Front and Supply is already required; it does not authorize a separate AI rewrite.

- **Fair difficulty.** Map each menu label (Trainee, Soldier, etc.) to its actual campaign entry and tactical profile **before changing values**. Check `GameConstants.xml` → `ProgressiveCampaignDifficultyInfo` (VeryEasy through VeryHard, `HumanVsAIDamage`, `AIVsHumanDamage`, `AIMaxHealth`, `AIStrategic*`) and `AI/Difficulty/{Casual,Normal,Hard,Insane}Difficulty.xml` (`TacticalPriceMod`, `BuildTimeMod`, `MaxHealth`). These are leads, not an established mapping.
- Remove or replace AI damage resistance, extra damage and health advantages, including hard-level reductions to player health or increased damage taken. Keep Hard and Very Hard challenging through fair levers: AI Gold, Supply, depot stock, research speed/quality, score, starting units, deployment/unit caps or actions where supported. The AI seeing all player units is acceptable. Keep the change small and testable; the later sequence below puts difficulty last.
- **Better decisions.** Explore TGWAI, AI XML and strategic decisions, not just budgets: use Supply orders and depots, recognize weak fronts and defend prepared regions. Deep Front and Supply rules apply to AI too. Define repeatable before/after campaign turns or skirmish scenarios, measurable outcomes and evidence; distinguish decision quality from resource advantages.
- If the mod surface cannot support a real decision improvement, record the precise evidence and **bring it to Claude first**. The owner is open to an engine-level approach under the same guard, offline, update, testing and review conditions as Deep Front. This is not standing permission to start an AI DLL or to install anything manually.

### Evening follow-up · better opponent, in order

- The owner wants a reason to consolidate newly captured ground, and coordinated attacks rather than unsupported waves. Save the [opponent evidence and ordered brief](docs/research/ai-opponent.md) for admission **after** both active slots. This supersedes suggestions to start with difficulty.
- **0** matched real-game baseline (AI attacks and defends); **1** experiments with counterplay, including before a loss; **2** coordinated, concentrated assaults and follow-up waves, checking smoke availability and weak flanks; **3** threatened-region reinforcement, encirclement response, recovery from losses, weak opportunities and Supply decisions, later Deep Front awareness; **4** fair difficulty, including measured behaviour changes if warranted. Test each step in game against the baseline before advancing. The AI plays by the same rules as the player.

### Evening refinement · counter-attacks (examples, not specifications)

- Example: read both flanks. If the player masses on one side, possible responses include **defend** the threatened side with defensive support, **counter-stroke** across no-man's-land on the exposed opposite flank if the original push can be contained, or **retake** a lost position promptly with artillery support when the push is spent or weak. A player recall to defend the other flank can reopen the first gain; reassess rather than force a sequence.
- Vary choices within fair limits, e.g. a cautious, balanced or aggressive commander and bounded weights. Decisions must be explainable in test logs. Include a deliberately one-sided player push and record whether, when, where and how often each option is chosen. [Design and controls](docs/research/ai-opponent.md#required-over-commitment-comparison). Still queued; no change to active slots.

## Evening 16 Dec 2026 · quality and time budget

- The owner gives V2 **at least a full month**, through at least mid-January 2027. That is a minimum planning horizon, **not** a delivery deadline, freeze or stop date. Work continues until the owner is completely satisfied. Use the time to finish, test and refine a really good mod, not to grow scope faster than verification.
- Keep one integrated build daily and the **22 December 2026 owner trial** as checkpoints. The owner may still cancel the trial. Only independently verified content goes into it.
- [SANITY](docs/SANITY.md) still binds: **two mechanics maximum** in design including implementation and test; verify or cut before admitting another. **Real in-game test within 48 hours** of starting implementation or shrink/cut. **Verified-in-game mechanic count grows at least every 48 hours.** More time does not reset either clock. See the [evidence-led roadmap](PROGRESS.md#roadmap--order-not-deadlines).

## Evening 16 Dec 2026 · living project overview

[PLAN.md](PLAN.md) and [ARCHITECTURE.md](ARCHITECTURE.md) together are the project's main source of truth for the next lead: direction and priorities, then ownership and module boundaries. Record every owner decision and priority change in the plan. Update **both** when the plan or structure changes, in the same work rather than waiting for handoff. The [ledger](PROGRESS.md) remains the evidence and clock record; [HANDOFF.md](HANDOFF.md) is the session-specific queue, not a competing plan.

## Evening 16 Dec 2026 · AI examples and research sequence

This clarification supersedes prescriptive readings of the earlier AI examples. The goal is a **challenging, fair, varied opponent**. Counter-attacks, reading both flanks, defend/counter-stroke/retake and commander temperament are **illustrations**, not required features, fixed thresholds or a mandatory behaviour tree. Experiment, measure in real games and retain what plays best. Difficulty fairness and equal gameplay rules still apply.

**Queued, not now.** See [current priority](#19-dec--campaign-first). Only when the roadmap reaches Better AI, the lead must first start **one dedicated AI research worker**. Require a sourced deep dive on strategy/RTS/wargame AI (utility scoring, HTN/GOAP planning, influence maps, commander/doctrine layers, variety and personalities, difficulty without stat cheats), this game's actual Lua and community evidence, and how to measure AI quality. Deliver a research document with concrete options for this engine. Continue that research alongside implementation, revisiting conclusions with each experiment. The [existing note](docs/research/ai-opponent.md) is input, not a substitute. No worker or new design slot now.

## Evening 16 Dec 2026 · faster tests alongside features

- Tooling consumes no mechanic slot, but still obeys ten busy workers maximum, 6 GB admission, one game via the runner lock, and the same safety/review rules. No change to either anti-stall clock. Prediction, automation and forced outcomes are not proof of normal gameplay.
- **Offline prediction:** extend shared simulation and selector tools to read the actual region, battle-age settings and dated variants, predict in seconds and compare to an in-game confirmation. Keep uncertain inputs explicit.
- **Private TEST package only:** explicit flag, never in daily, trial or real builds. Enforce the separation in `tools/check` and `tools/twwf/package.py`. Shorten a battle by choosing the winning side (stock `killhq.lua` precedent); investigate tier control and shorter turns/routes only where supported. No battle-playing bot.
- **Prepared saves and recorded routes:** use guarded `real-game-run --save-fixture` support. Only lead-owned runner tooling may export/import the one named fixture in private evidence, protecting and restoring original userdata. No direct save access by workers. Use [recorded routes](#17-dec--checked-macro). See the [fixture spec](docs/tests/fast-return.md).

## Evening 16 Dec 2026 · desktop diagnosis and recovery

- The owner permits dispatched play-test workers to inspect full-desktop screenshots, including non-game frames. Study the frame to diagnose a stall (Activities overview, a dialog, another window covering the game). Keep it in private run evidence when it explains the problem; do not discard it blindly. This supersedes older game-only capture/discard instructions. No public sharing or unrelated data collection.

## Evening 16 Dec 2026 · lead owns runner and testing

“The lead should have all permissions to build what it needs.” The lead owns `real-game-run`, `real-game-mod`, `editor-lock`, `game-shot`, `game-click`, `game-key`, `game-focus`, `game-front-check`, `game-markers`, `game-fixture` and **all new test tooling**: fixtures, checkpointed routes, TEST shortcuts and any later authorized DLL guard. Workers may implement under lead direction. Prefer `tools/runner/` for Gemini-reviewed changes. Claude audits and is the safety net, not an implementer. Contact Claude only for an owner-level decision or a real blocker. This supersedes earlier tooling assignments, not the evidence gate for engine work.

[RUNNER-SAFETY.md](../RUNNER-SAFETY.md) under `/home/tali/Tali/AI/GreatWar/` binds every change:

1. Refuse unless Steam is offline. Never change Steam settings, launch options or Cloud; never read credential files.
2. One game or editor at a time using the locks, [17 Dec thermal rule](#17-dec--short-loading-spikes), no idle game left running.
3. Snapshot the profile before every run and restore saves afterwards via `twwf-userdata-guard`; settings and remotecache carry over. Fixtures only through a guarded run.
4. No writes to the game install or Proton prefix outside guarded, verified, logged install and unconditional removal.
5. [Dedicated desktop](#17-dec--dedicated-desktop); account and credential protections remain absolute.
6. Offline single-player only. No multiplayer, publishing, Workshop uploader, spending, logins or secrets in git.
7. TEST shortcuts and fixtures never enter daily, trial or player builds.

## Evening 16 Dec 2026 · build and test more, write less

- One short note per result; at most one design review round, no iterative goldfish drafts. Prefer a small in-game prototype to a paper cut unless clearly impossible. Code PR gates remain mandatory. Fixture/TEST acceleration is first.
- Guard restores saves but retains `Player_settings_*.bin` and `remotecache.vdf`. Next runs report warning, Loaded status and restart separately. Re-enable the correct ZIP in Mod Manager if necessary. Never edit settings files.
- Up to **10 busy workers**, no total limit; keep 6 GB free admission and a single game. Parallelize offline builds and tests.
- Revisit frontline upkeep, labs and Supply-priced unlocks during Better AI when AI thresholds can be matched. Test both buyers rather than assume permanent cuts. Two mechanic slots and clocks unchanged.

## Evening 16 Dec 2026 · evidence and recovery

- TEST builds only: give testers concise text of the relevant live state (owners, Supply, Gold, Will, count/age, raw instance, pending orders, turn/date); screenshots back it up. Unknown is not zero. No private files or gameplay bot.
- Before play, a P worker and separate sceptical evaluator agree a short testable contract. After play the evaluator checks every criterion against original evidence and fails unmet criteria. The lead coordinates, never grades its own testers. Calibrate on P9 and P10. Only evaluators may promote mechanics in `features.json`; derive the PROGRESS count and anti-stall deadline from dated evidence.
- After 20 consecutive game actions without contract progress, stop, write what failed and one change, then change approach if safe. For code/tools reflect after 8 failed attempts on the same problem; after another 8 hand off with notes to a fresh worker. Never override safety stops. Keep rules short for Claude's sanity audit.
- Owner-provided references: Anthropic Engineering, *Harness design for long-running apps* and *Effective harnesses for long-running agents*; TITAN [2509.22170](https://arxiv.org/abs/2509.22170) (owner cites 95% → 72% without state abstraction and 20 actions); Osmani, *Code Agent Orchestra* (eight iterations, about 3% decline with agent-authored instructions). These are practices to test here, not local measurements.

## Evening 16 Dec 2026 · strict automated quality gate

- Scripts, not agent memory: before PR submission run StyLua and Ruff format and automatically commit changes as `style: format`. CI rejects unformatted code. `tools/check` runs strict sandbox luacheck (including line length, complexity, unused arguments/variables/values and shadowing), matching selene, LuaLS `--check` with shared core annotations, Ruff check (E,F,W,I,B,UP,SIM,C90,N,PL,RUF with complexity limit) and symilar. Keep pylint where Ruff does not cover it. Return diagnostics to authors.
- **First priority (19:36), ahead of new work.** One scripted formatting commit, then **one** cleanup worker for all existing violations, aim within a day. No grandfathering. PR precheck rejects new suppressions, deleted tests and config changes unless titled `lint-config`; configs may only tighten. Keep Gemini focused on judgment. Lint is not verification.

## Evening 16 Dec 2026 · automatic quality checks

- `tools/check`: validate mod XML, unique IDs, references to stock or mod definitions and documented Lua engine calls against the private ModTools/API/manual inputs. Keep proprietary inputs private. Hypothesis economy properties: nonnegative Supply, equal costs under identical rules, no resources created by capture, bounded research. Strict vulture and jscpd (Python, Lua, XML) alongside existing checks. No suppressions.
- Nightly only, **report, not PR gate**: incremental mutmut and Lua core mutations on changes since the last run. User timer near 03:00, nice 19, idle I/O, CPUQuota, about two **active** hours maximum, never count waiting. **Correction:** never skip a night. Wait or pause only mutation work for a game/editor lock or Tctl ≥85°C (also pause on invalid sensor), resume on clearance even after morning. Produce a dated report every night and queue overlapping nights; never pause or delay the game. Give a worker a short survivor task list. This lower limit is for the nightly job only.
- Owner declined import-linter or architecture scripts, document size gates and gitleaks. Architecture judgment stays with Gemini.

## Evening 16 Dec 2026 · explain why

Every PR starts with `### Why` and one to three plain-English sentences about the owner goal or problem, never a placeholder. Require `--why` for new and updated PRs, backfill open ones without changing their tips, and put that paragraph first in each squash body. Use the shared `.gitmessage` template for worker commits and teach this in worker dispatch.

## Evening 16 Dec 2026 · lean shared documentation

- Enforce docs in `tools/check` during the single cleanup. Shared Lua exports (V2 core and other shared modules): LuaLS `missing-global-doc`, `missing-local-export-doc`, `incomplete-signature-doc` and checked `---@param`, `---@return`, `---@class` annotations as applicable. Public functions, methods and classes in `tools/twwf`: Ruff missing-docstring D1xx; a one-liner is fine. Internal helpers, tests and harnesses are exempt from documentation requirements by scope, never suppression comments. All ordinary lint still applies.
- [Reviewer](REVIEW.md) flags absent one-line reasons for non-obvious workarounds, engine quirks, sandbox constraints and magic numbers (medium); history and code narration (low); comments contradicting code (high). Explain why, not what.

## 16 Dec 20:40 · public source, protected master

The owner made `TaliEsch/great-war-v2` public so GitHub can enforce **master gate**. No bypass for anyone: every change, including notes, requires a same-repository PR, successful `gemini-review` and `check` on its tip, and a squash merge. No direct master commits, pushes, force-pushes or deletion. Ignore all fork PRs and never merge one. Batch docs, handoffs and briefs on a branch; Markdown-only changes get deterministic precheck approval instead of a code review. No scheduled bulk pushes. This is not permission to publish on the Workshop or share builds, game content, credentials, personal data or private evidence.

## 17 Dec · project read access

The owner approved broad read access for the lead and all Great War worker sessions, including future worktrees. The owner chose a host-wide rule, not project configurations in individual worktrees. No per-evaluator grants needed. Credential files, private keys, service configuration and environment secrets stay excluded. This does not widen task scope or permit manual profile, save, install or Workshop access. Evaluators only read assigned evidence; testers write only their own run folder. Keep originals private.

**17 Dec · after P17 (Claude).** P19/E9 cleared once with the same sealed ×40 and carried settings: only that mod already Loaded on client one, no activation or restart. ×11 stays conditional on a complete route. Acknowledging the game's normal photosensitivity notice with an ordinary game key or click is allowed on either client, as the owner does at launch. This supersedes earlier no-input instructions for that notice only, not any other warning or safety stop.

## 17 Dec · enemy HQ test after P19

[Archived decision](docs/archive/owner-history.md#17-dec--enemy-hq-test-after-p19). No current dispatch.

## 17 Dec · fix and relaunch

Owner via Claude: a failure **before the battle or measured step** (startup, permissions, warning, focus, wrong click route, runner or tester problem) is **not a package or attempt**. Supersedes earlier retry limits for these stops. Lead fixes the cause and relaunches that same package through a P worker the same day without asking. No safety waiver, extra measured attempt or clock reset. Keep the independent contract, use a new evidence folder and confirm cleanup first. Decide routine matters locally under these rules, [SANITY](docs/SANITY.md) and `../RUNNER-SAFETY.md`. Ask Claude only about owner-only matters: publishing, spending, logins, real install writes or a major direction change. None is authorized here.

## 17 Dec · checked macro

Owner via Claude: high priority. Replace the manual-only recorded route with **checked playback** in lead-owned runner tools. Reuse verified steps through splash/ordinary photosensitivity notice, menus, campaign start and known routes up to battle. Compare recorded game views to catch a wrong screen and return unfamiliar steps or the measurement to P. No battle bot.

**17 Dec follow-up:** the photosensitivity notice can dismiss itself. If the frame matches a known later intro or menu, skip the key rather than stopping. List this playback and the enemy HQ test in the [architecture inventory](ARCHITECTURE.md#what-exists-now).

## 17 Dec · dedicated desktop

Owner clarification via Claude, **all agents**: dedicated AI machine, not a personal desktop. Supersedes earlier desktop restrictions including the per-input focus and screenshot requirement in the initial macro request. Desktop clicks, typing, focus recovery and simple replay are allowed. Frame checks detect wrong screens, not permission to click. Keep measurement evidence. Steam stays offline: no credential files, Steam/account settings or logins. Never access credentials, `.env` or keys. No publication or spending. Guarded game access, profile and install boundaries, thermal cutoff, cleanup and worker roles remain.

## 17 Dec · lead autonomy

Owner via Claude: decide locally without waiting for approval except publishing, spending and logins. None is authorized here. Global read and package installation via pip, pipx and npm are enabled. If a permission or tool still blocks work, report the exact denied command once via `~/bin/wa` and work on another ready item. Guarded installs only, no manual profile or Workshop access, unchanged offline and credential boundaries. This does not waive the PR or independent evidence gates.

## 17 Dec · same-size slices and captured trenches

Supersedes narrower readings of [Deep Front](#evening-16-dec-2026--deep-front-sliding-battlefield). Every slice has the **same playable dimensions**. After an attacker victory `[A | B | C] → [C | D | E]`: **only C**, the enemy's former buildable/trench area (about 30–40% of the map), overlaps. It becomes the winner's buildable start. The other side deploys beyond it on wholly new ground. A defending victory slides the front back by the same rule. Recognisable surviving trenches dug in the shared strip must carry over **in the pilot**, not later. A small first fight does not mean a smaller map. [W61](workers/W61-report.md)'s fixed-map build-line shift is only a fallback after evidence demonstrates the precise native limitation under the existing conditional DLL approval. No DLL work now.

## 17 Dec · grade, depth and persistent ground

- Reuse the base game's result grades, movement and capture rules. If the result does not push the front in stock, **stay at the same depth**. The slide above requires an actual push. One slice per native capture level of that region. Taking the last level captures the region normally, not another map or a second capture system.
- The winner starts among the enemy's captured works **as they were**, facing the wrong way. The player must adapt them to use them. No automatic turning, repair or replacement.
- Durable campaign state per region and depth is core to the pilot: both sides’ trenches and works, wire, shell craters and destroyed buildings. Advance from depth 1 to 2 and get pushed back: the original depth-1 trenches and craters must be there again. A fresh map on return, a snapshot in one tactical VM or decorative lookalikes do not qualify.

## 17 Dec · private battle grade tool

[Archived decision](docs/archive/owner-history.md#17-dec--private-battle-grade-tool). No current dispatch.

## 17 Dec · parallel instant victory tests

[Archived decision](docs/archive/owner-history.md#17-dec--parallel-instant-victory-tests). No current dispatch.

## 17 Dec · terminal map authoring

Owner via Claude: start **one worker now**, in parallel as tooling, to decode terrain (TED heights, textures and other layers), regions/buildability, passability (CPD/GPD) and server objects (SOB). Goal: create slices entirely from the terminal. Use private stock maps, the official editor manual and controlled one-change editor diffs. For **each format**, shared Python reader and writer, byte-identical stock round trip, then a deliberate small edit the editor reopens and the game loads. Report separately as each is decoded. No fallback work; owner discussion only after prolonged lack of progress. Later uses: catalogue by region × capture level, real-elevation extensions slice by slice, a no-build middle and balance checks.

**Reproducibility (owner, same day).** Every experiment including inventory, editor change, byte comparison and decoding step must be a committed rerunnable script, not a transcript of manual actions. Prefer one shared `tools/` map-format tool with round-trip tests. Integrate findings in the reader/writer and short README with exact commands. A fresh agent must be able to reproduce everything from this repo and the documented private inputs without chat history. If a step cannot yet be scripted, record the precise manual procedure and why. Never commit private game files.

## 17 Dec · group tools by subject

Standing rule from the owner via Claude: when several tools address one subject, keep them together under a dedicated `tools/<subject>/` folder, not flat or in a catch-all package. All map tooling belongs in `tools/maps/`, including the format readers/writers, map I/O, editor driver and screen helpers, map gate, tests and README contracts. Start new map work there now. Move existing map tools in **one behaviour-preserving refactor PR**, updating imports, tests and documentation together. Field inputs and evidence are not tool implementations.

## 17 Dec · verified mechanics and milestones

Owner decision delegated to Claude. The main count is **finished, player-visible mechanics independently verified in the real game**. Only that count satisfies the two-day growth rule. Under it, [PROGRESS](PROGRESS.md) lists separately verified milestones: evaluator-passed building blocks and test tools, starting with [E10](docs/tests/E10.md)/[E11](docs/tests/E11.md) and [E17](docs/tests/E17.md). Name the next expected mechanic, run and date alongside the deadline. A milestone never changes it. No retrospective promotion.

## 17 Dec · short loading spikes

Owner via Claude: the Ryzen 7 8700G boosts up to its 95°C junction limit. P31 lost the load on a brief 92.625°C sample. Superseding the instantaneous 92°C cutoff: abort on Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds. A cooler reading breaks the interval. Retain peak evidence. Missing, ambiguous or invalid readings still stop the run. No lower admission threshold, cooldown or unchanged retry. This does not change the nightly mutation pause at 85°C. The earlier run-specific boost service is superseded by the [owner’s cap](#17-dec--cpu-boost-cap); agents never change CPU or boost settings and safety must not rely on that service.

## 17 Dec · maps as data

Afternoon SANITY audit: new map work uses shared `tools/maps/mapformat/` readers, writers and operations plus per-map data and recipes under `maps/`, **not** new field-specific Python. As existing per-field scripts are touched, fold those operations into shared tools. Moving field code under another directory name is not consolidation.

[W83 stopped](#18-dec--terrain-smoothing-closed); no parallel consolidation.

**Owner-approved gate update.** Lead owns [SHARED-FOLDERS](tools/maps/SHARED-FOLDERS) (one folder per line, `#` comments); it supersedes the [original defaults](docs/archive/owner-history.md#map-consolidation-assignment). Start with the three existing shared folders. Add a genuine new shared subject in the same PR as its first use, reviewed as code. Except tests and fixtures, new shared files may not be named after a `maps/<name>/` field. [Gemini](REVIEW.md) also checks generic names for hidden field logic.

## 17 Dec · AI research handoff

Owner via Claude: if a model declines or waters down a game-AI task, stop rather than repeatedly rewording it. For permitted game development work, the designated alternate is Gemini, run headless in an isolated scratch directory with a written brief, read-only copies of the minimum inputs and scratch-only output. Review the result through the normal worker and pull-request process; no exceptions to safety, privacy or review rules. Do not delegate a prohibited request to bypass a safeguard.

## 17 Dec · AI pause

[Archived decision](docs/archive/owner-history.md#17-dec--ai-pause). No current dispatch.

## 17 Dec · lead housekeeping

Owner via Claude: check private work before retiring merged lead worktrees; automate retirement in `pr-merge`. Keep [PROGRESS](PROGRESS.md) around 150 lines with the ledger, verified milestones, next mechanic, slots and recent results. Move Days 1–2 to the [archive](docs/archive/PROGRESS-archive.md); drop per-PR line-count and duplicate boilerplate. Keep a linked summary of active rules above the intact history. Review reads the rules from master, not the candidate branch.

## 17 Dec · gameplay before tools

Owner via Claude, effective immediately. Prioritize `mod/` and real play-tests. Idle worker slots are preferable to speculative tooling; the lead keeps pushing gameplay. Start a tooling worker only to unblock a named `mod/` change or a specific failed play-test. Play-test speed and reliability count. At most **one general tooling worker** at a time. Every PR touching `tools/` must name the `mod/` mechanic or failed P-run it unblocks in `--why`. Accuracy, extra regression coverage and nicer abstractions wait for gameplay need.

**Freeze** a tool once its asset loads and plays in-game. Reopen only for a player-visible defect found in play. Map work counts as Deep Front only when producing the next playable slice. Prefer written heights and one recorded editor Save As, not byte-perfect editor internals. This takes precedence over earlier open-ended map investigations and consolidation work.

The 07:30 and rotation `[METER]` reports mod gameplay feat/fix, mod style, tools, docs-only and verified count. Information only, not a quota or a change to the evidence clocks. Batch the rules and housekeeping in one PR.

## 17 Dec · mechanics and Lua studies

Owner via Claude: read the two completed studies as **offline proposals**. Same-turn debit, turn-start upkeep with tooltip and the `AIDefaultPersonalities.xml` wrapper pointer are acceptable. A small player-visible stock fix verified in play may count as a milestone, not as a mechanic. [Past dispatch](docs/archive/owner-history.md#17-dec--mechanics-and-lua-studies) superseded by [current priorities](#19-dec--campaign-first).

## 17 Dec · CPU boost cap

Owner via Claude, corrected: CPU turbo boost is on but capped at 4.8 GHz, enforced by a root service at boot and every 30 seconds. This supersedes switching boost around a run and the brief 4.2 GHz boost-off setting. Expect slower CPU-bound work; no action by the lead or workers. Keep all [thermal safeguards](#17-dec--short-loading-spikes).

## 18 Dec · AI and ground studies released

Owner via Claude after spot-check: supersedes the 17 Dec AI pause and today's temporary hold. The private AI, map and Held Ground studies are available read-only, offline only. Bring what we use into the project through normal PR review. Keep game assets, generated maps and private inputs out of git. A source check, simulation or study's own test suite is not in-game proof. Still only two active mechanics and both 48-hour rules. The [fortification study](#18-dec--fortification-study-queued) arrived separately.

- **Better AI:** [parked until last](#19-dec--campaign-first). Preserve the [entry findings](docs/tests/duty.md) and [offline findings](docs/archive/owner-history.md#ai-dispatch).
- **Deep Front:** stock remains Slice 1. [Crossing measured](docs/tests/E57.md). The first proof was **one** Thionville extension, one Map Editor rebake of navigation, a real battle and units pathing across the join. About 105 regions have offline output; the study's batch report was replaced with a four-front rerun. No batch approval or quality claim.
- **Held Ground:** decide fit before building. Proposal: retain captured points after a non-sweep on the **same** map. Stock calls `Set_Capture_Point_Owning_Team` (`FAR_20x22_MAP_03.lua:2806`); that does not demonstrate memory across battles. The study proposes two infantry only, no tanks, 180 s spawn lockout from simulations. It reports no Lua-only carry across multiple Deep Front slices. Keep default off; no new slot or DLL permission.

## 18 Dec · close immediately on STOP

Claude safety direction after P56 and P64: the runner must end the client itself when the operator stops. Do not wait for the launch time limit or a lead message. Keep all three locks, temperature monitoring, verified closure, mod removal and restoration. No new run before the fix. [Worker protocol](workers/README.md#p-workers-only).

## 18 Dec · terrain smoothing closed

Owner closed W72’s terrain-smoothing tests (#224) unmerged and kept the branch. Not on hold for review. W83 remains stopped under the separate [gameplay-first rule](#17-dec--gameplay-before-tools).

## 18 Dec · tactical entry control

Claude, after the [missing AI marker](docs/tests/E55.md) report: no redesign or unchanged retry. A silent marker cannot tell whether the engine ignored the script or one of the marker's own checks failed. Use one short behavioural test instead. Point only the tactical personality at a file that does nothing. No stock AI import, initializer or checks. Compare German deployment and movement with ordinary play. Keep Thionville separate. Not a player package, policy change or permission for engine work.

## 18 Dec · fortification study queued

Owner via Claude: the private fortification study is now available, read-only and offline. Read the design, strategy research, audit, integration checklist and probes as proposals. The audit found even suggested objects absent from game XML. Its corrections, measurements and rankings still need independent checks and real play. **Nothing starts before M1 passes and the threat-based HQ defence item.** No third slot or clock reset.

The owner wants reproducible but varied layouts: a seeded doctrine per battle, randomness bounded to near-best options, every approach covered and no repeat of the last layout. Merely making a repeat less likely is not enough. Verify the ability to remember that layout before claiming it.

## 18 Dec · M1 engine evidence

Owner via Claude: use the engine's own file records, **not display markers or a DLL**, to establish AI entry. The installed game's `log/` alone is approved for read-only inspection. Never change or delete anything there. The runner must copy the folder into private evidence after each run before another launch and print a short account of loaded mods, V2 opens and alternate resolutions, type files and Lua errors in both instance error logs. No raw logs in git.

P62 opened stock `TGWAI.lua`, not the proposed wrapper. Fix registration first. Check the sample `AdditionalAIScripts` and actual file resolution. Require a new AI script open in the log, then confirm the [empty opponent behaviour](#18-dec--tactical-entry-control). No unchanged personality override or marker test. Keep both mechanic slots and deadlines.

## 18 Dec · M1 entry comparison

Test [all candidate paths together](docs/tests/duty.md) after P62's stock open; [logs first, explicit positive and negative evidence](docs/SANITY.md), no further AI work without proof.

Keep new decisions to one line each with links to detail; [preserve the existing history](#17-dec--lead-housekeeping).
