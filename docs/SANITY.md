# V2 sanity rules · binding from 16 December 2026

Claude is the owner's sanity checker. These rules supersede earlier process and deadline instructions. They do not expand permission to access owner data or play a campaign.

1. **Done means verified in the real game.** The private copy loads, plays, and visibly demonstrates the feature. Cite a screenshot or log line that proves the claim. Editor reopens, hashes, manifests and simulations only support it. A worker cannot certify its own work; the lead or a fresh session checks the proof.
2. **One integrated build daily.** By evening, master must produce one installable V2 ZIP from a single command. Install it and launch it once in the private copy. Branches do not count until merged and included. Record missed gates, never backfill success.
3. **One measure of progress:** the ledger at the top of `PROGRESS.md`, one line per feature: idea / built / in-game verified / in today's build. Claude audits it. Commits, reports and checked plan items are not progress measures.
4. **Calibrate before trusting balance.** Compare simulator predictions with at least two to three real short battles and record the gap. Unsupported outcomes remain unknown.
5. **Time-box.** At most two worker packages per feature. Then lead must ship as-is, cut, or choose a genuinely different method. Never a third try with the same method. Workers commit at least every 60–90 minutes.
6. **Keep it light.** Worker reports: at most 15 lines covering what works in-game, what doesn't and what's next. No hash/manifest work unless needed to deploy.
7. **Scope and freeze (owner extension, 16 Dec).** Keep all eight campaign mechanics and maps in scope, with MUST/SHOULD/COULD priorities. On **22 Dec 2026 evening** give the owner an intermediate trial containing only in-game-verified features. Freeze features **29 Dec evening**. On **30–31 Dec** only integrate, test in-game, fix bugs and finish the install guide. Final build **1 Jan 2027**. Anything unverified goes in known issues rather than either handoff, even a MUST.
8. **Honesty.** Call out stubs, synthetic, partial or untested work plainly. Only call a goal blocked when an owner decision is truly required. Report a Steam/auth failure as BLOCKED without working around it. Never conflate a failed probe with a blocked project.
9. **Git.** Private GitHub push is automatic. Tag each daily build on its exact commit (`v2-day2`, `v2-day3`, …); a tag is not verification. Never commit game files, binaries or anything over 5 MB. Keep builds, logs and frames private outside git.
