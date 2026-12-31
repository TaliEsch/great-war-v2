"""A discontinuity at a compact or mirrored bank must not pass a fixed-row check."""

import json
import unittest
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

import numpy as np

from tools.maps.mapformat import bank_review, scene, ted
from tools.twwf.tests import registered

from .test_scene import _fixtures


class BankTest(unittest.TestCase):
    def test_mirrored_road_and_paint(self):
        _, source = _fixtures(12)
        mirror = ted.Terrain(scene.reverse_paint(source))
        for key, grid in source.layers.items():
            np.testing.assert_array_equal(mirror.layers[key], grid[::-1])
        self.assertEqual(scene.knots(scene.splines(mirror)[1]), [(12, 40, -20, 20), (12, -120, 60, 32)])
        self.assertEqual(scene.reverse_paint(mirror), source.serialize())

    def test_join_at_shorter_end(self):
        surface = np.full((408, 84, 3), 192, dtype=np.uint8)
        ink = surface.copy()
        surface[239:, :, 1] -= 14

        def inspect(row=239):
            return bank_review.transition(surface, ink, 26, row)["failed"]

        self.assertFalse(inspect())
        surface[239:, :, 1] -= 1
        self.assertTrue(inspect())
        self.assertFalse(inspect(247))
        surface[239:, :, 1] += 1
        ink[239:, 26:32] = 255
        self.assertFalse(inspect())
        ink[239:, 32] = 255
        self.assertTrue(inspect())
        with self.assertRaisesRegex(ValueError, "incomplete"):
            inspect(42)

    def test_pond_on_grass(self):
        field = np.zeros((265, 200, 4), dtype=np.uint8)
        dry = np.ones(field.shape[:2], dtype=bool)
        play = dry.copy()
        field[238:241, 62:64] = [85, 91, 67, 255]
        field[239, 62] = [85, 91, 68, 255]
        dry[240, 62] = False
        play[240, 63] = False
        self.assertEqual(bank_review.dry_ponds(field, dry, play, 239), 1)
        self.assertEqual(bank_review.dry_ponds(field, dry, play, 0), 3)


class PipelineTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = root = Path(tmp.name)
        self.layout = root / "layout.json"
        self.layout.write_text("{}")
        self.probe = Mock(R4_SRC=root, __file__=str(self.layout))
        self.probe.cm.__file__ = str(root / "colour.py")
        Path(self.probe.cm.__file__).write_bytes(b"")
        (root / bank_review.SETTINGS).write_bytes(b"{ }")

    def test_view(self):
        path = self.folder / "A.ted"
        path.write_bytes(b"field")
        path.with_name("A_SHARED.cpd").write_bytes(b"lanes")
        active = np.array([[True, False], [True, True], [False, False]])
        lanes = Mock(movement=np.where(active, 0, bank_review.cpd.OUTSIDE).T)
        with (
            patch.object(bank_review.cpd, "Passability", return_value=lanes),
            patch.object(ted, "Terrain") as load,
            patch.object(scene, "reverse_paint", return_value=b"reversed") as reverse,
        ):
            for face, data, mask in (("north", b"field", active), ("south", b"reversed", active[::-1])):
                view, play = bank_review._view(self.folder, dict(leaf="A", attack_direction=face))
                self.assertEqual(view.read_bytes(), data)
                np.testing.assert_array_equal(play, mask)
            load.assert_called_once_with(b"field")
            reverse.assert_called_once_with(load.return_value)

    def inspect(self, row, broken=None, *, reviews=None):
        root, probe = self.folder, self.probe
        (root / bank_review.finish.META).write_text(json.dumps(dict(map_id="test", seam_row=row)))
        rgb = np.zeros((160, 20, 3), dtype=np.uint8)
        if broken == "bank":
            rgb[row:] = 100
        probe.cm.terrain_finished_rgb.return_value = rgb, None
        probe.check_ted_composition.return_value = {"overall": "FAIL" if broken == "soil" else "PASS"}
        play = np.ones(rgb.shape[:2], bool)
        field = Mock(bgra=np.zeros((*play.shape, 4)), layers={(37, ted.SURFACE): np.zeros_like(play)}, shape=play.shape)
        if broken == "pond":
            field.bgra[row, 5, 0] = 100
        with (
            patch.object(bank_review.water_region, "review", return_value={"failed": broken == "water"}),
            patch.object(bank_review.ground_review, "inspect", return_value={"failed": broken == "surface"}) as ground,
            patch.object(bank_review, "_view", return_value=(Mock(), play)),
            patch.object(ted, "Terrain", return_value=field),
            patch.object(bank_review.finish, "span", return_value=(4, None, None)),
        ):
            report = bank_review.check(root, self.layout, (), probe, reviews=reviews)
            ground.assert_called_once_with(root, self.layout, (), reviews=reviews)
        self.assertEqual(report["failed"], broken is not None)
        self.assertEqual("bank" in report, bool(row))

    def test_bank_and_first_field(self):
        self.inspect(0)
        self.probe.cm.terrain_finished_rgb.assert_not_called()
        self.inspect(0, reviews={"test": {"approved": False}})
        for condition in (None, "surface", "soil", "bank", "pond", "water"):
            self.inspect(80, condition)

    def test_batch(self):
        with (
            patch("sys.argv", ["bank", "a", "b"]),
            patch.object(bank_review.ground_review, "_probes"),
            patch.object(bank_review, "import_module", return_value=self.probe),
            patch.multiple(
                bank_review,
                COMPOSITION=sha256(b"{}").hexdigest(),
                COLOUR=sha256(b"").hexdigest(),
                CALIBRATION=sha256(b"{ }").hexdigest(),
            ),
            patch.object(bank_review, "check", side_effect=[dict(failed=True), dict(failed=False)]) as check,
            patch("builtins.print") as show,
        ):
            with self.assertRaisesRegex(ValueError, "bank failed"):
                bank_review.main()
            self.assertEqual(show.call_count, 2)
            for attr in ("COMPOSITION", "COLOUR", "CALIBRATION"):
                with patch.object(bank_review, attr, "old"), self.assertRaisesRegex(ValueError, "changed"):
                    bank_review.main()
            self.assertEqual(check.call_count, 2)
            self.assertEqual([c.kwargs["reviews"] for c in check.call_args_list], [None, None])
            path = self.folder / "reviews.json"
            reviews = {"a": {"approved": False}}
            path.write_text(json.dumps(reviews))
            check.reset_mock()
            check.side_effect = [dict(failed=True), dict(failed=False)]
            with (
                patch("sys.argv", ["bank", "a", "b", "--reviews", str(path)]),
                self.assertRaisesRegex(ValueError, "bank failed"),
            ):
                bank_review.main()
            self.assertEqual([c.kwargs["reviews"] for c in check.call_args_list], [reviews, reviews])


load_tests = registered(BankTest, PipelineTest)
