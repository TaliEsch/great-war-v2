# Startup stalls · 16 Dec 2026

**Two stalls after enabling a mod, one on first launch.** Not enough evidence to blame activation or a specific archive. The 0.7 ZIP failed once and passed once. A single warning frame cannot diagnose a stall. Check startup separately from Loaded, campaign selection, return from battle and receipt delivery.

## Five runs, UTC

Full PNG capture times under `../play-evidence/P<n>/` (private, rounded seconds), compared to the recorded action, **not** to unobserved process creation. The sampled game filled the screen. No OS-level focus trace exists. No desktop interaction or input to dismiss this screen was reported in any run. Only P4 reported the system's “Is Not Responding” dialog; absence in other samples does not rule one out later.

| Run | Anchor | What followed, with no input to the warning | End |
|---|---|---|---|
| [P4](../../workers/P4-report.md) 0.7 | Accepted restart 12:12:11 | E01h–p warning at +20 to +188 s, nine identical frames. System prompt +228 s; worker stopped, OS frame discarded. | Claude closed and restored after interruption. |
| [P6](../../workers/P6-report.md) 0.6 | Runner 12:52:59–12:53:03 | **No menu or restart**. G01a–f warning 12:53:16–12:56:16, six identical frames. No input at all. | Closed, removed 13:09:35. |
| [P2](../../workers/P2-report.md) receipt | Accepted restart 14:16:52 | D01k–m warning +20, +149, +302 s. Three identical frames. Stopped observing, not proof it stayed stuck until shutdown. | Time limit, removed 14:39:03. |
| [P5](../../workers/P5-report.md) 0.8 | Accepted restart 12:36:14 | F01i intro +27 s, yellow Loaded F01k +166 s. No dismiss input. | Campaign played; time limit, removed. |
| [P7](../../workers/P7-report.md) 0.7 | H01h pre-confirmation 14:43:31 | H01i intro 14:44:14 (≤43 s from acceptance, exact click time unavailable), H01k Loaded 14:46:32. No dismiss input. H01a on first launch also showed the warning, H01b had moved on 51 s later. | Campaign played; closed, removed. |

Independent comparison: exact decoded RGB equality across **all** E01h–p and D01k–m originals (2560×1440). G01a–f and passing H01a match each other; compared to D01k only the bottom-right notification rectangle differs. A notification is neither proof of lost focus nor a safe target. The other passing path F01i and H01i both show the intro title. No common missed button or visible “press a key” instruction. These observations fit a startup hang or intermittent delay, not a required confirmation. No proof of a codec, driver, focus, overlay or mod fault.

## Runner and restart boundary

Checked all five `runner.log` files, the runner's timestamp markers and its launch command. It discards Steam launch output and keeps no Proton or client log in these runs. P2 retained only completion lines. `game restarted itself` depends on noticing a gap between Steam sessions; a missing marker is **not** proof of no restart. No personal logs inspected. `game-shot` records pixels; `game-key` sends a global key, not a window-addressed event.

`real-game-mod` stages files only. `real-game-run` has no preselection flag. The mod manual (`work/web/manual.txt:2241`) requires Status → Confirm → restart; lines 2347–2361 concern the editor, not the campaign. Skip confirmation only if this exact kit is already the only Loaded entry. No direct game invocation, new launch arguments, profile, Steam or helper edits. A future preselection experiment would require a supported mechanism and a Claude-maintained runner change inside its guard; it would not address the P6 first-start stall.

The private ModTools reference `xml/GameConstants.xml:7468` selects `UI_INTRO_CINEMATICS`; `xml/InputTranslatorConfigurations.xml:1074–1099` maps Space, Return, Escape and left click to **skip UI animation** in that context. It does not say whether the photosensitivity warning is in that context, or whether a hung client processes the key. That makes Space a plausible probe, not a required acknowledgement. It also means a late key could skip an intro that just began. Do not send a key once motion is visible.

The stock reference `Client.logger.properties:81–94` configures application and error files with append off. This does not establish that any particular live file exists, that it survived a restart or that it is safe to collect. If another stall occurs, request runner-side phase timestamps and a game-foreground boolean only, not raw client, Steam, keystroke, window-title or profile data. The helper is maintained by Claude.

## P8 diagnostic only

Allow at most **one Space in the whole run**, not a general brief change. Time from the first clean warning frame in that phase. Wait ≥60 seconds; require an unchanged game-only warning throughout the samples, clean recent full-screen foreground confirmation and no prompt, overlay, desktop, owner activity, safety stop or doubt. A notification is not a clean sample. Recheck with a fresh `game-shot` immediately before input. No key if normal progress, a modal or focus uncertainty. Never Enter (default confirmation), clicks, queued input, retries or window switching. If the game looks unresponsive at OS level, stop without input. Capture the immediate result, then again about 30 s later if still there. If still unchanged 60 s after Space, or stalled without a safe probe for 180 s, stop and let the runner clean up. No second attempt even across restart. Record times, phase, whether a key was actually sent and its apparent effect. A pass without input or progress after one key does not establish causation. No new standard shortcut without repeatable evidence.


### P8 result · startup only

On the **same diagnostic receipt archive** as P2 (not an integrated daily), the worker recorded restart acceptance 15:34:55.500–.758 UTC. Lead reviewed `../play-evidence/P8/J01h` (publisher logos, +19 s), `J01i` (intro title, +26 s) and `J01k` (15:37:47 UTC, **V2 Verdun Receipt**, Campaign, yellow Loaded; every other visible entry unchecked). No Space sent; no system nonresponse reported. The warning did not require acknowledgement on this run. This is a second archive that has both stalled and passed, alongside 0.7.

**Decision:** do not add a routine warning key to future briefs. The probe was never exercised. Startup recovered on the next authorized run, not by an identified fix. Keep the no-input baseline and require better evidence before changing it. Loaded does not establish a working campaign, receipt or persistence.
