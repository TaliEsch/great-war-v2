# Indian gun crews · private trial

Indian Corps orders currently draw British crews. Try the game’s Indian models on the light and heavy guns. Inherit the British guns and companies, including their animation templates and five-gun complements. Do not give the corps extra artillery.

## Boundaries

`python3 -B -m tools.finish --TEST indian-crews` seals a private ZIP with one manager entry, cover, registration and `V2_IndianGunCrews.xml`. No scripts or engine changes. The [source](../../mod/Data/XML/V2_IndianGunCrews.xml) defines the two batteries. The [seal](../../tools/twwf/indian_crews_test.py) checks that both brushes still assign Indian orders to the British and that both British batteries still use the expected guns. It adds the two complete dispatch lists, changing only the Indian destination. No registration in the campaign build.

## One ordinary deployment

1. Use the test alone. Check the loaded name. Open single-player Skirmish on Ridgeline, Allies, Summer. Choose the British army and start from an empty roster. Use Indian infantry corps only, not the mixed Infantry template. Show the nationality and the final roster before starting. If the stock picker cannot give an unambiguous Indian battery, stop there. No extra grants.
2. Show a light battery and a heavy battery. Record Supply and price before and after each order. Take a normal view to locate the pieces, then the closest readable view of the crews. Look for a clear view of the crew, not just an Indian flag. A British-looking gun with no evidence that the crew changed is not a pass.
3. Watch a gun turn, fire and reload in play. Look for missing models, broken poses and texture errors. Record which gun was visible and whether its reload could be heard. An inherited animation template does not prove the crew moves or the sound plays.

Use original pictures and the actual load log. Separate the two gun types in the result. Other nationalities are an offline routing check, not a claim of play. Before any campaign inclusion, check the German objectives that count destroyed Allied guns and the reload sound mapping for the new models.
