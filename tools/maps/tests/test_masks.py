import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools.maps import mapio, screen
from tools.maps.fields.bourlon_sparse import clearances as check
from tools.maps.screen import BLUE, GREEN, rectangles, rim, stepped
from tools.twwf.tests import registered


class Evidence(unittest.TestCase):
    def setUp(self):
        self.base = np.full((385, 312, 3), GREEN, dtype="uint8")
        self.after = self.base.copy()
        self.boxes = [(120, 115, 150, 158), (177, 115, 200, 158)]
        self.colors = [(37, 235, 140), (168, 15, 237)]
        for (left, t, r, b), rgb in zip(self.boxes, self.colors, strict=False):
            self.after[t:b, left:r] = rgb

    def compare(self):
        return rectangles(self.base, self.after, self.boxes, self.colors)

    def test_unknown(self):
        for x, y, rgb in [
            (161, 191, (25, 220, 35)),
            (130, 130, GREEN),
            (120, 115, BLUE),
            (130, 130, self.colors[1]),
            (120, 115, GREEN),
            (135, 126, (19, 245, 70)),
        ]:
            with self.subTest(x=x, y=y, rgb=rgb):
                old = self.after[y, x].copy()
                self.after[y, x] = rgb
                with self.assertRaises(ValueError):
                    self.compare()
                self.after[y, x] = old

    def test_border(self):
        self.after[115, 121] = (19, 245, 70)
        solid, full = self.compare()
        self.assertEqual(full.sum() - solid.sum(), 1)
        inside = full.copy()
        inside[:118] = inside[155:] = False
        for x in [120, 150, 177, 200]:
            inside[:, x - 3 : x + 3] = False
        rim(solid, inside, 2)
        with self.assertRaises(ValueError):
            rim(solid, inside, 4)
        inside[116, 132] = True
        with self.assertRaises(ValueError):
            rim(solid, inside, 2)

    def test_seams(self):
        a = np.zeros((385, 312), bool)
        self.assertEqual(check(a).shape, (838, 683))
        for x, y in [(156, 190), (177, 190), (128, 191), (81, 151), (96, 210), (207, 190), (155, 36)]:
            a[y, x] = True
            with self.subTest(x=x, y=y), self.assertRaises(ValueError):
                check(a)
            a[y, x] = False

    def test_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for name in ("work", "archive"):
                folder = root / name / "runs/tag"
                folder.mkdir(mode=0o700, parents=True)
                (root / name).chmod(0o700)
                image = folder / "view.png"
                image.touch(mode=0o600)
                args = [] if name == "work" else ["--root", str(root / name)]
                with (
                    patch.object(screen, "ROOT", root),
                    patch.object(screen, "overview") as view,
                    patch("sys.argv", ["screen", *args, "tag/view"]),
                ):
                    screen.main()
                    view.assert_called_once_with(image)
                    image.unlink()
                    image.symlink_to(root)
                    with self.assertRaises(ValueError):
                        screen.main()


class Stepped(unittest.TestCase):
    def setUp(self):
        self.base = np.full((385, 312, 3), GREEN, dtype="uint8")
        self.after = self.base.copy()
        self.stands = [[(120, 135, 146, 172), (130, 130, 140, 150)], [(168, 140, 198, 162), (170, 150, 186, 180)]]
        self.colors = [(37, 235, 140), (168, 15, 237)]
        for boxes, rgb in zip(self.stands, self.colors, strict=False):
            for left, t, r, b in boxes:
                self.after[t:b, left:r] = rgb

    def compare(self):
        return stepped(self.base, self.after, self.stands, self.colors)

    def test_full_mask(self):
        self.after[130, 131] = (19, 245, 70)
        solid, full = self.compare()
        self.assertTrue(full[130, 131] and not solid[130, 131])
        self.assertEqual(full.sum(), 26 * 37 + 10 * 5 + 30 * 22 + 16 * 18)
        for x, y, c in [
            (161, 192, BLUE),
            (155, 140, self.colors[0]),
            (169, 144, self.colors[0]),
            (127, 148, (19, 245, 70)),
            (131, 130, GREEN),
            (134, 131, GREEN),
        ]:
            old = self.after[y, x].copy()
            self.after[y, x] = c
            with self.subTest(x=x, y=y), self.assertRaises(ValueError):
                self.compare()
            self.after[y, x] = old
        self.after[130:135] = GREEN
        with self.assertRaises(ValueError):
            self.compare()

    def test_geometry(self):
        for box in [
            (146, 140, 176, 160),
            (146, 172, 180, 179),
            (180, 180, 190, 190),
            (170, 142, 183, 150),
            (0, 145, 170, 155),
        ]:
            self.stands[1].append(box)
            with self.subTest(box=box), self.assertRaises(ValueError):
                self.compare()
            self.stands[1].pop()

    def test_strip_generation(self):
        plan = json.loads((mapio.ROOT / "maps/bourlon/strips.json").read_text())
        self.assertEqual(list(plan), ["back", "crown", "lip", "spur"])
        for name, actions in screen.strips(plan):
            first, second = plan[name]
            line = actions.splitlines()[2].split()
            self.assertEqual(list(map(int, line[1:5])), second)
            py = int(line[6])
            self.assertGreater(py - 2, 561.5 + 0.302 * (first[3] - 828))
            self.assertLess(py + 2, 561.5 + 0.302 * (second[3] - 828))
        # The second centre here is deep inside strip one; only its tail is new.
        overlap = {"test": [(950, 670, 1000, 750), (960, 680, 1000, 780)]}
        self.assertIn(" 542 0 0 255", dict(screen.strips(overlap))["test"])
        overlap["test"][1] = (960, 680, 1000, 760)
        with self.assertRaisesRegex(ValueError, "short probe span"):
            list(screen.strips(overlap))
        for _name, actions in screen.strips(plan, 14):
            self.assertTrue(actions.startswith("inset "))
            self.assertEqual(actions.count("snap "), 1)
        for bad in [30, True, -1]:
            with self.assertRaises(ValueError):
                list(screen.strips(plan, bad))
        for bad in [0, 14]:
            with self.assertRaises(ValueError):
                list(screen.strips({"test": [(950, 670, 1000, 710), (960, 710, 1000, 760)]}, bad))


load_tests = registered(Evidence, Stepped)
