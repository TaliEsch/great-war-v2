# W15 · Bellicourt historical starts • lead handoff • 16 Dec 2026

**Offline editor only.** `w/W15` from `bcd786a`, no integration. `49eb63c` design, `e4a29f1` isolation and inert tests, `81a6dc4` field survey and join, `1a7747d` Central round-trip, `fb54b88` geometry probe, `a5c41e2` lead's revised editor-slot isolation, `7e83049` Allied numbering and precision, `118728a` final inspection timing; final handoff commit adds evidence and this report. Only `tools/start_editor/`, `docs/{designs,tests}/bellicourt-exports.md`, `workers/W15-report.md`. No shipped material in git, no sibling inputs, no AI, game, client, Workshop, promotion or registration. Leave ignored physical clone in place until lead verifies receipt.

## Private transfer

`C=/home/tali/Tali/AI/GreatWar/twwf-wt-W15/tools/start_editor/private` (not outer `work`). `P=$C/tools/bellicourt_start/.private`. Lead only: **copy**, don't move, exactly the following from `$P/candidate/` to the same private candidate location in a fresh isolated checkout. Compare sizes and SHA256 with `$P/manifest.txt`, re-snapshot lead's original eight into private `field/` using W10's pins and run `python3 -B -m tools.bellicourt_start.check` **without** `--states`. Never copy sibling prefix, companion CPD/GPD, old lists, starter folders or any probes. Read `$P/validation.txt`. Proposed paths for a future inactive diagnostic only:

* `V2_BELLICOURT_00_StartObjects_CP_001.sob` → `Data/Art/Maps/ServerObjects/` (same filename)
* `V2_BELLICOURT_00_StartObjects_ALLY_001.sob` → same folder
* `V2_Bellicourt_Field.xml` → `Data/XML/` (same filename; omission only; W10 intentionally rejects extra fields)

## Basis

[EGM-lite, alternatives, explicit source links](../docs/designs/bellicourt-exports.md) and [repeatable commands, versions, timings and limitations](../docs/tests/bellicourt-exports.md). [Installed Petroglyph manual](https://hosting.zaonce.net/thegreatwar/modding/TGW-MAP_Editor.pdf) local edition `$C/work/manual:1244–1300,2534–55,2661–95,2788–93,2978–3002` governs placement, clear and save. [Official example](https://store.steampowered.com/news/app/2109370/view/7038615889388930200), `$C/work/ref/FAR_HSTY_MOD_VIMY_RIDGE01_Instances.xml:42–66`, same stem `_StartObjects_{CP,ALLY}_001.sob:1–428`, `Instances.xml:5711–35,6946–68` for seat-local structure, not source objects. [Sheet 62b.NW](https://commons.wikimedia.org/wiki/File:Trench_Map_62b.NW_(Bellicourt)_(detail).jpg), [Bean VI 943–44,974](https://s3-ap-southeast-2.amazonaws.com/awm-media/collection/RCDIG1069560/document/5519057.PDF), [ABMC VI 373–75,378,383–84](https://www.abmc.gov/wordpress-uploads/Section6.pdf) via [W3 research](../docs/research/quentin.md), for orientation and mixed frontage, not authentic command positions. W5 `tools/bellicourt/field.py:7–42`, W13 `tools/bellicourt_start/check.py:15–25,116–238` determine precise positions and signatures.

## What to do next

Review independently, off-line. Keep this separate from stock W10, especially if considering any later terrain/CTRL/SHARED replacement: a different field invalidates the grounding and route evidence. No casual substitution into a newer map. Before a smoke, lead must resolve wrong default Allied AI command and readiness ordering, field joins and Cloud isolation. Require two correctly owned named HQs, no duplication, attached buildable neighbours and viable footprint, 1:2 claims, ten real exits with observed owners/debits, supply and eligible troops. Re-run calibrated analyser and simulator from both sides and only then consider an authorized short smoke. Don't infer from coordinates or metadata. No new duty or release clearance.

## Outcome

Both original exports independently reopened against W5 in offline public editor 0.204.822194, Proton 11.0-3. `$C/work/runs/{finalcp,finalally5}/{terrain,loaded,anchor,spawn,command}.{png,txt}`, 94.66/106.82 s, six matching property panels. The editor's second Save As populated marker HUMANPLAYER and inherited gold 800; Allied needed automatic numbering and a Y correction in properties. **Unchanged W13 exit 0**, Python 3.14.4, 0.245 s for both + omission XML; see [full test record](../docs/tests/bellicourt-exports.md). SHA256 for independent transfer verification:

* CP 9,175,417 bytes `f1455ed72f8fbeb5c07a907e658e74947579dbf60ff729eb650b91bdbd0eb34b`
* ALLY 9,175,427 bytes `8185344b08bbf625902620aafb84ba5810cb0f8fbc22fb60d03d057863f21736`
* XML 1,690 bytes `bd392903dcae746291c026a352f6bef3778343f3545534c6df27520438492ea2`

W2 survey (9 cases in 1.014 s) remains incomplete. Both commands are on the intended lattice with the intended child attachment in the file. **Check southern Village routes first**: provisional straight links within 54.47/68.81 game units of Allied/Central HQ centres, not reliable clearance. Eastern middle transfer increases shortest model Central Village approach by 33.6%. No stock tuning, no runtime or AI claim.
