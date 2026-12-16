Staged `tools/runner/game-fixture import|capture NAME ZIP` (0 verified copy, 2 usage, 3 refusal); no deployment or game proof.
Require `TWWF_GUARDED_RUN=1`, absolute physical `TWWF_GUARD_U`, `TWWF_GUARD_S` with sibling `.ok`, `TWWF_FIXTURES` and `TWWF_ACF`.
Owned, no group/world writes on input leaves and immediate parents; fixture folders 0700/files 0600. Linux `renameat2`, Python 3.11+.
Lead: pin W43-validated TEST ZIP/build through closure; import before launch or capture after clean close under one lock, then restore.
14 synthetic controls (`python3 -B -m unittest tools.twwf.tests.test_runner_fixture`); actual Load visibility and loaded state remain unknown.
