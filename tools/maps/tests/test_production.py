"""The campaign has multiple field dimensions and advances in either direction."""

import json
import struct
import tempfile
import unittest
from hashlib import sha256
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

import numpy as np

from tools.maps.mapformat import field_recipe, finish, frontage, production, scene, scenery, ted, ted_container
from tools.twwf.tests import registered

from .test_cpd import packed
from .test_scene import _field, _road
from .test_scenery import _item


def _rectangle(y):
    return struct.pack("<BB3fBB3fBB3f", 5, 12, -60, -y, 0, 6, 12, 60, y, 0, 7, 12, 8, 9, 10)


def _end(north, *, shift=7):
    spec = SimpleNamespace(attack_direction="north" if north else "south", shift_rows=shift)
    old = production.Overlap(spec, None)
    old.count = 12 - shift - 1
    old.prior = True
    return old


class ProductionTest(unittest.TestCase):
    def test_headlands(self):
        original = _rectangle
        engine = SimpleNamespace(_place_landforms_and_craters=original, RIM=12)
        self.assertIs(production._landforms(engine, {}), original)
        with self.assertRaisesRegex(ValueError, "boolean"):
            production._landforms(engine, {"next_north": 1})
        with self.assertRaisesRegex(ValueError, "unknown headland"):
            production._landforms(engine, {"next_north": True})
        code = """def _rectangle(w_site, w_rim_feat, seam_row, copied_is_south):
    shared = w_not_basin = 1
    w_feat = 0
    work_mask = shared * w_feat * w_not_basin
    return work_mask, w_feat
"""
        pins = {sha256(code.encode()).hexdigest()}
        with (
            patch.object(production, "_HEADLANDS", pins),
            patch.object(production.inspect, "getsource", return_value=code),
        ):
            parent, child = (production._landforms(engine, {"next_north": flag}) for flag in (True, False))
        weights = np.ones((90, 72))
        for render, last in ((parent, 0), (child, 1)):
            mask, other = render(weights, weights, 30, True)
            self.assertEqual(other, 0)
            self.assertEqual(mask[35, 30], 0.5)
            self.assertEqual(mask[-1, 30], last)
        self.assertIs(engine._place_landforms_and_craters, original)

    def test_tie_keeps_opposite_fade(self):
        old = _end(True)
        old.field = Mock()
        base = production.Roads.__new__(production.Roads)
        base.spec = SimpleNamespace(raw_json={})
        base.survey = []
        base.fades = {("street", "start"): (160, 6), ("street", "end"): (300, 9)}
        base.plan = SimpleNamespace(sources=[{}])
        reach = dict(id="street", side="start")
        with patch.object(production.crossings, "plan") as create, patch.object(production.Roads, "_beds"):
            create.return_value = SimpleNamespace(sources=[{}], roads=[], captured=[])
            final = base.tie(old, {"extend": [reach]})
            self.assertIsNot(final, base)
            self.assertEqual(create.call_args.kwargs["fades"], {("street", "end"): (300, 9)})
            self.assertEqual(len(base.fades), 2)
            for bad in ({}, {"extend": [dict(id="street")]}, {"extend": [reach, reach]}, {"other": [reach]}):
                with self.assertRaises(ValueError):
                    base.tie(old, bad)
            create.return_value.sources = []
            with self.assertRaisesRegex(ValueError, "road count"):
                base.tie(old, {"extend": [reach]})

    def test_paint_follows_both_vacated_and_new_gravel(self):
        before, after = np.eye(4, dtype=bool), np.eye(4, dtype=bool)
        before[0, 1] = True
        after[3, 2] = True
        fields = Mock(gravel=after, track=before)
        transform = fields.engine.nd.distance_transform_edt
        transform.return_value = np.array([0.0, production.VERGE, production.VERGE + 1])
        mask = production.Roads.tie_area(fields, SimpleNamespace(gravel=before, track=after))
        np.testing.assert_array_equal(transform.call_args.args[0], before == after)
        np.testing.assert_array_equal(mask, [True, True, False])
        with self.assertRaisesRegex(ValueError, "unchanged"):
            production.Roads.tie_area(fields, fields)

    def test_replace_only_local_bed_and_stock_border(self):
        for south in (True, False):
            old = _end(south)
            old.stock, old.paint = True, 2
            mask = np.zeros((12, 9), dtype=bool)
            mask[:, 3] = True
            patch = mask.copy()
            patch[:, 4] = True
            final = Mock(mask=mask)
            final.surface.return_value = patch
            final.centre.return_value = mask
            final.tie_area.return_value = patch

            def bed(value, mask=mask):
                return dict(
                    material=np.full_like(mask, value, dtype=np.uint8),
                    bgra=np.full((*mask.shape, 4), value, dtype=np.uint8),
                )

            render = Mock(old=old, roads=final, stats={}, open=~patch, woods=~patch, wet=~patch, channel=~patch)
            render.formation.surface.return_value = np.zeros_like(mask)
            render.formation.centre.return_value = np.zeros_like(mask)
            render.profile.road_soil_slot = 3
            render.profile.road_soil_bgra = 4
            render._bed.side_effect = [bed(1), bed(2)]
            record = production.Render.colours(render)
            material = finish.seen(record["material"], south)
            np.testing.assert_array_equal(material[:, (0, 5)], 1)
            np.testing.assert_array_equal(material[:, 4], 2)
            self.assertEqual(material[:, 3].tolist(), [2, 2, 3, 3] + [2] * 8)
            np.testing.assert_array_equal(finish.seen(record["bgra"], south)[2:4, 3], 4)
            render.open[0, 4] = True  # shoulder only, not the centreline
            render._bed.side_effect = [bed(1)]
            with self.assertRaisesRegex(ValueError, "blocked approach"):
                production.Render.colours(render)
            final.surface.return_value = mask  # captured apron lies outside the centre line
            final.centre.return_value = patch
            render._bed.side_effect = [bed(1)]
            with self.assertRaisesRegex(ValueError, "blocked approach"):
                production.Render.colours(render)
            render.open[0, 4] = False
            render.woods[0, 3] = True
            render._bed.side_effect = [bed(1)]
            with self.assertRaisesRegex(ValueError, "blocked approach"):
                production.Render.colours(render)

    def test_older_smoothed_sheet_does_not_undo_a_new_approach(self):
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp)
            work = base / "review"
            work.mkdir()
            cfg = {"smoothed_layouts_root": str(base)}
            a = dict(id="road", points=[[0, 0], [200, 0], [400, 0]])
            b = dict(id="branch", points=[[0, 10], [0, 20], [0, 30]])
            c = dict(id="lane", kind="track", width=120, name="Lane", points=[[40, 5], [60, 90], [90, 180]])
            raw = dict(map_id="test", roads=[a, b])
            smooth = dict(a, points=[[0, 0], [200, 5], [400, 0]])
            (base / "test_smoothed.json").write_text(json.dumps({"roads": [smooth, b]}))
            path = base / "recipe.json"
            path.write_text(json.dumps(dict(trim=[["branch", "start", 1, [10, 5]]], add=[c])))
            self.assertFalse(field_recipe._approaches(raw, cfg, path, work))
            self.assertEqual(raw["roads"][0], smooth)
            self.assertEqual(raw["roads"][1]["points"][0], [10, 5])
            self.assertEqual(raw["roads"][2]["id"], "lane")
            self.assertEqual(cfg["smoothed_layouts_root"], str(work))
            self.assertEqual((work / "approaches.json").read_bytes(), path.read_bytes())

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

    def test_overlap_copy_rejects_parent_rim_row(self):
        for north in (True, False):
            for stride in (5, 9):
                spec = SimpleNamespace(attack_direction="north" if north else "south", shift_rows=7, rim_cells=1)
                old = production.Overlap(spec, None)
                old.prior = True
                old.count = 4
                lane = np.zeros((12, 4, stride), dtype=np.uint8)
                # Mark outer rim rows 0 and 11 as OUTSIDE in the parent CPD.
                lane[[0, 11], :, 1] = finish.cpd.OUTSIDE
                # shift=7, count=4 reads oriented rows 7..10 (original 7..10 north, or 4..1 south): safe.
                copied = old.copy(np.zeros_like(lane), lane)
                self.assertFalse((finish.seen(copied[:, :, 1], north)[1:4] & finish.cpd.OUTSIDE).any())
                # Extending count to 5 reaches oriented row 11 (original 11 north, or 0 south = OUTSIDE rim).
                old.count = 5
                with self.assertRaisesRegex(ValueError, "parent rim"):
                    old.copy(np.zeros_like(lane), lane)
                # An explicit parent rim limit blocks non-CPD layers too.
                old.limit = 11
                with self.assertRaisesRegex(ValueError, "parent rim"):
                    old.copy(np.zeros((12, 4)), np.zeros((12, 4)))

    def test_overlap_load_enforces_parent_cpd_rim(self):
        def make_cpd(out_rows):
            header = struct.pack(
                "<9IfIf", 0, 0x80000003, 1, 32, 0x22050033, 12, 0x22050133, 4, 0x24050233, 40, 0x24050333, 40
            )
            grid = np.zeros((4, 12, finish.cpd.PRIMARY), dtype="u1")
            for row in out_rows:
                grid[:, row, 1] = finish.cpd.OUTSIDE
            data = struct.pack("<II", 4, grid.nbytes) + grid.tobytes()
            return packed(header + data + struct.pack("<II", 3, 240) + bytes(240))

        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            parent = base / "FAR_A_1916.TED"
            parent.write_bytes(_field([], [], 0).serialize())
            for direction, bad_out in (("north", (0, 10, 11)), ("south", (0, 1, 11))):
                raw = dict(attack_direction=direction, shift_rows=7, rim_cells=1, depth=1, previous_map="FAR_A")
                spec = SimpleNamespace(**raw, raw_json=raw, raster_rows=12, raster_cols=4)
                # Parent playable rows 1..10: shift=7, count=4 stops before rim -> succeeds and sets limit=11.
                parent.with_suffix(".CPD").write_bytes(make_cpd((0, 11)))
                old = production.Overlap(spec, parent)
                self.assertEqual(old.limit, 11)
                # A parent whose OUTSIDE rim begins one row earlier causes _load to reject the strip.
                parent.with_suffix(".CPD").write_bytes(make_cpd(bad_out))
                with self.assertRaisesRegex(ValueError, "parent rim"):
                    production.Overlap(spec, parent)
                # A corrupt all-OUTSIDE parent CPD fails closed instead of leaving limit unset.
                parent.with_suffix(".CPD").write_bytes(make_cpd(range(12)))
                with self.assertRaisesRegex(ValueError, "no playable parent rows"):
                    production.Overlap(spec, parent)

    def test_play_rectangle(self):
        grid = (1, [(259, _rectangle(220))])
        bounds = ((-60, -200), (60, 200))
        self.assertIs(scene.play_rectangle(grid, bounds), grid)
        for x, y in ((60, 260), (30, 200), (50, 160)):
            with self.assertRaisesRegex(ValueError, "cannot widen"):
                scene.play_rectangle(grid, ((-x, -y), (x, y)))
        for layers in ([], grid[1] * 2, [(259, _rectangle(220)[:-1])], [(259, _rectangle(float("nan")))]):
            with self.assertRaises(ValueError):
                scene.play_rectangle((1, layers), bounds)

    def test_stock_scenery_keeps_vertical_offsets(self):
        for step in (-1, 1):
            old = _end(step == 1)
            old.stock = True
            old.field = _field(
                [], [_item(15, 15, "tent", (5, step * 160, 11)), _item(16, 16, "lamp", (-5, step * 160, -2))], 80
            )
            with self.assertRaisesRegex(ValueError, "stock elevation sampler"):
                production.props(old, [], lambda x, y: 1)
            sample = Mock(side_effect=[5.5, 4.25])
            objects = production.props(old, [], lambda x, y: x + y / 2, sample=sample)
            self.assertEqual(sample.call_count, 2)
            for call, x in zip(sample.call_args_list, [5, -5], strict=True):
                heights, u, v = call.args
                np.testing.assert_array_equal(heights, old.field.heights[ted.BASE] * ted.STEP)
                self.assertEqual((u, v), (x, 160 * step))
            pts = [xyz for _, xyz, _, _ in scene._props(_field([], objects, 0))]
            self.assertEqual(pts, [(5, -120 * step, 10.5 - 60 * step), (-5, -120 * step, -11.25 - 60 * step)])

    def test_road_and_scene(self):
        for north, step in ((True, 1), (False, -1)):
            old = _end(north)
            old.field = _field(
                [_road("old", 0, 30)], [_item(50, 50, "oak", (0, 160 * step, 11)), _item(93, 93, "ash")], 0
            )
            new = production.props(old, [_item(1, 88, "fir", (0, 0, 11))], lambda x, y: y / 2)
            self.assertEqual([scenery.uid(o) for o in new], [50, 94])
            test = _field([], new, 0)
            items = [(uid, y, z) for uid, (_, y, z), _, _ in scene._props(test)]
            self.assertEqual(items, [(50, -120 * step, -60 * step), (94, 0, 11)])
            path = _road("new", 20, 70)
            groups = list(old.field.groups)
            tag, layers = ted_container.tree(*groups[1])
            groups[1] = ted_container.streams((tag, [*layers, (259, _rectangle(232))]))
            style = ted.Terrain(ted_container.encode(groups))
            repl = production._with_roads(style, [path], ((-60, -200), (60, 200)))
            self.assertEqual(scene._child(ted_container.tree(*repl.groups[1]), 259), _rectangle(200))
            self.assertEqual(scene._child(ted_container.tree(*style.groups[1]), 259), _rectangle(232))
            self.assertEqual(scene.splines(repl), [path])
            self.assertEqual(repl.groups[2], old.field.groups[2])
            self.assertEqual(len(ted_container.decode(repl.serialize())), len(test.groups))

    def test_survey_index_keeps_both_extents_and_exclusion_data(self):
        spec = SimpleNamespace(region_slug="heights", region_id=90)
        region = dict(country="france", crs="EPSG:2154", region_id=90)
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp).resolve()
            src = root / spec.region_slug
            src.mkdir()
            for i, (kind, name) in enumerate(field_recipe.SHEETS.items()):
                data = name.encode()
                (src / name).write_bytes(data)
                region[kind] = dict(
                    file="geodata/heights/" + name,
                    bytes=len(data),
                    sha256=sha256(data).hexdigest(),
                    en_bbox=[i, 0, 3, 4],
                )
            index = root / "manifest.json"
            index.write_text(json.dumps(dict(regions=dict(heights=region))))
            cfg = {}
            field_recipe.valley(cfg, spec, root / "copy", root)
            stage = Path(cfg["survey_root"]) / "heights_stock_chain"
            report = json.loads((stage / "manifest.json").read_bytes())
            self.assertEqual(report["dem"]["en_bbox"], [0, 0, 3, 4])
            self.assertEqual(report["hist_map"]["en_bbox"], [1, 0, 3, 4])
            self.assertEqual((stage / "osm_raw.json").read_bytes(), b"osm_raw.json")
            (src / "ign_rge_alti_raw.tif").write_bytes(b"wrong")
            with self.assertRaisesRegex(ValueError, "survey hash"):
                field_recipe.valley(cfg, spec, root / "bad", root)
            spec.region_id = 91
            with self.assertRaisesRegex(ValueError, "wrong survey"):
                field_recipe.valley(cfg, spec, root / "wrong", root)

    def test_legacy_names_and_repeated_effect_ids(self):
        tree = _item(1, 777, "oak", (0, 160, 0))
        effect = _item(1, 1, "rain", (40, 160, 0))
        old = _end(True)
        old.field = _field([], [tree, effect, _item(44, 44)], 0)
        objects = production.props(old, [_item(1, 3)], lambda x, y: 4.0)
        self.assertEqual(list(map(scenery.uid, objects)), [1, 45, 46])
        self.assertEqual(
            list(map(scenery.uid, production.props(SimpleNamespace(prior=None), [tree, effect], None))), [1001, 1002]
        )
        self.assertEqual(list(scene._props(_field([], objects, 0)))[1][1], (40, -120, 4))
        self.assertEqual(next(scene._props(old.field))[2], tree)

    def test_street_signs_are_not_trees(self):
        tree = _item(1, 1, "P_TREE_ROW_04")
        roadside = [_item(2, 2, "P_ROADSIGNS_STREET_01"), _item(3, 3, "P_SMALLBUSH_01")]
        source = _field([], [tree, *roadside], 0)
        trees = production.tree_source(source)
        self.assertEqual([node for _, _, node, _ in scene._props(trees)], [tree])
        self.assertEqual(len(list(scene._props(source))), 3)
        with self.assertRaisesRegex(ValueError, "no seasonal tree donors"):
            production.tree_source(_field([], roadside, 0))

    def test_plots_keep_clear_of_either_army(self):
        def site(x, y):
            return SimpleNamespace(xy=(x, y))

        spec = SimpleNamespace(
            hqs={"N": site(0, 10000)},
            flags_south=[site(10000, -8000)],
            flags_north=[],
            entrances_south=[],
            entrances_north=[site(-10000, 8000)],
            front_lines=[(-10000, -700, 600), (10000, -700, 600)],
        )
        x = np.array([-10000, 0, 10000])[None, :]
        y = np.array([-8000, -900, 0, 700, 8000, 9500])[:, None]
        np.testing.assert_array_equal(
            frontage.protected(spec, x, y), [[0, 0, 1], [1, 1, 1], [0, 0, 0], [1, 1, 1], [1, 0, 0], [0, 1, 0]]
        )

    def test_plots_follow_both_trench_lines(self):
        spec = SimpleNamespace(
            hqs={},
            flags_south=[],
            flags_north=[],
            entrances_south=[],
            entrances_north=[],
            front_lines=[(-2000, -900, 700), (0, -500, 900), (2000, -100, 100)],
        )
        # Halfway along the first segments the lines are at -700 and 800.
        y = np.array([-961, -960, -440, -439, 539, 540, 1060, 1061])
        np.testing.assert_array_equal(frontage.protected(spec, -1000, y), [0, 1, 1, 0, 0, 1, 1, 0])
        # Beyond the bend the clear strip narrows and the two setbacks overlap.
        x = np.array([0, 1000, 2000])
        np.testing.assert_array_equal(frontage.protected(spec, x, 0), [0, 0, 1])

    def test_settlement_masks(self):
        shape = (241, 31)
        empty = np.zeros(shape, bool)
        spec = SimpleNamespace(
            hqs={},
            flags_south=[],
            flags_north=[],
            entrances_south=[],
            entrances_north=[],
            front_lines=[(-1000, -10, 10), (1000, -10, 10)],
            playable_bounds=((-420, -4820), (419, 4820)),
            back_margin_u=400,
        )
        roads = production.Roads.__new__(production.Roads)
        roads.mask, roads.plan, roads.inputs = empty.copy(), None, [dict(width_u=80, curve_xy="lane")]
        roads.mask[175, 5] = True
        engine = Mock()
        engine.compute_territory_masks.return_value = (~empty, None, None)
        roads.engine = engine
        engine._rasterize_polylines.return_value = roads.mask
        cols = np.arange(shape[1])[None, :]
        engine.nd.distance_transform_edt.return_value = np.abs(cols - 5)

        def expand(grid, size, mode, cval):
            self.assertEqual((size, mode, cval), (9, "constant", 1))
            windows = np.lib.stride_tricks.sliding_window_view(
                np.pad(grid, size // 2, constant_values=cval), (size, size)
            )
            return windows.any(axis=(-2, -1))

        engine.nd.maximum_filter.side_effect = expand
        render = SimpleNamespace(
            engine=engine,
            shape=shape,
            spec=spec,
            roads=roads,
            old=SimpleNamespace(south=True, count=10),
            woods=empty.copy(),
            open=empty,
            wet=empty,
            stream=empty,
            channel=empty.copy(),
            gap=empty.copy(),
            reserve=empty.copy(),
            movement=empty.copy(),
        )
        render.reserve[:, 5:9] = True
        render.movement[165, 7] = True
        render.woods[150, 15] = True
        render.channel[90, 10] = render.gap[90, 20] = True
        for south in (True, False):
            render.old.south = south
            if not south:
                roads.plan = SimpleNamespace(roads=[dict(width_u=240, curve_xy="avenue")])
            blocked, lanes = frontage.masks(render)
            side = blocked if south else blocked[::-1]
            self.assertTrue(side[:64].all())
            self.assertFalse(side[64, 15] or side[-20, 15])
            self.assertTrue(blocked[165, 4] and blocked[165, 25])  # Outside or partial cells
            self.assertFalse(blocked[165, 5] or blocked[165, 24])  # Whole cells, even on a flank
            self.assertTrue(blocked[165, 7])  # Actual movement obstruction
            self.assertTrue(blocked[146:155, 11:20].all())
            self.assertFalse(blocked[145, 15])
            self.assertTrue(blocked[94, 10] and blocked[94, 20])
            self.assertFalse(blocked[95, 10] or blocked[95, 20])
            engine._rasterize_polylines.assert_called_with(shape, ["lane" if south else "avenue"])
            self.assertTrue(lanes[175, 7])
            self.assertEqual(lanes[175, 9], not south)
            self.assertFalse(lanes[175, 10])

    @staticmethod
    def _settle(render, nodes, count, anchors, result):
        donor = Mock()
        donor.stock.return_value = ("donors", {})
        donor.place.return_value = result
        with (
            patch.object(frontage, "hamlet", donor),
            patch.object(frontage, "masks", return_value=("block", "roads")),
            patch.object(frontage.street, "Survey") as survey,
        ):
            objects = frontage.settle(render, nodes, count, (anchors, ("stock",)))
        survey.assert_called_once_with(render, "stock", donor.stock.return_value[0])
        return objects, donor, survey

    def test_two_rounds_after_inherited_effects(self):
        render = SimpleNamespace(z=None, stats={})
        nodes = [_item(55, 55), _item(60, 60)]
        result = [*nodes[1:], _item(61, 61)], []
        objects, donor, survey = self._settle(render, nodes, 1, [4, 5], result)
        self.assertEqual(list(map(scenery.uid, objects)), [55, 60, 61])
        donor.place.assert_called_once_with(
            donor.stock.return_value, nodes[1:], [4, 5, 4, 5], None, ("block", "roads", survey.return_value)
        )

    def test_settlement_after_tree_free_strip(self):
        render = SimpleNamespace(z=None, stats={})
        nodes = [_item(55, 55)]
        fresh = [_item(1, 1)]
        reports = [dict(placed=[dict(uid=1)])]
        objects, donor, _ = self._settle(render, nodes, 0, [1], (fresh, reports))
        self.assertEqual(list(map(scenery.uid, objects)), [55, 56])
        self.assertEqual(render.stats["settlements"][0]["placed"][0]["uid"], 56)
        self.assertEqual(donor.place.call_args.args[1], [])
        self.assertEqual(fresh, [_item(1, 1)])
        self.assertIs(frontage.settle(render, nodes, 0, None), nodes)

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

    def test_wartime_woods(self):
        original = {"woods": {"real_period_wood_pct": 11}}
        field_recipe.period_share(original)
        self.assertEqual(original["woods"]["real_period_wood_pct"], 11)
        for percent in (17.41, 22):
            woods = {"real_1916_wood_pct_seam_corrected": percent}
            field_recipe.period_share({"woods": woods})
            self.assertEqual(woods["real_period_wood_pct"], percent)
        for wrong in (False, -1, 101, float("nan"), "?"):
            with self.assertRaises(ValueError):
                field_recipe.period_share({"woods": {"real_1916_wood_pct_seam_corrected": wrong}})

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

    def test_stage_pinned_survey(self):
        def site(y):
            return SimpleNamespace(xy=(0, y))

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "region_styles.json").write_text(json.dumps(dict(stock_dir=tmp)))
            decoy = root / "data/masks"
            decoy.mkdir(parents=True)
            src = root / "heights.npz"
            (decoy / src.name).write_bytes(b"obsolete")
            grid = np.zeros((4, 6), bool)
            np.savez(src, blocking_wood=grid, brush_ctx=grid, open_trees=grid)
            raw = dict(map_id=src.stem, depth=0, leaf="V2_HEIGHTS")
            spec = SimpleNamespace(
                **raw,
                attack_direction="north",
                hqs={"N": site(12000), "S": site(-12000)},
                flags_north=[site(3000), site(4000)],
                flags_south=[site(-3000), site(-4000)],
                rear_south_y=-8000,
                rear_north_y=8000,
                raster_rows=4,
                raster_cols=6,
            )
            engine = Mock(WORK=root)
            engine.load_layout_spec.return_value = spec
            layout = src.with_suffix(".json")
            args = SimpleNamespace(
                layout=layout, masks=root, facts=None, parent=None, baked=None, water=None, roads=None
            )
            args.geodata = root
            raw["survey_raster"] = dict(mask_sha256="0" * 64)
            layout.write_text(json.dumps(raw))
            with self.assertRaisesRegex(ValueError, "two terrain surveys"):
                field_recipe.prepare(engine, args, root / "two")
            args.geodata = None
            with self.assertRaisesRegex(ValueError, "wrong survey archive"):
                field_recipe.prepare(engine, args, root / "wrong")
            raw["survey_raster"]["mask_sha256"] = sha256(src.read_bytes()).hexdigest()
            layout.write_text(json.dumps(raw))
            work = root / "ready"
            _, settings, *_ = field_recipe.prepare(engine, args, work)
            self.assertEqual(json.loads(settings.read_bytes())["masks_dir"], str(work))
            self.assertEqual((work / src.name).read_bytes(), src.read_bytes())

    def test_conditioned_window(self):
        dem = np.arange(24, dtype="<f4").reshape(6, 4)
        window = dict(
            field="test", region=3, depth=0, attack="north", bearing=18, origin_en_epsg2154=[1, 2], center=-800
        )
        pin = dict(window=window, raster_sha256=sha256(dem.tobytes()).hexdigest())
        spec = SimpleNamespace(
            map_id="test",
            region_id=3,
            depth=0,
            attack_direction="north",
            plus_y_bearing_deg=18,
            origin_en=(1, 2),
            corridor_y_center=-800,
            raster_rows=6,
            raster_cols=4,
            raw_json=dict(grid=dict(cell_size_u=40, metres_per_cell=4), survey_raster=pin),
        )
        with tempfile.TemporaryDirectory() as tmp:
            cfg = dict(masks_dir=tmp)
            file = Path(tmp) / "test.npz"
            np.savez(file, conditioned=dem)
            with self.assertRaisesRegex(ValueError, "survey source"):
                field_recipe.survey(None, spec, cfg)
            np.savez(file, conditioned=dem, source="survey")
            values, history, stats = field_recipe.survey(None, spec, cfg)
            np.testing.assert_array_equal(values, dem)
            self.assertIsNone(history)
            self.assertEqual(stats["conditioned"], pin["raster_sha256"])
            spec.corridor_y_center += 40
            with self.assertRaisesRegex(ValueError, "survey window"):
                field_recipe.survey(None, spec, cfg)
            spec.corridor_y_center -= 40
            for wrong in (dem[::-1], dem.T, dem.astype(float), np.full_like(dem, np.nan)):
                np.savez(file, conditioned=wrong, source="survey")
                with self.assertRaisesRegex(ValueError, "height"):
                    field_recipe.survey(None, spec, cfg)

    def test_shipped_bank(self):
        leaf = "V2_TEST"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            assets = root / "layers"
            assets.mkdir(mode=0o700)
            layers = {}
            for part in (".ted", "_SHARED.cpd", "_CTRL.sob", "_SHARED.sob", ".tga", "_SHARED.gpd"):
                name = leaf + part
                (assets / name).write_bytes(part.encode())
                (assets / name).chmod(0o600)
                layers[name] = sha256(part.encode()).hexdigest()
            survey = dict.fromkeys(list(layers)[:4], "0" * 64)
            region = dict(region_id=32, previous_real_map=leaf, previous_real_map_hashes=survey)
            layout = dict(region=region, depth=3, previous_map=leaf)
            recipe = root / "binding.json"
            recipe.write_text(json.dumps(dict(region_id=32, depth=2, leaf=leaf, survey="old.json", land="new.json")))
            (root / "old.json").write_text(json.dumps(survey))
            (root / "new.json").write_text(json.dumps(layers))
            folder = root / "bank"
            with self.assertRaisesRegex(ValueError, "predecessor"):
                field_recipe._baked(layout | {"depth": 2}, (assets, recipe), folder)
            field_recipe._baked(layout, (assets, recipe), folder)
            self.assertEqual((folder / (leaf + ".ted")).read_bytes(), b".ted")
            self.assertEqual((folder / (leaf + "_SHARED.sob")).read_bytes(), b"_SHARED.sob")
            (assets / (leaf + ".tga")).write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "sample drift"):
                field_recipe._baked(layout, (assets, recipe), root / "other")
            survey.clear()
            with self.assertRaisesRegex(ValueError, "stale survey"):
                field_recipe._baked(layout, (assets, recipe), root / "other")

    def test_surveys_keep_region_and_coordinates(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            folder = root / "north_stock_chain"
            folder.mkdir()
            manifest = dict(corridor=dict(region_id=12), ign_dem={"projection": "L93"})
            (folder / "manifest.json").write_text(json.dumps(manifest))
            for member in ("ign_rge_alti_raw.tif", "ign_etatmajor_1820_1866.png"):
                (folder / member).write_bytes(member.encode())
            cfg = dict(survey_root=str(root))
            with self.assertRaisesRegex(ValueError, "wrong survey"):
                field_recipe._survey(cfg, SimpleNamespace(region_slug="north", region_id=11), root)
            field_recipe._survey(cfg, SimpleNamespace(region_slug="old", region_id=12), root)
            relocated = Path(cfg["survey_root"]) / "old_stock_chain"
            self.assertEqual(json.loads((relocated / "manifest.json").read_bytes())["dem"], manifest["ign_dem"])
            self.assertNotIn("dem", json.loads((folder / "manifest.json").read_bytes()))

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
