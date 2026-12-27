# The Great War V2 0.27 · Deep Front and campaign orders

**Do not play the 26 December builds `55a69f042fc3` or `2541c34bbd73`.** Both can crash when you return to a captured flag. The replacement showed the limit on the [return to Verdun](tests/held-ground.md). It is still for controlled tests only.

Private English single-player build. Start a **new 1916 campaign**, Allied or Central Powers, or choose a skirmish. No multiplayer, old saves, manual installation or distribution.

## Campaign · where to fight

During deployment, look above the objective for your role and the battlefield. **Defending Thionville: Ornes** means you are defending Thionville on the ground around Ornes. **Attacking Château-Thierry** names the town just once. If you hold a flag behind enemy lines, the four-company limit takes priority. The original Thionville opening keeps its usual name.

Fight a battle yourself. At Verdun, three stars put you in **Bois des Caures**. A German push can take the fight south to Beaumont, then Louvemont. At four stars the field is Ville-devant-Chaumont. Both armies fight over the same ground. If you approach from another town, you still start on your army’s side of the battlefield. On the Thionville side the Allied advance runs from Bezonvaux through Ornes to Grémilly and Azannes. The brook crosses the old front near Bezonvaux. At Ornes the meadows beyond the captured trenches are open ground. At four stars, attacking Thionville from Longwy now brings you to the same battlefield as attacking from Verdun. The ground can look more battered on one front than on the other. It is still the same place.

At **Metz**, both armies now fight on the same approach at four stars. With three stars, fight at Vionville, then at Rezonville and Gravelotte as the Allies advance. At **Meaux**, follow the German advance from Trocy through Étrépilly to Barcy and Chambry. Here the Allied army starts at the top of the battlefield, not the bottom.

As at Metz, these four regions each open on one of the game’s original battlefields. The choice is fixed even if you approach from a different town. As at Metz and Thionville, repeated fighting can change how the ground looks. You can still find your old line there. At three, two and one stars, look for these places:

- **Château-Thierry:** Monthiers, Givry, then the Bois de Belleau. More of the old line fits on the next field here because the advance is shorter.
- **Soissons:** Pargny, the Chemin des Dames, then Aizy-Jouy. As at Château-Thierry, the Germans attack from the bottom.
- **Stenay:** Chassogne, Villers-devant-Dun, then the Bois de Tailly.
- **Péronne:** Hardécourt, Maurepas, then Combles. Here and at Stenay the Allies attack from the bottom.

In four more regions the German advance runs from the bottom of the screen towards the Allied lines. Count down from full strength:

- **Compiègne (three stars):** follow the mill stream out of Dives. Use the tracks through Thiescourt forest to reach Ridge 171.
- **Villers-Bretonneux (three stars):** from Bois du Sart to Bayonvillers, then Lamotte-en-Santerre.
- **Sainte-Menehould (two):** follow the road through Cheppy to the mine craters on the Butte de Vauquois.
- **Labuissière (two):** head through Loos. At the Double Crassier, try the gap between the spoil banks or go around. The Germans must first reach this part of the front.

Look for the enemy’s old line on your side of the field. Take care where you dig: if you lose that ground, your opponent can inherit your trenches too.

