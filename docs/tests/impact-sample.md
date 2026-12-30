# Where did the barrage land?

A player returning to this stretch of front should find the churned ground where the shells fell, not a dark disc under the aiming cursor. Before the campaign records any marks, test whether a one-second server sample sees individual explosions in the first place.

## Private trial

`python3 -B -m tools.finish --TEST impacts` from a clean checkout, with the checked build 17044257 study inputs. This is not the [material comparison](scars-look-stock.md). The six-file TEST kit changes just the skirmish map script on `FAR_30x22_MAP_01_1918`. It calls the normal map handler and samples only during battle. Use the neutral server host in log-only mode. No ground, effects, damage, cover, save or player settings changes. No campaign attachment.

On River and Fields, Late War, identify a British Heavy **Precision Barrage** on legal dry ground. Record the card, aim, cost, firing interval and scene. For the defended trial, fire one early Precision Barrage and allow time for the aftermath and return. Distinguish opening, hostile and overlapping fire. Do not assign ambiguous explosions. Compare space only when observed aim centres are at least 3,200 map units apart. Otherwise compare time windows, or report just one.

## Read the sample

- Match the battle map and clock with the bound server log's PID, VM and UTC. `IMPACT` probes the log with `ready`. Only `start` at tick zero confirms that the timer started. A `stop` line gives the reason, requirement and observation. Expect one `tick` or `gap` per timer call, not necessarily per wall second. A missing stream or unexplained gap is not a zero.
- `first`, `move`, `replaced` and `absent` carry Lua-local object ID, type, XY and history. `absent` means first later **complete** sample without it. Report first/last observed ticks and count. A single observation establishes no positive dwell. Treat histories spanning gaps or the end as uncertain. The end line counts live entries at the last valid tick, not at the end of a gap. A zero `last_valid` means no complete sample. An abrupt exit may leave no end line.
- Separate the targeting spell from the individual `ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT` centres. Report unique observed histories, distinct positions and offsets from attributable aims. The unmodified scanner's `ground` counter includes moved centres rounded to map units. It is **not** a shell count. Airbursts, smoke and unknown types are not ground HE.
- `seen` includes every object in the bounded set. `env` counts the exact `ENVIRONMENTSPELLOBJECT` rows. These still require valid, distinct IDs and go to the scanner, which ignores that type before reading coordinates. They never enter spatial history. No other type gets this exception.
- A sample over 128 objects or with an unreadable spatial row or identity does not replace either live set. A bad coordinate gives a `position` gap with a count and the first unreadable object’s ID, type and axis results. `partial` lines show other readable positions in that sample, **not** new arrivals or dwell. Their separate 512-line budget ends at `partial_cap_reached`. The timer continues after a coordinate gap; ten consecutive failures to collect a bounded set with trustworthy identities, or 1,200 ticks, stop sampling. After 512 change lines, `cap_reached` and the dropped count mark incomplete histories.
- Within **each** 512-line budget, opening bombardment (`PREBATTLE_ARTILLERY_BOMBARDMENT_EXPLOSION_SPELL_OBJECT`) and reconnaissance (`RECON_MISSION_FOW_REVEAL_SPELL_OBJECT`) share a limit of 128 lines. `background_cap_reached` or `partial_background_cap_reached` marks the first omitted background line. Report these omissions separately from drops at the full limit. Never use a capped stream to infer a missing object's lifetime.

Only an independent, authorized combat-generation log can supply a comparison count by type and time. Never equate a Lua ID to a network ID without a verified bridge. This does not prove coverage, Z, physical contact, damage, persistence or a visible scar.

## P265a · 30 December · the gun was ready

The British player spent 90 Supply to place a heavy gun on River and Fields. The last picture shows the pointer over **Begin Battle** in the confirmation window. The helper returned a refusal. No firing was observed. The independent assessment passed setup and loader attachment through deployment, failed normal exit and left the barrage unassessed.

