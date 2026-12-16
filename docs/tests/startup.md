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

## P8 campaign control · not daily evidence

Lead review of `../play-evidence/P8/`, receipt `d3a733479fba` only. After the successful restart, **Mod Campaign** → Allies (Trainee) showed the exact receipt description (J02c) and **V2 | VERDUN RECEIPT** loading title (J02d). May 1916 introduction and Research Grants appeared (J03e–f); Verdun French, Thionville and Metz German (J03g).

- J04c–d: a figurine below the Thionville label opened **Verdun → Metz**, not Thionville. The worker cancelled before committing. J04i: after targeting the label the region was highlighted, but no pending battle panel established that route. Do not infer an attack from an arrow or map position. An accepted battle and return were never observed.
- J08o and J08q: on the German turn, **Enemy Spy!** at Noyon, orange circled check, no purchase. Worker reports one acknowledgement at 15:50:08.512; J08r at 15:50:11.501 shows June and unchanged owners. This was an ordinary campaign notice, **not** the startup warning. The passage of time alone cannot establish the click was necessary. For comparison P7 H08e–i showed the Lille report for at least 91 s; it had cleared by H08j. P7 did not document an acknowledgement input.
- No AI battle or V2 receipt seen. This is an empty-turn control, not evidence of a working listener or evidence against it. A signal never received and one correctly ignored look the same here. Do not include a receipt or mark regional memory verified on this result. No third attempt with the same loss-dependent diagnostic. A different approach needs a visible check for **successful acquisition** before testing next-turn recall, without assuming that tactical damage crossed into the campaign.

## Next run · phase evidence

P8 closed normally and the runner confirmed removal at 15:53:31 UTC. Claude confirmed the profile matched the backup. **After P8**, Claude added timestamped UTC markers to the normal `real-game-run` output. No historical focus data can be recovered from this change. Keep the worker's private `runner.log` and identify each client separately: `run started`, `game client start #n (N s after run start)`, `game client exited (start #n)`, `game in front: yes/no` transitions. Do not launch or edit `game-markers` directly.

For a future stall, compare time from that client's start to the warning and the first moving frame, as well as restart acceptance to client exit and the next start. Note focus changes during the same interval, inputs (including none), any system prompt and closure. An absent marker is unknown, not evidence of focus or a freeze. A foreground marker alone is not permission to act; require a fresh game shot, stop on conflicting focus or owner activity. No routine input on the warning. Do not collect titles or personal logs.

## P10 · a missing marker is not permission to act

Lead compared the private `../play-evidence/P10/{phase,runner}.log` records. Client 1 started at 18:09:27 UTC. After the activation confirmation at 18:12:32.499, the runner recorded client 2 starting at 18:12:34. Its last recorded foreground state was still the initial “yes”. The worker reported a non-game view at 18:25:40.296 (L08d, discarded). No later input or capture appears in the phase record. Client 2 exited at 18:39:27 at the time limit; the runner reported V2 removed and returned at 18:40:02.

This is a discrepancy, **not** proof of continuous focus, a particular cause or a missed OS transition. A fresh inspected frame overrides the marker. P10 correctly stopped input on conflict. Claude confirmed the marker samples every two seconds, so the discrepancy could reflect a shorter interruption or a misread frame. The frame was discarded; cause unknown.

**P11 clarification (Claude 18:44):** after cleanup and desktop clearance, [the return test](../../workers/P11.md) may check one fresh game-shot if focus appears to change. Suspend input first. Only if the actual game is clearly in front with a safe inert area may a single game-click there restore keyboard focus. Recheck before continuing. A desktop overview, background window or unclear target is not eligible. Owner activity or a safety stop always takes precedence.


## P11 · Activities overview confirmed

At 18:44:20 UTC the runner logged client start and `game in front: no`. The worker reported overview-only views at 18:44:36 and 18:44:57 and sent no input. Claude independently observed GNOME Activities with the game's main menu (822194) in a thumbnail. This is consistent with the marker. What opened Activities is unknown; it does not establish the cause of P10. No campaign measurement. Do not resume P11.

For subsequent runs use the [current focus protocol](../../workers/README.md), not the earlier P10/P11 discard practice. Study the full frame, retain explanatory evidence privately, and send no input outside the game. Recovery only through Claude's approved runner helper once announced.
