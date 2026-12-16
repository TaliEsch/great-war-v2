# W50 · offline economy

- `python3 -B -m unittest tools.twwf.tests.test_economy` under heavy; existing discovery includes it. Lead: pin `hypothesis==6.151.9` locally and in CI, set `HYPOTHESIS_STORAGE_DIRECTORY` to private scratch (constants cache).
- Six tests, four deterministic properties × 64 generated cases plus boundary examples (~0.6 s including imports). Reused `paired.Pool` and `Scenario.starts`; immutable `economy.Account` fills the missing national ledger.
- Independent prefix checks: order caps and refusal, equal stock debits, one paid reserve, capture/recapture with local stock only, earned RP minus distinct unlocks, Science Grants once then +1 per tick.
- [P5](../docs/tests/preparation.md): tracked 0.8 player −1,000/+400 vs **modeled** stock/AI −500/+200 at 0.4. No AI settlement, P6 baseline, native transfers, grant timing or balance claim.
- Private uv venv; focused discovery, 25 related regression cases, pinned Ruff 0.14.10, vulture and symilar. Ten isolated fault injections exercised fee, seat, cap, capture, grant and unlock checks. Full gate/CI integration left to lead; no game access.
