# Rethel to Château-Thierry · 27 December

**The four-star opening held through settlement.** Claude and Gemini checked the order and deployment in P235a and the remaining settlement in P235b. Both used the ordinary 0.26 build (`1121fcb9`), a fresh German campaign on Soldier, May 1916. No victory helper or forced result. These were separate battles, not a reload.

## P235a · where to attack

Army Intel from Rethel cost 300 Gold (6,000 → 5,700) and revealed four French infantry corps in Château-Thierry. The player mistook a figure on the edge of Rethel for one in Laon and clicked intending to cancel. That click confirmed the order. Read the pending attack header, not the nearest town label. The header and the server both showed Rethel → Château-Thierry (62 → 16), 100 Supply.

Preview, commitment and launch chose `V2_CHATEAU_THIERRY_D0_APPROACH_1916` at four stars, age 17, no previous battle. Germany deployed in the south and the Allies in the north. The heading said “Attacking Chateau-Thierry D0”. The [revised heading](../FRONT.md) needs a picture in play. The internal map code stays unchanged.

A basic trench cost two Supply and its German infantry company five (1,067 → 1,065 → 1,060). The opening record includes the paid trench. A network outage interrupted the tester after Begin. The guard closed the game and restored the profile. No checkpoint survived. This run did not show a settlement.

## P235b · what the attack cost

The second campaign omitted the intelligence mission. The player attacked from the same town, dug and manned a new trench at the same prices, and offered a cease-fire at 23:15. The company was still inside. The opening and closing records agree on entry 80: German basic trench 2715 at (−1420, −12380), facing 90°, health 800/800.

The campaign reported a minor loss. National Supply fell from 2,000 to 1,900. Gold stayed at 6,000. National Will stood at 579 against 581. Château-Thierry still had four stars. No captured flag carried over. The player returned to the campaign map and exited normally.

The old automatic check rejected an override on the first field. That restriction predates fixed openings. The graders checked the pictures and actual selection. The hold left the first field to native restoration. The suppression rule for field two applies **if the front advances**, not to a repeat on field one. Neither run proved the trench would be there in another battle.

## The six openings offline

At four stars, changing the attacking town must not change the ground. The same rule covers Thionville, Metz, Stenay, Soissons, Péronne and Château-Thierry. Thionville uses the three original instance names. The other five use a separate alias for each age.

For each of the six openings we ran build 17044257’s trench selection with the early, middle and late names, both assignments of player and opponent, and four random draws. All 144 matched the original map’s label, damage year and four trench templates. The early map did not call for prop damage. The other two called for 1916 and 1918 respectively. At Thionville guns A and B stayed with the Allies in the south, C with the Germans in the north. Metz kept its German fort in the north.

Separately, the engine selected Thionville by destination, attacking army, front age and prior battles. It returned no replacement for an unknown age or battle count. Both age boundaries (11 to 12 and 36 to 37) changed the appearance, not the army’s side. These checks cover the selector and opening scripts, not who actually occupies a fort in battle.
