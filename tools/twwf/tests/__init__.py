"""Core tests independent of the game, account and display."""

from collections import Counter
from unittest import TestSuite


def _classes(suite):
    for item in suite:
        if isinstance(item, TestSuite):
            yield from _classes(item)
        else:
            yield type(item)


def registered(*cases):
    """Check module discovery against the selected cases without changing its order or filters."""

    def check(loader, tests, _pattern):
        counts = Counter(_classes(tests))
        for case in cases:
            selected = len(loader.getTestCaseNames(case))
            if counts[case] != selected:
                raise ValueError(f"{case.__name__}: discovered {counts[case]} of {selected} selected tests")
        return tests

    return check
