# Lead handoff · 27 Dec 2026 · 05:43 UTC
- [Ledger](PROGRESS.md): 8/14 mechanics, 0/8 systems. Deep Front and Enemy Commander active. Day 10 unchanged.
- [0.22](docs/FRONT.md): eight regions, 30 overrides. Hold player distribution. Never play the two retired marker builds.
- [Held Ground](docs/tests/held-ground.md): only the visible rule and four-company cap remain on the Verdun retest.
- [Grove](maps/grove-saves.md): ten additions and five replacements saved, not bound. Editor window closed.
- No game, seal or GO outstanding. Gemini restored the resting pin and coordinates checks during rotation. Read `../DLL-HANDOFF.md` from 05:38.

## Decisions since yesterday
- [Tali](OWNER-DECISIONS.md#active-rules): protect held flags for both armies. Four infantry, no tanks. Campaign cover and mud on. Sample final maps by size and terrain, not individually.
- Options → Mods for settings; Mod Manager → DLL MODS for modules. V2 on, others off. Intro film parked. No AI media. OTT never merges.

## In flight
- Neon `w/neon-ai-cheat-handoff` #901: settings return, resolving review. Exclusive check from 05:40 → Flags → lead.
- Flags `w/flags-p233f-hud-and-fixture`: one PR including March pin, both seats, TEST ownership, replay, evidence and plan.
- Gemini: prebuild, pins, AI. `w/gemini-step2-schema2` awaits selector integration. `w/gemini-hg-ai-receiver` and `w/gemini-gq-mocks-fixes` are separate.
- W72 `w/W72` formats and W83 `w/W83` consolidation stopped; preserve. W114–122 removed. W123–127 not dispatched.

## Next in order · `d=/tmp/opencode/lead26`
1. P234a first after #901 squash. Follow `../neon/P234a-plan.md`. Gemini prebuilds **neutral**, Neon seals. Verify plan, evidence access, Claude clearance and Gemini pin before one `bash $d/go234a SHA ZIPHASH ZIPPATH` for Tester1. Capture `P234-SETTINGS`, no reload.
2. After restoration and Flags squash, agree P233f with both graders. Battle 2 only, load `P233-D-HG-VERDUN`. Gemini prebuilds **30 ANY**. Lead adapts `$d/seal233e` and rehearses actual extraction before the same clearance chain. Never reuse an old GO.
3. `../lead-orchard` (`lead/orchard` 9c027416): merge master, reconcile docs and pins, rerun gate after lint fixes. Switch to 40 rows only after Verdun. `$d/campaign23/supplies` requires clean `../lead-field-list` at merged 0.23.
4. Submit `lead/flanders` briefs before dispatch. After Gemini’s selector, integrate `lead/dated` → `lead/appearances` → `lead/banks` (16d8ee11 unfinished). Carry `newBorders` then `fixedBanks` through `for_region`. Test reversed roles and refresh adapter pins.

## Risks and gotchas
- Serial permission first, then `bash $d/thermal && bash $d/gate` in dedicated worktrees. Shared master. Never write through `work` links.
- Stock overwrites row 2; no third row. TEST requested trenches before ownership. No spawned markers. Quarantine P233c.
- Never prelist a new save. On error or unexpected exit flush `STOP` immediately, no dismissal. Even negated `crash`/`crashed` stops copy 1. Use `paused` for questions.
