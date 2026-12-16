import unittest
from pathlib import Path

from tools.twwf.tests import registered

from .contract import positions, saved, selector
from .deploy import BOURLON, WAIST


class Readback(unittest.TestCase):
    def test_roles(self):
        for stem in WAIST, BOURLON:
            planned = {k: list(v) for k, v in positions(stem).items()}
            record = dict(review=[], anchors={k: dict(xy=v.copy()) for k, v in planned.items()})
            self.assertEqual(saved(stem, record), planned)
            record["review"].append("wrong sector")
            with self.assertRaisesRegex(ValueError, "unreviewed"):
                saved(stem, record)
            record["review"].clear()
            record["anchors"]["A"]["xy"][0] += 1
            with self.assertRaisesRegex(ValueError, "differ"):
                saved(stem, record)

    def test_no_other_card(self):
        for opts in [
            dict(wood=WAIST),
            dict(solo=True, wood="unknown"),
            dict(solo=True, crossing=True, wood=BOURLON),
            dict(solo=True, wood=BOURLON),
        ]:
            with self.assertRaises(AssertionError):
                selector(Path("mod"), Path("work/game"), **opts)


load_tests = registered(Readback)
