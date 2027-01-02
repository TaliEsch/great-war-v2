# V2 feature ledger · 2 January 2027

**Mechanics verified in-game: 9** ([ledger](features.json)). Latest: [better ai](docs/tests/enemy-commander.md) at 2026-12-26T07:41:00Z. 48 h after that result: **2026-12-28T07:41:00Z**.

**[Deep Front milestones](OWNER-DECISIONS.md#active-rules): 5/5** (all passed 22–23 Dec; Deep Front verified in `features.json` via [E218](docs/tests/march.md#24-dec--p218e)). Earlier per-run logs, 28–31 Dec results, map-batch tables and older verified milestones are preserved verbatim in [docs/archive/PROGRESS-2027-01-02.md](docs/archive/PROGRESS-2027-01-02.md) ([24–27 Dec](docs/archive/PROGRESS-dec27.md) · [15–23 Dec](docs/archive/PROGRESS-archive.md)).

## Active slots

**Open work & latest verified checkpoints (2 January 2027):**

1. **Wholesale Battle AI replacement (`AI/Commander/` + `engine/ai_hooks.cpp`).** `better_ai` verified for the original six Enemy Commander stages ([E232](docs/tests/enemy-commander.md)); wholesale tactical replacement is now active priority. Latest recordings: [River P311a](docs/tests/enemy-commander.md#river-calibration--p311a--2-january-2027) (two usable calibration recordings), [Villers P312a](docs/tests/enemy-commander.md#quiet-handback--p312a--2-january-2027) (quiet handback), [Sedan P313d](docs/tests/enemy-commander.md#sedan--p313d--2-january-2027) / [P317a](docs/tests/enemy-commander.md#empty-defence--p317a--2-january-2027) (pre-deployment bugs diagnosed). [Sedan openings](docs/tests/enemy-commander.md#sedan-openings--p322a-and-p323a): `P322a` defence and `P323b` attack use different revisions. Our attacker kept control for 188 rounds and ordered six companies toward British HQ; four of six started in firing trenches. Next: fix the staging watchdog and replace all stock handovers with our emergency commander before `P323c`. Order firewall in parallel. Prep grades all 15 requirements. Hold River attack (`P316a`). Open: `fair_difficulty` (Elite infantry bonus removal check on next Verdun attack), specialist traits and OTT runtime compatibility.
2. **Whole front & village scenery (`maps/`, `docs/FRONT.md`).** **248/248 custom fields saved and backed up** (2 Jan 01:41 UTC) plus 22 backed-up repairs and 500 binary SOBs verified against text before village changes; 20 offline soak campaigns passed 2,580 turns. [P324a](docs/tests/whole-front.md) confirmed the May 1916 strategic start only (not all fields opened in battle); Formerie D1 (`P315a`) confirmed a paid company crossing village streets at full strength. Next: complete village/scenery pass across fitting fields (two steady editor lanes A 13+14 and B 11+12), pack SOBs and back up; view scenery in battles already needed for other work (no second dedicated 248-field campaign start).
3. **Battle scars & in-battle remains.** [P306a](docs/tests/ground-return.md) showed May shelling returning in June (cell resolution); [P310a](docs/tests/ground-return.md#p310a--saclay) confirmed fallen soldiers and readable crosses; [P314a](docs/tests/ground-return.md#p314a--the-whippet-on-river) confirmed a Whippet wreck staying visible 380 s under `TGWV2.Remains`. Open: returning scars on player campaign fields, shared-strip/ageing proof, revised damaged gun in a planned kit, and incidental fallen-infantry check.
4. **DX12 graphics & UI (`engine/graphics/`).** Neutral daylight (C) default and Warm (B) live-switchable under `Options → Mods` (`P243d`, `P254d`); `P281h` verified Neutral contact shadows. Open: missing shadow-mask shader (`P254d`), Warm daylight contact check, camera motion-vector check before vendor DLSS/FSR binaries.
5. **Recent campaign checks (2 Jan):** [Colmar P321a](docs/tests/ai-cheats.md#two-attacks-on-colmar--p321a--2-january-2027) (forecast pairing), [Paid research P320a](docs/tests/ai-cheats.md#paid-research--p320a--2-january-2027) (German AI paid research verified), [Veteran Supply P319a](docs/tests/ai-cheats.md#veteran-supply--p319a--2-january-2027) (0.40 → 0.60 conversion rate verified), [Verdun P318b](docs/tests/ground-return.md#p318b--two-approaches-to-verdun) (two borders distinct).
6. **Runners & release state.** Checked playback, `run_notes.py` and zero-minute runs active on both seats (`#1147`); `#1145` merged, not activated. Player release stays on hold; Day 10 (`v2-day10` at `864f5cc4`) remains the clean control.

## Roadmap · order, not deadlines

[PLAN.md](PLAN.md) · [docs/SANITY.md](docs/SANITY.md) · [earlier results](docs/archive/PROGRESS-2027-01-02.md).

- **Verified (9/14 in `features.json`):** `deep_front` (E218), `better_ai` (E232), `battle_variety` (E47), `home_front_choices` (E104), `offensive_preparation` (E83), `seasons_and_mud` (E74), `rail_logistics` (E92), `lessons_and_doctrine` (E89), `supply_order_size` (P5).
- **Open (1/14):** `fair_difficulty` (Elite bonus toggle proof pending).
- **Cut / deferred until campaign AI (4/14):** `depot_delay` (0.7/1A/1B/N1 cut), `frontline_upkeep` (U2 closed), `research_labs` (XML-only ×4 fails AI parity), `supply_unlock_fee` (no atomic pre-unlock gate).

## Known debt

- **#1158 · Contact floor.** Keep the shader and checks identical to the tested revision for the field comparison. At the next shader change, clarify that contact strength scales partial hits before the combined floor limits full blockers. Derive the floor test from the ambient occlusion cap and replace the redundant fixed product check with a partial-hit case.

- **#1155.** The adapted survey function can still report `<string>` in a diagnostic. The regeneration matches all eight TEDs. Leave working generation code frozen; name the source if a field failure requires reopening it.
- **#1153.** The survey test compares campaign fields with the scars frame table, not the independent carry bounds. Keep the latter in sync at the next frame change. The map test deliberately uses the package suite’s Lua locator rather than guessing an executable.

- **#1141 · Contact cost and tests.** The shader requests four neighbouring depth samples before rejecting dark or steep receivers. Move those reads after the lighting and slope-orientation checks in a measured shader change, keeping derivatives unconditional. Compare compiler output and the daylight image first: the timing sample did not isolate this cost. The scale test reads coefficients from the shader, but the response and split tests still rely on exact source lines. Replace those assertions with numerical cases alongside that change so the guard order and two independent traces stay covered.

- **#1136 · P271a directional sample.** `gfx_dir_pending` samples the pending pipeline, not a draw. It shares the private motion-proof switch to keep the P271a spec and guard together. Give any independent directional trial its own opt-in, schema checks and negative tests before reuse. Normal contact shadows do not use this sample.

- **Editor scripts · #1150.** Each Save As script repeats the same actions with a different map name. Keep the individual pins. Consider a single pinned template only if the duplication blocks production.

- **Direct dispatch · 30 Dec review of `bba2e2b2`.** The inactive seat-order check compares a fractional issue time with a start that may omit fractions. A genuine start in the same second can look too early. Before activating direct dispatch, use a precise start timestamp and test both sides of the issue boundary. Keep rejection of pre-order starts. This path did not issue P273b or P265h.

- **#1123 · checked setup.** A moving background, different campaign preview or save list can stop a route before a click. P270b and P276a stopped playback before input at the animated menu. Check both retained sets before replacing the installed route. On the next route edit, cover both pointer formats and their edge coordinates in the bounds test. Share the rule that assigns P254d references to Copy 2 before adding a second source. Keep the installed and rehearsed helper identical for these first runs.

- #1104: the long-list menu test checks the correct Warm index but its failure message still calls it daylight. Rename the message on the next menu change. No picker change needed.

- #1093: keep withdrawal after both games close. An accidental attempt beside Copy 1 can leave an empty staging directory. Verification then refuses until an idle withdrawal completes. Move that check before directory creation and correct the old P254a module description on the next approved guard change. No change to reviewed bytes during the shadow trial.

- Copy 2 shutdown, 29 Dec review of `229fda3e` (low). The `second_watch.py` comment says immediate exit. In fact a watch failure requests closure and waits for drain. Correct the comment with the next reviewed guard change rather than change installed bytes for prose.

- [Lunéville](maps/luneville/README.md), PR #999 (low). Three paid starts touch surveyed stream mud: D0 A and B and D2 X. None touches blocked or submerged ground on the dry plates. Check all twelve on the finished fields before use. If a shallow-water region reaches one, move that start onto clear ground, then repeat the sector, lane and join checks.
- Copy 2 withdrawal, PR #991 (low). The guard reports any failure reading the enabled count as a registry check failure. An unexpected code error could also give that message. Keep every exception fatal and preserve its original cause. Narrow the message at the next approved guard change, not by altering the reviewed bytes.
- [Bezonvaux](maps/bezonvaux/README.md), Thionville depth 1. Next time this field changes, check the 3,842 open wet cells outside the reserve on the Allied bank. Start at (+8240, −14020). Block deep water and slow the shallows as at Ornes. Check the joins and paid starts again before replacing the field.

- #932, medium. The [La Caure search point](maps/longwy/d1-places.json) falls between the lines. Keep it on the period farm rather than moving it to a different fork. Neither pass could place a building. The [hollow stays open](maps/crest-saves.md).

- #921, low. The March Orders lint description still says `translate: false`. Accented headings on row 1 need a text key and `true`. Row 2 always takes a literal. [The callback test](tools/lua/test_march.lua) checks both. Keep the narrower lint rule until it can express that distinction without permitting translated orders.

- #873. The live bridge now takes its army names from `depth.army`. Only the approach entry indexes aliases by parent and may rebind `InstanceInfo`; its two members stay read-only. Keep the packager’s army and opening checks independent of the Lua it checks and the named lint permission narrow.

- #858, low. The Soissons meadow blend may lighten the last few wood-floor cells before the shade cap. The rebuilt files match the reviewed set byte for byte. Leave the generator frozen unless a visible edge appears in play. At that point cover those cells, document the pasture mask update and split the rear-boundary test cases.

- #838, medium. The shallow-mouth check assumes every water-region bit at a wet join belongs to a measured open reach. A mixed join (wet hollow, Pit or unmeasured channel alongside a shallow course) could reject a valid bank or continue a dry channel. None of the 23 fields has one: only the Ornes → Thionville join has region water there, all seven cells on the surveyed shallows. Before admitting a mixed join, distinguish its water sources and test its actual widths. Do not loosen the existing gate.


- #681, low. The late-anchor test checks eventual detection, not the exact sample number. A slow test host can see the delayed anchor on its third sample. Do not reintroduce a timing race for this assertion. Check sample order if the harness gets an explicit synchronisation point.

- #677, low. Keep the approved launcher bytes. At the next runner change, replace the run IDs in the comment with the omitted argument name: `DISABLE_CLOUD_SAVES` sent P218a outside the guarded directory. Network isolation and offline admission remain mandatory.

- #633, medium. The single-sector pilot drops the saved comparison on any tactical return without a verified pair, even on an unmapped field. An untouched request can also mean a broken battle reader. Do not reuse earlier works until an independent receipt distinguishes an unmapped return; the game continues on stock rules.

- #624, low. June verifies shell marks nine ticks after creation, July ten. Keep the independently approved P211 seal for the hold, for which marks are optional. Count completed ticks only on the next change and assert the boundary in both deployments. Cover missing, stale and mismatched companies and invalid HP directly in `test_player_turn.lua` too; the manning scenario already stops on lost or hurt rifles.

- [#612](https://github.com/TaliEsch/great-war-v2/pull/612), disposable skirmish only. An incomplete building census can omit the early-company diagnostic. An out-of-tolerance creation can omit its first position and spoil the later fire trace. No loosening for campaign. Keep the independent wallet and occupancy stops and judge from the timed views; neither missing evidence nor an incomplete line is a pass. Do not add a fourth disposable build for these two unlikely diagnostics. Retire this probe after the paid result.

- Master review `afec25c1`: before any installer use, refuse symlink components, restore missing-file rollback on partial upgrades and bound PE section arithmetic (installer owner notified). Leave billing slots and amounts in Hooks until the closed upkeep test is reopened. Unregister the TEST Return frame even on missing engine if that fixture is reused. Neither fixture ships in ordinary play.

- #456 medium/low: every parallel check installs the same pinned tools. The list comparison runs in CI only, and a quoted pair of neighbouring names can select two parts. CI passes one fixed name per job and the local gate runs all parts. Keep this first rollout intact until CI timings justify splitting provisioning; check matrix membership, the ledger job and exact arguments together then.

- #429 low: the private switch rehearsal supplies a fake `ClientGUIUtils` table even when loading the stock field. Checked `FAR_20x22_MAP_03.lua:10` directly for this build. S1 ran on the reviewed kit and is closed. Use the imported table in any future authorized replay.

- 20 Dec save study SL-002/004 (offline). Relief row 4 risks a stale reading after reload: `V2_Handover.lua:9,194` retires timers and suppresses writes. Fresh starts only on the archived candidate. The private strategic adapter also replaces a global runtime on load (`V2_Campaign.lua:65–66,103`); recheck function indexing and second settlement before activating it. See [campaign boundary](ARCHITECTURE.md#feature-boundaries).
- 20 Dec correction: AUDIT-001 / SL-001 timer risk is in the **archived 0.3** [Field](mod/Data/luaversions/current/lua/MapScripts/V2_Field.lua), not General 0.13. Rechecked the sealed archive: only WAIST, BELLICOURT and Handover in MapScripts. No skirmish reload claim. AUDIT-002: a missing original at `V2_Handover.lua:170` can say unavailable rather than failed. The archived [play card](docs/OWNER-TRIAL.md) notes the workaround. Defer the HUD fixes and Belleau wording; don't invalidate the four checks.
- Audit 007 / [P77b](docs/tests/E67.md): retain fail-closed whole-word shutdown, including timestamped requests (`test_operator_stop_drains_before_cleanup`). A line-only matcher would ignore those. Write the abort command alone; **reserve the word everywhere** in phase logs.

- #400 medium/low: before using the C gate for an engine source, check the specific compiler/tidy diagnostics, standalone headers, plain C, letter case and vendor provenance. Keep Python checks in reserved directories and fix the outdated tidy fixture comment then. Resolve the vendor clone policy before adding a dependency. Merge master before submitting older branches: the formatter now needs `.clang-format` even though preflight doesn't name it. Step 0 now has first-party C++ sources, no vendor dependency. No lint waivers.

- Master review `8d86c82`, 19 Dec: no AI or retired prototype work now. Before resuming, narrow the Picket adapter to typed read-only calls and check them against the engine API. Keep offset and salvage excluded from players. New ground rules must validate site and strip data from `*Data.lua`, not embed pilot coordinates. Spent P87 window removed. [Worker limits](workers/README.md) govern panning.

- Master review `83a4e82`, 18 Dec: keep the depot packaging/XML for historical reproduction, including its tests. On gameplay-driven reuse, factor the crossing card, faction and post into recipe data and move shared deployment helpers out of the legacy field module; use `_test_identity` for the retired wallet. Keep the strict snapshot identity check: no observed failure from a reader changing access time. No reopening frozen tools for cleanup.

- 18 Dec nightly, `1cd89dd`: two selector survivors. On the next gameplay-driven change to [the forecast](tools/maps/variant.py), distinguish adjacent age buckets with **equal** effective dates from strictly increasing ones (`:261`). Do not invent a valid inheritance graph for `:114`: if every node were a parent, every node would have a parent and a finite nonempty graph would cycle. No new tooling work for a retired method.

- #202 low: shared edge selection still imports the two legacy layout/readback adapters. [W83](workers/W83.md) prepared a conversion. W83 remains frozen; no qualifying defect. W72 smoothing #224 closed by owner without merging.

- #168 low: the editor dirty-title check currently has exactly one positive brush control, `tint`. Before adding a second texture edit, move its snapshot expectations into the validated recipe data. Keep the present check strict, not a general allowance for an unsaved title.

- #142: keep the 128-object reader limit, strict type checks and unknown zero-capacity counts until a real sample justifies changing them. A failed read must not become evidence of erasure.

- #97 low: the staged `tools/runner/real-game-mod` deliberately rejects unrecognized TEST layouts including wallet. Keep it closed; support surviving private kits with strict manifest tests before migrating, not by loosening the guard for temporary experiments. No change to deployed helpers.

- Master review `2f9bfdc`: move field-specific survey geometry into map data after lint cleanup; requires private editor comparisons, not a formatting-only change. #53 installer refusal covered by `test_quality.py`.
