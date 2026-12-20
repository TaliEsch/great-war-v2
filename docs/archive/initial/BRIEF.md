# Brief: extending The Great War: Western Front (Petroglyph/Frontier, Steam app 2109370)

> **Archived initial brief (15 Dec 2026).** Moved out of repo root in Batch 1; its restrictions, deadlines and package caps are superseded by [OWNER-DECISIONS.md](../../../OWNER-DECISIONS.md#active-rules), [PLAN.md](../../../PLAN.md), and [docs/SANITY.md](../../SANITY.md).

Historical brief. [Current owner decisions](../../../OWNER-DECISIONS.md) and [SANITY](../../SANITY.md) supersede its dates and restrictions on starting work.

Owner (2026-12-15): the game had great potential but development stopped. After a few battles you've seen it
all; it feels bland. Long-term goal: extend it with mods/code so it gets depth and variety, **following the
game's existing balance and feel**. This is a large, multi-phase project. This first job is research and
strategy only. **Do not build mods yet.**

## Hard rules
- Game install (Steam, read-only for you): `~/.steam/debian-installation/steamapps/common/` (find the folder).
  For editor experiments, copy it to `work/game` and use that copy. Play-tests in the game itself are
  owner-approved: use `../real-game-run` as described in AGENTS.md (play-testing). Don't edit the install,
  Steam settings or Workshop subscriptions by hand.
- Nothing is published or uploaded. No spending. Private only; the owner decides on any release.
- Read the game's EULA/Frontier's modding terms you can find and summarise what they allow
  (modding, reverse-engineering, sharing). Single-player only; never touch multiplayer/anti-cheat.
- Ship nothing from the game in git (no game DLLs/assets). Notes, scripts and our own code only.

## Phase 1: what is possible (report: `docs/01-modding-map.md`)
1. Engine and runtime: Unity Mono vs IL2CPP, version, Proton/Windows-only build, managed assemblies.
2. Official mod support: any SDK, Workshop, mod folder, data files (XML/JSON/Lua/ScriptableObjects/asset
   bundles), what each controls (units, tech, campaign, AI, maps, events, UI text).
3. Existing community work: Nexus, Steam Workshop, forums, Reddit, Discord mentions, GitHub. What's been done,
   what tools exist, what failed.
4. Code injection route if data modding is thin: BepInEx 5/6 (+Harmony) or MelonLoader for Unity; under
   Proton, the winhttp/doorstop override. Prove feasibility on paper (and at most a hello-world log line in the
   private copy).
5. Map the main game systems in code: campaign layer (strategic map, resources, research, events, AI turns),
   battle layer (units, morale, artillery, trenches, weather, AI), save format. Where are the hooks?

## Phase 2: why it's bland, and what would fix it (report: `docs/02-design-strategy.md`)
- Collect player and critic complaints/wishes (Steam reviews, Reddit, forums, reviews) with links, grouped and
  counted. Keep quotes short.
- Look at what makes comparable games replayable (e.g. Total War, Hearts of Iron, Unity of Command, Darkest
  Hour, Gates of Hell), and which ideas fit this game's existing systems and WW1 history.
- Propose a ranked roadmap of improvements: for each, the player problem it fixes, the system it touches,
  data-only vs code, effort (S/M/L), risk to balance, and how to test it. Favour changes that add variety and
  decisions while respecting existing balance numbers. Mark the 3 best first steps.

## Done means
Both docs written with sources, plus a short summary reply: engine/route verdict, top problems, top 3 first
steps, open questions for the owner. Commit. Use Qwen explore for bulk reading where useful.

## Phase 3 (owner, 2026-12-15): EGM strategy
Owner: Total War is great inspiration, but look wider too. Really explore what's possible, and use the EGM
(Elephant-Goldfish Model) skills and workflow to draft a clear strategy.
- EGM bundle (read-only, allowed): `/home/tali/egm-opencode/bundle/` (skills/egm-brainstorm, egm-draft,
  egm-review, egm-resolve; personas in agents/ and skills/*/agents/; standards in resources/).
- Flow: egm-brainstorm (on Phase 1+2 findings: write `docs/egm/concepts_brief.md`) → egm-draft (the strategy
  design: `docs/designs/strategy.md`) → goldfish review → egm-resolve.
- Inspiration: survey widely, not just Total War: grand strategy (HoI, Darkest Hour, Victoria, EU), operational
  (Unity of Command, Panzer Corps, Decisive Campaigns, Strategic Command WW1), WW1-specific (Verdun/Tannenberg,
  Battlefield 1 campaign ideas, board wargames like Paths of Glory), tactics (Gates of Hell, Close Combat),
  roguelite/replayability systems (XCOM, Battle Brothers, FTL). For each idea: what makes it replayable and
  whether it fits this game's systems and WW1 history.
- **Goldfish reviews:** your agent can't spawn fresh-context subagents, so do NOT self-review. When EGM calls for
  goldfish (brainstorm lenses like zoom_out / inventive_catalyst, draft reviewers like comprehension /
  design_critic / implementation_readiness / structural), write each exact prompt to
  `docs/egm/goldfish/<persona>.prompt.md` (tell it which persona file and which docs to read), commit, and reply
  "[GOLDFISH READY] <list>". Claude runs each in a fresh session and saves `docs/egm/goldfish/<persona>.report.md`,
  then tells you to continue.
- Clarifying questions for the owner: put them in `docs/egm/questions.md` and reply; Claude answers or asks the owner.
- Done: approved-ready `docs/designs/strategy.md` with a phased roadmap (data-only first, then code), first 3
  steps, risks, how each step is tested. Still no mod building.

## Phase 4 (owner, 2026-12-15): build it. Approved, "do all that and more"
The owner approved the battle-first strategy (docs/designs/strategy.md) and widened it: **research and create
new maps and new features.** **Stretch goal: working fortress maps like in real life** (e.g. Verdun's
Douaumont/Vaux and the ring forts, Liège/Namur, Maubeuge, Antwerp, Belfort: real layouts with casemates,
turrets, glacis, ditches, interval works, wire, and assault/siege mechanics that make them play differently).
Also: **find what the devs had planned before work stopped** (roadmaps, dev diaries, patch notes, Frontier
announcements, datamined/disabled/unfinished content in the shipped files) and implement what we now can.

### How
- **Dev plans first:** write `docs/04-dev-plans.md`: each planned/teased/unfinished item, the source, what
  exists in the files, and whether we can build it now (data / Lua / map editor / not possible).
- **Per feature, EGM:** egm-lite for small data changes; full EGM (draft, goldfish via Claude, resolve) for
  big ones (new objective types, AI behaviour, fortress maps). Designs in `docs/designs/`, then PLAN.md tasks.
  Claude approves designs for the owner; anything that changes the owner's own install, or any release,
  needs the owner.
- **Maps:** use the official Map Editor (`Public_PGTerrainEditor64.exe` / in-game Mod Manager) and the Map
  Editor manual. Find out whether maps can be authored or edited as files (scriptable) or only in the GUI. If
  GUI-only, say so and propose how (scripts, generated files, or a guided session with the owner).
- **Testing:** play-test in the game via `../real-game-run --mod <zip>` from a play-test worker (AGENTS.md,
  owner 2026-12-16); the editor keeps using the private copy and prefix. Don't copy files into the game install
  or its prefix by hand. Leave Qwen on. Log proof (game logs/screenshots).
- **Balance:** keep the existing balance numbers unless the design says why; each feature needs a test that
  it adds a decision, not just novelty.
- Order: dev plans → first battle-variety feature (new objective type) end-to-end in a private test → more
  objective types/layouts/AI → new maps → fortress maps (stretch). Commit each working feature. Our mod is
  one private mod folder (`mod/`), no game files in git.
- Report to Claude at each finished feature or blocker (one short summary). Nothing published.

## GOAL (owner, 2026-12-15): "The Great War V2" mod in one week, deadline 2026-12-22
Owner: "Implement all they had planned yourself. You have a week to make the Great War V2 Mod."
- Working name: **The Great War V2** (private mod folder `mod/`). Nothing published; the owner decides.
- Scope, in priority order:
  1. **Everything the developers had planned** (docs/04-dev-plans.md): implement each item ourselves where
     the data/Lua/map tools allow; for anything impossible, record why.
  2. The battle-variety features from the approved strategy (new objective types, layouts, AI behaviour).
  3. New maps; stretch: real fortress maps.
- Work continuously; keep a dated `PROGRESS.md` (done / in progress / next / blocked) updated after every
  feature. Each feature must load and work in a private test game before it counts as done.
- Time-box: if something blocks you more than ~2 hours, record it, move to the next item, come back later.
- Daily target: at least one tested feature committed per day. By 2026-12-21 evening: a complete, tested
  V2 mod build in `mod/`, an install guide, a feature list and known issues, ready for the owner to try.
- Use EGM-lite for most features to keep pace; full EGM (goldfish via Claude) only for the big ones
  (fortress maps, AI changes).

## Autonomy and research standard (owner, 2026-12-15)
- **Completely autonomous**: no owner help with tools. Map Editor GUI-only? Automate it yourself (xdotool /
  ydotool + screenshots) in an isolated display (try gamescope headless or Xvfb with the private Proton
  prefix; nested session if needed). Game play-tests on the real desktop via
  real-game-run are owner-approved; for other desktop automation ask Claude first.
- **Well researched**: every feature and map gets a short research note with sources (period trench maps,
  IGN/Carte de l'état-major, British/French/German official histories, battlefield guides, fort plans).
  Maps: real terrain and regional fit; balanced and interesting, with choices for both sides, no single
  dominant route; tested vs. the AI from both sides; record the balance test results.

## Parallel work (owner, 2026-12-15): optimise for the week
You are the **lead**. Your own subagent is only Qwen explore (local, one at a time), so parallel cloud workers
are started by Claude as separate Astra sessions, each in its own git worktree.
- Split the remaining work into **up to 3 independent work packages** at a time (e.g. W1 historical/map
  research and map building, W2 new objective types + Lua, W3 Map Editor automation / dev-plan items). Write
  each in `workers/<id>.md`: goal, files it owns (no overlap), done-check, research standard, report format.
  Reply `[WORKERS READY] <ids>`; Claude creates worktrees `../twwf-wt-<id>` on branch `w/<id>` and starts a
  fresh session per package.
- Workers commit on their branch and finish with a report in `workers/<id>-report.md`. You review and merge
  into main, resolve conflicts, keep PROGRESS.md and the mod coherent (one `mod/`).
- **One game/editor instance at a time** across all sessions: every launch goes through
  `flock /home/tali/Tali/AI/GreatWar/game.lock <command>`, private prefix only. Keep tests short.
- Keep doing lead-only work (integration, balance tests, EGM reviews) while workers run.

## Testing speed (owner, 2026-12-15): don't waste time on real in-game tests
A real battle can take an hour. Build our own tools to test in seconds; use the real game only as a short
final smoke test (mod loads, map/objective appears, no script errors; minutes, not hours).
Build these early (a worker package of its own if useful), in `tools/`:
1. **Map analyser:** reads map/editor data and computes balance metrics per side: path distances
   spawn→objectives, chokepoints, cover/elevation/line-of-sight advantage, objective reachability, symmetry
   score, artillery coverage. Flags dominant routes. Runs in seconds; becomes the balance gate for maps.
2. **Battle/campaign simulator:** a fast model built from the game's own data (unit/weapon stats in XML) and
   its own resolution logic (auto-resolve / simulated results, morale, Will rules from the Lua/XML). Run
   thousands of seeded AI-vs-AI or scripted-policy battles per feature to measure win rates, casualty ratios,
   decision diversity (does the best choice change between situations?). Calibrate it against the game's own
   auto-resolve results and one or two short real runs; state its error.
3. **Lua harness:** run the shipped and our Lua (AI, objectives, events) in a standalone Lua interpreter with
   stubbed engine APIs, for unit tests and to replay AI decisions fast.
4. If the engine can run battles headless or at maximum speed (server process, AI vs AI, no rendering),
   measure that too as a slower but authoritative check.
"Tested against the AI from both sides" = simulator + analyser results, plus a short real smoke test.
Record calibration and results in docs/tests/.
