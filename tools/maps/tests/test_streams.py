"""Synthetic captured bends, sources, stock grids and shallow water at a baked join."""

import json
import tempfile
import unittest
from functools import partial
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import ch, field_recipe, finish, ford, production, streams, water_region, woods
from tools.twwf.tests import registered

from .test_advance import _layer
from .test_command_grade import _binary
from .test_ted import _micro


def _river(*points, width=80):
    return {"width_u": width, "pts_xy": points}


def _field(sign=1):
    direction = "north" if sign == 1 else "south"
    layout = dict(bounds=[[-120, -200], [120, 200]], shift_rows=6, attack_direction=direction, rim_cells=1)
    meta = dict(attack_direction=direction, shape=[12, 8], seam_row=5, parent_ted_path="previous.ted", leaf="final")
    return layout, meta


class TraceTest(unittest.TestCase):
    def test_every_bend_and_width(self):
        for sign in (1, -1):
            layout, meta = _field(sign)
            prior = dict(streams=[_river((0, 40 * sign), (60, 120 * sign), (0, 200 * sign))])
            for x, width, good in ((60, 80, True), (50, 80, False), (60, 60, False)):
                layout["streams"] = [
                    _river((0, -200 * sign), (x, -120 * sign), (0, -40 * sign), (0, 200 * sign), width=width)
                ]
                report = streams.trace(layout, meta, prior)
                self.assertEqual(report["failed"], not good)
                self.assertEqual(bool(report["differences"]), not good)
            self.assertTrue(streams.trace(layout, meta, {})["failed"])

    def test_real_tip_only(self):
        main = _river((0, -200), (0, 0), (0, 200))
        reach = _river((0, 0), (40, 0))
        layout, meta = _field()
        meta["seam_row"] = 0
        layout["streams"] = [main, reach]
        self.assertEqual(streams.trace(layout, meta, None)["ends"], [(40, 0)])
        source = dict(kind="pond", xy=[40, 0], evidence="mill pond on the period sheet")
        streams.replace(layout, dict(streams=[main, reach], sources=[source]))
        self.assertFalse(streams.trace(layout, meta, None)["failed"])
        source["xy"] = [0, 0]
        self.assertTrue(streams.trace(layout, meta, None)["unused"])
        source["evidence"] = " "
        with self.assertRaisesRegex(ValueError, "evidence"):
            streams.trace(layout, meta, None)
        with self.assertRaisesRegex(ValueError, "identity"):
            streams.replace(layout, dict(streams=[dict(main, movement="Pit"), reach], sources=[]))

    def test_mouth_must_continue(self):
        layout, meta = _field()
        layout["streams"] = [_river((0, -200), (0, -40)), _river((0, -40), (0, 200), width=60)]
        self.assertTrue(streams.trace(layout, meta, None)["failed"])


def region(tag, bit, cells, name):
    size = _micro(0, cells.shape[1]) + _micro(1, cells.shape[0])
    layer = [(8032111, _micro(0, bit)), (8032112, _micro(2, name)[2:])]
    grid = [(8032012, size), (8032014, [(8032110, layer)]), (tag, cells.tobytes())]
    return _binary(6000, [(8032011, grid)])


def _scene(tag, bit, cells, name):
    return ch.encode(region(tag, bit, cells, name), ch.PACKED)


