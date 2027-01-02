# V2 plan · 2 January 2027

> **[Active rules](OWNER-DECISIONS.md#active-rules).** Lead owns campaign rules, map/village/editor work, settings UI, runners and private trials. Gemini owns DLL/engine work and battle AI. One Prep chat clears both copies separately; never let the packer clear their own kit. Only testers launch, each with a fresh lead single-use GO. Claude is Coordinator and auditor. No manual installation or publication.

**Make a campaign feel like a fight for ground, not the same reset battle for each star.** Read with [ARCHITECTURE.md](ARCHITECTURE.md) (update both when plan or structure changes). [OWNER-DECISIONS.md](OWNER-DECISIONS.md) and [docs/SANITY.md](docs/SANITY.md) bind; [PROGRESS.md](PROGRESS.md) owns dated proof, counts and open debt; [HANDOFF.md](HANDOFF.md) owns the live queue. Finished trials, past runs and retired notes are preserved verbatim in [docs/archive/PLAN-2027-01-02.md](docs/archive/PLAN-2027-01-02.md) (and earlier in [docs/archive/PLAN-dec28.md](docs/archive/PLAN-dec28.md)).

## What comes next

**New development first.** Deep Front (5/5 milestones, verified E218) and the original six Enemy Commander stages (E232) are complete; all 248/248 custom maps are saved and backed up. Give both testers work that advances new development; check older items only when a tester would otherwise be idle.

### Better AI and fair difficulty

1. **Wholesale battle AI replacement (top priority).** Per Tali (2 Jan 12:10 UTC: “We should replace the base games battle AI wholesale imo”), replace stock tactical AI in normal battles with `AI/Commander/` + `engine/ai_hooks.cpp` (Historical Battles, tutorials and campaign AI stay untouched for now). Keep the old `V2_BestAI_Tactical.lua` for breakage fixes only until the replacement passes play and is approved, then remove it.
2. **Sedan openings (`P322a` / `P323a`, deployment check).** Go to play on [both Sedan openings](docs/tests/enemy-commander.md#sedan-openings--p322a-and-p323a) (no saves/loads) once the matched simulation fields both armies in legal trenches without Lua errors; this is a deployment check, not a gate on closing all stock leaks. Record remaining stock activity (log active counter totals including 0) with no blocking or AI hooks in these kits; freeze after Evade’s pre-Sedan PR or 14:00 UTC on merged command, with Prep’s independent dated prediction first. Keep River attack (`P316a`) on hold until deployment and defence hold.
3. **14 battle AI requirements & simulator parity.** Before replacing any stock step, document its duties and engine calls and test none are silently dropped; measure stray orders before blocking; give each new part an off switch; repeat the same battles after each merge. Enforce shared-Supply pre-Begin deployment straight into trenches, real entrances/delays, and one digging planner covering line ends and angled reserves. Prep alone grades the [14 requirements](docs/tests/enemy-commander.md#battle-ai-requirements) (1–5 before opponent comparisons, then 7–8, then the rest); judge by battle result first, treating single numbers as clues.
4. **Own emergency mode & order firewall.** Build our own simple, isolated emergency mode (man trenches, hold, shoot, buy infantry, keep attacks moving; fair sight; faulty parts switch only themselves off) to replace hand-back to stock once proven in a real battle (stock hand-back stays last resort until then). Switch the `ai_hooks.cpp` order firewall from log-only to blocking stock orders for AI companies once a real battle log proves none of our orders would be blocked.
5. **Difficulty overrides, specialists & Over the Top.** Keep full-strength AI across all difficulties with stock bonuses as presets overridable in `Options → Mods` (extra Supply and vision default off). Verify Elite infantry health/damage removal on the next ordinary Allied attack from Verdun (first prove Elite gave a bonus, then toggle Off/Fair and compare fresh soldiers). Keep Over the Top strictly optional inside the single normal mod (positive runtime detection, preserve 42 AI / 32 player limits, never merge `w/ott-compat`).
6. **Campaign AI (held until battle AI completes).** Adopt the new campaign commander only after the battle AI is finished and the independent campaign review passes; revisit frontline upkeep, integer-scaled research labs and Supply unlock costs alongside matching AI thresholds then. Translations remain on hold.

### Villages, scenery and battle scars

1. **Villages across the 248 fields (two steady sandboxed editor lanes A 13+14 and B 11+12).** Consider all 248 fields — add a village only where it fits without squeezing, modelled on comparable stock villages/roads (check footprints, approaches and capture space). Lane B yields after its current field only if a before-Sedan check waits for cores. Review layouts and pictures before adoption, rebake changed navigation, pack the 500 binary SOB files last and back up off-machine. Check offline (pairs, routes, entrances, backups, package); no second dedicated campaign start after scenery is in (`P324a` was the only dedicated 248-field start) — view scenery in battles already needed for other work.
2. **Full scenery pass.** After planned village work, review houses, farmyards, fences, hedgerows, streets, agricultural textures and roadside props together across adjoining shared strips.
3. **Battle scars & in-battle remains.** Extend `ScarBook` + `client_scars.cpp` from private proof to returning campaign fields (shade 2; shapes A heaviest shelling, B former trenches, C edges, D ordinary fighting; shared-strip carry-over; ageing across quiet months without double-ageing on reload; dry-ground filter off waterways). Keep approved flat fallen-soldier groups and weathered brown-oak crosses/mounds (turned 90°, parallel, behind own trenches or cleared former no man’s land); check the revised damaged gun in an already planned kit. Check fallen-infantry lifetime under `TGWV2.Remains` incidentally in ordinary play.

### DirectX 12 graphics & UI

1. **DX12 pipeline (`engine/graphics/`).** Keep Neutral daylight (C) as default and Warm (B) as option under `Options → Mods` (live switch, no restart, keep out of campaign builds until ready). Close open visual items incidentally: investigate missing shadow-mask shader from `P254d`, verify Warm daylight contact shadows, and verify camera motion vectors on textured ground (still → pan → stop) before adding signed NVIDIA DLSS / AMD FSR vendor binaries (FSR fallback, no frame generation; show Claude filenames/versions/licences first). Plan a higher-quality RTX 5080 tier above the GTX 1660 SUPER minimum.
2. **UI & presentation.** Keep `Options → Mods` in the player build and `DLL MODS` out of player builds until signed-installer release. Keep the intro film parked until Tali reopens it (loading screens, music, turn-1 note and credits continue separately; no AI-generated media, no dead/wounded/carried figures).

### Incidental checks & final full campaign

- **Observe during ordinary play (no dedicated runs):**
  - Campaign ground effects: first winter crossing and spring thaw; painted cover bonus and rain+mud together.
  - Campaign choices & fixes: Bread for Amiens, scouting, wet-ground airfields, Volunteers, Field Trials, German final objectives, Allied Belgian-loss / Stolen Marks / turn-43 Buying Happiness rules, and `4/4` held-flag notice or surviving away flags on cease-fire when they arise.
  - Private small trials (keep separate from player build until approved): Legion Sappers (already passed `P242a`, keep fix), winter fog tooltip on an ordinary winter turn, trench shock, rain showers, Indian gun crews.
- **Final end-of-project gates (only after all mechanics finish):**
  - Sample-only map play-testing (one per map size and distinct terrain, a few full battles) — never test all 248 maps individually.
  - One unscripted full campaign at the very end, after **all** mechanics are finished (plus checking one earlier-player-version save override cleanly). Player release stays on hold until verified and cleared by Tali.

## Queue · not authorized to start

- No new difficulty scales or edits to stock presets beyond the `Options → Mods` overrides.
- Unit experience, additional crises (e.g. Australian ballot), `orders` ("Keep one open"), and translations wait until after the active work above.
- Cut items (Depot 0.7/1A/1B/N1, Ration Sidings, Siege Trains, Reserve Trains, XML-only ×4 labs, Supply unlock fee) stay closed unless revisited with campaign AI.

## Standing process references

- **Governance, safety & PRs:** [OWNER-DECISIONS.md](OWNER-DECISIONS.md#active-rules), [docs/SANITY.md](docs/SANITY.md), [docs/rules/merge.md](docs/rules/merge.md), [docs/rules/run-game-test.md](docs/rules/run-game-test.md), [docs/rules/rotation.md](docs/rules/rotation.md).
- **Build, runner & quality architecture:** [ARCHITECTURE.md](ARCHITECTURE.md#build-and-play-boundary), [runner ownership](ARCHITECTURE.md#runner-ownership-and-migration), [automated quality gate](ARCHITECTURE.md#automated-quality-gate).
- **Evidence, counts & open debt:** [PROGRESS.md](PROGRESS.md#roadmap--order-not-deadlines).
