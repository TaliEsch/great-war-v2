# Brief: extending The Great War: Western Front (Petroglyph/Frontier, Steam app 2109370)

Owner (2026-12-15): the game had great potential but development stopped. After a few battles you've seen it
all; it feels bland. Long-term goal: extend it with mods/code so it gets depth and variety, **following the
game's existing balance and feel**. This is a large, multi-phase project. This first job is research and
strategy only. **Do not build mods yet.**

## Hard rules
- Game install (Steam, read-only for you): `~/.steam/debian-installation/steamapps/common/` (find the folder).
  For any experiment, copy it to `work/game` and use that copy. Never touch the owner's real install, saves,
  profiles, settings or Workshop subscriptions. Don't launch the game in this phase unless you really need a
  runtime fact; if you do, use the private copy, stop the local llama (Inkling) first, leave Qwen on, and
  don't run it while the owner is playing.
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
