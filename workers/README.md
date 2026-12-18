# Worker essentials · 17 Dec 2026

Follow [AGENTS](../AGENTS.md), [SANITY](../docs/SANITY.md) and your assigned brief only. No worker dispatch by workers. No writing through shared `work`; use private 0700 scratch with umask 077. Commit every 60–90 minutes or sooner. Report ≤15 lines including evidence, gaps and next action. No self-certification.

Public source: keep private materials out of commits and PRs. All work including reports goes on `w/<ID>` via `../pr-open` with `--why`. Never push directly, merge a fork or change master.

## Evidence access before launch

[Project read access](../OWNER-DECISIONS.md#17-dec--project-read-access) is not permission to browse other runs. P alone writes the new private run folder (physical, mode 0700, umask 077). Before release, P and E independently open a harmless text marker and synthetic PNG there using the exact viewers and paths intended for evidence. Both report what they saw. A readable marker alone did not prevent [P15’s stop](../docs/tests/E5.md). No desktop capture for this check. On denial stop and notify the lead, never copy or bypass. E reads only, after explicit clearance.

## P workers only

Name any private screenshot shorthand `shot` or `capture`, never `snap` (a system package command). The supported helper remains `../game-shot`.

- No launch until you and the independent evaluator agree on a short pass contract. Verify exact ZIP, revision/digests, owner pause, approved duration and game build. One `../real-game-run --mod <ZIP> [minutes]` foreground inside the heavy claim; no retry. Steam offline. Leave runner cleanup intact. No other game, editor, settings, save folder, Steam or profile access.
- Private `../play-evidence/<run>/`: `runner.log`, UTC actions/phase log, focused TEST state text and named frames. One temporary preview at a time in a private ignored physical directory, remove after viewing. `../game-shot <file.png>` gives 1280×720 click coordinates. Record original frames at evidence checkpoints and unexpected screens. Keep frames private.
- [Dedicated desktop](../OWNER-DECISIONS.md#17-dec--dedicated-desktop) supersedes older desktop instructions in briefs: clicks, typing, focus recovery and macros allowed. No per-click shot required. Use `../game-click X Y [left|right]`, `../game-click --hover X Y` (move only for tooltip evidence, no button), `../game-key esc|enter|space` for the game; these still refuse lost focus. `../game-focus` can restore it. A wrong screen means reorient, not an extra attempt. Never interact with Steam, account settings, credentials, `.env` or keys. Measurement and role boundaries still apply.
- Only when explicitly assigned in a handover contract, `../game-key assign-one` (Ctrl+1) or `../game-key select-one` (1) in a confirmed battlefield view. Require visual evidence of the original company and its group membership. An input error means stop; do not resend.
- When released for [checked replay](../docs/tests/fast-return.md#checked-route-to-battle), log `../game-replay` output with the phase record. Its own pinned references only; do not browse other runs. Inspect the handoff. No segment repeat or automatic attempt after a refusal.
- Stop and report owner conflict, unexpected prompt, Steam/auth, lost temperature or a [thermal stop](../OWNER-DECISIONS.md#17-dec--short-loading-spikes) (Tctl ≥95°C immediately or ≥92°C continuously for 10 seconds), crash or uncertainty. Never change settings, skip warnings or operate helper internals. [17 Dec exception](../OWNER-DECISIONS.md#17-dec--project-read-access): the ordinary game photosensitivity notice may be acknowledged on either client with a normal game key or click. No other prompts or safety overrides. Report warning, Loaded status, reactivation and restart separately. Correct ZIP only in Mod Manager. After 20 actions without progress apply AGENTS reflection, never override a stop.
- Only when assigned: add `--capture-fixture DF-1916-05-19-32` **or** `--save-fixture DF-1916-05-19-32` before minutes, never both. [Exact TEST build](../docs/tests/fast-return.md); runner alone handles files. No typing/overwriting. Report Load listing and loaded state separately. Never Continue an unknown game.

## E and W workers

- Evaluator agrees criteria before launch, then checks original text, screenshots, logs and report. Fail any unmet criterion; distinguish missing evidence from a negative result. Only an evaluator may set a mechanic true. No live operations.
- W workers are offline. No desktop or live tooling. Read `../RUNNER-SAFETY.md` for explicitly assigned runner work; synthetic roots only. Editor only if explicitly assigned, through the isolated launcher and `../editor-lock`, never `--game`. No borrowed mutable files, chmod of shared hardlinks or writes to another checkout. Use [architecture](../ARCHITECTURE.md) for tool boundaries, environments and checks.