- **Setup.** Build 17044257, source `1cee6c22`, archive `a85d2421`, neutral eight `76b1d87f`. Picture 13 showed **V2_TEST impacts** alone loaded after restart. Pictures 22 and 28 showed Late War, Summer, British Empire Infantry, Soldier and 20:00. In the supplied layout, pictures 36 and 43 show 6,580 → 6,490 Supply and 0/30 → 1/30.
- **Observer.** Loader processes 424 and 712 each attached with logging only. The latter attached to two Lua environments on map load. Neither attachment proves the battle timer ran. There was no `IMPACT` line, not even `ready`. Do not count this as a sample with zero explosions.
- **Interruption.** At 04:04:25 UTC the guard returned 75 on confirmation after picture 47. The pilot had skipped some board and status checks and wrote “confirmed” concurrently with the request. That note is not a receipt. An offline replay accepted the 45 earlier records and rejected the stops. It did not establish the exact cause of the refusal. Read the board, phase and safety state serially, wait for the helper to return and report what actually happened.
- **Closure.** The emergency stop ended input and pictures. The game drained with no process left. Withdrawal restored both stock builds and the original settings, but returned 1 because one saved mod selection remained. Nothing cleared it by hand. A saved choice cannot identify what is loaded in a later process.

## P265b and P265c · 30 December · the saved choice

Both attempts used the same six files and observer as P265a. Neither reached the gun.

- **P265b.** The first progress line named the run but omitted the observation after it. Start was refused before the game opened. An offline replay reproduced that refusal. Adding the observation to the example made the line valid, and a stop still blocked it.
- **P265c.** Picture 04 showed **V2_TEST impacts** alone loaded. The pilot cancelled without toggling anything. Picture 06 showed the pointer over Skirmish. The guard stopped the game before the click. The final observation reads 04:27:29.902 UTC, about 0.76 seconds later than the file modification time even after the stop. The progress reader refused that future entry offline but accepted each observation at its own recorded time. A separate clock test did not reproduce the discrepancy. Its cause remains unknown.

Both attempts ended with no game processes left. Withdrawal restored the stock builds and original settings but again reported one retained selection. Only the in-game list in P265c showed what actually loaded. There is still no battle sample, shell count or ground position.

## P265d · 30 December · the gun was overrun

The same kit reached battle. The gun stood alone. Picture 46 showed 32% health; by 47 it was gone. The player surrendered without firing Precision Barrage. The independent assessment passed setup and attachment, failed the sample stream and normal exit, and left the question of shell positions open.

- The timer started on River and Fields. In `step4-420.log` (lines 5–37), 22 of 25 samples reported unreadable positions. At tick 14 the only observed object was an opening bombardment effect, absent by tick 15. Ten more gaps stopped the timer before the first live battle picture. The old log gives neither the offending type nor the failed axis. It does not establish that this effect caused the gaps.
- The progress guard stopped the run after Great Loss, before the player could turn the kit off. Both games drained. Withdrawal restored the stock files and settings, but left the one saved selection in place.
- For the next trial, defend the gun and HQ. The revised observer keeps reading past coordinate failures. An offline replay of the gap sequence, with **synthetic** missing values, reached later complete samples. This says nothing yet about what the engine returns or how many shells a one-second sample can see. Do not turn a missing position into evidence that a shell landed or an object vanished.

## P265e · 30 December · deployment only

The manager showed only the impact kit loaded. Picture 17 showed the deployment screen on River and Fields. The player selected Troop Deployment but the progress guard expired before the next picture. No infantry or gun was placed and the battle never began. The repaired observer has not yet faced the gaps from P265d.

Both copies closed and returned to stock. Withdrawal reported one retained selection. Settings differed from the opening settings and were left in place. Use the manager to check what actually loads next time. Keep the same player, kit and defended position plan under a fresh order.

## P265f · 30 December · the defended gun fired

Four British infantry companies cost 20 Supply. Two occupied the command trench and two held the left approach. The player put the heavy battery behind them, off the direct line to the headquarters. Picture 26 shows five units deployed and 6,470 Supply. The gun survived long enough to fire.

