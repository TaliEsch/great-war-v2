"""Small original fixtures; no launch or private inputs required."""

import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image

from tools.maps.studio import bundle, survey
from tools.maps.studio.verify import field
from tools.twwf.tests import registered


class Layers(unittest.TestCase):
    def test_axis_sign(self):
        a = np.zeros((377, 306))
        a[86:96, 145:155] = 1
        self.assertTrue(bundle.patch(a, -280, 8600).all())
        self.assertFalse(bundle.patch(a, 280, -8600).any())

    def test_independent_claims(self):
        docs = []
        for layer, names in bundle.ROLES.items():
            objects = [dict(name=k, type=k[:-4], xyz=[x, y, 100], id=k) for k, (x, y) in names.items()]
            docs.append(dict(file=layer, sha256="fixture", objects=objects))
        for case, (blocked, _) in survey.CASES.items():
            data = survey.layers(docs, case)
            self.assertEqual(3, sum("objective" in n for n in data["nodes"]))
            self.assertEqual(10, sum("spawn" in n for n in data["nodes"]) + len(data["inactive"]))
            self.assertTrue(all("offset" not in n for n in data["nodes"]))
            for goal in ("Station", "Village", "Bridge"):
                paths = sum(goal in (e["a"], e["b"]) for e in data["edges"])
                self.assertEqual(paths, 0 if goal == blocked else 4)
        docs[0]["objects"][0]["xyz"][0] *= -1
        with self.assertRaisesRegex(ValueError, "drift"):
            survey.layers(docs, "opening")

    def test_control_screen(self):
        im = Image.new("RGB", (1600, 1600))
        for x, y in [(739, 842), (1395, 842)]:
            im.paste("blue", (x, y, x + 2, y + 2))
        for x, y in [(1056, 502), (1079, 813), (1067, 1178)]:
            im.paste((0, 122, 0), (x, y, x + 2, y + 2))
        with patch("tools.maps.studio.bundle.Image.open", side_effect=lambda _: im.copy()):
            bundle.alignment("synthetic")
            im.paste("black", (1060, 1170, 1080, 1189))
            with self.assertRaisesRegex(ValueError, "not visible"):
                bundle.alignment("synthetic")

    def test_region_connections(self):
        im = Image.new("RGB", (1600, 1050))
        colors = [
            (181, 230, 29),
            (179, 255, 255),
            (213, 162, 213),
            (136, 0, 21),
            (94, 72, 0),
            (202, 156, 0),
            (18, 92, 40),
            (0, 121, 121),
        ]
        for i, color in enumerate(colors):
            im.paste(color, (27, 131 + 17 * i, 40, 143 + 17 * i))
        # Schematic territories. Leave a recess around the east command.
        area = Image.new("RGB", (306, 377))
        area.paste(colors[6], (12, 12, 124, 366))
        area.paste(colors[7], (182, 12, 294, 366))
        area.paste(colors[0], (12, 69, 169, 115))
        area.paste(colors[3], (139, 156, 294, 171))
        area.paste(colors[3], (139, 156, 186, 211))
        area.paste(colors[3], (275, 156, 294, 211))
        area.paste(colors[4], (139, 273, 294, 315))
        im.paste(area, (104, 521))
        with patch("tools.maps.studio.bundle.Image.open", return_value=im):
            bundle.regions("synthetic")
            im.paste("white", (260, 707, 264, 710))
            bundle.regions("synthetic")
            im.putpixel((260, 705), (255, 255, 255))
            with self.assertRaisesRegex(ValueError, "region CAPTURE"):
                bundle.regions("synthetic")
            im.paste(area, (104, 521))
            im.paste("black", (320, 676, 330, 692))
            with self.assertRaisesRegex(ValueError, "missing sector"):
                bundle.regions("synthetic")
            im.paste(area, (104, 521))
            im.paste(colors[3], (345, 700, 360, 730))
            with self.assertRaisesRegex(ValueError, "region MARKER"):
                bundle.regions("synthetic")

    def test_cut_and_access(self):
        im = Image.new("RGB", (1600, 1050))
        a = np.zeros((385, 312, 3), dtype="uint8")
        a[:] = (188, 0, 188)
        a[14:-14, 14:-14] = (18, 52, 86)
        a[26:-26, 26:-26] = (0, 255, 0)
        a[240:272, 140:173] = (2, 232, 148)
        a[323:371, 135:171] = (2, 232, 148)
        im.paste(Image.fromarray(a), (101, 369))
        with patch("tools.maps.studio.bundle.Image.open", return_value=im):
            z = field.encode(field.relief())
            bundle.movement("synthetic", z)
            im.paste((0, 255, 0), (230, 738, 285, 740))
            with self.assertRaisesRegex(ValueError, "cut"):
                bundle.movement("synthetic", z)
            im.paste((0, 255, 0), (116, 460, 125, 475))
            with self.assertRaisesRegex(ValueError, "magnet"):
                bundle.movement("synthetic", z)


load_tests = registered(Layers)


if __name__ == "__main__":
    unittest.main()
