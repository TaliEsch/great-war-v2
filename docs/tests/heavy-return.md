# Heavy return · Hardécourt, May 1916

Can a British battery leave an accurate record of shelling when a campaign battle ends? The [River & Fields sample](impact-sample.md) identified Heavy ground bursts, not a campaign return. This probe follows one real salvo across that boundary. It does **not** draw craters.

`tools.finish --TEST heavy-return` is a private offline seal, not an order to install or play. The sole manager entry is `V2_TEST heavy-return`. Use the guarded test process and a new campaign only. Never use a player save or an old Hardécourt fixture. The player build, client switches and field registrations stay unchanged.

## Record the decision and the shot

- Start fresh Allied Elite in May 1916. Confirm a British corps at Villers-Bretonneux (37) against German Péronne (40) with three of four stars. Confirm Hardécourt in the briefing. This is depth **2**, even though the map file uses `D1`.
- Before Begin, capture the named **Heavy Field Artillery** card and the actual campaign price. Put it legally behind cover with a defence. Show the supply change and the selected battery. If the card or Precision Barrage is unavailable, report the setup gap. Do not substitute a light gun or mortar.
- Fire one Precision Barrage in ordinary play. Show the aim, debit, bursts and cooldown on that battery. Keep the UTC interval and target distinct from opening fire and enemy guns. Finish normally, win or lose. Show the settlement and the usable campaign map. Do not start a second battle just for a receipt.
- After recording the usable strategic map, create one new manual save only if there is a safe new entry. Never overwrite a row. Document the new row and the guarded capture after exit separately. Neither proves that the cells survived a restart. Do not reload in this run.

## Evidence needed

1. Fresh campaign, no save load, no initial override. The battle must carry a valid `df.in` ticket for `40:2`, `V2_PERONNE_D1_HARDECOURT_1916`, standard frame, no early transform and a confirmed override. Wrong field, frame or ticket means no sampling or result write.
2. Correlate the real shot with `ARTILLERY_AREA_BARRAGE_SHELL_EXPLOSION_SPELL_OBJECT` at weight 4. Show positive scans and attributable impacts, no failed reads or truncated ticks, and report one-snapshot gaps separately. No credit for targeting, radar, recon or unlocated objects. The one-second sampler runs in battle only and must stop on exit.
3. Survey and Held Ground close first. Follow the signed `df.sc.end` count and nonempty cells across tactical return without a KV clear. Verify consumption, deletion and the same saved `40:2` on strategic resume, with existing field and Held Ground books intact. Record next-arm publication and eight spare slots separately; do not infer them from a successful resume.
4. Require the independent test review, clean desktop exit and guarded restoration. Report engine diagnostics separately. This is not evidence of visible persistence, height, another weapon, another depth or a shifted frame.

## Isolation

The seal adds the recording helper and three Scars modules from the same commit. Only two March call sites differ. The builder reverses those changes, compares the entire player payload except manager identity and art, then checks the original player adapters and replays them separately. The recording harness runs against the actual TEST extraction.

## The road fork · P275a, 31 December

**Gemini confirmed the shot and the return to campaign.** In May 1916 the British attacked Péronne from Villers-Bretonneux. The order showed 900 local Supply plus 400 in reserve and a cost of 100. The battle opened at Hardécourt, depth 2. The British spent 90 on a Heavy behind the HQ trench and put two infantry companies on guard. The first aim was too close. Supply did not move.

The player aimed again, just southeast of the road fork and northwest of B. At 11:50 the sight was white. At 10:58 the battery was cooling down, shells were bursting and Supply had fallen from 1,200 to 1,192. At 10:10 the new holes were visible. Those were ordinary battle effects, not marks drawn from a save.

The server recorded **33 impacts in three cells** on ticks 592–611. It excluded 18 repeat sightings after one missing sample. None of the 864 scans failed or reached the truncation limit. The ceasefire cost the British three National Will. Central held A but had not taken HQ. The British lost 500 to 1,800, with no casualties on either side.

The closing ticket was `DF_2_1`. On tactical return the bridge stayed live. The campaign applied the three cells as new damage at `40:2` and stored one lost point. It published works, ownership and scars separately under the next ticket, `DF_8_2`. The May map showed German Péronne at three of four stars, national wills 586 and 592, 5,600 Gold, 2,100 Supply and two research points.

The player made one new manual save, **Allies, May 1916, 3:10:42 AM**, not the 3:03:01 autosave. The runner registered `P275-HEAVY` and restored the game after a normal exit. The older loader diagnostic still rejected the client log format and nine hooks instead of six. Gemini read the original logs and pictures separately. The scanner’s `failed=0` is a zero count, not an error.

### What a restart can show

Use only that registered manual save and its original test build for the comparison. Check that the bridge clears on manual load. A fresh successful write to `df.sc.b1` shows a nonempty book. It does not identify the field or cells. Compare the actual cost and readiness of the same corps with the first attack. Holding is a valid decision.

Only if another attack makes sense, compare A’s owner, works and `Scars match 40:2 cells=3 battles=1` on entry before any new fire. Note any intervening battle. The counts cannot prove identical cell contents, and this kit does not draw the saved damage. The newer shared-strip rule was not in this build.