- **[Hold a flag](tests/held-ground.md) (experimental).** If the front stays put, a flag you captured stays yours in the next fight. You can deploy up to four infantry companies there, but only in existing trenches. No space means no deployment. The flag gives you no free trench. **Stop at four.** The game can charge you for a fifth company and keep its icon over the trench until you begin. At Verdun the fifth company cost five Supply and the trench was empty when fighting started. Check your HQ before ordering another company. Tanks must stay outside. The other side must deploy outside the area. Leave the works in the flag’s sector and capture circle as you found them. Neither army should build, upgrade, sell or turn them during deployment. The game currently blocks construction inside the circle, not the whole sector. At Verdun it refused both a player trench and an enemy trench there. We haven’t verified every edit. A clear placement preview may still lead to a refused order. Once the battle starts, use your home entry for reinforcements during the first three minutes. A flag does not travel to the next field.
- **Keep or turn.** During deployment select a captured firing trench you control. If offered, leave it facing its old way for free or spend **one Supply** to turn it around. Wait for confirmation before giving another order. On a complete landing, the damage count covers empty captured trenches outside protected areas that face the wrong way. Keep shows health at selection. A successful turn shows health after the change. Neither repairs a damaged trench.
- **Fight your way back.** The field remembers the works left behind. Recent fighting in the strip shared with the next battlefield can change what survives. Watch for **Gaps** during deployment. An obstructed trench may not come back, even if the rest of the line is intact. A reserve line is not a restored line.
- **Stay on the same ground.** The game handles a repeat battle there, including any repairs. Auto-resolving can change control but records no new trenches. The rest of the front uses the usual maps. Do not count on wire, shell holes or seasonal variants moving with your line.

