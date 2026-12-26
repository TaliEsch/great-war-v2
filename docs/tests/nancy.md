# Fort Overlook · 26 Dec · P232

## What a crossing would prove

At Nancy the southern floodplain has painted shallows but no painted cover. The agreed comparison: two identical German infantry companies on parallel orders, about ten seconds of normal movement in the same view. Gemini needs the muddy-ground indicator on the unit card **and** a company in the shallows moving about half as far as the company on dry ground. A company leaving a trench, fighting or taking suppression is not a clean comparison. Rain can slow both companies. Loading the field alone says nothing about their speed.

Claude checks the French defence separately. Record who manned the works, who fired on the approach and where the reserves were before and after contact. The Germans attack here. A French offensive is neither required nor evidence for the new attack planner.

## Build and custody

Normal 0.22, `V2-integrated-2541c34bbd73.zip` (`32ab9665…98117b1`), build 17044257. Step 4 uses the 30 fixed field choices (`c4f43b2b…4de6b3`). The offline checks found all 30 painted stock entries, 25 inherited fields and five direct approaches. Neither a field count nor an offline return proves a live campaign visit. Tester1’s assigned checkpoint is `P232-NANCY` before the sole order from Morhange. No turn advance, second attack or reload.

## P232a · stopped in setup

Mod Manager showed both V2 and Over the Top unchecked, with no warnings. The first brief did not allow activation. At 18:19:11 UTC the tester recorded a stop while asking about it. That word in the phase record orders shutdown, even in a question. The client exited before the clarification reached the tester. No settings changed, no save was made and there was no campaign or battle to grade.

The runner confirmed client drain, withdrawal of the extension and removal of V2. It did **not** confirm restoration (exit 75). The guard expects a sealed save for every listed name. `P232-NANCY` was listed before launch but the run ended before capture.

At 18:24 UTC Claude checked the snapshot, withdrawal, locks and client exit. The only permitted file difference was the remote cache. Removing the unmade reservation let the guard confirm the match. Claude retained the old list and markers. Never list a new checkpoint before a run. The runner registers the name after sealing the manual save. Write `paused` for a question, never the stop signal.

## P232b · campaign start only

Tester1 selected V2 alone, accepted one automatic restart and recorded V2 loaded with no warnings. Over the Top stayed off. At 18:34:54 UTC the tester selected **Begin Campaign** (Central Powers, May 1916, Trainee). That was the last recorded action. The operator stopped reporting progress during a service interruption. After 225 seconds without a new record the guard stopped play. It confirmed client exit at 18:38:42 UTC, withdrew the extension, removed V2 and confirmed restoration. Exit 75, peak 72.4°C. No manual save, order or tactical measurement.

Gemini’s audit found the ground XML without parser errors, all 30 map choices armed and a fresh campaign. The save check was inconclusive and the exit was not clean. Evidence: `P232b/phase.log`, `mods_loaded.png`, `runner.log`, both Step 4 logs and the host and client mod logs. No movement or commander result.

Offline, the guard accepted the thirteen recorded setup intervals. It refused a 225-second silence, an explicit stop and a replaced log. In a separate synthetic tree the save check accepted a sealed row and rejected an unmade reservation and changed files. These checks do not establish operator availability. Resume only with a responsive tester, the unchanged guard and a fresh dispatch. No automatic progress messages.

## P232c · Fort Overlook

At 19:42 UTC Tester1 reported deployment after attacking Nancy from Morhange. Nancy had two of two stars, native depth 1. The game picked `FAR_20X25_MAP_06_000_GERMAN_1916`. The Germans started in the south in clear weather, with 579 + 175 supply, a 30-minute clock and firing trenches at two supply. The map did not need a Step 4 override.

**Ground · Gemini, pass.** Two full regular German companies (225 men each) set off level at 29:27. At 29:17 the dry company had reached the trench lip. The company crossing the pool was still well short. Only its card showed the symbol and the explanation “Unit is moving through muddy or rough terrain; movement speed reduced.” Compare `walk0_3.png` with `walk10_2.png`, then `mud_2.png` with `dry_2.png`. Gemini estimated about half the distance. Tester1 and Claude estimated about two thirds. The comparison shows a slowdown, not an exact multiplier. Nancy did not test painted cover, rain or frost.

**Defence · Claude, pass.** French artillery was ready at Begin. Fog hid the initial trench garrison. At first contact the fort turret, a machine-gun nest and three companies fought. Rifle and machine-gun fire and a barrage drove one German company to retreat. The other surrendered. The French took Y within three minutes, though no reserve crossed the watched patch. See `contact.png`, `fire.png`, `reserve0.png`, `reserve1.png`, `reserve_2.png` and the loss of Y in the score log. This was not a test of the attack planner.

**Return · Gemini, pass.** Tester1 called a ceasefire. The Central Powers lost 310 to 1,150 and returned to the campaign with 1,900 supply, down 100. Tester1 made the manual save before the order. The runner sealed `P232-NANCY` after exit. V2 alone loaded without a restart. Over the Top stayed off. No XML or Lua errors. The Step 4 check passed all six checks, including the return to campaign. At 20:06 UTC the client closed normally. The runner withdrew the additions, removed V2 and confirmed restoration. Evidence: `P232c/` mod logs, `mods.png`, `save_2.png`, `return_3.png`, `return_4.png`, `loader/step4-420.log` and `runner.log`.
