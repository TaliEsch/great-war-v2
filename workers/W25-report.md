# W25 · review slice · `w/W25` · PR #12 · `abe0908`, `3cffb5b`, master sync `a4103d3` + review fixes
- In-game proof: **none**. No launch, adapter, stock edits, registration or activation. Other four chains held for first-slice review.
- `mod/Data/luaversions/current/lua/V2/Mechanics/{crises.lua,crisesData.lua,README.md}`: Allied October 1916 ballot → conditional November relief. Invalid dates close early; pure acceptance then exact success. No index or Lua payment.
- [Design, adapter and extractable XML/English](../docs/designs/crises.md): [28 October ballot](https://www.awm.gov.au/articles/encyclopedia/conscription/ww1); E:494–623, C:37–181, GameSignals.lua:1311–1418 (full paths there).
- [Offline evidence](../docs/tests/crises.md): `tools/check` 6.407 s (now includes crises); Lua 5.1.5 `work/checks/usr/bin/lua5.1 tools/lua/crises.lua` 152 starts/0.040 s; append `work/src/lua/` for private sandbox + eight stock pool snapshots, 156 starts/0.038 s.
- Six of ten pairs split next-turn eligibility; intervening spending can reverse it. Competing missions can starve the window. No proof of queue safety, display, settlement or actual reload.
- Review lows: added early-date and direct-step regressions. Relief alone requires unchanged fresh `payload.national_will` 1–994 (GameConstants.xml:230); 995 suppresses both branches. No proven live source, no caching.
- Lead: after exact-tip APPROVE and green check, `/home/tali/Tali/AI/GreatWar/pr-merge w/W25`. Require rechecked human snapshots, safe stock-first admission and bounded buffered completions before any live trial.
