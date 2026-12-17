"""Artificial reports only; no launch or game files."""

import unittest

from tools.maps.studio.deployment import compare

FIXED_ROLES = 5


class Observation(unittest.TestCase):
    def setUp(self):
        self.points = {f"K{i}": (i, -i, 1 << (20 + i % 5), None if i >= FIXED_ROLES else i % 2) for i in range(15)}
        self.ref = self.points, 31 << 20
        self.rows = ["entry early human=? ai=?", "start ready human=900 ai=800", "human=german"]
        for key, (x, y, bits, team) in self.points.items():
            suffix = "" if team is None else " team=" + str(5 - team)
            self.rows.append(f"{key} x={x} y={y} bits={bits}" + suffix)
        self.rows.extend(
            [
                "deployment ready human=900 ai=800",
                "offer ready human=900 ai=888",
                "decline ready human=900 ai=888",
                "battle ready human=900 ai=777",
            ]
        )

    def run_case(self):
        return compare(self.rows, self.ref, "german", "decline")

    def test_team_ids_and_unrelated_flags(self):
        self.rows[3] = "K0 x=0 y=0 bits=" + str((1 << 20) + 2 - (1 << 31)) + " team=5"
        actual = self.run_case()
        self.assertEqual((actual["allied"], actual["german"]), (5, 4))
        self.assertEqual(actual["other_bits"], {"K0": (1 << 31) + 2})
        self.assertEqual(actual["human_ai_changes"]["deployment to offer"], (0, 88))
        self.assertEqual(actual["human_ai_changes"]["reply to battle"], (0, -111))

    def test_unknown_order_and_drift(self):
        for index, old, new in [
            (2, "german", "allied"),
            (18, "ready", "early"),
            (20, "decline", "accept"),
            (21, "777", "?"),
            (4, "x=1", "x=1.00000000000000001"),
            (8, "K5", "K6"),
            (4, "team=4", "team=5"),
            (5, "team=5", "team=4"),
            (3, "1048576", "1"),
            (3, "1048576", "3145728"),
            (3, "1048576", "4296015872"),
        ]:
            original = self.rows[index]
            self.rows[index] = original.replace(old, new)
            with self.subTest(index=index, new=new), self.assertRaises(ValueError):
                self.run_case()
            self.rows[index] = original
        self.rows.pop()
        with self.assertRaises(ValueError):
            self.run_case()
