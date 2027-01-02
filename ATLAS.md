# Great War V2 · Documentation Atlas

Start here. One canonical file per question (after cleanup batch 1, 20 Dec; dates from git; Steam build `17044257`).
See [docs/STALE.md](docs/STALE.md) for cleanup status, remaining historical items, and [docs/archive/README.md](docs/archive/README.md) for the archive layout.

## 1 · Owner rules & governance

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What rules bind every session and PR? | [AGENTS.md](AGENTS.md) | Daily loop, worker dispatch, PR gate, strict lint, stock KB pointer. | 2026-12-20 |
| What has the owner decided (current & history)? | [OWNER-DECISIONS.md](OWNER-DECISIONS.md#active-rules) | Current active rulings grouped by topic (2026 history verbatim in [owner-decisions-2026.md](docs/archive/owner-decisions-2026.md)). | 2027-01-02 |
| What counts as DONE and what checks bind? | [docs/SANITY.md](docs/SANITY.md) | Real-game E-verification, early tests, 2-slot cap, parallel play/editors, `pr-fast` merge gate. | 2027-01-02 |
| Which hard-won engine/game traps must not be repeated? | [docs/rules/engine-traps.md](docs/rules/engine-traps.md) | Active Lua/save/Deep Front/Held Ground/scars/AI/UI/runner invariants (build 17044257). | 2027-01-02 |
| What does Gemini check during PR review? | [REVIEW.md](REVIEW.md) | Severity rubric (safety, honesty, architecture, contracts, comments). | 2026-12-17 |
| What licence covers our code vs game files? | [NOTICE.md](NOTICE.md) | MPL-2.0 scope for V2 code/data; excludes game files and publishing. | 2026-12-19 |

## 2 · Plan, progress, handoff & owner trial

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What are the priorities, active slots & cuts? | [PLAN.md](PLAN.md) | Upcoming work: wholesale battle AI replacement, village scenery pass, battle scars, DX12 graphics, final full campaign. | 2027-01-02 |
| What is verified, what failed, what is next? | [PROGRESS.md](PROGRESS.md) | Live ledger (9/14 mechanics), open work slots, roadmap and open Known debt. | 2027-01-02 |
| Which mechanics are officially verified? | [features.json](features.json) | Nine mechanics including Deep Front and Enemy Commander. A finished campaign is a separate test. | 2027-01-02 |
| What is in flight and which ZIPs are pinned? | [Handoff](HANDOFF.md), [Allied march](docs/tests/march.md) | [Day 9](docs/tests/E121c.md) saw June, not July. P217a completed the Day 10 check. P211 and P216 closed. A handoff is not permission to launch. | 2026-12-24 |
| Was a trial scheduled? | [20 Dec ruling](docs/archive/owner-decisions-2026.md#20-dec--owner-rulings-afternoon) | Cancelled. [General 0.13](docs/TRIAL.md) and [play card](docs/OWNER-TRIAL.md) archived. [Day 7](docs/tests/E105.md) reached deployment only. | 2026-12-21 |

## 3 · Architecture & V2 runtime

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| How are VMs, Lua Core, tools & guards structured? | [ARCHITECTURE.md](ARCHITECTURE.md) | Live codebase architecture (`mod/`, `engine/`, `tools/`, `maps/`), feature boundaries, runners, check env. | 2027-01-02 |
| What is the `V2/` Lua Core & Hooks contract? | [mod/Data/luaversions/current/lua/V2/README.md](mod/Data/luaversions/current/lua/V2/README.md) | Interface, invariants and side effects for Core, Store, Hooks, Reserve. | 2026-12-18 |
| How do pure mechanic reducers plug into Core? | [mod/Data/luaversions/current/lua/V2/Mechanics/README.md](mod/Data/luaversions/current/lua/V2/Mechanics/README.md) | `{id,version,events,valid,step}` contract for all mechanic modules. | 2026-12-20 |
| How do `MapScripts/` entries wrap stock scripts? | [mod/Data/luaversions/current/lua/MapScripts/README.md](mod/Data/luaversions/current/lua/MapScripts/README.md) | Engine entry adapters: Handover, FrontA/B, Campaign observer, Skirmishes. | 2026-12-18 |
| Which XML overlays & TSV text files exist? | [mod/Data/XML/README.md](mod/Data/XML/README.md) | Registration rules and invariants for all V2 XML and TEST overlays. | 2026-12-21 |

## 4 · Mechanics (verified, active, deferred & cut)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| Overview of all 8 campaign mechanics & economy? | [docs/designs/campaign-v2.md](docs/designs/campaign-v2.md) | Ranked backlog, merge contract, shared economy test, strategic adapters. | 2026-12-19 |
| Battle variety · how does Relief in Place work? | [docs/RELIEF.md](docs/RELIEF.md) | Verified (E47) 0.12 HQ handover rule, UI states, limits & build command. | 2026-12-18 |
| Battle variety · why was "Keep one open" parked? | [docs/designs/orders.md](docs/designs/orders.md) | Parked (Stage 8) returning-front defence order & offline reducer (`orders.lua`). | 2026-12-16 |
| Offensive prep · how do I scout a second front? | [docs/tests/intel.md](docs/tests/intel.md) | Agent Housing (Second Section in E83) unlocks a second start. Revised labels untested. | 2026-12-20 |
| Seasons & mud · how do waterlogged airfields work? | [docs/tests/rain.md](docs/tests/rain.md) | Verified (E74) rain-blocks-Airfield-I rule; [E75](docs/tests/E75.md) stopped before the June reading. | 2026-12-20 |
| Lessons & doctrine · how does Field Trials work? | [docs/tests/trials.md](docs/tests/trials.md) | Verified (E89): deploy 2 regular French companies → +1 RP on report acknowledgement. | 2026-12-20 |
| Rail logistics · how do Volunteer railheads work? | [docs/tests/railheads.md](docs/tests/railheads.md) | Verified (E92): Volunteers spawns British corps inland at Abbeville (2 routes). | 2026-12-20 |
| Rail logistics · why were Reserve/Siege/Sidings cut? | [docs/tests/reserve.md](docs/tests/reserve.md) | Cut: [Reserve Trains](docs/tests/reserve.md) (E76/E79), [Siege Trains](docs/tests/siege.md) (E90), [Ration Sidings](docs/tests/sidings.md) (E91). | 2026-12-19 |
| Home Front · who pays for bread? | [docs/tests/bread.md](docs/tests/bread.md) | [Both payments verified](docs/tests/E104.md), May 1916. Separate [Australian ballot](docs/designs/crises.md) still deferred. | 2026-12-21 |
| Supply orders & depots · what passed / was cut? | [docs/designs/preparation.md](docs/designs/preparation.md) | P5 verified 1000G order; 0.7/0.10/0.11 depots cut; Verdun prep offline. | 2026-12-17 |
| Frontline upkeep · how to check both payments? | [U2 contract](docs/tests/longwy.md) | [U1](docs/tests/quartermaster.md) had duplicate notices. [P127c](workers/P127-contract.md#p127c--settle-the-target-before-the-first-click) showed a price, but [no attack or payment](docs/tests/E117c.md). | 2026-12-24 |
| Research labs · why did XML-only ×4 scaling fail? | [docs/research/scale-parity.md](docs/research/scale-parity.md) | Cut: `TGWStrategicAI` literal `< 5` RP threshold breaks parity at ×4. | 2026-12-16 |
| Tech Supply fee · why was prepayment cut? | [docs/research/unlock-payment.md](docs/research/unlock-payment.md) | Cut: no atomic pre-unlock gate for RP + Supply across both buyers. | 2026-12-16 |

## 5 · Deep Front (flagship persistence)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What is the Deep Front design & 261-map plan? | [docs/designs/deep-front.md](docs/designs/deep-front.md) | Equal-size slices, defender works in C only, zero collisions, 261 region×depth plan. | 2026-12-20 |
| Does the client see deployment? | [Neutral bridge](docs/tests/bridge.md) | P237a stopped. P237b reached deployment and recorded three client closes. | 2026-12-27 |
| Which DLLs started? | [Mod Manager](docs/tests/dll-loader.md) | P239a: compare the switch, the next start and the start after switching off. | 2026-12-28 |
| Can I see a protected sector? | [Bellicourt](docs/tests/sector-preview.md) | P238a: an orange band at X and two clear sectors. Neither purchase tried. | 2026-12-28 |
| Did the choices made in battle come back? | [The first German attack](docs/tests/first-defence.md) | P236a: Soldier, French defence at Châtillon, two labels distinguish a return from a reset. | 2026-12-27 |
| What did the four-star opening prove? | [Rethel → Château-Thierry](docs/tests/rethel.md) | P235a/b: German scouting and deployment, occupied trench at settlement, unchanged stars. No revisit. | 2026-12-27 |
| How must every deeper map be laid out? | [docs/designs/map-layout.md](docs/designs/map-layout.md) | Only copy: shift, HQs, flags, entrances, strips, woods, seasons, war years. Re-read before building. | 2026-12-22 |
| Can a campaign save hold a whole field? | [Restart control](docs/tests/token.md#result--20-dec) | The token and 128 short synthetic rows totalling 16 KiB survived a full restart. | 2026-12-20 |
| Why check the same front twice? | [C1](docs/tests/revisit.md) | May stock works vs two June readings. Not a depth change. | 2026-12-20 |
| Can the player confirm a deployment order? | [Engineers’ drill](docs/tests/drill.md) | [P117/E107](docs/tests/E107.md) put prices above CHOOSE and displayed a two-step receipt, not an actual turn. | 2026-12-21 |
| Which trenches connect to X before the advance? | [Direct connections](docs/tests/joints.md) | [E108](docs/tests/E108.md) found no usable readings. [E110](docs/tests/E110.md) closed point queries. Use the [network roster](docs/tests/roster.md). | 2026-12-22 |
| Can a survivor cross onto new ground? | [C3](docs/tests/advance.md) | One captured Basic. [Damage](docs/tests/damage.md) held at deployment. [Two links](docs/tests/line.md), not the entire line. [Field pins](maps/meuse/field.json) and [editor results](maps/meuse/README.md#editor-result--20-dec). | 2026-12-22 |
| Can a captured line fit the next field? | [First network](docs/tests/landing.md) | Keep Fort C on the old field. P109n kept 34 works and 29 joints through Begin. | 2026-12-22 |
| What did a player dig and recover? | [P216](docs/tests/first-return.md#24-dec--p216) | German joined pair survived a cold load. Stock recreation on a hold, not a script placing trenches. | 2026-12-24 |
| Where is the combined three-battle route? | [P218](docs/tests/march.md) | P218b: advance and paid turn. P218c: June reload and recapture. No replay. | 2026-12-24 |
| Can the whole line return after Ornes? | [P132](docs/tests/old-line.md#23-dec--p132) | A restart, one quiet month and 43 returning works. [P135](docs/tests/verdun.md#23-dec--result) checked the German push. | 2026-12-23 |
| Who chose the trench, and did its facing last? | [Player choice](docs/tests/occupation.md), [hold and restart](docs/tests/holdline.md) | [P202b](docs/tests/about-face.md#23-dec--result) paid for a fixed target. P212a proved selection and manning but not damage at Begin or a return. | 2026-12-23 |
| What goes in a battle report? | [First firing-trench census](docs/tests/carry.md) | C2 `--TEST carry`, single field and full restart; do not confuse the census with placement or a list of eligible defenders. | 2026-12-20 |
| When does Thionville advance to the next map? | [First return](ARCHITECTURE.md#deep-front) | Offline rule: require the right front, manual result and settled 4→3 still visible at the next order. | 2026-12-20 |
| How do we check the loader without changing a battle? | [Step 0 contract](workers/P104-contract.md) | [Offline build](ARCHITECTURE.md#developer-tools-by-subject), [server receipt](workers/W90.md), guard and withdrawal. [E94](docs/tests/E94.md): no receipts. [P104c](docs/archive/owner-decisions-2026.md#20-dec--owner-rulings-afternoon): 2/2, loading only. | 2026-12-20 |
| Where were the command sites and reinforcement markers at deployment? | [Sites](docs/tests/sites.md) | [P110](workers/P110-contract.md) measures positions on the opening field, not construction permissions. | 2026-12-20 |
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
| What is Thionville Depth 2? | [Ornes](maps/ornes/README.md) | 216 rows from Bezonvaux, a high western ridge and ponds on the shorter eastern route. [Ornes skirmish](docs/tests/flank.md#p130c--23-dec-result): [both armies reinforced](workers/E120c-report.md) in P130c. [First attempt](docs/tests/E119.md) lacked a new regular German company. Campaign: [P132](docs/tests/old-line.md#23-dec--p132) and [P135](docs/tests/verdun.md#23-dec--result). | 2026-12-23 |
| How is the Thionville Slice 2 (Bezonvaux) map built? | [maps/bezonvaux/README.md](maps/bezonvaux/README.md) | [1916 campaign field and depth row](maps/meuse/README.md) separate from [skirmish crossing](docs/tests/route.md). | 2026-12-20 |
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

## 9 · AI & fair difficulty (parked until last)

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| What did the deep AI study & experiments find? | [docs/research/ai-study.md](docs/research/ai-study.md) | Living canonical study: stock tactical/strategic AI, callbacks, replays. | 2026-12-20 |
| What was the original AI intake brief? | [docs/research/ai-opponent.md](docs/research/ai-opponent.md) | Historical 16 Dec W39 brief & fair-difficulty checklist (read `ai-study.md` first). | 2026-12-16 |
| Which AI script paths does the engine actually load? | [docs/tests/duty.md](docs/tests/duty.md) | M1 entry matrix (flat `Data/XML` won in E56; silent control in [silent.md](docs/tests/silent.md)). | 2026-12-18 |
| How does the parked Forward Block shadow work? | [docs/tests/approach.md](docs/tests/approach.md) | Shadow wrapper `V2_TESTApproach`, stage witnesses, log inspection. | 2026-12-18 |

## 10 · DLL / engine & stock Lua knowledge base

| Question an agent would ask | Canonical file | Summary | Updated |
|---|---|---|---|
| When is a DLL allowed and what guards apply? | [ARCHITECTURE.md](ARCHITECTURE.md#conditional-engine-fallback) | Conditional Deep Front DLL gate, shared guarded host, `engine/` rules. | 2026-12-20 |
| Where are verified engine facts (VM, logs, cache)? | Private, outside this public repo: `../gq-engine-kb-merge/work/engine/INDEX.md` | Engine knowledge base by subsystem (it quotes binary details, so it is never committed). | 2026-12-19 |
| Where is the stock Lua/XML API reference? | [AGENTS.md](AGENTS.md#hard-limits) | Points to private read-only `../gemini-lua-kb-study/work/kb/INDEX.md`. | 2026-12-20 |

## Canonical vs History (do not read first)

Read these only when linked from a canonical file above or auditing prior evidence (see [docs/archive/README.md](docs/archive/README.md)):

| Folder / pattern | `.md` count | Role |
|---|---:|---|
| `workers/*.md` (all except `workers/README.md`) | 603 | History: worker briefs, P contracts, W/P/E session reports (standing boundary). |
| `docs/archive/**` (excluding `docs/archive/README.md`) | 82 | History: initial briefs, retired 0.3–0.5 previews, retired strategy/champagne designs & EGM rounds, Days 1–2 progress & owner history. |
| `docs/tests/E*.md` | 81 | Immutable test evidence: per-run evaluator cards (stay in `docs/tests/` for `features.json` and `tools/twwf/ledger.py`). |
| `docs/egm/**` (remaining `douaumont/` & `orders/`) | 52 | History: remaining EGM goldfish files queued for Batch 2 archive. |
| Labelled historical `docs/01,03,04*.md`, `docs/WOOD-TRIAL.md`, `docs/designs/*` (27), `docs/research/*` (7), `docs/tests/*` (37) | 75 | History: early 15 Dec notes, W1–W20 field/editor studies & retired probes (`lead`, `day2-play`, `ai-entry`, `waist-editor`, `bourlon*`). Retained in place for `workers/` and `tools/` references; queued for later batches. |
