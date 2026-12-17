"""Read the actual AI offers without ModTools, a map script or native placement."""

import re
import unittest
from hashlib import sha256
from unittest.mock import patch

from tools.maps import skirmish
from tools.maps.fields import deploy
from tools.maps.thionville import layout, plan
from tools.twwf.tests import registered


class Offers(unittest.TestCase):
    def test_army_files(self):
        files = layout.layout()
        self.assertEqual(files, layout.layout())
        for visit, shift in (("RIDGE", 0), ("VALE", -11200)):
            for side, kind, facing, xs, y in (
                ("SOUTH", "FIRING_TRENCH_BASIC_03", "90.022003173828", [-7660, 7700], 2820),
                ("NORTH", "FIRING_TRENCH_BASIC", "269.97802734375", [-7180, 7220], 8420),
            ):
                data = files.pop(f"TrenchTemplates/V2_THIONVILLE_{visit}_TMP_{side}_000.lua")
                start, west, east, end = data.decode("ascii").splitlines()
                self.assertEqual((start, end), ("return {", "}"))
                for line, x in zip((west, east), xs, strict=True):
                    row = re.fullmatch(
                        r'    \{ObjectType="(\w+)", Position=\{X=(-?\d+), Y=(-?\d+)\}, Facing=([\d.]+)\},', line
                    )
                    self.assertIsNotNone(row)
                    self.assertEqual(row.groups(), (kind, str(x), str(y + shift), facing))
        self.assertEqual(files, {})  # No player templates or hooks.

    def test_incoming_work(self):
        base, test = layout.layout(), layout.layout(advance=True)
        target = "TrenchTemplates/V2_THIONVILLE_VALE_TMP_NORTH_000.lua"
        first = b'    {ObjectType="FIRING_TRENCH_BASIC", Position={X=2420, Y=-1180}, Facing=269.97802734375},\n'
        before = base.pop(target)
        self.assertNotIn(b"X=2420", before)
        self.assertEqual(test.pop(target), before.replace(b"return {\n", b"return {\n" + first))
        self.assertEqual(base, test)
        for other in test.values():
            self.assertNotIn(b"X=2420", other)

    def test_witness_blocks_claim_route(self):
        # Shift Y inwards. Survey still clears the exits and flag, but the new
        # witness would block the approach between Y and its flank magnet.
        with patch.dict(plan.SITES, Y=(1460, -1180)), patch.object(plan, "WITNESS", (7220, -1180)):
            layout.layout()
            with self.assertRaisesRegex(ValueError, "blocked approach"):
                layout.layout(advance=True)

    def test_refuse_broken_offers(self):
        for pad, reason in (
            (layout.PADS["A"], "overlapping work"),
            ((7701, 2820), "off lattice"),
            ((7700, 1220), "blocked approach"),
            ((7700, 4420), "outside claim"),
            ((10580, 2820), "reserve build"),
            ((5300, 2020), "return HQ conflict"),
        ):
            with patch.dict(layout.PADS, B=pad), self.assertRaisesRegex(ValueError, reason):
                layout.layout()
        with patch.dict(layout.PADS, A=(-4300, 420)), self.assertRaisesRegex(ValueError, "near command"):
            layout.layout()
        with patch.dict(deploy.FACING, N=deploy.FACING["S"]), self.assertRaisesRegex(ValueError, "wrong firing"):
            layout.layout()

    def test_cross_visit(self):
        # Shift only VALE's western rear lane onto a RIDGE work. W62 has
        # no such work in its survey, so the anchors alone remain valid.
        pair = plan.windows()
        pair[1]["anchors"][skirmish.MAGNET + "_003"] = (-7660, 2680)
        pair[1]["exits"] = plan.survey(pair[1])
        with patch.object(plan, "windows", return_value=pair), self.assertRaisesRegex(ValueError, "blocked approach"):
            layout.layout()
        with patch.dict(layout.PADS, Y=plan.WITNESS), self.assertRaisesRegex(ValueError, "overlapping work"):
            layout.layout()

    def test_legacy_bytes(self):
        # Captured before extracting the writer. Both forms are intentional on these fields only.
        for stem, south, north in (
            (
                deploy.WAIST,
                "3edf48c760383f33188f3801e91c657a82ad4c8c23707d400d87d7e4eb1450c6",
                "ca9643e0c1d5741197d10f5629975de9fc5e71e592bf236e544b6bbf9c40afd7",
            ),
            (
                deploy.BOURLON,
                "e1226739d98a268a82085ac7bb66bc80d842be0f51891afc8672d7e2a9f13734",
                "557a749415be64d90bd0bd6b7f2fc0d3b413ea33a36bc392b5cbf8552e7e818b",
            ),
        ):
            with patch.object(deploy, "reference", return_value=960):
                files = dict(deploy.layout(stem))
            for side, expected in (("SOUTH", south), ("NORTH", north)):
                for suffix in ("", "_PLAYER"):
                    data = files.pop(f"TrenchTemplates/{stem}_TMP_{side}_000{suffix}.lua")
                    self.assertEqual(sha256(data).hexdigest(), expected)
            self.assertEqual(files, {})


load_tests = registered(Offers)
