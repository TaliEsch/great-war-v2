# W27 · w/W27 · 2069631 · offline only
- No game proof, launch, activation, XML registration or live transaction. Keep out of trial.
- `V2/Mechanics/{preparation.lua,preparationData.lua,README.md}`: one 19→32 commitment, reverse synthetic control; two advances, one fee proposal, separate receipt, expiry.
- [Design, source locators and draft text/XML](../docs/designs/preparation.md) · [commands and evidence](../docs/tests/preparation.md) · `tools/lua/preparation.lua`.
- Lua 5.1.5 0.095 s: 203 starts, 41 plain-state restores, 13 corrupt restores rejected. Shared gate 6.102 s; private `work/w27-review.log`.
- 20 synthetic pairs: 8 save 25 Supply, 8 lose 50, 4 ineligible. AI and auto parity unverified. No battle calibration.
- Local Holiday affects repeated prices, not ordered attacks. Tactical attacker + defender region lack source. Post-battle aggregates are too late.
- Missing: attributable debit, first eligible pre-fee order and settlement in both modes. No live path; use observer only for post-battle direction and churn.
- PR #16 revision: malformed or unlisted attacks and uncorrelated payments close the plan; valid later attempts cannot revive it.
- Lead: review and squash with `../pr-merge w/W27` after exact-tip approval and CI; no adapter or package change.
