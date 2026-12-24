# Superseded owner instructions · 15–18 Dec 2026

Historical record only. Follow the [current rules](../../OWNER-DECISIONS.md#active-rules).

## Desktop access

- 2026-12-15: **Fully autonomous.** The owner will not drive any tool. If the Map Editor is GUI-only, we drive it
  ourselves (scripted input + screenshots), preferably in an isolated display (gamescope headless / Xvfb /
  nested session) so the owner's desktop isn't disturbed; the real desktop only as a last resort and never
  while the owner is using it. Or generate the map files directly if the format allows.

## 16 Dec 2026 · supersedes original week deadline

Campaign experience includes the battles it generates. Keep all eight mechanics and maps in scope. [SANITY](../../docs/SANITY.md) applies: trial evening 22 Dec from real-game verified features only; freeze evening 29 Dec; integration, live checks, fixing and guide 30–31 Dec; final 1 Jan 2027. No extension of runtime permissions: short authorized private skirmishes, Steam offline, stop on Steam/auth error. No campaign play or use of real profiles, saves, backup, desktop or subscriptions.

## 16 Dec 2026 · owner reopens the 0.7 regional depot test (recorded by lead at owner's request)

- Persistence remains the headline. After P2's persistence run, the **next play-test** is one fair campaign test of the original tagged 0.7 Supply Depot I experiment. P3 lost focus and P4 stalled on restart; neither reached campaign play or tested depot construction. This specific owner authorization supersedes the earlier cut after those two attempts. Do not restart P4. No general change to package limits.
- The decision worth testing is **where to commit resources while the front can shift**. As in P5, observe one purchase: one region, visible debit, delay and result. No repeat purchases. The lead may retain the depot alongside Supply orders or replace them based on the evidence. This is not approval to ship an unverified feature.

## Parallel tooling

- Build **all three tooling tracks in parallel** with Deep Front and AI research. Aim for tracks 1 and 2 within about two days; their first feature use is the Deep Front return.

## Desktop restrictions

- **Superseded by [dedicated desktop](../../OWNER-DECISIONS.md#17-dec--dedicated-desktop).** No click or key unless a fresh shot shows the actual game in front. A thumbnail is not the foreground game. Outside-game recovery is exclusively through the lead-owned `game-focus` helper. After any recovery check a fresh shot again. No desktop clicks, shortcuts or manual window manipulation. Steam/auth and owner activity remain stop conditions.

## Timed return exception

**17 Dec · timed return clearance (Claude).** The zero-input P15 viewer failure was an infrastructure stop, not one of the two packages. One fresh run with the same sealed ×40 is authorized after viewer checks; one sealed ×11 control only if the route is demonstrated. No new build, clock reset or general retry permission.

## 17 Dec · enemy HQ test after P19

Owner via Claude: **queue, do not start before P19.** Try a separate fast-result TEST method based on the idea behind stock `killhq.lua`, but identify the opposing team and destroy **only its HQ** at battle start. Let the game end the battle and grade it on the normal debrief instead of requesting a winner or guessing the victory tier. The result is unknown until observed. Private TEST build only, never daily, trial or release. No change to the sealed P19 run or its control.

## 17 Dec · private battle grade tool

Owner via Claude: run **one** parallel investigation of a small TEST-only DLL injection to end a battle immediately with a chosen native victory grade. Clocks give holds, not the attacker pushes needed to test the slide. Research Proton loading (including the proposed proxy approach) and engine result entry points first. If practical and safe, one guarded in-game probe. Let the game settle debrief, campaign and front movement; no campaign edits. Report briefly and cut an impractical route. This is a narrow exception for test tooling only, **not** permission to implement the Deep Front or AI fallback now.

Private TEST only. No daily, trial, release or public binary. Only the lead-owned runner may install, with backup, identity checks, verification, logging and unconditional removal on every exit, including failure. Never manually. Steam remains offline and untouched, no client or credential files, no multiplayer. All existing runner, review and independent play-test rules remain.

## 17 Dec · parallel instant victory tests

Owner via Claude supersedes [W67's cut](../../workers/W67-report.md). Treat **17044257 as final**. The owner has permission for private TEST mod tooling. Neither a hypothetical future build breaking startup nor licensing is an objection to this work. Keep exact current-build and file identity checks.

Reopen the [private battle grade tool](#17-dec--private-battle-grade-tool) with **one** worker. Research Proton DLL loading (proxy DLL / `WINEDLLOVERRIDES`, local `../reference-docs/`) and the engine battle-end and result path. Pursue one guarded in-game probe in parallel with the native surrender experiment, not instead of it. The first method independently shown to give a real attacker victory **and** push the front wins. No simultaneous game runs. Same private TEST limits, lead-owned guarded installation and unconditional cleanup, Steam untouched. No gameplay DLL authorization here.

## Map consolidation assignment

**Owner enforcement, 17 Dec via Claude.** PR precheck already rejects new per-map code directories in `tools/maps/`. Original shared defaults: `mapformat`, `editor`, `survey`, `checks`, `shared`, `tests`, `fixtures`. Existing folders may be edited until folded. One worker [W83](../../workers/W83.md) inventories and consolidates `bourlon2`, `cambrai`, `quentin`, `thionville`, `waist_finish`, `woodland`, `historical`, `fields`, `studio` in parallel with play. Script byte comparisons for every map; remove replaced code only after identical results. The daily audit tracks falling total lines in `tools/maps/`, not renames.

## AI study hold

Claude's separate 24-hour offline Gemini study is independent. Do not access it, modify it or depend on its results. The owner will decide whether to share it.

## 17 Dec · AI pause

Owner via Claude: **pause all AI work** pending the independent Gemini study, expected around 18 Dec 16:00 UTC. Finish only the runs and evaluations already under way (Hold versus March). No new AI runs, workers, research or designs. Do not read or depend on the separate study. The expected time is not permission to resume: wait for the owner to decide what to share and what comes next. Focus on the first Deep Front slide (P34) and map work. No new mechanic in place of AI.

## 17 Dec · mechanics and Lua studies

Depot route 1A first, 1B fallback. Start none before the current Deep Front step unless a better next mechanic warrants it. The cap and AI pause stand. Leave AI bugs until the separate AI study and owner decision.

## AI dispatch

- **Better AI resumes.** Adopt threat-based HQ defence as the first intended improvement. **Test entry first**: can `AIDefaultPersonalities.xml` actually load our passive Lua wrappers around both stock AIs? Do not build more AI before that real-game witness. Report failure before redesigning. Claude confirmed the empty-list `avgTarget` in `EventManager.lua:1371` prevents `ADJUST_DEFENSE`, free currency in `PreBattleManager:Supplement` (643–655), and `data.SpottedTargetsOnly or true` in `AbilityManager.lua:168` cannot select false. Source findings, not live effects.


## Finished one-off entries moved from Active rules · 24 Dec 2026

Moved whole and unchanged from OWNER-DECISIONS.md. Historical, not instructions.

- **24 Dec · Claude, 06:26 UTC, lead release.** Gate and switch #619 first while #642 is being repaired. Only the independently checked nine helpers, both games stock, all three locks, rollback and hash read-back. Tester1 plays copy 1 and Tester2 copy 2. Gemini and Claude grade. Keep loading windows quiet and separate. Once loaded, reviews, merges and one-core checks can continue. Use real log facts in replays, give each refusal a reason, and keep good records if one work is unreadable. After Deep Front: maps and the enemy commander side by side, then other campaign features, then the full play-through.

- **24 Dec · Claude, 03:09 UTC.** G6 closed Meaux. G7 was a deployment look at Metz. At 03:43 UTC Claude left both joins open: get a view on the next relevant visit, no dedicated run. No walking orders. No further maps before 26 Dec. Keep the player return first.

- **23 Dec · Claude, 22:20, 22:53 and 22:57 UTC.** No P212 retry. [P211](../../docs/tests/holdline.md) checks the missing live and closing readings. Correct a full reset of the paid work once at Begin. Continue observing on refusal. Stop on a partial heal, changed site or lost garrison. G3b small maps accepted. Read crater poses later, not on creation. No G3c. Check soldiers in a crater alongside G4 unless the campaign shows the marks first.

- **23 Dec · Claude, 20:49, 21:25 and 21:43 UTC.** [P212](../../docs/tests/occupation.md) replaces P210 after the post-sale stop. Same question, limits and launch order. After P211 teardown, retire spent test controls first. G3 ground and roads accepted by eye on both maps. Judge battle craters and the small maps separately. No change to the five-milestone count.

- **23 Dec · Claude, 17:36 UTC.** One ordinary campaign, no separate start rehearsal. If the isolated start has landed, prove it in this campaign with copy 2 at the menu. Otherwise do not wait: use the existing order, copy 1 first. No simultaneous loads.

- **22 Dec · Claude, 07:20 UTC.** Startup comparison postponed. One [P126b](../../workers/P126-contract.md#p126b--second-layer-only) recovery on identical bytes. No credit with doubled dialogs. The original Soissons route for the TEST surrender offer was superseded at 07:56. Normal settlement, no combat, AI or balance credit. Gemini may develop a generic read-only single-site placement check offline. Review against the four exceptions. No game slot until upkeep is through.
