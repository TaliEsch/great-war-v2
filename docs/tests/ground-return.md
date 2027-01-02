# Reading a battlefield · 2 January 2027

## Water and crossings

P296a exposed a blocked but apparently dry crossing near Pimprez. The later Noyon trial used visible liquid and a dry paved crossing. P301a showed soldiers crossing, not universal passage for every unit type. A trench along the bank could still make water vanish at Begin. Gemini checked the second leg of P303a: the same behaviour on the stock river. Leave it alone under the owner’s decision. Do not block digging to conceal it.

## From a sample to a real return

P291a measured changed materials, not which layer was visible. On the first leg of P303a only the third test placement produced a persistent patch. Gemini checked P304a and P305a independently on DirectX 11 and 12. All nine centres were present in eight visible groups. The overlap did not leave a square edge. The groups survived a pan away and back. Shade 2 was the closest soil match. Those were controlled placements, not a campaign result.

**P306a · May to June.** The player paid eight Supply for a real Heavy barrage in May. Claude confirmed two new churned patches on the June return. Both survived a pan and the control stayed clean. The western mark was not an exact impact location: three shells landed just inside the east edge of a 1,600-unit cell. Its June core lay 532–614 units west of those hits. This verifies a visible record of the fighting, not a crater at every impact.

## P309a · objects

Claude accepted the scattered fallen, the soft old earth and the unchanged return view. The gun looked parked and the crosses looked like stakes. Tali approved only small groups lying flat. Do not infer approval of wrecks, crosses or other poses. Nothing here promotes a feature or clears distribution.

## P310a · Saclay

Claude confirmed that the roads continued into the original ground without a black line, bank or height step. Both ponds and the dry causeway were visible. All nine fallen lay flat. The crosses read as graves at normal zoom, pending owner approval. The gun still looked parked.

The British player paid five Supply for one infantry company at headquarters. The display read 18:57 both at full strength and later under attack. The company retreated before the tester could confirm arrival at the first waypoint. There was no second order. The route around the ponds remains unmeasured.

**Clock correction.** The server clock advanced while the display stayed at 18:57. The first recorded Jäger damage to British infantry came 119.6 seconds after the server clock resumed, not 63 seconds. German elite infantry joined 52.4 seconds later. The damage log shows infantry taking hits, not the headquarters building. The defeat notice is not a building damage receipt.

Both German companies already existed before battle. The log identifies their owner but not their starting positions. The AI queried ground near headquarters without identifying a company. Neither an entry point nor a travel distance can be recovered. There is no evidence for a nearby reinforcement exploit or a TEST placement error. Record company identity, entry, first position and server time together in the next ordinary battle. Order the crossing early and follow the company to its destination.

DirectX 12 initialized before all three menus, including both restarts. The tester verified all nine entries off after unloading. The guard closed cleanly and the copy returned to stock.

## P314a · the Whippet on River

Claude confirmed the hull by eye. Prep matched the same narrow Whippet wreck at normal play height after the camera moved away. Follow the single track above the road, right of the fork and above the white house. The wider vehicle on the twin tracks to its right was still alive in the first view.

The loss appeared at 17:56 on the battle clock. Count from the later settled view at 17:23 (frame 41). The hull remained at 15:04, 11:17 and 11:03 before exit (43, 45 and 46). That last view is 380 seconds after the baseline. A small flame remained on the Whippet. Flames on the wider wreck died away. Neither drifting smoke nor a different wreck counts as the hull.

On build `34f2e2e5`, the server recorded barrage 3895 killing Whippet 2825 at (15063, −2564) on tick 345. In the same logged second, both server and client changed a 300-second lifetime to −1 with the default setting on. Neither lifetime event names a unit. The timing supports the pictures but cannot tell us which change kept the hull visible. No result for infantry, the off setting, persistence across battles or a save.

## P318b · two approaches to Verdun

In May 1916 the player attacked from Thionville, then from Metz in the same turn. Prep checked both deployments. Both used Bois des Caures (19:2). They were **not** a step to the next depth. The earlier P318a lacked the engine observer and does not establish what the game recorded.

On the first approach a German Basic trench (2372, 800/800) and its Artillery Ammo Cache (2375, 2000/2000) pointed to each other. All seven works matched from Begin to close. The ground record identified the cache as a separate emplacement. Its omission from that list does not prove that the game removed the object. No flag changed hands. At the next deployment neither work was visible. The loader recorded no suppression or reinjection at 19:2. A preparation warning for 19:3 did not describe this deployment.

Why does the player see the same field without the trench? The stock game counts battles on each border. The first approach used front 22639, the second 31038, both with zero prior battles. In build 17044257 `Instances.xml:13148–53,13200–05` sends the Allied 1916 leaf to `FAR_20x22_MAP_03.lua:1923–52`. That script expects persisted works only on a previously fought front. Otherwise it seeds works according to the front’s age. This fits the result. It is not an unmodified comparison run. Leave the repeat native. Check transfer of the parent and the cache on a real depth change when one arises.
