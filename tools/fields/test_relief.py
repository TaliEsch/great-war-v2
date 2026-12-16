import unittest
from io import BytesIO

import numpy as np
from PIL import Image

from tools.twwf.tests import registered

from . import relief as r
from .survey import verified


def png(samples):
    out = BytesIO()
    Image.fromarray(samples).convert("RGB").save(out, format="PNG")
    return out.getvalue()


class Transfer(unittest.TestCase):
    def test_reference_and_mirror(self):
        for stem in r.WAIST, r.BOURLON:
            z, peak, _ = r.design(stem)
            gray = np.clip(np.rint(z * 255 / peak), 0, 255).astype(np.uint8)
            r.transfer(stem, png(gray))
            with self.assertRaisesRegex(ValueError, "drift"):
                r.transfer(stem, png(gray[::-1]))
            gray[42, 11] = 0
            with self.assertRaisesRegex(ValueError, "drift"):
                r.transfer(stem, png(gray))
            rgb = np.repeat(gray[:, :, None], 3, axis=2)
            rgb[0, 0, 2] = 0
            with self.assertRaisesRegex(ValueError, "neutral"):
                r.transfer(stem, png(rgb))

    def test_saved_heights(self):
        z, peak, xy = r.design(r.BOURLON)
        data = png(np.rint(z * 255 / peak).astype(np.uint8))
        c, row = xy(0, 0)
        item = dict(name="control", xyz=(0, 0, z[row, c] + 0.01))
        samples = [(0, 0)] * 272
        result = r.check(r.BOURLON, data, [item] * 30, samples)
        self.assertAlmostEqual(result["object_max"], 0.01)
        with self.assertRaisesRegex(ValueError, "incomplete"):
            r.check(r.BOURLON, data, [item] * 30, samples[:-1])
        item["xyz"] = (0, 0, z[row, c] + 8)
        with self.assertRaisesRegex(ValueError, "object height"):
            r.check(r.BOURLON, data, [item] * 30, samples)

    def test_formula_alone_is_not_the_export(self):
        z, peak, _ = r.design(r.WAIST)
        data = png(np.rint(z * 255 / peak).astype(np.uint8))
        r.transfer(r.WAIST, data)
        with self.assertRaisesRegex(ValueError, "W9 dry elevations"):
            r.check(r.WAIST, data, [], [])

    def test_no_dry_substitution(self):
        with self.assertRaisesRegex(ValueError, "evidence"):
            verified(r.WAIST, None, None, dict(grid=None, movement=None, regions=None, dry=None))


load_tests = registered(Transfer)
