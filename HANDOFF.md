# Lead handoff · 28 Dec 2026 · 06:05 UTC
- [Ledger](PROGRESS.md): 9/14 mechanics, 0/8 systems. Deep Front and Enemy Commander active. Day 10 unchanged.
- [0.29](docs/FRONT.md): 56 fields, 19 regions, 136 selector rows. Offline only. Hold distribution.
- [DLL MODS](docs/tests/dll-loader.md) stays out of player builds. Options → Mods stays in.
- [Held Ground](docs/tests/sector-preview.md) needs a real order beyond the circles, not another grid drill.
- Both copies stock. No editor, booking, prebuild, stage or GO outstanding. No games until the new lead gets GO.

## Decisions since yesterday
- [Tali](OWNER-DECISIONS.md#active-rules): split whole regions with Maps. Both Arras fields use Vimy. Sample by size and terrain at the end. Editor beside checks, not games.
- Block the held sector at placement. No substitute markers. Realistic battle wear, stock materials first. No new gameplay effects. Graphics upgrades are research only.
- V2 built in, other DLLs off. Expose hooks to modders. OTT optional. Never merge `w/ott-compat`.

## Queue · Gemini assigns cores through rotation
- 06:05 UTC: 13 Neon. Gemini has 12 and 14. Read `../DLL-HANDOFF.md` from 06:00 for changes. No lead jobs.
- Gemini traits #976 and Flags skirmish #978 merged. OTT `w/ott-unit-traits` next on #977.
- Neon `w/neon-dll-mods-ui-look` #979: recheck Escape and warning. Text incident resolved, never merged. Never revive `w/neon-text-number-fixes` or its history. After the menu, start fresh from master.
- Maps #975 merged twelve paper fields only. Spring10 returned. Spring11 queued. Hold dry runs. Flags `w/flags-scars-engine` #981 separate. Hold save and client code until P240a.
- Branches `w/W<ID>`: W127 Épinal revised HQs `b336c073`, W128 Lunéville dry ground ready `c7e36d8c`, W129 Ypres needs four minutes for paper and a commit. Await lead clearance. Hold W124 Yser fords and W125 summit slopes. Preserve stopped W72 formats and W83 consolidation. W123/126 removed.

## Next · `d=/tmp/opencode/lead26`
1. Confirm core handback. Finish `lead/menu-look` in `../lead-menu-look` (uncommitted). Run `bash $d/look/style` then `bash $d/look/synthetic first` under the scheduler. Compare with `$d/modules/dry3`, including interruptions. Only the rendered run ID may differ. Claude approves exact bytes before PR and alone swaps after identical rerender on squash.
2. After Neon, P239b: Tester2, one visual visit, separate original pictures at equal scale, Cancel the warning. No examples enabled. See `$d/look/{seat-final,grade}`. Never reuse P239a evidence or ship `lead/module-proof`.
3. P240a separately: `$d/belt/from-gemini` is the seat draft. Fix `$d/belt/kit` modes. Rehearse the extracted [42 files](docs/tests/scars-look.md). Tester2, one cold start. Eight server files, bridge `log_only=0`, carryover `1`. Allied west, check sight at (−2800,3400) before firing. No client extension, campaign or OTT.
4. Resume `lead/luneville`, `lead/epinal`, `lead/ypres` with `$d/forest` (softu5, then softe3) and `$d/salient`. Use `$d/available` for legal starts. Paper PRs before production. Sign W129 JSON beside its copied masks. No inherited Vimy exceptions.
5. Campaign: clean physical `../lead-field-list` at exact prebuilt squash. Run `crest28/supplies` then `wave29/supplies` under `$d` (33→38→48), then rehearse extracted archive. Look for heading and sector refusal during normal play.

## Stops
- At most three scheduled single-core jobs, explicit handback. Freeze heavy work during loads. Keep 150 GB free. Never play either retired 0.22 build.
- Per run: agree graders and evidence access, Gemini prebuild, seal, Claude clearance, Gemini pin and verification, one GO. Never prelist a new save. On error or unexpected exit flush STOP before pictures. No dismissal.
