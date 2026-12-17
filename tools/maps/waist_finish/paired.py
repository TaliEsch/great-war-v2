"""Deterministic before/after checks. W2 reads SOB, not native path masks."""

import os
import sys

from .audit import WORK, competition, need
from .intake import sealed

EXPECTED_CASES = 19


def compare():
    for case in competition.CASES:
        for name in ["layers", "w2", "race"]:
            f = "competition/" + case + "." + name + ".json"
            need((WORK / "paired" / f).read_bytes() == (WORK / f).read_bytes(), f)
    need(len(competition.CASES) == EXPECTED_CASES, "case count")
    need((WORK / "skirmish.json").read_bytes() == (WORK / "skirmish-sealed.json").read_bytes(), "skirmish")
    print("all 57 dossiers and skirmish identical", file=sys.stderr)


if __name__ == "__main__":
    os.umask(0o077)
    competition.MAPS = sealed()
    competition.WORK = WORK / "paired"
    competition.WORK.mkdir()
    competition.main()
    compare()
