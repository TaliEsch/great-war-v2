"""A discontinuity at a compact or mirrored bank must not pass a fixed-row check."""

import unittest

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


load_tests = registered(BankTest)
