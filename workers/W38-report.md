# W38 · campaign technology prepayment

[Source audit](../docs/research/unlock-payment.md) only. No gameplay, implementation or balance result.
- AI: `TGWStrategicAI.lua:1198–1240` requests ordinary upgrades with `false`; the same node can be forced with `true`. No joint price or debit receipt.
- Player: `AdvisorManager_UI_Data_Volume_5.lua:1839–1869,1985–2010` distinguishes node selection from Apply. Tutorial observations cannot authorize a purchase.
- `GameSignals.lua:1023–1040` reports only the researched tech, too late to protect the last 100 Supply or distinguish grants.
- Lead: cut the unlock fee. No supported shared atomic RP + national Supply gate. Keep stock; no repeat package or in-game credit.
