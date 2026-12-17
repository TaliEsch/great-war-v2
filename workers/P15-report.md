# P15 · [timed Thionville return](P15-contract.md) · access stop · 17 Dec 2026 UTC
- E5 and P15 agreed `ff86141dd82fd1a37db8d311cc585103fcb04a06`. E5 could read the empty marker. The lead confirmed build 17044257; pause clear.
- One offline launch with a 30-minute limit, `V2-TEST-clock-40-5c52f37e5aa7.zip`. Approved SHA-256, revision and 12 member digests matched. Archive metadata: `V2_TEST clock 40`, General.
- Private P15 evidence: `phase.log`, `runner.log`, `state.txt`, R01a. Start 05:29:45; client #1 and foreground marker 05:29:51. R01a capture requested 05:29:59 (Tctl 67.875°C).
- The tester's viewer denied access to R01a. Stopped immediately, notified lead. No inputs, further shots, manual exit or retry.
- Warning, Loaded state, activation and restart not visually checked. No campaign, deployment, timer, settlement or return observations.
- Lead requested a guarded abort at 05:30:48. Runner returned 75 at 05:31:54, not normal exit or timeout. It reported `removed: V2_TEST` and `guard: restoration confirmed (settings retained)`; no separate client exit marker. Runner Tctl 54.25–80.25°C.
- Before another release, verify that **both** tester and evaluator can open a harmless private preview with the intended viewer.
