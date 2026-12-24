"""Tiny battlefields catch direction, seam and template errors without stock art."""

import json
import tempfile
import unittest
from hashlib import sha256
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import finish, ted
from tools.twwf.tests import registered

from .test_ted import _sample


def _art(values, masks=b"\0" * 48):
    return _sample(
        shape=(4, 12),
        heights=values,
        colour=bytes(192),
        material=bytes(48),
        masks=dict.fromkeys(ted.PLANES, masks),
        extras=[(16, [(256, b"old mark")])],
    )


class FinishTest(unittest.TestCase):
    def test_both_ends(self):
        prior = ted.Terrain(_art(range(48), bytes(range(48))))
        for north in (True, False):
            old, new = (slice(8, 11), slice(1, 4)) if north else (slice(1, 4), slice(8, 11))
            heights = np.zeros(prior.shape, dtype=int)
            heights[new] = prior.heights[36][old]
            field = ted.Terrain(_art(heights.flat))
            result = ted.Terrain(finish._capture(field, prior, (1, 4, 7), north, {}))
            for key, layer in result.layers.items():
                expected = field.layers[key].copy()
                expected[new] = prior.layers[key][old]
                np.testing.assert_array_equal(layer, expected)
            with self.assertRaisesRegex(ValueError, "captured layer"):
                finish._capture(field, prior, (1, 4, 7), not north, {})

    def test_missing_join_or_wrong_shape(self):
        meta = {"attack_direction": "south", "seam_row": 4}
        layout = {"rim_cells": 1, "shift_rows": 7, "attack_direction": "south"}
        self.assertEqual(finish._span(layout, meta, 12), (1, 4, 7))
        for bad in ({"seam_row": 0}, {"attack_direction": "north"}, {"seam_row": 5}):
            with self.assertRaises(ValueError):
                finish._span(layout, meta | bad, 12)
        grid = {"grid": {"playable_rows": 693}, "shift": {"rows": 480}}
        self.assertEqual(finish._span(grid, {"attack_direction": "north", "seam_row": 239}, 745), (26, 239, 480))

    def test_easing_only_on_stock_unbuildable_ground(self):
        meta = dict(border_frame_paint_lock_row=2, wall_foot_safe_start=3, attack_direction="south", shape=[12, 4])
        parent = Path("FAR_X.TED")
        with patch.object(Path, "read_bytes", return_value=b"old"), patch.object(finish.cpd, "Passability") as reader:
            surface = reader.return_value
            surface.movement = np.zeros((4, 12), dtype="u1")
            surface.primary = np.zeros((4, 12, 9), dtype="u1")
            surface.movement[1:3, 1:3] = finish.cpd.MOVEMENT
            self.assertEqual(finish._limits(parent, meta, (1, 4, 7))[ted.HEIGHT], 3)
            surface.movement[2, 1] = 0
            with self.assertRaisesRegex(ValueError, "buildable border"):
                finish._limits(parent, meta, (1, 4, 7))
            with self.assertRaisesRegex(ValueError, "not a stock wall"):
                finish._limits(Path("V2_X.ted"), meta, (1, 4, 7))

    def test_new_directory_and_digest(self):
        art = _art(range(48))
        with tempfile.TemporaryDirectory() as path:
            base = Path(path)
            source = base / "source"
            source.mkdir()
            target = base / "out"
            layout = base / "field.json"
            meta = dict(
                leaf="V2_A", depth=0, map_id="a", shape=[12, 4], style_parent="FAR_A", parent_ted_path=None, seam_row=0
            )
            layout.write_text(json.dumps(meta))
            (source / finish.META).write_bytes(layout.read_bytes())
            (base / "FAR_A.TED").write_bytes(art)
            rules = Path(__file__).resolve().parents[3] / "docs/designs/map-layout.md"
            data = {
                "V2_A" + ext: b"unchanged"
                for ext in (".tga", "_minimap.png", "_CTRL.sob", "_SHARED.sob", "_SHARED.cpd")
            }
            data["V2_A.ted"] = art
            data[finish.RULES] = sha256(rules.read_bytes()).hexdigest().encode()
            for name, content in data.items():
                (source / name).write_bytes(content)
            (source / finish.HASHES).write_text("".join(f"{sha256(b).hexdigest()}  {key}\n" for key, b in data.items()))
            finish.finish(source, layout, base, target, None)
            output = finish._members(target, "V2_A")
            self.assertNotEqual(output.pop("V2_A.ted"), data.pop("V2_A.ted"))
            self.assertEqual(output, data)
            with self.assertRaises(FileExistsError):
                finish.finish(source, layout, base, target, None)
            (source / "V2_A.ted").write_bytes(b"bad")
            with self.assertRaisesRegex(ValueError, "changed input"):
                finish.finish(source, layout, base, base / "fresh", None)
            self.assertFalse((base / "fresh").exists())


load_tests = registered(FinishTest)
