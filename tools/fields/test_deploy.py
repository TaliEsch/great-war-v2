import unittest
from unittest.mock import patch

from . import deploy as start


class Plans(unittest.TestCase):
    def test_works(self):
        for stem in start.RUNS:
            samples = []
            files = start.scripts(stem, lambda wing, p: samples.append((wing, p)))
            self.assertEqual(len(files), 5)
            for wing in "ABXY":
                self.assertEqual(sum(w == wing for w, _ in samples), 68)
            for side in ("NORTH", "SOUTH"):
                path = "TrenchTemplates/" + stem + "_TMP_" + side + "_000"
                table = files[path + ".lua"]
                self.assertEqual(table, files[path + "_PLAYER.lua"])
                self.assertEqual(table.count(b"FIRING_TRENCH_BASIC"), 8)
            script = files["MapScripts/" + stem + ".lua"]
            self.assertIn(b"'ALLIED',2)", script)
            self.assertNotIn(b"BELLICOURT", script)

    def test_placement_fail_closed(self):
        runs = start.RUNS[start.WAIST]
        first, last = runs["A"]
        for change in [
            (first, first),
            ((first[0] + 1, *first[1:]), last),
            ((-5260, -4380, 1), last),
            ((2420, -2780, 1), last),
        ]:
            with patch.dict(runs, A=change), self.assertRaises(AssertionError):
                start.scripts(start.WAIST)

    def test_screen_veto(self):
        def check(wing, point):
            if wing == "Y":
                raise ValueError("no colour evidence")

        with self.assertRaisesRegex(ValueError, "no colour"):
            start.scripts(start.BOURLON, check)
