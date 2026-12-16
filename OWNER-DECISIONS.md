# Owner decisions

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
- 2026-12-15: **Fully autonomous.** The owner will not drive any tool. If the Map Editor is GUI-only, we drive it
  ourselves (scripted input + screenshots), preferably in an isolated display (gamescope headless / Xvfb /
  nested session) so the owner's desktop isn't disturbed; the real desktop only as a last resort and never
  while the owner is using it. Or generate the map files directly if the format allows.
- 2026-12-15: **Everything well researched.** Maps must be historically grounded (real terrain, rivers,
  woods, villages, rail, elevation, trench lines and forts from period maps/sources), fit their region, and be
  **balanced and interesting** (both sides get real choices; no dominant route; tested from both sides and
  vs. the AI). Cite sources per map and feature in docs/.
- 2026-12-15: If OpenAI/Astra usage runs low before the deadline, Claude moves work packages to Gemini (agy) so the week isn't lost. Keep work packages self-contained (workers/<id>.md) so any agent can pick them up.

## 16 Dec 2026 · supersedes original week deadline

Campaign experience includes the battles it generates. Keep all eight mechanics and maps in scope. [SANITY](docs/SANITY.md) applies: trial evening 22 Dec from real-game verified features only; freeze evening 29 Dec; integration, live checks, fixing and guide 30–31 Dec; final 1 Jan 2027. No extension of runtime permissions: short authorized private skirmishes, Steam offline, stop on Steam/auth error. No campaign play or use of real profiles, saves, backup, desktop or subscriptions.

## 16 Dec 2026 · owner decisions as recorded by Claude (owner's safety net; only Claude edits this section)

- **Priority = campaign experience**, which includes the battles fought inside the campaign.
- **All 8 campaign mechanics are in scope:** hard choices with lasting consequences; multi-turn offensive preparation (shells, mining/tunnelling, reserves); **persistence between battles (headline feature: the devs promised it as a selling point but never explored it)**; seasons and mud; doctrine learned from battle experience; rail logistics and supply; smarter AI (reserves, counter-attacks, no repeated failed attacks); battle variety (raids, holds, breakthroughs, sieges).
- **Deadline extended to 2027-01-01.** Owner trial build 22 Dec evening; feature freeze 29 Dec evening; 30-31 Dec integration and testing.
- **Bourlon woods:** write the woodland directly into the map files with our own tool; fallback = better editor automation. The owner does not hand-paint.
- **Real game runs allowed** on the private copy only (owner: "please start the game if you need"). The owner's Steam Cloud is OFF for this game (saves backed up in ../owner-cloud-backup-2026-12-16); Steam is in offline mode.
- **No code spaghetti:** clear maintainable architecture, shared helpers and utilities, no disconnected code paths (see ARCHITECTURE.md, docs/SANITY.md).
- **Roles:** the lead manages its workers. Claude is the owner's safety net above the lead (audits, rules, safety), not a worker manager. **Gemini does independent code review** of every worker branch before merge and of the lead's own master commits daily (reviews in ../reviews/).
- **Fresh lead session every day** from written handoff notes (HANDOFF.md), to avoid long-session drift.
- Git: private remote TaliEsch/great-war-v2, pushed automatically. Never publish anything without the owner.

### 16 Dec 2026 (later) · real game (recorded by Claude)
- **Play-tests run in the owner's real copy of the game** through Steam (offline, Steam Cloud off). This supersedes "private copy only" for game runs. Owner: "It's really not a massive issue, messing with my game for now." Campaign play is allowed.
- Use only `../real-game-run` (and its `--mod` option); its guards snapshot and restore the owner's saves. Backups: `../owner-real-backup-2026-12-16`, `../owner-cloud-backup-2026-12-16`.
- A separately built launcher (`twwf-play`) replaces it after Claude's review.