class WaterTest(unittest.TestCase):
    def test_stock_slots(self):
        for tag, bit, dtype in ((8032013, 31, "<u4"), (8032016, 40, "<u8")):
            cells = np.array([[1, 1 << bit, 0], [0, 0, 1]], dtype=dtype)
            scene = _scene(tag, bit, cells, woods.WATER)
            np.testing.assert_array_equal(water_region._binary(scene, cells.shape), cells > 1)
            with self.assertRaisesRegex(ValueError, "shape"):
                water_region._binary(scene, cells.T.shape)
            self.assertFalse(water_region._binary(_scene(tag, bit, cells, "wood"), cells.shape).any())

    def test_stock_baked_and_generated(self):
        layout, meta = _field(-1)
        layout.update(previous_map="previous", streams=[_river((0, 200), (0, -200))])
        water = ford.shallow(layout["streams"], meta["shape"])
        dry = np.zeros_like(water)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            parent = root / "clean"
            parent.mkdir()
            (root / "input").mkdir()
            (root / "input/previous.json").write_text(json.dumps(dict(map_id="previous", streams=layout["streams"])))
            scene = parent / "previous_SHARED"
            scene.with_suffix(".SOB").write_bytes(_scene(8032013, 0, water.astype("<u4"), woods.WATER))
            scene.with_suffix(".sob").write_bytes(_layer([], height=12, bounds=layout["bounds"], water=water))
            final = root / "final_SHARED.sob"
            for kind in ("stock", "baked", "generated"):
                info = dict(map_id="previous")
                if kind == "baked":
                    info["land"] = "pins.json"
                (parent / finish.META).write_text(json.dumps(info))
                path = parent / ("previous.TED" if kind == "stock" else "previous.ted")
                meta["parent_ted_path"] = str(path)
                old = SimpleNamespace(prior=path, south=False, shift=6, count=5)
                old.copy = partial(production.Overlap.copy, old)
                actual = water_region.surface(layout, old, dry)
                np.testing.assert_array_equal(actual[:7], water[:7])
                final.write_bytes(_layer([], height=12, bounds=layout["bounds"], water=actual))
                self.assertFalse(water_region.review(root, layout, meta)["failed"], kind)
                cut = layout.copy()
                del cut["streams"]
                final.write_bytes(
                    _layer([], height=12, bounds=layout["bounds"], water=water_region.surface(cut, old, dry))
                )
                self.assertGreater(water_region.review(root, cut, meta)["mouth_errors"], 0)

    def test_fresh_shallows_beyond_dry_mouth(self):
        layout, meta = _field()
        layout.update(streams=[_river((-120, 120), (120, 120))])
        blank = np.zeros(meta["shape"], bool)
        old = SimpleNamespace(prior=True, south=True, shift=6, count=5)
        old.copy = partial(production.Overlap.copy, old)
        with patch.object(water_region, "_parent", return_value=(blank, dict(streams=[]))):
            self.assertFalse(water_region.surface(layout, old, blank).any())
            layout.update(fresh_shallows=True)
            expected = water_region.surface(layout, old, blank)
            self.assertTrue(expected.any())
            with patch.object(water_region, "_xml", return_value=expected):
                self.assertFalse(water_region.review(Path(), layout, meta)["failed"])
                expected[:] = False
                self.assertGreater(water_region.review(Path(), layout, meta)["missing_shallows"], 0)
            blank[10, 3] = True
            with self.assertRaisesRegex(ValueError, "dry generated mouth"):
                water_region.surface(layout, old, blank)

    def test_first_shallows(self):
        layout, meta = _field()
        layout.update(depth=0, streams=[_river((0, 200), (0, -200))], initial_shallows=True)
        meta["seam_row"] = 0
        wet = np.zeros(meta["shape"], bool)
        wet[2, 1] = True
        initial = water_region.surface(layout, SimpleNamespace(prior=None), wet)
        self.assertTrue(initial[2, 1] and initial[:, 3:5].all())
        self.assertEqual(wet.sum(), 1)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            final = root / "final_SHARED.sob"
            for water, missed in ((initial, False), (wet, True)):
                final.write_bytes(_layer([], height=12, bounds=layout["bounds"], water=water))
                self.assertEqual(water_region.review(root, layout, meta)["failed"], missed)

    def test_recipe_input(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "region_styles.json").write_text('{"stock_dir":"stock"}')
            layout = root / "first.json"
            channel = _river((0, -200), (0, 200))
            layout.write_text(json.dumps(dict(map_id="first", depth=0, streams=[channel])))
            water = root / "river.json"
            args = SimpleNamespace(
                layout=layout, facts=None, parent=None, masks=None, roads=None, baked=None, water=water
            )
            engine = SimpleNamespace(WORK=root, load_layout_spec=lambda *_: None)
            water.write_text(json.dumps(dict(streams=[_river((20, -200), (20, 200))], sources=[])))
            work = root / "input"
            with (
                patch.object(field_recipe, "align", side_effect=ValueError("at alignment")),
                self.assertRaisesRegex(ValueError, "at alignment"),
            ):
                field_recipe.prepare(engine, args, work)
            self.assertEqual((work / "water.json").read_bytes(), water.read_bytes())
            self.assertEqual(
                json.loads((work / layout.name).read_bytes())["streams"], json.loads(water.read_bytes())["streams"]
            )
            water.write_text(json.dumps(dict(streams=[_river((0, -200), (0, -200))], sources=[])))
            with self.assertRaisesRegex(ValueError, "segment"):
                field_recipe.prepare(engine, args, root / "bad")
            self.assertFalse((root / "bad" / layout.name).exists())
            self.assertEqual(streams._distance((3, 4), (0, 0), (0, 0)), 5)

    def test_shallow_copy_and_mouth(self):
        layout, meta = _field(-1)
        layout["streams"] = [_river((0, 200), (0, -200))]
        water = ford.shallow(layout["streams"], meta["shape"])
        prior = water.copy()
        prior[3, 6] = True  # a pool in the captured band, not on the mouth
        water[9, 6] = True
        with (
            patch.object(water_region, "_parent", return_value=(prior, None)),
            patch.object(water_region, "_xml", return_value=water),
        ):
            self.assertFalse(water_region.review(Path(), layout, meta)["failed"])
            water[9, 6] = False
            self.assertEqual(water_region.review(Path(), layout, meta)["changed_cells"], 1)
            prior[1, 5] = True
            water[7, 5] = True
            water[6, 3] = False
            report = water_region.review(Path(), layout, meta)
            self.assertEqual((report["mouth_errors"], report["missing_shallows"]), (1, 1))


load_tests = registered(TraceTest, WaterTest)
