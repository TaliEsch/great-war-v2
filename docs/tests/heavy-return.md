# Heavy return · Hardécourt, May 1916

Can a British battery leave an accurate record of shelling when a campaign battle ends? The [River & Fields sample](impact-sample.md) identified Heavy ground bursts, not a campaign return. This probe follows one real salvo across that boundary. It does **not** draw craters.

`tools.finish --TEST heavy-return` is a private offline seal, not an order to install or play. The sole manager entry is `V2_TEST heavy-return`. Record in a fresh guarded campaign. For a restart use only its registered manual save with the same build. Never use a player save or an old Hardécourt fixture. The player build, client switches and field registrations stay unchanged.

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

## Five against twelve · P276a, 31 December

**The player could pay for another attack but chose not to.** After a full restart, the May map matched the one before saving. The five British corps were still on cooldown. Péronne had three German corps. The player waited one month. Two defeats at Châtillon-sur-Marne and a spy report left Allied National Will at 554 against 582.

In June all five British corps were ready. They could still bring 100 infantry, five field guns and five Heavies. The order still offered 900 Supply plus 400 from reserves and quoted 100 to attack. But Péronne now had **twelve** German corps. The forecast read **Great Loss**. The player cancelled the order and quit without saving. The registered save was unchanged.

Gemini confirmed that the saved campaign published a nonempty scar record after the restart. The selected manual row was the 3:10:42 AM save, with override off. The engine reported `df_load_save kind=manual_load kv_cleared=1`. The brief expected `DF campaign manual_load` from Lua, but this build says `DF campaign load DF_2_3`. That line alone cannot distinguish a manual load from an autosave. The engine and selected row do. After the clear, fresh writes included `df.hg.40.2` and `df.sc.b1` under the new ticket. The older loader diagnostic still rejected the client format and hook count.

**No second deployment.** The campaign write does not identify the cells. On a genuine return to Hardécourt, check who holds A, which works remain and whether `Scars match 40:2 cells=3 battles=1` appears before new fire. Account for intervening battles. Even matching counts cannot establish identical contents or visible marks. This build draws nothing and predates the shared-strip rule.

## The mark west of the fork · 1 January

**P289a, skirmish replay.** The test replayed a known six-part plan, not a campaign load. The receiver matched six entries and admitted four. Gemini compared three clean views with three marked views of the same fork. One mark appeared and disappeared in the same place west of the road, without spilling onto it. Its centre fell from about 88–96 to 17–19 in brightness. It looked almost black rather than like churned earth. Keep the position evidence, reject the look. This still view says nothing about movement.

**P290a, campaign return.** A separate compatibility test loaded the registered May save from P275a. The player advanced into June, attacked Péronne from Villers-Bretonneux and reached Hardécourt before Begin. The campaign found three cells from one battle on the correct field. Gemini verified that the planner produced the same six positions as the earlier replay. The client matched six entries and admitted four. This was not the skirmish replay. The client ran DirectX 11, so the DirectX 12 drawing code never started. The twelve steady pictures cannot test the appearance of a mark. The player exited without saving. No repeated campaign visit or visible return credited.

**Next comparison.** Test the ground colour before repeating the campaign route. Confirm the active renderer in the same client at the main menu. A loaded extension alone is not proof of drawing.
