# The attack from Laon · P250a, 29 December

Could Germany take a position at Soissons with both French infantry bonuses set to +50%? The run stopped in battle. There was no ordinary exit, no confirmed settlement and no June visit. Do not repeat the attack for missing evidence.

## What the switches bought

Coordinator and Gemini independently matched the integrated archive, engine and tactical logs to the original pictures. The Soldier campaign opened with all four selectors at Difficulty Default and the four boxes off (11, 21). The player changed only AI Unit Health and AI Unit Damage. Both read +50% on reopening the page (24–25). The strategic script wrote `v2.ai_cheats` twice at 07:05:46. Neither the write nor the tactical script loading proves that the French received the bonuses.

- **Health.** At the first recorded opposing rifle hit on each of 1,092 French `UNIT_INF_FRENCH_00` soldiers, every target had 5 health, not 7.5. For example, German 14319 hit French 9303 at 07:13:29, dropping him from 5 to 1. The 150 German targets also started those hits at 5. This is a reading before a hit, not a direct maximum-health measurement.
- **Damage.** Coordinator matched all 2,323 opposing hits to both soldiers and their armies. The 150 hits from 114 French shooters recorded 5 before and after attacker modifiers. For example, at 07:13:45 soldier 7241 hit 11821: 5 after the type matchup, 5 after attacker changes, no critical, 5 to 0. Every hit was lethal. The final loss alone could not distinguish 5 from overkill. In the opposite direction, 2,051 hits did 4 and 122 did 3 after a ×0.75 reduction. The cause of the reduction is unconfirmed. The opposite direction is not a matched control.

The last picture is not the end of the log. Up to that picture the same pattern held for 596 French targets and 92 French shots. Coordinator traced French hits to 07:20:52 and German hits to 07:21:00, before the client exited.

Neither named bonus appeared in the logs Gemini searched. Missing names alone do not establish where application stopped. Keep the two effect questions open, separate from the menu readback.

## At Pargny

The player attacked from Laon. Soissons had three stars of four. The Germans advanced from the bottom on the second field, `V2_SOISSONS_D1_CHAVIGNON_PARGNY_1916`. The preview showed 600 + 400 Supply and an attack cost of 100 (33). The balance fell from 2,000 to 1,900. Deployment showed 750 + 250, with 1,000 still available at Begin. The Germans spent nothing in deployment, the French 94. The opening record had two headquarters and two bunkers, no paid trench. The player bought three German infantry companies for 10 each. The counter reached 3/30 with 970 Supply (49). Rifles fired in both directions. At the last tooltip the counter was 2/30; the next picture still showed the battle, not a settlement. No closing census, return or star date to judge.

## Where the record ends

Tester1 used the integrated campaign at `4bbf0a97` on Copy 1. The new May row appeared at 07:05:44 UTC (picture 28). That is not a recovery point: the runner never sealed `P250-AISNE`.

The instruction was to try a cease-fire once. The phase record lists two clicks, no acceptance and no explicit `SETTLED` or `STOP`. The last recorded step was the Cease Fire prompt at 07:17:15 (53). A later picture (54) has no corresponding progress entry. After 225 seconds without progress the guard ordered shutdown (status 75). The final wrapper exit code was not recorded. The client drained, the runner removed V2 and its additions and confirmed restoration. This happened **before** the session service restarted. The record cannot tell us why the operator went quiet. There was no second launch.

## Who was there when the settings loaded?

Gemini matched the opening tactical settings messages at 07:07:48.948 to the creation records for French player 5115. The first French infantry company appeared at 07:07:48.960 and the first soldier at 07:07:49.135. The old effects could search before either existed. They did not request another search. The messages do not give a live effect ID, so they cannot show that the game accepted either request.

In `f2bf3bc8` the [health and damage effects](../../mod/Data/XML/V2_AICheats.xml) follow the stock battle fatigue example and ask the game to look again. This change is unverified in play. Neither the cause of every missing bonus nor the way the game combines modifiers is settled.

## Before the attack from Verdun · P251a and P251b

Neither start reached a campaign, created a checkpoint or tested a bonus. Both used the same player archive from `f2bf3bc8` on Copy 1. The proposed comparison is different from the attack on Soissons: German infantry on Elite, first at the preset and then with both bonuses switched to Off (Fair) in battle.

