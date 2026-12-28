# The first German attack · P236a

**Can I change the enemy’s settings in battle and keep that choice back on the campaign map?** In [P234b](ai-cheats.md), the battle adopted the change, then the campaign lost it. This time the player is defending as the Allies on Soldier in the ordinary [0.27 build](../FRONT.md), `6df58e99`. No scripted attack, forced result or settings probe.

**27 Dec · Claude and Gemini both confirmed the first defence and the return of both choices.** No new measurement of bonus effects. No custom heading or held-sector refusal on this stock field.

## What distinguishes a return from a reset

| When | Faster Reinforcements | Extra Supply |
| --- | --- | --- |
| Expected after the May order | On | Difficulty Default |
| Expected after changing both in battle | Off | Off (Fair) |
| If the campaign resets both controls | Off | Difficulty Default |
| If the campaign keeps its old choices | On | Difficulty Default |

On Soldier, Off (Fair) changes the label without giving the AI extra Supply. Seeing Faster off alone cannot distinguish a return from a reset. Compare both controls after closing and reopening the battle page **after Begin**, then on the first available campaign page before touching either control. A bridge write names a setting, not its value. A checkpoint is not evidence of a reload.

## What counts as a defence

Match the German order to the pending battle, actual deployment, live opponent and settlement. A preview or an automatic result cannot show a manual defence. Check the field name against the campaign map. Separate shelling from infantry contact. The fact that a player saw no movement on one approach says nothing about the rest of the line.

## May, before the attack

- **Bread for Amiens.** Frame 24 shows both June terms. Hiring carts costs 400 Gold for 50 Supply in June. Opening army stores costs 200 Supply for 100 Gold in June. The player chose stores. Frame 26 still shows 2,000 Supply behind the receipt. After Continue the map shows 1,800 Supply and the same 6,000 Gold (36).
- **Research.** The player had two points. The Advanced MG Training tooltip offered 25% more base damage for machine gun emplacements for one point (29). No purchase or damage measurement.
- **Settings.** In Options → Mods all four lists showed Difficulty Default and all four boxes were empty (33). After closing and reopening, only Faster Reinforcements was checked (36). Extra Supply still read Difficulty Default. The May save row was visible before the player ended the turn (41).

## From Rethel, but not to Château-Thierry

The Germans attacked **Châtillon-sur-Marne** from Rethel. The preview (51) showed eight Central Powers corps in the region, 40 Allied infantry companies, two field and two heavy artillery units, no fatigue and a predicted minor loss. The French had 360 corps Supply and could draw another 400. The player chose Engage Battle, not the forecast.

Deployment (54) showed two stars and the stock Châtillon heading. This was not the four-star [Château-Thierry field](rethel.md) reached from the same town. The deployment counters read 624 and +190. They are not a second measure of the campaign balance or evidence of an AI setting. No custom field title was due here.

## In the trenches

The player put one French infantry company into an existing trench. Deployment changed from 40 to 39 companies available, 624 to 621 Supply, and still +190 (56). After Begin (58), Battle Options → Mods showed **On** and **Difficulty Default** (63). The player unticked Faster Reinforcements (64) and chose **Off (Fair)** for Extra Supply (66). After closing the page and letting the battle run, reopening it at 24:27 still showed **Off** and **Off (Fair)** (70).

With the clock running down on the test, the player chose **Surrender** (78–80). This was a manual battle, not the predicted minor loss, a cease-fire or a defence played out to its conclusion. Do not judge the balance of a normal defence from one company or this result.

## The first June map

Châtillon fell from two stars to one. Three screens stood between the battle and the first chance to open Options:

1. **New Turn Begins** (84) offered 1,200 Gold and two research points. The balance still read 6,000 Gold, 2,000 Supply and two points. The next screen showed 7,200 Gold and four points.
2. **Spies Everywhere** (85) cost five National Will. The Allied total fell from 579 to 574. That was not the cost of surrender.
3. **Amiens Repays the Army** (86) promised 100 Gold. After Continue (87), Gold went from 7,200 to 7,300. Supply stayed at 2,000. Count that payment once, separately from ordinary income. These two screens do not explain the intervening change in Supply since May.

Before giving any orders the player opened Options → Mods (88). **Faster Reinforcements was unchecked and Extra Supply read Off (Fair).** This was neither the earlier May pair nor the default pair. Only after that picture did the player put Extra Supply back on Difficulty Default (89). The test ended without a second save or a reload.

## Match the screens to the log

- **May.** In the active session’s `step4-704.log`, the first campaign environment (VM 1) wrote `v2.ai_cheats` at 17:12:28, 17:31:51 and 17:35:11 UTC. The battle (VM 4) wrote twice at 17:42:14. These are writes to the same key. Do not turn two writes into a count of applied bonuses.
- **Return.** At 17:46:36 the tactical return kept the settings (`kv_cleared=0`, line 127). The next three environments restored their tables at 17:46:37–38 (VMs 6, 7 and 8, lines 129, 131 and 135). Only VM 6 wrote the key, at 17:47:28 (238), after its own table was ready. Unlike P234b there was no early write. Frames 70 and 88 give the values.
- **Contact.** The damage reader covered both rotations from deployment at 17:38:34 to settlement at 17:46:06. The first hit on a German unit came at 17:43:09. All 137 hits were **on** `AIPLAYER` units: 84 on infantry, 46 on stormtroopers and seven on grenadiers. None was on a German structure. At 21:51 on the battle clock (78) A, B and C were red and six German companies were closing on the HQ. Capturing ground is not the same as inflicting casualties. Neither file established a German infantry or rifle hit on a French unit before surrender.
- **Exit.** The guard ran from 16:59:34 to 17:51:03, returned zero and confirmed removal. The May checkpoint `P236-MARNE` was sealed. The log reader found no Lua errors. The checkpoint does not contain the subsequent battle orders.