The player selected the battery from the bottom card. Picture 32 showed **Precision Barrage** at a cost of eight. In 33 the white aiming circle was on open ground beyond the infantry. In 34 Supply had fallen to 6,462, the action had dimmed and all five guns were still present at 76% health. A cluster of shell holes replaced the aiming circle. The change between 16:09 and 14:27 on the battle clock gives a firing window, not an exact firing time. The cursor position is not a shell coordinate.

By picture 35, at 13:09, Precision Barrage was available again. Supply and the battery’s strength were unchanged. This was one burst, not a comparison between targets.

**Independent assessment: the timer ran, but no shell positions survived.** Gemini matched all 742 samples to the battle. Only samples 9–14 were complete. In the other 736, object 744 (`ENVIRONMENTSPELLOBJECT`) had neither X nor Y. Partial observations ended at sample 118, after 210 opening bombardment rows and 302 reconnaissance rows. That was over five minutes before the gun fired.

Between pictures 33 and 34, the raw count rose from four to as many as thirteen objects at samples 440–459. The log gives no names or positions for them. Those changes cannot tell us which objects were targets, which were explosions or how long a shell effect lasted. The campaign scanner already ignores this environment type before asking for a position. Correct the private measurement first.

The player surrendered. Picture 39 reported no heavy guns lost. In the manager, picture 45 showed the test switched off pending restart. Pictures 48 and 49 showed the intro and the menu again. The 90-minute allowance and three minutes for exit expired before the player could check the list again. The guard closed the game at 14:04:29 UTC. No processes remained. This was not a normal exit to desktop, and the last menu picture cannot establish which mods were loaded.

Guarded removal succeeded on the first attempt. Both copies returned to stock. The settings matched the start of P265f, not the start of P265e. The manager had cleared the enabled count to zero. The old four bytes remained in the selection list, but with a zero count they do not show an enabled mod.

## P265g · 30 December · no start

The revised observer keeps spatial history for later shots by ignoring the non-spatial environment object. It never ran in P265g. The launch request arrived before the first progress entry existed. The guard refused it. No battle, no samples. The installer removed the test while both games were closed. The next attempt uses the same sealed build with a fresh order.

## P265h · 30 December · a defended battery

The player placed a Heavy Field Artillery battery between the rear barns for 90 Supply. Two infantry companies guarded headquarters and two held the left trench. The player began with 6,470 Supply and all five guns (32–44).

The Precision Barrage tooltip quoted eight Supply. At 18:12 on the battle clock the player aimed at bare ground clear of friendly units (49–50). Picture 51 shows the burst, the cooldown and 6,462 Supply remaining. At 16:37 the craters were still visible and the battery still had five guns (52). The player surrendered. The report showed no heavy guns lost (58). The pictures do not identify individual impact coordinates, prove how long each explosion lasted or show that a mark survived a return visit.

The player switched the test off, restarted and checked that all nine entries read Not Loaded (71). The game reached the desktop. The supervisor could not finish its process check while the other copy was running. Reaching the desktop is not a successful guarded drain.

The supervisor wrote STOP after the desktop exit. Its process check failed twice while checking the other copy. After that copy closed, the independent check showed no programs left on either copy. That later check does not change the original failure.

**Gemini confirmed 32 distinct ground explosions from the Precision Barrage.** One aim object appeared at sample 280. The first explosion followed one second later. All 32 shell objects appeared in samples 281–299, none before or afterwards. Their centres lay 5.19 to 652.78 world units from the aim point (median 203.62). The aim point, radar blips and reconnaissance were not explosions. The scanner recognises the Heavy shell type at weight four. This test says nothing about Light Suppression.

All 427 sample numbers were present, with no reported failures, truncation or drops. At samples 285, 288, 291, 294 and 297 the search missed two, one, one, two and two shell objects respectively. All eight returned one sample later with the same IDs and positions. That gave 40 first sightings for 32 explosions. Count each object once. Those dips cannot establish when a shell disappeared. The last interval, across the surrender question, lasted 89 seconds. No persistent marks were switched on.
