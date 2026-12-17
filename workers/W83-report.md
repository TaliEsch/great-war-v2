# W83 · Maps as data

A new field shouldn't need its own program to generate heights, paint and approach graphs. Cambrai and Quentin now describe those inputs in `maps/<field>/relief.json`. See the [shared render command](../tools/maps/README.md).

## Inventory at c647505

Run `git ls-tree -r --name-only c647505 tools/maps/{bourlon2,cambrai,quentin,thionville,waist_finish,woodland,historical,fields,studio} | grep '\.py$'` in Bash. Scanned AST imports (including relative package imports), main guards and docstrings; checked dynamic callers and file effects in source. 95 modules. Below, `*` denotes a `python3 -B -m tools.maps.<folder>.<name>` entry point, not permission to run; arrows give results or consumers. Other names are libraries.

- **Relief and artwork.** `cambrai/bourlon*` study geometry → PNG and graph, Bourlon terrain. `quentin/field*` cut and anchor plan → PNG, guide, portal graph, studio checks; `tint*` relief → vertex/preview TGA and bundle reference; `harvest` relief → autumn pair for scenery.
- **Bourlon2.** `terrain` field/options/scenarios + raster → masks, points, constraints for fields and `build*` (Saddles art, guide, manifest, sums). `models` masks → mesh/grid solvers; `control*` cases → race dossiers; `independent*` same scenarios → distinct launch and path audits.
- **Woodland.** `terrain` Belleau plan → height, guide, placement checks; `access` layouts → routes, loss and overlap tests; `build*` both → images, reports and sums. `editor/paint*` relief → June and preview; `seed*` height reopen + object template → XML seeds and companions; `competition*` saved anchors → route and race dossiers; `dossier*` layers + panels → field audit/manifest; `checkpoint*` intermediate saves → south checkpoint index.
- **Thionville** (Ground lead owns integration). `plan` → window geometry; `relief` → heights; `territory` → edited capturable bits; `reserve` → zone masks; `author*` these plus verified inputs → import and layer seeds. `readback*` four saves → restored vectors/assets; `layout` plan → paid requests; `probe` requests → TEST scripts; `kit` checked assets + scripts → trial package inputs.
- **Receipts and reopens.** `waist_finish/intake*` sealed manifest → private copies; `audit*` exports + panels → checks, manifest or competition; `paired*` original vs revised → regenerated dossiers and byte comparison; `reopen*` edit pair → differential checks and revised bank.
- **Fields.** `intake*` pinned handoff → receipt; `relief` PNG vs design → height and position checks; `survey` receipt, panels, roles → verified starts. `bourlon_sparse*` pinned receipt → clearances and survey; `waist_cores*` target boxes → brush coordinates and panel checks; `waist_evidence` old/new banks → class and deployment comparisons for `waist_extension*` pinned revision → stage. `minimap*` preview vs overhead → alignment. `deploy` anchors → scripts, `rehearse*` scripts → stub exercise, `tile` anchors → art and briefing, `reserves*` receipt → setup sheet. `stage*` reviewed receipt → private tree; `contract` saved files → readback; `kit` authorized payload → sealed archive.
- **Studio.** `_cli` script → package dispatch. `verify*` exports vs design → route/height checks; `bellicourt*` fresh layers + examples → role seeds; `survey*` SOBs → case graphs and W2; `bundle*` saves + panels → W5 manifest. `crossing*` W5 → control seed; `cross_bundle*` reopens → skirmish inventory. `deployment*` redacted observations vs starts → differences; `field_sheet*` preview + starts → reference. `scenery*` inventory → visual copy, paint and checks; `forest*` saved field → stand copy and region check; `season*` season sets → movement checks; `pockets*` panels → command clearances; `seam*` changed boundary → differential audit. `cross_stage*` verified files → private trial, using `smoke_card` diagram and `integration` three-card payload comparison.
- **Historical.** `bellicourt/__init__` package only; `field` pins, roles → validation and studio; `cards` geometry → diagrams; `stage*` authenticated files → diagnostic overlay; `study*` local sources → overlay audit; `bellicourt_start/check*` scripts + starts → signature checks.
- **27 test modules**, `tools/check` runs fixture → assertion controls. `test_` suffixes: bourlon2 `field`; woodland `woodland`, editor `waist`; historical/bellicourt `stage lua`, bellicourt_start `check lua` (stub observers); fields `contract deploy intake kit minimap relief stage survey tile waist_cores`; studio `deployment editor field_sheet forest integration layers pockets scenery season smoke_card`.

## Terrain replay

From this change's checkout under a heavy claim, in one Bash process:

```bash
set -euo pipefail
umask 077
export OPENBLAS_NUM_THREADS=1
t=$(mktemp -d /tmp/opencode/relief.XXXXXX)
mkdir "$t"/{old,new}
git archive e1d5565 tools maps | tar -xC "$t/old"
git archive HEAD tools maps | tar -xC "$t/new"
cp "$t/"{new,old}/tools/maps/tests/replay.py
(cd "$t/old" && python3 -EB -m tools.maps.tests.replay legacy)
(cd "$t/new" && python3 -EB -m tools.maps.tests.replay current && python3 -EB -m tools.maps.tests.replay compare "$t/old" "$t/new")
```

Same interpreter, public design inputs, seeded images and synthetic SOB records on both sides. No game, editor, installation or private evidence. Compare every file, including both W2 reports, nine survey variants, both paints/previews and the downstream Saddles kit. Both partial graphs must remain incomplete. Only source attestations differ: `manifest.json` replaces `cambrai/bourlon.py` with `maps/cambrai/relief.json`, `mapformat/{design,cpd}.py` and `mapio.py`, and rehashes `bourlon2/{terrain,build}.py`. Recompute each exact ordered input block and the entire `SHA256SUMS` independently; compare all remaining bytes, including unchanged source pins. The historical portal source label is part of the frozen graph.

Replay against e1d5565: 24 byte-identical files (SHA-256 of `compare` stdout after its two attestation lines: `3ca56b8e1e1874ade01b6556d7dd29037482ce7f3788db058a97d06731a579d1`). In both scratch trees independently, refusal controls changed trailing bytes, source membership, hash, order, indent or map bytes and rebuilt checksums; also tested checksum padding and an extra file. All 16 rejected.

All tracked `tools/maps/` lines (`git grep -I -c '^' REV -- tools/maps`, sum all and `.py`): Python 23,545 → 23,528 (−17); all text 25,196 → 25,181 (−15). Still +157 Python vs f5d81dc. Includes new replay and tests.

Next after squash: shared survey and receipt checks. Remaining seven families and native reopens are not proved by this slice.
