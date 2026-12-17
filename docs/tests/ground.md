# V2_TEST Ground and Dig · private campaign probes

**Do not install by hand. Never use for normal play.** One campaign, fresh 1916 Allied Trainee. Manifest is outside `V2_TEST/`. Only a contracted play worker may launch this exact ZIP via the offline guarded runner. No fixtures, saves, multiplayer or distribution. Quit without saving. The runner removes the kit and restores saves; activation may persist.

## Scheduled shift (Ground)

- Build from the clean revision in the physical [editor workspace](../../maps/thionville/README.md) under heavy. Provide private `work/game/ModTools/src` from build 17044257 and `TWWF_CHECK_ENV` as in [architecture](../../ARCHITECTURE.md). `umask 077; python3 -B -m tools.finish --TEST ground`. The final name is printed only after independent extraction, checksums and a Lua replay.
- All 13 final layer digests are fixed in [ground.json](../../maps/thionville/ground.json). A new native save can vary even in link order. Recheck the native readback, compare the changed layers and review new pins; do not silently accept a new export.
- Require General `V2_TEST Ground` alone Loaded, tile **GROUND / VALE TO RIDGE**. Use only Verdun → Thionville, manual engagement. VALE should have Allied A/B south and German X/Y north. Capture the [survey rows](deep-front.md#thionville-test--read-before-building) and bounds before orders. One German request for surrender may be accepted in May. Only the debrief and settled region panels together establish a push. No instant-result command.
- Repeat the same attack in June only as contracted. Inspect RIDGE *before* construction, including the rear of Allied Home. Record what the game actually lets either side build or traverse. Capture the raw instance and DF tag on both deployments; neither proves the visible field alone.
- This archive changes the global age multiplier to 40 and gives one campaign edge two custom alternates. The second deployment is scheduled by prior count even after a hold. It does **not** implement star-driven motion, restoration, compensation or a playable release. No verification from a menu, a matching silhouette or a replay.

## Player dig control

- Same build procedure and 13 checked map layers, **`python3 -B -m tools.finish --TEST dig`** instead. General `V2_TEST Dig` alone Loaded, **DIG / HOLD VALE**. Require the exact archive in the play contract, never swap packages mid-campaign.
- Stock ×11 age. Only May’s first manual Allied attack from French Verdun to German Thionville in this run may shorten its normal 1800 s clock to 45 s. No offer or instant result. Expect May and June on VALE only with verified unchanged levels and flags after settlement. The kit has no player trench layout or repair script.
- Establish a blank first read, buy a single ordinary firing trench in Allied territory, isolate the debit, show its centre, orientation and actual garrison. The [reader](../../tools/lua/README.md) considers the entire south strip Y [−14400,−8000), not the north pad. A missing HQ control invalidates the scan. Retain all gaps and unknown fields. Compare the last live sample against the first fill and untouched next deployment before rebuilding anything.
- Even on a match, this tests native retention on **unchanged** ground. No credit for capture, shifted coordinates or a new mechanic. Never infer erasure from a missing or late read.
