# Indian gun crews · private trial

Indian Corps orders currently draw British crews. Try the game’s Indian models on the light and heavy guns. Inherit the British guns and companies, including their animation templates and five-gun complements. Do not give the corps extra artillery.

## Boundaries

`python3 -B -m tools.finish --TEST indian-crews` seals a private ZIP with one manager entry, cover, registration and `V2_IndianGunCrews.xml`. No scripts or engine changes. The [source](../../mod/Data/XML/V2_IndianGunCrews.xml) defines the two batteries. The [seal](../../tools/twwf/indian_crews_test.py) checks that both brushes still assign Indian orders to the British and that both British batteries still use the expected guns. It adds the two complete dispatch lists, changing only the Indian destination. No registration in the campaign build.

## One ordinary deployment

1. Use the test alone. Check the loaded name. Open single-player Skirmish on Ridgeline, Allies, Summer. Choose the British army and start from an empty roster. Use Indian infantry corps only, not the mixed Infantry template. Show the nationality and the final roster before starting. If the stock picker cannot give an unambiguous Indian battery, stop there. No extra grants.
2. Show a light battery and a heavy battery. Record Supply and price before and after each order. Take a normal view to locate the pieces, then the closest readable view of the crews. Look for a clear view of the crew, not just an Indian flag. A British-looking gun with no evidence that the crew changed is not a pass.
3. Watch a gun turn, fire and reload in play. Look for missing models, broken poses and texture errors. Record which gun was visible and whether its reload could be heard. An inherited animation template does not prove the crew moves or the sound plays.

Use original pictures and the actual load log. Separate the two gun types in the result. Other nationalities are an offline routing check, not a claim of play. Before any campaign inclusion, check the German objectives that count destroyed Allied guns and the reload sound mapping for the new models.

## P249a · Ridgeline, 29 December

Coordinator and Gemini independently matched the seven-file trial on `246f7e0f` to the loaded mod, roster, pictures and server records. The British side spent 100 on one Indian Infantry Corps and nothing else. Each battery used its only available slot. No British company supplied the guns. Both groups flew Union Jacks.

- **Light, left.** Supply fell from 11,750 to 11,680. The server created the Indian light company and five Indian light guns (`InstanceLog_16000`, lines 212383–93). Suppression cost 6. The camera missed the muzzles at the moment of firing.
- **Heavy, right.** Supply fell to 11,590. The server created the Indian heavy company and five Indian heavy guns (212409–19). The second barrage cost 8, leaving 11,576. The barrels pointed up and to the left. Smoke appeared beside them.

The orders activated both barrages (214537 and 215373). That does not prove a hit. Views 45–46, 50 and 52–54 show five guns in each group and small figures in brown. Neither the clothes nor the poses identify the men. There was no infantry comparison or close view of the loaders. No obvious missing parts in those frames. Traverse, reload and sound remain unverified. Keep the trial out of campaign.

**Procedure failure.** At 02:59:23 UTC checked playback stopped before sending input because a menu reference was missing. The tester continued manually instead of stopping. Normal exit and removal do not correct that error. Skip unavailable routes before invoking playback. On STOP or exit code 3, log and flush STOP immediately, with no more input or pictures. Do not replay this deployment.
