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
