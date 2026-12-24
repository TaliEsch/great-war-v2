"""The campaign has multiple field dimensions and advances in either direction."""

import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

import numpy as np

from tools.maps.mapformat import field_recipe, finish, production, scene, ted, ted_container
from tools.twwf.tests import registered

from .test_scene import _field, _prop, _road


def _end(north, *, shift=7):
    spec = SimpleNamespace(attack_direction="north" if north else "south", shift_rows=shift)
    old = production.Overlap(spec, None)
    old.count = 12 - shift - 1
    old.prior = True
    return old


class ProductionTest(unittest.TestCase):
    def test_opposed_movements(self):
        for north, step in ((True, 1), (False, -1)):
            for shift in (6, 7):
                old = _end(north, shift=shift)
                old.field = _field([], [], 1)
                fresh = np.full((12, 4), 21 * ted.STEP)
                planes = old.quantize(fresh)
                for tag in ted.PLANES:
                    expected = old.field.heights[tag][::step][shift:-1]
                    np.testing.assert_array_equal(planes[tag][::step][: old.count], expected)
                    np.testing.assert_array_equal(planes[tag][::step][old.count :], 21)
                old.wall = old.count - 1
                np.testing.assert_array_equal(old.quantize(fresh)[ted.BASE][::step][old.wall], 21)
                with self.assertRaisesRegex(ValueError, "height overflow"):
                    old.quantize(fresh * 1e6)
                with self.assertRaisesRegex(ValueError, "invalid copied layer"):
                    old.copy(fresh, fresh.T)

    def test_road_and_scene(self):
        for north, step in ((True, 1), (False, -1)):
            old = _end(north)
            old.field = _field([_road("old", 0, 30)], [_prop("oak", 50, 160 * step), _prop("ash", 93, 0)], 0)
            new = production.props(old, [_prop("fir", 1, 0)], lambda x, y: y / 2)
            test = _field([], new, 0)
            items = [(uid, y, z) for uid, (_, y, z), _, _ in scene._props(test)]
            self.assertEqual(items, [(50, -120 * step, -60 * step), (94, 0, 11)])
            path = _road("new", 20, 70)
            repl = production._with_roads(old.field, [path])
            self.assertEqual(scene.splines(repl), [path])
            self.assertEqual(repl.groups[2], old.field.groups[2])
            self.assertEqual(len(ted_container.decode(repl.serialize())), len(test.groups))

    def test_home_and_reserve(self):
        def site(y):
            return SimpleNamespace(xy=[0, y])

        spec = SimpleNamespace(
            attack_direction="north",
            depth=1,
            hqs={"N": site(260), "S": site(-260)},
            flags_north=[site(30), site(100)],
            flags_south=[site(-80)],
            rear_north_y=40,
            rear_south_y=-120,
            raster_rows=18,
            raster_cols=16,
            playable_bounds=[[-280, -280], [280, 280]],
            side_edge_cells=1,
            back_margin_u=80,
        )
        field_recipe.lines(spec)
        self.assertEqual((spec.rear_south_y, spec.rear_north_y), (-120, 180))
        ring = field_recipe.reserve(spec)
        self.assertEqual(ring.sum(), 14 * 14 - 12 * 10)
        self.assertFalse(ring[0].any() or ring[:, -1].any())
        self.assertTrue(ring[3, 4] and ring[4, 1])
        spec.attack_direction = "south"
        spec.hqs["S"] = site(-140)
        with self.assertRaisesRegex(ValueError, "no room"):
            field_recipe.lines(spec)

    def test_half_cell_on_side_not_end(self):
        for height, inner, rim in ((838, 776, 31), (745, 693, 26)):
            edge = inner * 20
            spec = SimpleNamespace(raster_rows=height, playable_bounds=((-12440, -edge), (12440, edge)), rim_cells=30)
            field_recipe.align(spec, {"playable_rows": inner})
            self.assertEqual(spec.rim_cells, rim)
            for wrong in (inner + 1, inner - 2):
                with self.assertRaises(ValueError):
                    field_recipe.align(spec, {"playable_rows": wrong})

    def test_private_destination(self):
        with tempfile.TemporaryDirectory() as tmp:
            link = Path(tmp) / "link"
            link.symlink_to(tmp)
            with self.assertRaises(ValueError):
                production.build(SimpleNamespace(destination=link / "new"))
            self.assertFalse((link / "new").exists())

    def test_period_grid(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            engine = SimpleNamespace(WORK=root)
            spec = SimpleNamespace(map_id="test", raster_rows=6, raster_cols=4)
            cfg = {}
            with self.assertRaisesRegex(ValueError, "missing period masks"):
                field_recipe._masks(cfg, spec, engine, root)
            grid = np.full((6, 4), False)
            for wrong in (True, False):
                np.savez(root / "test.npz", blocking_wood=grid, brush_ctx=grid, open_trees=grid.T if wrong else grid)
                if wrong:
                    with self.assertRaisesRegex(ValueError, "open_trees"):
                        field_recipe._masks(cfg, spec, engine, root)
                else:
                    field_recipe._masks(cfg, spec, engine, root)
                    self.assertEqual(cfg["masks_dir"], tmp)

    def test_only_own_predecessor(self):
        with tempfile.TemporaryDirectory() as tmp:
            parent = Path(tmp)
            layout = dict(depth=1, region={"stock_map_family": "FAR_A"}, previous_map="FAR_A_001")
            self.assertEqual(field_recipe._previous(layout, None, parent), parent / "FAR_A_1916.TED")
            self.assertEqual(layout["previous_map"], "FAR_A")
            layout["previous_map"] = "FAR_AB"
            with self.assertRaisesRegex(ValueError, "stock family"):
                field_recipe._previous(layout, None, parent)
            layout = dict(depth=2, region={"region_id": 1})
            with self.assertRaisesRegex(ValueError, "previous finished"):
                field_recipe._previous(layout, None, parent)
            meta = dict(map_id="a1", leaf="V2_A", depth=1, region_id=1)
            (parent / finish.META).write_text(json.dumps(meta))
            self.assertEqual(field_recipe._previous(layout, parent, parent), parent / "V2_A.ted")
            self.assertEqual(layout["previous_map"], "a1")
            for changes in ({"depth": 0}, {"previous_map": "b1"}, {"region": {"region_id": 3}}):
                with self.assertRaisesRegex(ValueError, "predecessor"):
                    field_recipe._previous(layout | changes, parent, parent)


load_tests = registered(ProductionTest)
