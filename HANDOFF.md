# Lead handoff · 26 Dec 2026 · 07:18 UTC
- [Ledger](PROGRESS.md): 8/14, 0/8 systems. E218 promoted Deep Front. No repeat of P216 or P218.
- [Player archive](docs/FRONT.md) 0.17: both seats, improved pilot, orders, rain, bombers and commander. Day 10 unchanged.
- Lead owns campaign and maps. Water review blocks further saves: seven flags across 14 saved and nine western fields.
- No lead launch, switch, pin or editor clearance. Péronne d1 closed; preserve the isolated room.
- Gemini owns AI/engine/pins, Neon settings/loader. P226a partial; Tester1 started P226b at 07:15. Check the board.

## Decisions since 24 Dec
- [Active rules](OWNER-DECISIONS.md#active-rules): fixed region/depth for both sides, season changes appearance. No hand fixes or scripted craters.
- [Checklist 11](docs/designs/map-layout.md#checklist-before-the-map-editor) applies retroactively: match water like roads. Claude reviews batches. No game per field.
- Campaign AI at full strength, stock bonus presets. Signed setup is the master switch; stock UI for per-mod DLLs. [Plan](PLAN.md).
- Anyone can book free testers. Claude alone checks kits. Address testers only with their own jobs; keep loads apart.
- Before campaign risk, name the save (letters/digits/dashes) in plan and GO. **Never prelist a new save.** The runner registers it after capture and sealing. Only a load needs an existing entry.

## Workers
- W72 `w/W72` formats and W83 `w/W83` consolidation stay stopped. Preserve both.
- W113 merged (#820), removed. W114 `w/W114` (#822) checks pinned deployments. Only tooling worker. Check review, resolve findings, remove after merge.
- #821 briefs merged, **not dispatched**: W115 Clignon, W116 Soissons, W117 Stenay, W118 Thionville. Await overlays before authorizing PRs.

## Next in order
1. Dispatch W115–118 via `~/setup/twwf-start-worker.sh ID`. Tell W116 to include d2: copy the Près Béras brook −22400 with its source. W118: Orne x2547 misses the saved row ending x2480; check the western tip too.
2. Finish `../lead-water-lines` (`lead/water-lines`, 80bc0455, local checkpoint). Connect `streams.trace` to bank review, including stock and baked masks. Add synthetic tests and docs. All 23 first-pass results: board 07:08, `/tmp/opencode/lead26/check`.
3. Fix Soissons d1’s dark stock band in shared grading, not by repainting. Rebuild changed chains, check unchanged layers, period overlays, navigation inputs and templates. Post crops to Claude.
4. Resolve Péronne before another save. Request a new guarded serial editor window. Re-save only affected fields. Preserve originals.
5. Bind checked fields starting with Verdun via `depthData`, `--player-maps`, `player_front` and W114. Supply W113 bank surveys. Test both sides offline before planning actual campaign deployment.

## Risks and gotchas
- `../production-24/lead`: roll9, ties4 replaces Metz d1/Verdun d1/Thionville d3, west8 western nine. `../production-24/baked` holds 14 private exports. No assets in git.
- #771 changed the rules hash. Do not relabel old builds. Authenticate against their original revision; regenerate under current rules. TED wet cells alone miss shallow streams. Use actual shared SOB `Region_Water_00` and compare full translated bends.
- `../lead-west-saves` (`lead/west-saves`, c7b726cb) is **pre-review**, not for PR. Physical `work/` contains all saves. Move it back to `../production-24/first-room` before submission. Never touch profiles.
- Péronne `river-peronneb`: 13 meshes, eight magnets. Open Brush overlaps 677/766 and editor Y ±15520 → ±15736 exceed prior checks. Preserve raw and prove against stock before acceptance; do not relax guards.
- Private scripts `/tmp/opencode/lead24pm/`: `use-maps`, `roll-finished`, `build-valley`, `banks`, `west/` (archive and launch coupled!). Use `openchamber-heavy`, nice 19. Check scratch limits. Never write through work symlinks.
- `../lead-field-list` and `../lead-shadow` are empty planning branches. Merge master first. D0 = native 1, not necessarily the starting depth. Allied can be north. Château d2–3 lack a complete south offer; never borrow pilot ranks.
- Coordinate in `../DLL-HANDOFF.md` via `~/setup/board-post.py`. Use separate lead worktrees: Gemini also uses the main checkout.
