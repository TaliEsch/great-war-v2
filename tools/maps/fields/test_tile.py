import unittest
from io import BytesIO

from PIL import Image

from tools.twwf.tests import registered

from .tile import BOURLON, WAIST, briefing, positions, project, tile

COLOUR_TOLERANCE = 12


class Diagram(unittest.TestCase):
    def test_art(self):
        for stem in (WAIST, BOURLON):
            title, desc = briefing(stem)
            self.assertTrue(title.startswith("V2 | "))
            self.assertIn("Optional layout: eight basic trenches.", desc)
            self.assertLess(len(desc), 280)
            anchors = positions(stem)
            raw = tile(stem, anchors)
            self.assertEqual(raw, tile(stem, anchors))
            with Image.open(BytesIO(raw)) as im:
                self.assertEqual((im.format, im.size, im.mode), ("JPEG", (600, 429), "RGB"))
                self.assertFalse(im.info.get("progressive"))
                for key in "ABXY":
                    x, y = project(anchors[key])
                    r, g, b = im.getpixel((x // 2, y // 2))
                    self.assertGreater(min(r, g, b), 180)
            anchors["A"] = anchors["B"]
            with self.assertRaisesRegex(ValueError, "diagram differs"):
                tile(stem, anchors)

    def test_setup_only(self):
        for stem in (WAIST, BOURLON):
            title, desc = briefing(stem, sparse=True)
            self.assertTrue(title.startswith("V2 | Setup only: "))
            self.assertTrue(desc.startswith("Deployment check only. No woodland cover."))
            self.assertIn("Green patches are paint only.", desc)
            self.assertIn("Optional layout: eight basic trenches.", desc)
            anchors = positions(stem)
            full = Image.open(BytesIO(tile(stem, anchors)))
            setup = Image.open(BytesIO(tile(stem, anchors, sparse=True)))
            self.assertEqual((setup.format, setup.size, setup.mode), ("JPEG", (600, 429), "RGB"))

            # Stand fill after JPEG compression. Check the actual diagram, not just its caption.
            def forest(im):
                return sum(
                    n
                    for n, (r, g, b) in im.crop((350, 90, 565, 337)).getcolors(65536)
                    if abs(r - 89) + abs(g - 132) + abs(b - 109) < COLOUR_TOLERANCE
                )

            self.assertGreater(forest(full), 500)
            self.assertLess(forest(setup), 10)
            for key in "ABXY":
                x, y = project(anchors[key])
                self.assertGreater(min(setup.getpixel((x // 2, y // 2))), 180)


load_tests = registered(Diagram)
