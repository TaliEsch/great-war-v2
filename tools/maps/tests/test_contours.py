"""Integer envelope, asymmetric penultimate band and independent class scoring."""

import os
import tempfile
import unittest
from pathlib import Path

import numpy as np

from tools.maps.mapformat import identity
from tools.maps.mapformat.contours import _copies, _extend, _peaks, envelope
from tools.maps.mapformat.design import Design, design
from tools.maps.mapformat.ted import STEP
from tools.twwf.tests import registered

from .test_probes import cli
from .test_ted import _sample


class Contours(unittest.TestCase):
    def test_synchronous(self):
        base = np.ones((3, 5), dtype="<i2")
        base[1, 0] = 13
        expected = base.copy()
        expected[1, 1] = 3
        np.testing.assert_array_equal(envelope(base, 1), expected)
        self.assertEqual(base[1, 1], 1)
        # A left-to-right in-place sweep would leak the new 5 into the next cell, raising it to 2.
        base[1, 0] = 33
        expected = base.copy()
        expected[1, 1] = 5
        np.testing.assert_array_equal(envelope(base, 1), expected)
        flat = np.full((4, 3), 32767, dtype="<i2")
        np.testing.assert_array_equal(envelope(flat), flat)
        for bad in (None, base.T.astype(float), base.ravel(), base - 1):
            with self.assertRaisesRegex(ValueError, "dry TED"):
                envelope(bad)
        with self.assertRaisesRegex(ValueError, "invalid pass count"):
            envelope(base, -1)

    def test_later_hits(self):
        base = np.ones((3, 5), dtype="<i2")
        base[1, 0] = 33
        # One extra step recovers the second interior cell, losing the first.
        start = envelope(base, 1).astype(np.int32)
        goal = start.copy()
        goal[1, 2] = 2
        result = _extend(start, goal, goal != start)
        self.assertEqual(result["extension"]["peak"], (1, 301, 1))
        self.assertEqual(result["extension"]["best"], (1, 300))
        self.assertEqual(result["extension"]["never"], 0)
        self.assertEqual(result["extension"]["selective"], dict(at=301, wrong=0, over=0))
        # Starting below the target, the first step jumps from 1 to 5, not a clipped 3.
        start = base.astype(np.int32)
        goal = start.copy()
        goal[1, 1] = 3
        result = _extend(start, goal, goal != start)
        self.assertEqual(result["extension"]["selective"], dict(at=301, wrong=1, over=1))
        self.assertEqual(result["extension"]["never"], 1)

    def test_column_conflict(self):
        # Two independently reachable values in one column require disjoint passes.
        base = np.ones((7, 3), dtype=np.int32)
        base[[1, 5], 0] = 33
        target = base.copy()
        target[5, 1] = 5
        result = _extend(base.copy(), target, base != target)["extension"]
        self.assertEqual(result["never"], 0)
        self.assertEqual(result["columns"], dict(incompatible=1, tightest=[1, 301, 300]))
        target[5, 1] = 1
        target[0, 0] = 2
        target[0, 2] = 0
        result = _extend(base.copy(), target, base != target)["extension"]
        self.assertEqual(result["columns"], dict(incompatible=2, tightest=[0, 601, 600]))

    def test_peak_insets(self):
        # On an odd width the middle column belongs only to the west half.
        error = np.array([[0, 0, -7, 0, 2], [0, 0, 0, -5, 0]], dtype=np.int32)
        west = dict(edge="west", row=0, inset=2, error=-7)
        self.assertEqual(_peaks(error), [west, dict(edge="east", row=1, inset=1, error=-5)])
        error[1, 3] = 0
        self.assertEqual(_peaks(error), [west, dict(edge="east", row=0, inset=0, error=2)])
        error[0, 4] = 0
        self.assertEqual(_peaks(error), [west])

    @unittest.skipUnless("TWWF_TROUGH_TED" in os.environ, "private trough not provisioned")
    def test_native_copies(self):
        (report,) = cli(
            "contours",
            Path(os.environ["TWWF_TROUGH_TED"]),
            "6d73f0002fd4b13fbbba27eab373621b0ee5e524984b86c9e24c1e723ebcdd04",
            "--copies",
            "elevation",
        )
        self.assertEqual(report["train"]["bytes"], 40033)
        heights = report["train"]["heights"]
        self.assertEqual(heights["outside"], 0)
        self.assertEqual(heights["scores"]["east"]["mirror"], ["west"])
        for name in ("west", "east"):
            score = heights["scores"][name]
            self.assertEqual((score["xflip"], score["yflip"], score["mass"]), (442, 0, -1214))
        self.assertEqual(heights["error"], [-2, 0])
        self.assertEqual(heights["extension"]["columns"], dict(incompatible=34, tightest=[22, 305, 303]))
        for name, count in {"centre": 0, "turned": 0, "west": 1125, "east": 1125}.items():
            score = heights["scores"][name]
            self.assertEqual((score["misses"], score["different"]), (count, count))

    def test_copies(self):
        field = design("elevation")
        pixels = field.encode(field.relief())
        self.assertEqual(np.unique(pixels).tolist(), list(range(151, 156)))
        base = ((-570 + pixels[::-1].astype(float) * 1110 / 255) / STEP).astype("<i2")
        # The residual control must have cells still able to rise after 300 steps.
        centre = envelope(base[458:579, 311:372])
        self.assertTrue(np.any(envelope(centre, 1) > centre))
        error = np.zeros_like(base)
        error[519, 343] = error[220, 340] = -3
        error[519, 33] = -1
        error[0, 0] = 1
        result = _copies(field, base, error)
        self.assertEqual(result["outside"], 1)
        self.assertEqual(
            result["scores"],
            {
                "centre": dict(centre=[341, 518], misses=1, different=0, xflip=2, yflip=2, mass=-3, mirror=[]),
                "west": dict(centre=[31, 518], misses=1, different=1, xflip=2, yflip=2, mass=-1, mirror=[]),
                "east": dict(centre=[651, 518], misses=0, different=1, xflip=0, yflip=0, mass=0, mirror=[]),
                "turned": dict(centre=[341, 218], misses=1, different=0, xflip=2, yflip=2, mass=-3, mirror=[]),
            },
        )
        error[519, 649] = -1
        self.assertEqual(_copies(field, base, error)["scores"]["east"]["mirror"], ["west"])
        error[519, 649] = 1
        self.assertEqual(_copies(field, base, error)["scores"]["east"]["mirror"], [])
        with self.assertRaisesRegex(ValueError, "wrong imported heights"):
            _copies(field, base[::-1], error)
        for radius, why in [([32, 60], "outside raster"), ([12, 18], "unbounded copy")]:
            with self.assertRaisesRegex(ValueError, why):
                _copies(Design(dict(field.recipe, graph=dict(radius=radius))), base, error)

        centre, west, east, turned = field.recipe["anchors"]
        for anchors, why in [
            ([centre, [*turned[:3], {"quarter": 2}]], "invalid quarter flag"),
            ([centre, centre], "duplicate copy"),
            ([centre, ["copy", 0, 4040, {}]], "invalid copy window"),
            ([centre, ["copy", -12400, 4040, {}]], "unequal copies"),
            ([centre, west, east], "expected a flat surround"),
        ]:
            with self.assertRaisesRegex(ValueError, why):
                _copies(Design(dict(field.recipe, anchors=anchors)), base, error)

    def test_predictions(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()

        def save(name, base, byte, *, raised=None):
            direct = base.ravel().tolist()
            planes = dict.fromkeys((37, 38, 39), direct)
            if raised is not None:
                planes[raised] = direct.copy()
                planes[raised][base.shape[1] + 1] += 7
            mask = np.full_like(base, byte, dtype="u1")
            edge = mask.copy()
            edge[-2, :-1] = edge[:-1, -2] = 1
            data = _sample(
                shape=base.shape[::-1],
                heights=direct,
                planes=planes,
                masks={36: mask.tobytes(), 37: edge.tobytes(), 38: edge.tobytes()},
                material=bytes(mask.size),
                colour=bytes(4 * mask.size),
            )
            path = root / name
            path.write_bytes(data)
            path.chmod(0o600)
            return path, identity(data)["sha256"]

        base = np.ones((4, 5), dtype="<i2")
        train = save("train.ted", base, 255)
        with self.assertRaisesRegex(ValueError, "wrong imported heights"):
            cli("contours", *train, "--copies", "elevation")
        (single,) = cli("contours", *save("raised.ted", base, 255, raised=38))
        self.assertEqual(set(single), {"train"})
        heights = single["train"]["heights"]
        self.assertEqual(heights["error"], [-7, 0])
        self.assertEqual(heights["missing"]["count"], 1)
        self.assertEqual(heights["peaks"], [dict(edge="west", row=1, inset=1, error=-7)])
        self.assertEqual(heights["prior"], 1)
        self.assertEqual(heights["next_pass"], 1)
        self.assertEqual(heights["extension"]["selective"], dict(at=301, wrong=1, over=0))
        self.assertEqual(heights["extension"]["never"], 1)
        self.assertEqual(heights["extension"]["still_low"], 1)
        self.assertTrue(heights["extension"]["fixed"])
        self.assertEqual(heights["extension"]["through"], 301)
        for small in (base[:2], base[:, :2]):
            with self.assertRaisesRegex(ValueError, "expected TED interior"):
                cli("contours", *save("small.ted", small, 255))
        for plane in (37, 39):
            with self.assertRaisesRegex(ValueError, "different direct heights"):
                cli("contours", *save("different.ted", base, 255, raised=plane))
        base[0, 0] = 17
        second = save("test.ted", base, 215)
        (report,) = cli("contours", *train, "--holdout", *second)
        self.assertEqual(report["train"]["heights"]["missing"], {"count": 0})
        self.assertEqual(report["train"]["masks"]["special"], 6)
        self.assertEqual(report["train"]["masks"]["off_band"], 0)
        self.assertGreater(report["holdout"]["heights"]["extension"]["selective"]["over"], 0)
        self.assertEqual(report["holdout"]["masks"]["trained"], 1)
        self.assertEqual(report["holdout"]["masks"]["unseen"], 4)
        self.assertEqual(report["holdout"]["masks"]["wrong_known"], 2)
        with self.assertRaisesRegex(ValueError, "same holdout"):
            cli("contours", *train, "--holdout", *train)
        with self.assertRaisesRegex(ValueError, "wrong elevation input"):
            cli("contours", train[0], second[1])

    @unittest.skipUnless(
        {"TWWF_SLICE_MAPS", "TWWF_W20_CHECKPOINT"} <= os.environ.keys(), "private controls not provisioned"
    )
    def test_native(self):
        (report,) = cli(
            "contours",
            Path(os.environ["TWWF_SLICE_MAPS"]) / "V2_THIONVILLE.ted",
            "e9a4bb9812486e603f622c109d5df1fdd2bf9a26059846e8a041fb4c7038af4c",
            "--holdout",
            Path(os.environ["TWWF_W20_CHECKPOINT"]) / "Data/Art/Maps/V2_BOURLON_01.ted",
            "bcfeb6dc99c33165b1c193ad4b4f6f8c8499404c0c3cea05a3dbde8aa48f50ed",
        )
        first = report["train"]
        self.assertEqual(first["heights"]["missing"]["count"], 1468)
        self.assertEqual(first["heights"]["error"], [-6, 0])
        self.assertEqual(first["heights"]["extension"]["columns"], dict(incompatible=34, tightest=[641, 310, 300]))
        self.assertEqual(first["heights"]["peaks"], [dict(edge="east", row=367, inset=28, error=-6)])
        self.assertEqual(first["masks"]["wrong_known"], 0)
        self.assertEqual(first["masks"]["off_band"], 0)
        second = report["holdout"]
        self.assertEqual(second["heights"]["missing"]["count"], 3153)
        self.assertEqual(second["heights"]["error"], [-10, 0])
        self.assertEqual(second["heights"]["extension"]["columns"], dict(incompatible=122, tightest=[39, 332, 312]))
        self.assertEqual([p["inset"] for p in second["heights"]["peaks"]], [26, 27])
        self.assertEqual(second["masks"]["wrong_known"], 0)
        self.assertEqual(second["masks"]["unseen"], 898)
        self.assertEqual(second["masks"]["unequal_36_37"], 0)
        for record, peak, step in ((first, [857, 319, 36209], 324), (second, [1114, 346, 26459], 355)):
            extra = record["heights"]["extension"]
            self.assertEqual(extra["best"], [record["heights"]["missing"]["count"], 300])
            self.assertEqual(extra["peak"], peak)
            self.assertEqual(extra["never"], 0)
            self.assertEqual(extra["selective"], dict(at=step, wrong=0, over=0))
            self.assertEqual(record["masks"]["unequal_37_38"], 0)
            self.assertEqual(record["masks"]["values"]["39"], [255])
            for key in ("prior", "next_pass"):
                self.assertGreater(record["heights"][key], record["heights"]["missing"]["count"])


load_tests = registered(Contours)