A [German attack at Bois des Caures](tests/verdun.md#26-dec--p227a-on-the-player-field) reached the campaign result screen on 0.18. On 0.19 an [Allied attack at Vionville](tests/vionville.md) earned the Field Trials reward. Neither battle crossed to the next map. On 0.26 a [German attack from Rethel](tests/rethel.md) reached Château-Thierry. The trench we dug stayed occupied through the cease-fire. A minor loss left the town at four stars. We have not revisited that trench or played every new field. Deep Front needs the matching map table and a separately guarded engine. The ZIP does not include that engine. The other campaign orders and skirmishes do not depend on it.

## Campaign · ground under fire

Watch for the muddy-ground symbol as your companies cross shallow water. At [Fort Overlook](tests/nancy.md), a company on the dry bank reached the trench while its neighbours were still crossing the pool. In winter, frozen shallows should let both armies cross at normal speed. Expect mud again in spring. Neither change has been checked in battle. Painted cover gives infantry in the open the same protection as in skirmish: 25% against ordinary weapons, not gas or morale loss. Not every wood or puddle has an effect. Check the unit card before you commit reserves.

## Campaign · Bread for Amiens

Start a new **Allied 1916 campaign**. When flour runs short in May, choose which reserve the army can spare.

- **Hire local carts.** Pay 400 Gold now. In June, the returning carts bring 50 national Supply.
- **Open army stores.** Give up 200 national Supply now. In June, the people of Amiens repay the army 100 Gold.

Look for a June report after the town receives the flour. Closing a choice without a successful order earns nothing. The Central Powers do not get this decision.

## Campaign · where to spend a research point

- **Scouting.** In May 1916, one intelligence section can start one espionage mission per turn across the whole front. Choose a friendly town next to the enemy you want to inspect. For example, send **Army Intel** from Rethel to find out what is defending Château-Thierry. The mission costs 300 Gold before discounts. On success, it reveals the number and type of corps in neighbouring enemy regions for up to three turns. Research **Agent Housing** for a second, riskier attempt that turn. You do not have to build the Safe House to gain the extra mission.
- **Rain.** Check the rain icon before ordering a new Airfield I. Pick a dry region or wait. Existing airfields still operate and can upgrade.
- **Volunteers.** Need the men now? The Allies receive a British corps at Abbeville and a French corps in Paris. The Central Powers receive a corps at Ghent and another at Kreuznach. Check the routes from those towns before buying. The troops still need orders to reach the front.
- **Field Trials.** If this optional mission appears, deploy two regular French or German infantry companies for your side. Elites and conscripts do not count. Acknowledge the report after battle to collect one research point, even after a defeat.

## Campaign · can you spare a reserve?

Start a **new Allied campaign, 1916, Soldier**. In May, attack Thionville from Verdun and play the battle. The optional Relief order changes neither score nor victory conditions. You can keep the reserve for your advance and let the order expire.

1. Put one regular French infantry company in the roofed command trench under the HQ star. Leave the second slot open. Deploy another in the separate trench immediately north. Guard the approaches to A and B if you can.
2. Start with **only the original company inside HQ**. Pause, select that company alone and assign group 1 (default **Ctrl+1**). Check for the red 1. Select the reserve, send it into HQ and resume.
3. Wait for **send 1st out**. Pause. Press **1** to recall the original alone. Check the mark and selection, not the roster order. Send it into the trench the reserve just left. Resume.
4. Leave the replacement alone in HQ and keep both units fit. Five consecutive one-second checks after the original clears the post complete the change of guard. Finish within 90 game seconds. The deadline doesn't restart when the second company arrives.

Watch the **Relief** line: a fight over a point may stop the battle clock while the order continues. Failure or expiry ends the assignment, not the battle. Unavailable means it couldn't start or be tracked. No retry in that battle. No promise for later battles or a reload.

## Skirmish · find the front

Choose by name. Try Central Powers, Early War, Summer, Soldier, Infantry, 20:00. Accept the optional layout once. Locate your own command flag and trenches before deploying. The minimap can be turned halfway around from the preview. Directions below follow the preview.

- **V2 | Bellicourt: Three approaches** — Central east with Village and Crossing, Allies west with Station. Three flags against two including HQs. No playable tunnel. The southern route hasn't been proved passable.
- **V2 | Setup only: Belleau** — Central north, Allies south. Two points plus a command each. Green paint gives no forest cover.

## Battle & campaign · Enemy Commander (Stage 1+2+5 tactical + Stage 4 personas + Stage 6a+6b strategic)

Tactical battles (Campaign and Skirmish) use the additive V2 tactical AI (`V2_BestAI_Tactical.lua`), and campaigns use the additive V2 strategic AI (`V2_BestAI_Strategic.lua`), both pairing Stage 4 general personas (`general_personas{,Data}.lua`) at full strength with stock difficulty presets and weather untouched and zero fog-of-war cheats: Stage 5 Design-C doctrine-and-persona tactical trench siting (`trench_siting{,Data}.lua` + `V2_AI_TrenchSiting.lua`, zero free-Supply supplements, strict kept-trench & wrong-way capture protection), yield-ground defence with prepared rear lines and defensive artillery killboxes, fog-honest combined-arms attacks with recon, timed suppression/smoke/rolling barrages, live combat engagement/trench storming, and polled-loss call-off + rebuild cycles, plus four locked-pole seeded personas with decaying fog-legal habit adaptation, dynamic campaign corps/attack limits with two-tier gold floors, and need-based frontline building (capped at 2 structures/turn).

## Campaign & battle · Mod Settings and AI Cheats

Open the **MODS** button from the campaign or battle options menu to view **AI Cheats**. Every setting starts off or on its ordinary difficulty preset, so nothing changes in a normal campaign or skirmish unless you turn an option on.

- **Available options.** Adjust campaign AI Supply conversion, AI battle Supply bonus, faster AI reinforcement cadence, two-company reinforcement bursts, and AI unit health or damage modifiers. Skirmishes keep their usual rules and do not load the campaign settings relays.
- **Without the add-on.** You can still open and change the settings on the current screen, and the panel notes that changes will not carry over between the campaign map and battles unless the Great War V2 add-on is installed.
- **Test status.** Campaign and mid-battle toggles, live Supply and reinforcement changes, and mid-battle resets passed in [isolated play](tests/ai-cheats.md). Returning a mid-battle toggle back to the campaign map with the post-test fix is verified offline only and has not yet been checked in a live campaign.

## Internal access only

Build with `python3 -B -m tools.daily --integrated` from clean master under a heavy claim. Archive only. Check the revision, archive digest and `SHA256SUMS`. This guide grants no installation or launch authority. Keep the 0.13 control separate. Never stack kits.
