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
