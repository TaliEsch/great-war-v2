# W10 · Offline staging evidence and lead procedure

15 December 2026 · [decision, period sources, exact shipped references](../designs/bellicourt-diagnostic.md) · [W5 candidate record](bellicourt-layers.md#candidate-record) · [lead quarantine](lead.md#2206-gmt--gamescope-opens-stop-at-steam-cloud). **No game, editor, Steam connection, installation, owner data, W5 directory or lead directory accessed.** W10 validates a builder, not the real field. No promotion.

## Fresh checkout

Linux, Python 3.14.4, Pillow 12.1.1 (including `ImageDraw.circle`), DejaVu Sans Bold and Serif Bold, `libluajit-5.1.so.2` Debian `2.1.0+openresty20251030-1` for fixtures only. Start in the physical repository root. Don't use a linked `work/`; all writes are under the fixed ignored local path. Once per **fresh** checkout:

```bash
set -eu
umask 077
P=tools/maps/historical/bellicourt/.private
git check-ignore -q "$P/probe"
mkdir -m 700 "$P"             # must be new, not a symlink
H=/home/tali/.local/lib/node_modules/@openchamber/web/build/bin/heavy.cjs
/usr/bin/node "$H" wait 'Bellicourt fixture suite'
# Use the new ticket returned by wait, not the literal placeholder.
/usr/bin/node "$H" claim TICKET -- taskset -c 0 nice -n 15 /usr/bin/time -f '%e s wall %M KB' python3 -B -m unittest discover -s tools/maps/historical/bellicourt -t . -v
```

Each `wait` gets its own short foreground timeout; claim only after admission, keeping the command in the foreground until exit. No game lock needed for these offline commands. No dependency on a game copy for staging or fixtures. No private files in git.

### Optional repeat of the reference comparison

For `study.py` only: under `$P/study/` retain relative paths from a **private read-only copy** of `TheGreatWar/`. W10 used only XML and Lua from `ModTools/src/{xml,lua}` and `SampleMods/HistoricVimyRidge/Data`, no keys, binaries, links, client IPC or Workshop. Minimum file list below (shell braces denote alternatives). Use new real directories and ordinary independent copies; set study files 0400, study directories 0500. Never run the game source. The additional manual references are listed in the design.

```text
SampleMods/HistoricVimyRidge/Data/XML/{ModConfig,GameConstantsMod,FAR_HSTY_MOD_VIMY_RIDGE01_Instances}.xml
ModTools/src/xml/{Instances,GameConstants}.xml
ModTools/src/xml/Objects/Misc/{Markers,Reinforcement_Marker_Objects}.xml
ModTools/src/xml/Objects/Prototype_Test/Trench_HQ_Triangle.xml
ModTools/src/xml/Objects/Structures/Capturable/Capturable_Strategic_Location_Marker.xml
ModTools/src/lua/lua/SetupEmptyClient.lua
ModTools/src/lua/pglua/{Libs/PGGame,Utils/GameSignals}.lua
ModTools/src/lua/pglua/Libs/PGGame/{ObjectManipulation,Players,TerrainRegions}.lua
```

```bash
/usr/bin/node "$H" wait 'Bellicourt shipped references'
/usr/bin/node "$H" claim TICKET -- taskset -c 0 nice -n 15 /usr/bin/time -f '%e s wall %M KB' python3 -B -m tools.maps.historical.bellicourt.study
```

This compares the sample append and tags, base inheritance, seat assignments, year and Central UI references, active card/variant counts, start files, states, object types, claim overrides and public API identifiers. It does **not** execute those sources, validate native XML defaults, prove loader order, parse packed files, or certify the menu has a free slot.

## Lead only: real dry run and staging

Use **one** canonical absolute path to the existing dedicated import root containing *only* `Data/Art/...`, not its parent or a manifest. [Lead import](lead.md#2229-gmt--w5-w7-and-w8-handoff), `lead.md:129–133`, records the original manifest digest `e920f72377e9048c73bce0ccc0dd6a6ab50d18f5e37b444e42a618dcf14d5c8c`. Example from the lead's physical checkout **only if all components are real directories**. Otherwise supply the physical, independently verified private input path directly. Never point to the W5 worktree or to a mod installation. Do not resolve an untrusted link as a workaround.

```bash
IN="$PWD/work/review/wave3.6qAwMzuX/bellicourt"
/usr/bin/node "$H" wait 'Bellicourt W5 preflight'
/usr/bin/node "$H" claim TICKET -- taskset -c 0 nice -n 15 python3 -B -m tools.maps.historical.bellicourt.stage --dry-run "$IN" first
# Only on completion; same input, same new tag, different ticket.
/usr/bin/node "$H" wait 'Bellicourt W5 blocked overlay'
/usr/bin/node "$H" claim TICKET -- taskset -c 0 nice -n 15 python3 -B -m tools.maps.historical.bellicourt.stage "$IN" first
(cd "$P/blocked-first" && sha256sum -c SHA256SUMS)
```

`stage.py:30–76,132–204`, `field.py:7–99`: read each input with no-follow traversal and bounded reads; exact tree, sizes and SHA256 before parsing the two SOBs. Snapshot bytes are reused, not copied from the source a second time. W5 total 30,254,625 bytes. The eight destinations relative to `Data/Art/` are `Maps/V2_BELLICOURT_00.ted`, `Maps/ServerObjects/V2_BELLICOURT_00_{CENTRAL_CTRL,SHARED}.sob`, `Maps/Passability/V2_BELLICOURT_00_{CENTRAL_CTRL,SHARED}.{cpd,gpd}`, `Textures/SRGB/V2_BELLICOURT_00.tga`. No opaque mask interpretation. Editor roles and flags, XY, marker facing, counts and ordered declarations are a second check; hash equality pins the remaining bytes, including region paint, to W5's evidence. If a pin matches but a role check fails, compare the XML with the W5 ID table and `tools/maps/editor.py:18–82` before revising the reader. Do not bypass pins or hand-edit the field.

* Success (exit 0) still prints **BLOCKED**, the tag, 8 pins, 2 starts, 3 claims, 10 reserves and digest of `SHA256SUMS`. Dry run builds all 16 payloads in memory only. Require identical manifest digests on the same host and checkout. No real W5 digest for this new output claimed by W10. A changed font/Pillow can change generated art.
* Exit 2 on normal CLI refusals: additional or absent input, wrong case or seat, backup, misplaced or damaged file, linked ancestor/directory/file, hard-linked or special file, relative or aliased path (`.`, `..`, duplicate/trailing slash), changed spawner, malformed XML, invalid registration, unsafe private root or reused output. Tags match `[a-z0-9][a-z0-9_-]{0,47}`. No skip flag. A crash, partial write, missing checksum or any other nonzero exit also disqualifies the output. Use a **new** tag; don't repair, overwrite or register partial output.
* The output is a new 0700 `blocked-TAG/` directory. `BLOCKED.txt` first, `ModConfig.fragment.xml` outside the payload, `overlay/Data/` (eight W5 files, four original TGAs, two XMLs, one UTF-16 CSV and one Lua), `SHA256SUMS` last covering 18 files. `stage.py` uses exclusive creates and byte readback. No mod descriptor, active ModConfig, archives, automatic integration or installation.

## Measurements and scope

One CPU (0), nice 15, separate claimed jobs, times exclude queue. Wall and peak RSS from GNU time, fixture duration per unittest. No private inputs or raw logs needed in git.

* `tools/maps/historical/bellicourt/study.py`, one local comparison: 0.07 s wall, 40,164 KiB. Seven historical variants, six listed, each variant specifies two start SOBs; matched sample append, Central seat, seven observer types, 14 public Lua symbols. Not a claim that every example works.
* `test_stage.py` + `test_lua.py` with `test_probe.lua`: 12 unittest methods, 0.256 s (0.34 s process wall, 136,188 KiB peak). One synthetic positive CLI dry/build pair, readback, deterministic manifest, text and four exact-size TGA checks. Temporary 0700 test output discarded. Negative cases include aliases, directory and file links, FIFO, extra directory, truncation, equal-size corruption, wrong seat, duplicate destination, seven independently re-pinned role faults and eight XML mutations. Production pins cross-checked against W5's recorded hashes; tiny stand-ins rejected under those pins. Test-only dictionary substitution inside the Python process, no other input mode. Discovery uses the package marker; overwrite at the CLI is argparse exit 2, not a returned exception from the lower-level routine.
* LuaJIT exercises our file in an isolated stub environment, not the shipped scripts. Six cases: expected, empty, partial/error/overflow, wrong instance, load, registration failure. One complete synthetic trace: 21 collections, 55 tagged lines after repeated Main, unrelated and duplicate phase events. Empty: 25 lines. Partial: missing HQ, overflow, unavailable bridge, sanitized invalid name and continued reserve inspection. No inference about signal timing, CObjectRef validity, runtime print destination, actual claims, lease, visibility, balance or performance in battle.
* Zero real bundle runs here, zero launches, combat simulations and calibration observations; error unknown. The [W5 survey](bellicourt-layers.md#w2--what-to-test-first) has nine paired incomplete cases, not a W1 input. A diagnostic deliberately adds no decision or bonus to score. Still need independent review, legal exits, route alternatives, cover/sight/elevation and timing, then calibrated paired simulator policies from both seats and a short safe smoke per BRIEF. Do not convert fixture counts into wins.

## Lead-only observation gates

**Not permission to launch.** The [Cloud stop](lead.md#2206-gmt--gamescope-opens-stop-at-steam-cloud) remains controlling. No owner client, profile, saves, Workshop or real prefix. Only after an explicitly authorized isolated identity/storage or supported profile-free path, independent review and applicable lead guards (queue, shared `flock /home/tali/Tali/AI/GreatWar/game.lock`, isolated private prefix, service, display and thermal guards):

1. In a disposable private copy of **one** V2 mod check collisions case-insensitively for every path, instance, script and four IDs. Preserve the existing descriptor, `V2_Fields.xml`, text and registrations. Only for a reviewed experiment, merge `overlay/Data` by exact relative paths into empty destinations. In that copy's `Data/XML/ModConfig.xml` add `V2_Bellicourt_List.xml` once to `ModConfigs/ModConfig/AdditionalGameConstantsXMLFiles` and `V2_Bellicourt_Field.xml` once to `AdditionalInstancesXMLFiles` as `Entry` children, creating the former group if absent. Do not replace the document, duplicate the groups, register the fragment itself, or mix with another list experiment. Verify `Data/Text/V2_Bellicourt.csv` resolves; if a single table is required, merge its four unique rows into the private V2 table instead of loading them twice. No change to default V2. Rollback is to discard the entire disposable copy.
2. **Menu only first.** Record hashes/build and original six cards. Require exactly one additional historical-only Central test card, correct title, date, year, English warnings, tint, images and no missing stock card or new skirmish entry. Absent seventh row, wrong instance, truncation, bad text, bad aspect, fallback or error disproves this integration as-is. Never repurpose a stock slot. Do not select Begin Battle on the strength of this check.
3. **Deployment is separately blocked.** Resolve whether `StartingObjectsSOB` is mandatory, and review safe Allied AI initialization, unlocks, layout and HQ assumptions **before** attempting it. No five-second race. If a marker-only trial is explicitly cleared, use a fresh session, capture the tagged observer lines and UI at the earliest available deployment phase and exit there. Require the correct instance and two actual attached commands at the intended starts, Station/Village/Bridge with expected Faction1/2/2 (teams 1/0/0), ten magnet XY and observed object factions. Compare claim teams with the HUD. Missing signal, wrong seat, missing/extra HQ, invalid attachment, auto-win, script/AI error, blank loadout, invisible or swapped claims invalidate the trial. Keep unknowns separate from negative observations; do not force a phase or start a fight to obtain output.
4. **Later playable build only:** bind or author field-specific starts, loadout and Allied AI data/templates, verify names after creation, govern ordinary battle completion and test a separate reverse-seat build (human still `_000`, no terrain or claim reversal). Recheck every reserve icon and actual exit before/after transfers, especially 001/007/008, command pockets and crossing obstruction. Follow the [W5 sequence](bellicourt-layers.md#lead-survey-before-policy-simulation) before policy tests. Stop on hidden bypass, dominant opening, stranded reinforcements or unavoidable crossing. No W10 release or balance recommendation.
