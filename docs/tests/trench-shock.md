# Trench shock · British Raiders only

The private trial changes one number: British Raiders deal one point of trench morale damage per second instead of zero. Their physical rate stays at eight. Indian Raiders and all other companies keep both stock rates. No campaign change.

## Build

On clean reviewed master run `python3 -B -m tools.finish --TEST trench-shock`. The archive contains manager metadata, tile art, `ModConfig.xml` and its only registered file, `Data/XML/V2_TrenchShock.xml`.

## One skirmish

1. Use the cleared TEST archive alone through the tester's disposable copy. Confirm the name, one normal activation and the loaded list. Follow the runner's stop and exit rules throughout.
2. Choose stock Ridgeline, Allied British Infantry against Central AI Infantry on Soldier in clear summer. Choose Mid War for Elite Training: the stock voter needs both the technology and raider stock. Confirm British Raiders on the card. Buy one, record the cost and post it in an existing front trench by the central friendly point. No substitute, fire support or other unit. The [Belleau defence](E65.md) illustrates contact, but that custom field is absent from this trial.
3. Begin and watch the first isolated melee at normal speed. Record the approach, both banners, sustained contact and any break or surrender. The field clock may stop while points are contested. Do not read elapsed combat time from it. If no enemy approaches in about three minutes, the same Raiders may move once into the nearest clearly occupied, reachable enemy front trench if safe. No second order. Stop at six minutes of live play or sooner if contact is unclear or the Raiders are gone. Leave missing evidence open. No reversed fixture or second battle.

## What counts

Require a clean load, the sole override, a paid British Raider and the same two companies fighting. Link their network IDs to types and owners, not to object numbers. Align one-attacker, one-defender melee updates in `InstanceLogFile_Company_16000` with the matching `InstanceLog_Damage_16000` records from this visit.

- Look for repeated **company to company** British Raider morale hits with positive final amounts and a matching fall in the enemy's morale. Require the reciprocal stock zero checks on the same ticks. Compare the amounts with actual service intervals, allowing for any recorded modifiers. Record physical hits separately. No inferred kill count or balance claim.
- A dying soldier can cost its **own** company morale. Exclude those unit-to-company effects, artillery, nearby morale effects and overlapping fights. [P129](E119.md) shows the distinction: damage lines 4124–50 pair zero checks with physical hits; 4387–95 charge the casualty separately. These are examples of the log format, not trial evidence.
- A surrender, a falling bar alone or clean XML does not show the new effect. Do not promote on an instant break, missing control, untraceable hit or unchanged direct morale damage.
