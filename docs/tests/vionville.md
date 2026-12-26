# Metz · 26 Dec · P229a

**Gemini confirmed the Allied campaign visit, deployment and return on 0.19.** Claude independently checked the order, costs, reward and result. One battle linked Bread for Amiens, Field Trials and the first new Metz field. No change to the verified count.

## The May orders

Tester1 started a fresh Allied 1916 campaign on Trainee. The research grant brought the total to two points. Hiring local carts cost 400 Gold at acknowledgement (6,000 → 5,600) and left national Supply at 2,000. Field Trials asked for two regular French infantry companies. Tester1 made one new manual save before the attack. The runner captured it as `P229-METZ`.

The lime arrow did not appear in the hover shots. The pending attack header showed Verdun → Metz for 100 Supply. No other target was tried. With three of four stars, preview, binding and launch agreed on **20:2**, `V2_METZ_D1_VIONVILLE_FLAVIGNY_1916` (age 17, no previous visit).

## Who held the line

- The Allies dug west of their HQ at (−4300, −10780), on the strip shared with the preceding field. Supply fell from 1,125 to 1,123. Two regular French companies manned the trench for another six Supply, leaving 1,117 plus 375 in reserve. At 29:58 the objective read 2/2.
- The German commander sited two firing trenches on the northern side. Both were manned, at (−2380, 5220) and (8180, 6820). The deployment and closing records agree on these two works, the paid Allied trench at 800/800 and both headquarters, Allied (−1420, −10780) and German (5300, 11620). Coordinates rounded to game units.
- Cease Fire after about 40 seconds gave a 30–30 stalemate. Back on the campaign map: Minor Loss, 1,900 Supply, 5,600 Gold, National Will 579 against 581. Collecting Field Trials brought research to three points. Metz held at three stars. No crossing, next turn, second battle or manual reload.

## Limits and evidence

Build 17044257, `V2-integrated-e10ea09076ac.zip` (`4a31f20c…f6a2c4`), the sole loaded mod. The 12-row Step 4 selector passed Gemini’s six checks with `dllcheck.py --step 4 --expected-log-only 0`. The private record includes the order (09f), garrison (12–13), objective (14b), result and collection (16b–17b). The runner verified withdrawal and restoration. No engine Lua errors. The usual missing-class lines also occur on stock ground.

The pre-battle purchase path used Stage 5 trench siting without rollback. The strategic commander loaded, but the run did not reach End Turn. This is not evidence for strategic decisions, sustained tactical behaviour, a four-star return or the rest of the campaign.