- **P251a.** The guide gave the wrong spelling of the escape key. The helper printed usage and returned 2. The tester should have stopped there. Instead the same shell call took picture 02, and the next call sent the corrected key and took 03. The lead ordered a stop. The runner logged the client exit at 11:15:10 UTC. Even after the tester saw the stop, a failed check did not end the shell call. The phase log shows a menu entry after `STOP` at 11:15:13. The guards refused both the click and picture 04. That late entry is not evidence of a live menu.
- **P251b.** The tester let the intro finish. Picture 06 shows only The Great War V2 loaded in General. The tester clicked 12 pixels below Cancel without checking a hover first. Picture 07 still shows Mod Manager. The tester stopped immediately without a second click. Comparison with picture 08 from P250a confirmed the button bounds. The earlier Options pictures also show a panel still sliding into place. A target from an earlier picture can be wrong even on the same menu.

Both wrappers returned 75. The runner confirmed client drain, removal and restoration each time. The test team corrected the guides, checked the control forms without sending them and rehearsed on the original pictures. Leave the intro alone. Use one guarded operation per call, stop on **any** failure and verify each target on a fresh picture after hovering. That rehearsal is not a successful live click.

The automatic `step4` regrade failed on **both** starts with `MALFORMED_LOADER_LOG`. Each runner recorded thirteen file observations and no Lua errors. Those are separate checks, not a loader pass. The same discrepancy appeared at [Signal](signal.md#evidence-boundary).

## On the May map · P251c

The same build reached the Allied campaign. Picture 06 shows the mod loaded alone, 07–08 the hover and successful return from Mod Manager, and 18 the standard Elite choice. The opening map in 24 shows the Allied 1916 prompt, both national wills at 580, 6,000 Gold, 2,000 Supply and one research point. No campaign order, save, battle or difficulty change followed. This says nothing about German health or damage.

The tester tried to locate Continue by measuring part of the picture. The search found no text in that rectangle and the local script exited 1. The tester stopped immediately. The client exited at 12:14:31 UTC. The runner returned 75 and confirmed drain and restoration. The thirteen file observations and zero Lua errors do not certify the loader. The campaign load also lacks an explicit settlement report. No second copy started during it.

Inspect the native picture by eye. Hover, then confirm the control on a fresh picture before any click. Never run a separate measuring script during play.

## Waiting for permission · P251d

Picture 20 shows the highlighted Begin Campaign button for standard Allied Elite in May 1916. At 13:33:24 UTC the tester recorded the hover and asked for the load window. Permission was on the board fourteen seconds later. The tester had ended the turn to wait for a notification. No one clicked Begin Campaign. No second game started.

The runner requested an investigation at 120 seconds. With no new observation it stopped the client at 13:37:09, after 225 seconds. The runner returned 75, confirmed drain and restored the test copy. The passive check at 13:38:27 found no remaining process. No checkpoint or battle resulted.

Both operators rehearsed the same missed reply. Stay in the turn through shutdown. Check the board directly between short waits, check the whole progress record and report what the guard actually shows. A reminder is not an observation. No reply means no load.

## Choosing 1916 · P251e

Picture 08 shows the mod loaded alone. Picture 10 shows the return to the menu. On the Allied screen the tester aimed above the filled 1916 button, near the line below Starting Year. Picture 15 does not show a positive hover there. The preview changed, but picture 16 still shows 1914 in gold and December 1914 in the heading. The tester stopped immediately at 14:38:56 UTC. No second click, campaign load or save. The client closed two seconds later. The runner returned 75 and confirmed drain and restoration.

On a new campaign, look for the digits inside the filled rectangle. Check all four edges before clicking. Require both the selected year and the correct date above the preview. Do not transfer a position from one faction to the other.

### What the loader check found

All five P251 reports still fail the automatic loader check. Its six-hook rule predates the nine server hooks, and it reads the separate client host log as malformed. Gemini checked the original logs independently. Each visit recorded nine armed server hooks, four armed client hooks, Held Ground on and scars off, with no reported DLL errors. That establishes attachment, not combat behaviour. The unclean exits are real: all five visits ended with a stop, not a normal quit.
