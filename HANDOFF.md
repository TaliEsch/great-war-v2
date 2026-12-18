# Lead handoff · 18 December 2026 · Day 4

## Current state

- Follow [AGENTS](AGENTS.md) in order. [PLAN](PLAN.md) and [ARCHITECTURE](ARCHITECTURE.md) are current through [E46](docs/tests/E46.md), #275. No game running. Last run hit the time limit (4), not normal exit. Guard drained, V2 removed and restoration confirmed 06:29 UTC, peak 81.750°C.
- [Ledger](PROGRESS.md): **one** verified mechanic (P5 Supply order), 0/8 full systems, no matched balance calibration. Growth due **18 Dec 12:46:48 UTC**. No credit for milestones or clock resets.
- Slot 1: [Relief in place](docs/RELIEF.md) started 17 Dec 23:30:09 UTC, tested, handover and expiry timing proven, incomplete run. Next [P57/E47](workers/P57-contract.md), no dispatch yet. Same 0.12, one package used.
- Slot 2 reserved: [owner paused AI](OWNER-DECISIONS.md#17-dec--ai-pause). No runs, research, designs, replacement mechanic or reading the AI study. Resume only by owner decision, **not** automatically at 16:00.
- Daily tagged, staged and played. **22 Dec evening unless cancelled:** only the verified [Day 4 skirmish subset](docs/SKIRMISH.md) qualifies today. No campaign or diagnostic kit, no scenery, no release. Work through at least mid-January, not a final deadline.

## Decisions since last rotation

- [Deep Front](PLAN.md#deep-front--flagship-persistence-date-method-cut): ×40 switched and ×11 stayed after losses. [E25](docs/tests/E25.md) verified a usable trench after a hold. [E27](docs/tests/E27.md) saw the same June ID after a 4→3 push as after a hold. Equal inputs cannot select different windows by date. Cut that method, not the pilot goal. Both Ground packages spent. No third build, same-map substitute or DLL now.
- [Depot 1A](docs/tests/E28.md) gave immediate capacity despite the two-turn label. [1B](docs/tests/E29.md) offered ordinary Depot I, not the site. Both cut; keep stock depots. Supply, upkeep, lab and unlock parity questions wait for Better AI.
- [E30](docs/tests/E30.md) and [E31](docs/tests/E31.md) verified Central deployment and movement at Bellicourt and Belleau. Early War is not proof of zero damage. Minimap orientation differs from preview. No balance, crossing or forest claim.
- [E40](docs/tests/E40.md) and [E41](docs/tests/E41.md): assigning group 1 to the lone HQ company before the reserve arrived enabled a real handover. Complete at 23:46, battle still a Minor Loss. P51 matched the opening but missed **14 game seconds** between 23:31/1 and 23:17 already failed under attack. Timing and cause unknown in P51.
- [E46](docs/tests/E46.md) upheld P50. P56 showed 23:31/1 → 23:29 failed before HQ contact and returned to campaign. First observation +190 not +150; duplicate `menu` capture after Esc, then time limit. No promotion. This reached measurement, **not** a free pre-measurement retry.
- Gameplay first. Freeze successful tools until a player-visible defect. [Four Layers](docs/tests/E23.md) played. Maps are data under shared operations, not per-field tools. The 18 Dec report-only nightly completed at `1cd89dd` (73 mutations, two survivors); [debt](PROGRESS.md#known-debt) deferred. Next night 19 Dec.

## Workers and worktrees

- **No busy workers.** P56 `w/P56` and E46 `w/E46` finished and retired after #274 and #275. No outstanding evaluator decision. P57 and E47 are briefs only; do not reuse a retired session or launch receipt.
- **Stopped, not waiting for review:** W72 `w/W72` smoothing (#224 held), W83 `w/W83` map consolidation. Preserve both and private oracles. No restart absent a gameplay need. Ten busy workers maximum, ≥6 GB free, one game.
- `../lead-relief-trial` (`lead/relief-trial`) is an empty planning checkout at `1d49180`, no PR or implementation. No integration before verification. Preserve private data in detached checkouts, notably `lead-format-room` and `lead-slice-export`. Never write through shared `work` links.

## Next actions in order

1. After fresh-session clearance check master, guard, [P50 originals](docs/tests/E40.md) and the pins below. Dispatch **P57 then E47** with `~/setup/twwf-start-worker.sh ID`. HOLD. Require agreement on all six contract blobs and the exact archive. P creates private text and PNG markers; explicitly clear E for those only. Require independent actual viewer observations from both.
2. Recheck `../RUNNER-SAFETY.md` locally, all pins, locks, pause, build and launch isolation. Check [startup timing and unique capture names](workers/P57.md) before release. Release P57 alone for **one** foreground heavy claim of `../real-game-run --mod <absolute ZIP> 30`. First client already alone Loaded or stop. No other worker launches, heavy jobs, PRs, editor or host changes through guard closure, removal and restoration.
3. After cleanup require the report tip. Separately clear E47 to check original P50 **and** P57 frames, logs and reports. No P51 or P56 substitutions. Only E47 may promote just `battle_variety` for this objective with actual evidence UTC and regenerated ledger. If inconclusive change method, never weaken the clock or identity test.
4. Inspect diffs, compare `tools/check` and full duplicates on master and each proposed tree under heavy. Same-repo `../pr-open` with plain `--why`, exact-tip `gemini-review` and `check`, then `../pr-merge` only. Retire with `~/setup/twwf-remove-worker.sh ID`. Batch follow-up notes and update both overviews and ledger.
5. Only if verified, consider a second Relief package combining the two fields and the objective. Require both field checks and fresh handover and expiry on that exact tagged master ZIP before trial. Otherwise keep the pair separate. No new mechanic before verification or an explicit cut.

## Operational pins

- **Current guard pin:** `v2-day4.1` General 0.12, `d5b5b3fb42e2`, private `work/relief-9igd54yx/V2-relief-d5b5b3fb42e2.zip`, SHA-256 `e77899ef9af25533622577ad29b78d52d5c59c0e17b9a2633648c433a5aa08a7`. No repin needed for P57. Build 17044257. A pinned digest never authorizes launch.
- **Skirmishes, not pinned:** `v2-day4` 0.6, `8c306755d04e`, `work/daily-0cju9xhq/V2-daily-8c306755d04e.zip`, SHA-256 `d9114343530231469746a3ecac1dc68692e8dd94f2b020eed6bebcd96a6f5e43`. Not the older 0.6. Retired 0.10 and 0.11 archive pins: `git show 1d49180:HANDOFF.md`.
- [P57](workers/P57-contract.md) `adaa1d018918cf418319139a2cff604b7ac47ea0` + [P56](workers/P56-contract.md) `5162325d73c42992cafb1da7d2f29fd89d69353d` + [P50](workers/P50-contract.md) `f68b8fa185f22c8d7cfc78a2d7a27d69e3576a40` + [P48](workers/P48-contract.md) `b4046b583d30080954591e994c06b49a10386183` + [P44](workers/P44-contract.md) `72dc359ff04fda5c7a5cf852ac2cffdce1e1de9d` + [P42](workers/P42-contract.md) `8aef79a2f2272306fadb9fd9ea8fe726cd20b0ee`.
- External `real-game-run`, `game-ready`, `game-session`, `thermal.py` at `7f20c05`; six desktop helpers at `fcf6b60`; compare `game-replay` to master. External fixture and mod guards still active. Pin changes only under all three idle locks with rollback. Read `../RUNNER-SAFETY.md`. No manual install, save, profile, Workshop, credential or Steam changes.
- Private lead aids if retained under `/tmp/opencode/`: inspect before use. `retained-handover` checks P50 metadata. **Do not reuse P56-only gates unchanged**: update `continuous-{launch-prep,attest,gate}` for the new IDs and all six pins before use. `single-claim` (SHA-256 `6abf70c0b408871a86e04cdb9d555c9809e8c321762dbfc2ce17ebfc97b376a4`) checks [isolation](workers/P50.md#launch) inside P’s shell just before exec. `dec18-check w/P57` then `dec18-check w/E47` from clean detached `../lead-review` under heavy, against current master each time. Check evaluator ledger against base separately. No script authorizes launch.

## Risks and gotchas

- Require only the matching running claim and latest external event RESUMED at launch. P48c reached 95°C before the client. Stop on interference or heat, never resume suspended processes. Invalid reading or ≥95°C immediate stop; ≥92°C for 10 continuous seconds also stops. No cooldown, CPU changes or unchanged hot retry. Guard through drain. Never extend a live limit.
- Settings persist. Current protocol: passive startup +150 s from **client #1**, not runner; stop on unchanged notice at +180. Only ordinary photosensitivity notices have general clearance, no other prompt. No activation, restart or Soldier replay here. [P51](workers/P51.md) clarifies P20: green attack preview, not lettering. An arrow alone is insufficient. Never reconfirm a pending order.
- Check both tabs and resolve slots before arming placement. Clear each preview immediately. Guard A and B first; one HQ, reserve separately north. Banner and roster order failed to establish identity in P44/P46. **No live input** in P57. A contested point can stop stock time while Relief continues; daylight reads the same stock timer.
- One serial pass from Continue, 12 bursts of seven with checks between, no log-follow timeout or parallel shots. Require positive→failure within 23:30 ±2 stock seconds, no breach, play through 23:25. UTC fractions reversed in P51; record monotonic too, never infer game time. Allow seven minutes for exit before starting the measurement. Lead never plays or grades.
