"""Synthetic patches; real authoring requires new editor readbacks."""

import unittest
from unittest.mock import patch

import numpy as np

from tools.twwf.tests import registered

from . import waist_cores as c


class Core(unittest.TestCase):
    def setUp(self):
        self.clear = np.zeros((385, 312, 3), np.uint8)
        self.clear[:] = c.CLEAR
        self.m = self.clear.copy()
        self.b = self.clear.copy()
        for x_min, t, r, b in c.boxes(False):
            self.m[t:b, x_min:r] = (0, 0, 255)
        for (x_min, t, r, b), chip in zip(c.boxes(True), c.CHIPS, strict=True):
            self.b[t:b, x_min:r] = chip

    def read(self):
        return c.compare(self.clear, self.m, self.clear, self.b)

    def test_mask_and_clear_neck(self):
        blue, brush = self.read()
        self.assertGreater(blue, brush)
        self.assertGreater(brush, 300)
        self.b[192, 161] = c.CHIPS[0]
        with self.assertRaisesRegex(ValueError, "outside"):
            self.read()

    def test_crossed_or_repeated_context(self):
        x_min, t, r, b = c.boxes(True)[1]
        self.b[t:b, x_min:r] = c.CHIPS[0]
        with self.assertRaisesRegex(ValueError, "colour"):
            self.read()

    def test_rim_uses_solid_movement(self):
        self.read()
        x_min, t, r, _b = c.boxes(False)[0]
        self.m[t : t + 2, x_min:r] = (0, 40, 215)
        with self.assertRaisesRegex(ValueError, "incomplete"):
            self.read()

    def test_outside_and_near(self):
        anchors = [{"xyz": (0, 0, 0)}] * 30
        layout = [(6000, 200)] * 272
        c.design_check(self.clear, anchors, layout)
        with patch.dict(c.OUTER, north=(-7800, 3680, 1760, 5920)), self.assertRaisesRegex(ValueError, "canopy"):
            c.design_check(self.clear, anchors, layout)
        anchors[-1] = {"xyz": (0, 3310, 0)}
        with self.assertRaisesRegex(ValueError, "object"):
            c.design_check(self.clear, anchors, layout)
        with self.assertRaisesRegex(ValueError, "layout"):
            c.design_check(self.clear, [anchors[0]] * 30, [*layout[:-1], (1630, -5600)])


load_tests = registered(Core)
