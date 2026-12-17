import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

from . import deploy as start
from .rehearse import duty


class Plans(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.object(start, "reference", return_value=960))

    def test_works(self):
        for stem in start.RUNS:
            samples = []
            files = start.scripts(stem, lambda wing, p, samples=samples: samples.append((wing, p)))
            self.assertEqual(len(files), 5)
            for wing in "ABXY":
                self.assertEqual(sum(w == wing for w, _ in samples), 68)
            for side in ("NORTH", "SOUTH"):
                path = "TrenchTemplates/" + stem + "_TMP_" + side + "_000"
                table = files[path + ".lua"]
                self.assertEqual(table, files[path + "_PLAYER.lua"])
                self.assertEqual(table.count(b"FIRING_TRENCH_BASIC"), 8)
            script = files["MapScripts/" + stem + ".lua"]
            self.assertRegex(script, rb"'ALLIED'\s*,\s*2\s*\)")
            self.assertNotIn(b"BELLICOURT", script)

    def test_duty_bindings(self):
        source = Path("mod/Data/luaversions/current/lua/MapScripts")
        for stem in start.RUNS:
            with self.subTest(stem=stem):
                script = duty(stem, source).decode("ascii")
                self.assertRegex(script, rf"base\s*=\s*'{stem}'\s*,\s*tag\s*=\s*'TEXT_{stem}'")
                self.assertEqual(script.count("require('MapScripts.V2_Field')"), 1)

    def test_reject_ambiguous_claims(self):
        script = Path("tools/maps/studio/V2_BELLICOURT_00.lua").read_text()
        for extra in ("'ALLIED',1)", "'ALLIED', 1)"):
            with (
                patch.object(Path, "read_text", return_value=script + extra),
                self.assertRaisesRegex(ValueError, "one Allied"),
            ):
                start.map_script(start.WAIST)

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


load_tests = registered(Plans)
