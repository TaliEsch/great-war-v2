"""Inert; no work tree, editor, prefix or game needed."""

import unittest

import numpy as np

from .paint import colors, preview
from .seed import CTRL, D, ROLES, SHARED, STARTS, lattice, zone


class TestField(unittest.TestCase):
    def test_lattice(self):
        self.assertEqual([zone(pt) for pt in STARTS], ["south", "north"])
        self.assertTrue(all(lattice(*pt) for pt in STARTS))
        self.assertFalse(lattice(20, 420))
        self.assertFalse(lattice(0, 0))
        self.assertFalse(lattice(21, 1220))

    def test_zones(self):
        self.assertEqual([zone(pt) for pt in ROLES[CTRL].values()], ["south", "north", "A", "B", "X", "Y"])
        self.assertEqual(len(ROLES[SHARED]), 10)
        for (region, target, exit_), pt in zip(D["exits"], ROLES[SHARED].values(), strict=True):
            self.assertEqual(tuple(target), pt)
            self.assertEqual(zone(exit_), region)
            self.assertEqual(zone(pt), region)
            self.assertEqual(zone([a + 75 for a in pt]), region)

    def test_paint(self):
        field = np.asarray(colors())
        self.assertEqual(field.shape, (838, 683, 3))
        self.assertGreater(field[700:800, 250:450].mean(), field[300:355, 300:380].mean() + 40)
        self.assertEqual(preview().size, (1024, 1024))


class TestCompetition(unittest.TestCase):
    def setUp(self):
        self.docs = [
            dict(
                file=k,
                sha256="dummy",
                objects=[dict(name=name, type=name[:-4], xyz=[x, y, 1], id=name) for name, (x, y) in names.items()],
            )
            for k, names in ROLES.items()
        ]

    def test_reserve_switch(self):
        from .competition import competition, layers

        for case, side in [("opening", "allied"), ("B-switch", "central"), ("B-off", None)]:
            data = layers(self.docs, case)
            self.assertEqual([n["spawn"] for n in data["nodes"] if n["id"] == "M7"], [side] if side else [])
            self.assertTrue(all("offset" not in n for n in data["nodes"]))
            self.assertEqual(len(data["inactive"]), int(side is None))
            at = {o["id"]: dict(x=o["xyz"][0], y=o["xyz"][1]) for d in self.docs for o in d["objects"]}
            bindings = {n["id"]: at[n["anchor"]] for n in data["nodes"] if "anchor" in n}
            probes = competition(data, dict(bindings=bindings))
            self.assertEqual(len(probes["central"]), 9 + int(side == "central"))
            self.assertTrue(all(None not in r["costs"].values() for r in probes["allied"]))

    def test_fan(self):
        from .competition import layers

        data = layers(self.docs, "fan")
        for i in range(10):
            exits = {e["b"] for e in data["edges"] if e["a"] == f"M{i}"}
            self.assertEqual(len(exits), 3)
        self.assertEqual(data["scope"], "partial")

    def test_moved_marker(self):
        from .competition import layers

        self.docs[1]["objects"][3]["xyz"][1] -= 40
        with self.assertRaisesRegex(ValueError, "object drift"):
            layers(self.docs, "opening")


class TestPanels(unittest.TestCase):
    def test_regions(self):
        from .dossier import LEGEND, ORDER, verify_regions

        a = np.zeros((377, 306, 3), dtype=np.uint8)
        x = (np.arange(306) - 152.5) * 27320 / 306
        y = (188 - np.arange(377))[:, None] * 33520 / 377
        for color, key in zip(LEGEND, ORDER):
            l, b, r, t = D["zones"][key]["box"]
            a[(x >= l) & (x < r) & (y >= b) & (y < t)] = color
        verify_regions(a)
        for corrupt in [a[::-1], a[:, ::-1], np.roll(a, 12, axis=1)]:
            with self.assertRaises(ValueError):
                verify_regions(corrupt)
        a[110:140, 40:60] = 0
        with self.assertRaisesRegex(ValueError, "core"):
            verify_regions(a)

    def test_outline(self):
        from .dossier import LEGEND, same_regions

        a = np.zeros((377, 306, 3), dtype=np.uint8)
        b = a.copy()
        b[45:, 0] = 255
        same_regions(a, b)
        b[88, 0] = LEGEND[4]
        with self.assertRaises(ValueError):
            same_regions(a, b)
        b[88, 0] = 255
        b[88, 3] = 255
        with self.assertRaises(ValueError):
            same_regions(a, b)

    def test_movement(self):
        from .dossier import movement

        a = np.zeros((385, 312, 3), dtype=np.uint8)
        a[:] = (188, 0, 188)
        a[14:-14, 14:-14] = (18, 52, 86)
        a[26:-26, 26:-26] = (0, 255, 0)
        movement(a)
        a[186:188, 100:102] = (18, 52, 86)
        with self.assertRaisesRegex(ValueError, "mesh"):
            movement(a)
        a[186:188, 100:102] = (0, 255, 0)
        a[120:170, 15:25] = (0, 255, 0)
        with self.assertRaisesRegex(ValueError, "perimeter"):
            movement(a)
