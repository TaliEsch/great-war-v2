"""Keep the control list and terrain pinned independently of decoration."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np
from PIL import Image

from tools.maps.mapio import read_only, recipe_path
from tools.maps.studio import cross_stage, scenery
from tools.maps.studio.verify import field
from tools.twwf.tests import registered

BLUE_ADVANTAGE = 18
DRY_LEVEL = 60
DEEP_DEPTH = 100


class Scenery(unittest.TestCase):
    def test_separate_inputs(self):
        with tempfile.TemporaryDirectory() as folder:
            p = Path(folder).resolve()
            items = []
            for ext in ["tga", "ted", "sob", "gpd", "cpd"]:
                f = p / ("field." + ext)
                blob = ext.encode()
                f.write_bytes(blob)
                items.append(dict(source=str(f), bytes=len(blob), sha256=scenery.digest(blob)))

            def inputs():
                return [item.copy() for item in items]

            with patch.object(scenery, "PRIVATE", p), patch.object(scenery, "inventory", inputs):
                old_mask = os.umask(0o077)
                try:
                    scenery.prepare()
                finally:
                    os.umask(old_mask)
                copy = p / "visual"
                self.assertFalse((copy / "field.tga").exists())
                with self.assertRaisesRegex(ValueError, "no new scenery"):
                    scenery.visual_files()
                (copy / "field.ted").write_bytes(b"scenery")
                refs = scenery.visual_files()
                self.assertEqual(refs[0], items[0])
                self.assertEqual(refs[1]["sha256"], scenery.digest(b"scenery"))
                self.assertEqual((p / "field.ted").read_bytes(), b"ted")
                (copy / "field.cpd").write_bytes(b"bad")
                with self.assertRaisesRegex(ValueError, "movement"):
                    scenery.visual_files()
                (copy / "field.cpd").unlink()
                (copy / "field.cpd").hardlink_to(p / "field.cpd")
                with self.assertRaisesRegex(ValueError, "field.cpd"):
                    scenery.visual_files()

    def test_colour_registration(self):
        image = scenery.harvest.paint()
        self.assertEqual(image.size, (683, 838))
        rgb = np.asarray(image, dtype=int)
        # Only the actual bed should read as blue. Use a one-pixel margin
        # for interpolation around the two waterlines.
        z = field.relief()
        water = (rgb[:, :, 2] - rgb[:, :, 0]) > BLUE_ADVANTAGE
        self.assertFalse(water[z > DRY_LEVEL].any())
        self.assertTrue(water[z < -DEEP_DEPTH].all())
        for y in [-5550, -14000]:
            self.assertTrue(water[field.pixel(0, y)[::-1]])
        for y in [-9220, 400, 8600]:
            self.assertFalse(water[field.pixel(0, y)[::-1]])
        preview = scenery.harvest.preview(image)
        self.assertEqual(preview.size, (1024, 1024))
        self.assertEqual(preview.getextrema()[3], (255, 255))

    def test_colour_inputs_pinned(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(scenery, "PRIVATE", Path(folder).resolve()):
            mask = os.umask(0o077)
            try:
                paths = scenery.paint_files(write=True)
                self.assertEqual(paths, scenery.paint_files())
                with self.assertRaises(FileExistsError):
                    scenery.paint_files(write=True)
                paths["Harvest.tga"].write_bytes(b"bad")
                with self.assertRaisesRegex(ValueError, "changed paint"):
                    scenery.paint_files()
            finally:
                os.umask(mask)

    def test_paint_reopen(self):
        with tempfile.TemporaryDirectory() as folder:
            src = Path(folder) / "paint.tga"
            output = Path(folder) / "after.tga"
            sample = Image.new("RGB", (683, 838), (127, 62, 33))
            sample.putpixel((11, 97), (81, 108, 102))
            sample.save(src)
            sample.convert("RGBA").save(output)
            scenery.paint_roundtrip(src, output)
            tinted = sample.copy()
            tinted.putpixel((11, 97), (82, 108, 102))
            tinted.save(output)
            with self.assertRaisesRegex(ValueError, "colour mismatch"):
                scenery.paint_roundtrip(src, output)
            sample.transpose(Image.Transpose.FLIP_TOP_BOTTOM).save(output)
            with self.assertRaisesRegex(ValueError, "colour mismatch"):
                scenery.paint_roundtrip(src, output)
            sample.resize((1024, 1024)).save(output)
            with self.assertRaisesRegex(ValueError, "native colour"):
                scenery.paint_roundtrip(src, output)

    def test_reopen_timing(self):
        for stem in ("crosscheck", "crossground", "crossheight"):
            path = recipe_path("quentin", stem)
            text = read_only(path)
            self.assertIn("wait 16\nexpect terrain", text)
            if stem != "crosscheck":
                self.assertIn("wait 17\nclick 22 37\nwait 1\ndialog 83 83 Open", text)
            self.assertIn("dialog 111 156 Open\nwait 2\nexpect object Open\ntype V2_", text)
            suffix = "expect object Open\n"
            self.assertEqual(text.split(suffix)[1], path.read_text().split(suffix)[1])
        with self.assertRaisesRegex(ValueError, "not a read-only"):
            read_only(Path("dress.steps"))

    def test_private_trial(self):
        with self.assertRaisesRegex(ValueError, "needs --solo"):
            cross_stage.stage(autumn=True)
        with self.assertRaisesRegex(ValueError, "no archive"):
            cross_stage.stage(autumn=True, solo=True, archive=True)
        for missing in [True, False]:
            with self.assertRaisesRegex(ValueError, "changed file list" if missing else "reviewed pair"):
                cross_stage.verify_repaint({"map.sob": b"a"}, {} if missing else {"map.sob": b"b"})


load_tests = registered(Scenery)
