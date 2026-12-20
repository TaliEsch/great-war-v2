# Great War V2 · Documentation Atlas

Start here. One canonical file per question (built 19 Dec from 914 Markdown files; Steam build `17044257`; dates refreshed from git on merge).
See [`docs/STALE.md`](docs/STALE.md) for contradicting docs, duplicates and broken links.

## 1 · Owner rules & governance

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What rules bind every session and PR? | [AGENTS.md](AGENTS.md) | Daily loop, worker dispatch, PR gate, strict lint, stock KB pointer. | 2026-12-19 |
| What has the owner decided (current & history)? | [OWNER-DECISIONS.md](OWNER-DECISIONS.md#active-rules) | Active rules summary at top; chronological owner/Claude decisions below. | 2026-12-20 |
| What counts as DONE and what checks bind? | [docs/SANITY.md](docs/SANITY.md) | 12 binding rules: real-game E-verification, 48h clocks, 2-slot cap, safety. | 2026-12-19 |
| What does Gemini check during PR review? | [REVIEW.md](REVIEW.md) | Severity rubric (safety, honesty, architecture, contracts, comments). | 2026-12-17 |
| What licence covers our code vs game files? | [NOTICE.md](NOTICE.md) | MPL-2.0 scope for V2 code/data; excludes game files and publishing. | 2026-12-19 |

## 2 · Plan, progress & handoff

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What are the priorities, active slots & cuts? | [PLAN.md](PLAN.md) | Living roadmap: Deep Front on the DLL route (slot 1), slot 2 open, Better AI parked. | 2026-12-20 |
| What is verified, what failed, when are clocks due? | [PROGRESS.md](PROGRESS.md) | Feature ledger, verified milestones, latest P/E results, known debt. | 2026-12-20 |
| Which mechanics are officially verified? | [features.json](features.json) | Machine-readable ledger (6 verified mechanics on 20 Dec, growth clock). | 2026-12-20 |
| What is in flight and which ZIPs are pinned? | [HANDOFF.md](HANDOFF.md) | Live session queue, operational SHA-256 pins, launch risks/gotchas. | 2026-12-20 |
| Was a trial scheduled? | [20 Dec ruling](OWNER-DECISIONS.md#20-dec--owner-rulings-afternoon) | Cancelled. [General 0.13](docs/TRIAL.md) is the archived candidate. Daily checks continue. | 2026-12-20 |

## 3 · Architecture & V2 runtime

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| How are VMs, Lua Core, tools & guards structured? | [ARCHITECTURE.md](ARCHITECTURE.md) | System overview, feature boundaries, tool ownership, check env, DLL guards. | 2026-12-20 |
| What is the `V2/` Lua Core & Hooks contract? | [mod/Data/luaversions/current/lua/V2/README.md](mod/Data/luaversions/current/lua/V2/README.md) | Interface, invariants and side effects for Core, Store, Hooks, Reserve. | 2026-12-18 |
| How do pure mechanic reducers plug into Core? | [mod/Data/luaversions/current/lua/V2/Mechanics/README.md](mod/Data/luaversions/current/lua/V2/Mechanics/README.md) | `{id,version,events,valid,step}` contract for all 8 mechanic modules. | 2026-12-19 |
| How do `MapScripts/` entries wrap stock scripts? | [mod/Data/luaversions/current/lua/MapScripts/README.md](mod/Data/luaversions/current/lua/MapScripts/README.md) | Engine entry adapters: Handover, FrontA/B, Campaign observer, Skirmishes. | 2026-12-18 |
| Which XML overlays & TSV text files exist? | [mod/Data/XML/README.md](mod/Data/XML/README.md) | Registration rules and invariants for all V2 XML and TEST overlays. | 2026-12-20 |

## 4 · Mechanics (active, verified, deferred & cut)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| Overview of all 8 campaign mechanics & economy? | [docs/designs/campaign-v2.md](docs/designs/campaign-v2.md) | Ranked backlog, merge contract, shared economy test, strategic adapters. | 2026-12-19 |
| Battle variety · how does Relief in Place work? | [docs/RELIEF.md](docs/RELIEF.md) | Verified (E47) 0.12 HQ handover rule, UI states, limits & build command. | 2026-12-18 |
| Battle variety · why was "Keep one open" parked? | [docs/designs/orders.md](docs/designs/orders.md) | Returning-front defence order design and offline reducer (`orders.lua`). | 2026-12-16 |
| Offensive prep · how does Second Section work? | [docs/tests/intel.md](docs/tests/intel.md) | Verified (E83) espionage cap (1→2 via tech) & Agent Housing note. | 2026-12-19 |
| Seasons & mud · how do waterlogged airfields work? | [docs/tests/rain.md](docs/tests/rain.md) | Verified (E74) rain-blocks-Airfield-I rule; weather-clear test deferred. | 2026-12-19 |
| Lessons & doctrine · what is Field Trials? | [docs/tests/trials.md](docs/tests/trials.md) | Verified (E89): deploy 2 regular companies → +1 RP on settlement. | 2026-12-20 |
| Home Front · what is the deferred pilot design? | [docs/designs/crises.md](docs/designs/crises.md) | Deferred Allied hard-choice design (`crises.lua`); Amiens pilot queued. | 2026-12-16 |
| Rail logistics · what are Volunteer railheads? | [docs/tests/railheads.md](docs/tests/railheads.md) | Verified (E92): the new corps arrives at Abbeville. The player picks which sector to reinforce. | 2026-12-20 |
| Rail logistics · why was Reserve Trains cut? | [docs/tests/reserve.md](docs/tests/reserve.md) | Cut (E76/E79): Care Package extra-move flag gave no second leg at tier I. | 2026-12-19 |
| Supply orders & depots · what passed / was cut? | [docs/designs/preparation.md](docs/designs/preparation.md) | P5 verified 1000G order; 0.7/0.10/0.11 depots cut; Verdun prep offline. | 2026-12-17 |
| Frontline upkeep · why was it cut? | [docs/designs/upkeep.md](docs/designs/upkeep.md) | Cut: no shared pre-attack quote or confirmed once-only Supply debit. | 2026-12-16 |
| Research labs · why did XML-only ×4 scaling fail? | [docs/research/scale-parity.md](docs/research/scale-parity.md) | Cut: `TGWStrategicAI` literal `< 5` RP threshold breaks parity at ×4. | 2026-12-16 |
| Tech Supply fee · why was prepayment cut? | [docs/research/unlock-payment.md](docs/research/unlock-payment.md) | Cut: no atomic pre-unlock gate for RP + Supply across both buyers. | 2026-12-16 |

## 5 · Deep Front (flagship persistence)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What is the Deep Front design & 261-map plan? | [docs/designs/deep-front.md](docs/designs/deep-front.md) | Equal-size slices, defender works in C only, zero collisions, 261 region×depth plan. | 2026-12-20 |
| How do we check the loader without changing a battle? | [Step 0 contract](workers/P104-contract.md) | [Offline build](ARCHITECTURE.md#developer-tools-by-subject), [server receipt](workers/W90.md), guard and withdrawal. [E94](docs/tests/E94.md): no receipts. | 2026-12-20 |
| Can the battlefield switch after Engage (S1)? | [docs/tests/switch.md](docs/tests/switch.md) | P96/E86 crash; P103b/E93 switched fields but lost the enemy AI, so Deep Front went DLL (20 Dec). | 2026-12-20 |
| Why did native map selection fail (DLL gate)? | [docs/tests/deep-front.md](docs/tests/deep-front.md) | E10/E11/E27/E57 evidence proving date/fixed selection fails; DLL status. | 2026-12-19 |
| How does offline variant forecasting work? | [docs/tests/selector.md](docs/tests/selector.md) | `tools.maps.selector` CLI, age/count formula, nearest native alternative. | 2026-12-17 |
| What did stock promise & why do rebuilds fool us? | [docs/research/front-memory.md](docs/research/front-memory.md) | Stock persistence audit, template rebuild trap, Allied leaf scope check. | 2026-12-17 |
| What happened to X capture, offsets & About Face? | [docs/tests/turn.md](docs/tests/turn.md) | Paid Turn cut (E84); see also [salvage.md](docs/tests/salvage.md) & [offset.md](docs/tests/offset.md) (both cut). | 2026-12-19 |

## 6 · Maps & terrain authoring

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| Where are map recipes & editor registry specs? | [maps/README.md](maps/README.md) | `maps/editor.json` contract, calibration, per-field data layout. | 2026-12-18 |
| How do map format readers/writers & editor tools work? | [tools/maps/README.md](tools/maps/README.md) | Isolated editor launch, `mapio`, `screen`, `SHARED-FOLDERS`, freeze rule. | 2026-12-18 |
| How do binary TED/CPD/GPD/SOB tools work? | [tools/maps/mapformat/README.md](tools/maps/mapformat/README.md) | Lossless parsers, editors, round-trip checks, `route`/`quartet`/`render`. | 2026-12-18 |
| How is the Thionville Slice 2 (Bezonvaux) map built? | [maps/bezonvaux/README.md](maps/bezonvaux/README.md) | One SHARED Save As recipe; crossing check in [docs/tests/route.md](docs/tests/route.md). | 2026-12-18 |
| What are the two standalone skirmish maps (0.6)? | [docs/SKIRMISH.md](docs/SKIRMISH.md) | Belleau & Bellicourt play card; build rules in [docs/DAILY.md](docs/DAILY.md). | 2026-12-18 |

## 7 · Runner & play-testing

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What are the P/E/W worker play & STOP protocols? | [workers/README.md](workers/README.md) | Evidence preflight, `phase.log` STOP shutdown, input helpers, E grading. | 2026-12-20 |
| How do host runner commands & safety guards work? | [tools/runner/README.md](tools/runner/README.md) | `real-game-run`, `game-ready`, `game-replay`, `game-logs`, 7 safety bounds. | 2026-12-20 |
| How do checked macros, fixtures & TEST kits work? | [docs/tests/fast-return.md](docs/tests/fast-return.md) | `game-replay` segments, fixture contract, clock/offer/TEST state text. | 2026-12-20 |
| How does the separate strategic observer work? | [docs/OBSERVER.md](docs/OBSERVER.md) | `tools.observer` campaign signal & receipt test protocol. | 2026-12-16 |

## 8 · Tools, packaging & lint

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What do `tools/twwf/`, `daily` & `finish` provide? | [tools/twwf/README.md](tools/twwf/README.md) | Archive sealing, thermal guard, `game_data` validator, `ledger` CLI. | 2026-12-20 |
| How does `tools/check` lint Python, Lua & C/C++? | [tools/lint/README.md](tools/lint/README.md) | Ruff, StyLua, luacheck, selene, LuaLS, vulture, jscpd, `check-c`. | 2026-12-20 |
| How does the nightly mutation timer run? | [tools/lint/nightly.md](tools/lint/nightly.md) | Report-only mutmut/Lua mutation timer, 85°C pause, systemd setup. | 2026-12-16 |
| How do offline Lua & Python test suites run? | [tools/twwf/tests/README.md](tools/twwf/tests/README.md) | Shared tests; map tests in [tools/maps/tests/README.md](tools/maps/tests/README.md), Lua in [tools/lua/README.md](tools/lua/README.md). | 2026-12-20 |

## 9 · AI & fair difficulty (implementation parked; research continues)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What is the AI research brief & fair-difficulty plan? | [docs/research/ai-opponent.md](docs/research/ai-opponent.md) | Evidence, stock Lua AI hooks, measurement scenarios, fair difficulty. | 2026-12-16 |
| What did the deep AI study & experiments find? | [docs/research/ai-study.md](docs/research/ai-study.md) | Stock tactical/strategic AI study, callback replays, living record. | 2026-12-19 |
| Which AI script paths does the engine actually load? | [docs/tests/duty.md](docs/tests/duty.md) | M1 entry matrix (flat `Data/XML` won in E56; silent control in [silent.md](docs/tests/silent.md)). | 2026-12-18 |
| How does the parked Forward Block shadow work? | [docs/tests/approach.md](docs/tests/approach.md) | Shadow wrapper `V2_TESTApproach`, stage witnesses, log inspection. | 2026-12-18 |

## 10 · DLL / engine & stock Lua knowledge base

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| When is a DLL allowed and what guards apply? | [ARCHITECTURE.md](ARCHITECTURE.md#conditional-engine-fallback) | Conditional Deep Front DLL gate, shared guarded host, `engine/` rules. | 2026-12-20 |
| Where are verified engine facts (VM, logs, cache)? | Private, outside this public repo: `../gq-engine-kb-merge/work/engine/INDEX.md` | Engine knowledge base by subsystem (it quotes binary details, so it is never committed). | 2026-12-20 |
| Where is the stock Lua/XML API reference? | [AGENTS.md](AGENTS.md#L15) | Points to private read-only `../gemini-lua-kb-study/work/kb/INDEX.md`. | 2026-12-19 |

## Canonical vs History (do not read first)

Read these only when linked from a canonical file above or auditing prior evidence:

| Folder / pattern | Count | Role |
|---|---|---|
| `workers/*.md` (all except `workers/README.md`) | 562 | History: worker briefs, P contracts, W/P/E session reports. |
| `docs/egm/**` | 125 | History: EGM brainstorm & goldfish review prompts/reports (retired workflow). |
| `docs/tests/E*.md` | 73 | History: per-run evaluator cards (linked from `PROGRESS.md` & `features.json`). |
| `docs/archive/*.md` | 2 | History: Days 1–2 progress archive & superseded owner rules. |
| `BRIEF.md`, `INSTALL.md`, `docs/01..04*.md`, `docs/{BELLICOURT,INTEGRATION,WOOD-TRIAL}.md` | 9 | History: initial 15 Dec briefs, early research & archived 0.3–0.5 previews. |
| Superseded `docs/designs/*` (29), `docs/research/*` (7) & retired `docs/tests/*` (37) | 73 | History: field studies (Bourlon/Cambrai/Douaumont/Waist) & retired probes (`ground`, `layers`, `wallet`, `ai-entry`, `day2-play`, `lead`). |
