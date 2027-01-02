"""Tiny battlefields catch direction, seam and template errors without stock art."""

import json
import tempfile
import unittest
import zlib
from hashlib import sha256
from pathlib import Path
from struct import pack
from types import SimpleNamespace
from unittest.mock import Mock

import numpy as np

from tools.maps.mapformat import ch, finish, production, ted, woods
from tools.twwf.tests import registered

from .test_cpd import packed
from .test_production import _rectangle
from .test_streams import region
from .test_ted import _sample, _tree


def _art(values, masks=b"\0" * 48):
    return _sample(
        shape=(4, 12),
        heights=values,
        colour=bytes(192),
        material=bytes(48),
        masks=dict.fromkeys(ted.PLANES, masks),
        extras=[(16, [(256, b"old mark")])],
    )


LEGACY_STRIDE = 5


def _surface(stride, gap=False, *, outside=False, rows=12):
    header = pack("<9IfIf", 0, 0x80000003, 1, 32, 0x22050033, rows, 0x22050133, 4, 0x24050233, 40, 0x24050333, 40)
    grid = np.zeros((4, rows, stride), dtype="u1")
    grid[1, 1:3, 2] = finish.cpd.RESERVE
    grid[2, 1:3, 1] = finish.cpd.MOVEMENT
    if outside:
        grid[2, 6, 1] = finish.cpd.OUTSIDE | (finish.cpd.BRUSH if stride == finish.cpd.PRIMARY else 0)
        grid[1, 1, -1] = 8
    if gap:
        grid[2, 1, 1] = 0
    secondary = 4 * rows * finish.cpd.SECONDARY
    data = pack("<II", 2 if stride == LEGACY_STRIDE else 4, grid.nbytes) + grid.tobytes()
    return packed(header + data + pack("<II", 3, secondary) + bytes(secondary))


def _candidate(base, meta, art):
    source = base / (meta["leaf"] + "-raw")
    source.mkdir()
    layout = source / "field.json"
    layout.write_text(json.dumps(meta))
    (source / finish.META).write_bytes(layout.read_bytes())
    rules = Path(__file__).resolve().parents[3] / "docs/designs/map-layout.md"
    data = {
        meta["leaf"] + ext: b"unchanged" for ext in (".tga", "_minimap.png", "_CTRL.sob", "_SHARED.sob", "_SHARED.cpd")
    }
    data[meta["leaf"] + ".ted"] = art
    data[finish.RULES] = sha256(rules.read_bytes()).hexdigest().encode()
    for name, content in data.items():
        (source / name).write_bytes(content)
    (source / finish.HASHES).write_text("".join(f"{sha256(b).hexdigest()}  {key}\n" for key, b in data.items()))
    return source, layout, data


def _scene(maximum, rows=12):
    bounds = finish.BOUNDS.pack(145, 12, -10000, -maximum, 0, 146, 12, 10000, maximum, 0)
    cells = np.zeros((rows, 4), dtype="<u4")
    cells[2, 1] = 4
    header = ch.PAIR.pack(0, 0) + ch.PAIR.pack(2, len(bounds)) + bounds
    part = zlib.compress(header + region(8032013, 2, cells, woods.WATER))
    directory = ch.DIRECTORY.pack(8, len(part), 0, 0)
    checksum = zlib.crc32(directory, zlib.crc32(part))
    return pack("<3I", ch.MAGIC, finish.SOB_MODE, checksum) + directory + bytes(8) + part


class FinishTest(unittest.TestCase):
    def test_variant_perimeter(self):
        """A compatible fresh grid can differ in movement, never at the edge."""
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            style = root / "FAR_A_1916"
            layout = {"region": {"stock_map_family": "FAR_A", "stock_variant": "V1"}}
            legacy = _surface(LEGACY_STRIDE, outside=True)
            source = root / "FAR_A_V1_SHARED.CPD"
            source.write_bytes(legacy)
            (root / "FAR_A_SHARED.CPD").write_bytes(_surface(LEGACY_STRIDE))
            dated = root / "FAR_A_1916.CPD"
            dated.write_bytes(_surface(9))
            self.assertEqual(finish.shared("FAR_B", layout), "FAR_B_SHARED")
            with self.assertRaisesRegex(ValueError, "same perimeter"):
                production.movement_template(style, layout, (12, 4))
            template = root / "FAR_C_1916.CPD"
            template.write_bytes(_surface(9, gap=True, outside=True))
            self.assertEqual(production.movement_template(style, layout, (12, 4)), template)
            original = finish.cpd.Passability(template.read_bytes())
            blank = finish.cpd.Passability(original.blank())
            np.testing.assert_array_equal(blank.movement, original.movement & finish.cpd.OUTSIDE)
            self.assertTrue(original.primary[:, :, -1].any())
            self.assertFalse(blank.primary[:, :, 2:].any())
            self.assertEqual(source.read_bytes(), legacy)
            with self.assertRaisesRegex(ValueError, "unknown shared variant"):
                finish.shared("FAR_A", {"region": {"stock_map_family": "FAR_A", "stock_variant": "../../../V1"}})

    def test_fractional_stock_end(self):
        """The last partial row of playable stock land still belongs to the inherited line."""
        scene = _scene(15736)
        self.assertEqual(finish.stock_end(scene), 15736)
        with self.assertRaisesRegex(ValueError, "scene CRC"):
            finish.stock_end(scene[:8] + bytes(4) + scene[12:])
        edge = dict(previous_playable_max_y=15736, copy_rows=253, captured_seam_y=-6640)
        layout = dict(previous_map="FAR_A", depth=1, shift=edge)
        self.assertEqual(finish.copied(layout, 838, 560, 31), 253)
        with self.assertRaisesRegex(ValueError, "wrong stock edge"):
            finish.copied(layout | dict(shift=edge | dict(copy_rows=247)), 838, 560, 31)

    def test_odd_stock_end(self):
        for maximum, end in (
            (13876, 719),
            (13880, 720),
            (14401, 733),
            (14420, 733),
            (14421, 733),
            (14440, 734),
            (14900, 745),
        ):
            stop = end - 480
            for sign in (1, -1):
                edge = dict(previous_playable_max_y=maximum, copy_rows=stop, captured_seam_y=sign * (40 * stop - 14900))
                layout = dict(
                    previous_map="FAR_A", depth=1, shift=edge, attack_direction="north" if sign == 1 else "south"
                )
                self.assertEqual(finish.copied(layout, 745, 480, 26), stop)
                with self.assertRaises(ValueError):
                    finish.copied(layout | dict(depth=True), 745, 480, 26)

    def test_stock_rim_row_is_never_copied(self):
        """A fractional stock edge never rounds up into a stock OUTSIDE rim row."""
        for direction, sign in (("north", 1), ("south", -1)):
            bad_745 = dict(previous_playable_max_y=13876, copy_rows=240, captured_seam_y=sign * (40 * 240 - 14900))
            with self.assertRaisesRegex(ValueError, "wrong stock edge"):
                finish.copied(
                    dict(previous_map="FAR_A", depth=1, attack_direction=direction, shift=bad_745), 745, 480, 26
                )
            good_745 = dict(previous_playable_max_y=13876, copy_rows=239, captured_seam_y=sign * (40 * 239 - 14900))
            self.assertEqual(
                finish.copied(
                    dict(previous_map="FAR_A", depth=1, attack_direction=direction, shift=good_745), 745, 480, 26
                ),
                239,
            )
        # On even 838-row stock frames, north includes row half+reach while south stops at half-reach.
        for maximum, north_stop, south_stop in ((15736, 253, 252), (15540, 248, 247)):
            for direction, sign, expected, wrong in (
                ("north", 1, north_stop, north_stop + 1),
                ("south", -1, south_stop, south_stop + 1),
            ):
                good = dict(
                    previous_playable_max_y=maximum, copy_rows=expected, captured_seam_y=sign * (40 * expected - 16760)
                )
                self.assertEqual(
                    finish.copied(
                        dict(previous_map="FAR_A", depth=1, attack_direction=direction, shift=good), 838, 560, 31
                    ),
                    expected,
                )
                bad = dict(
                    previous_playable_max_y=maximum, copy_rows=wrong, captured_seam_y=sign * (40 * wrong - 16760)
                )
                with self.assertRaisesRegex(ValueError, "wrong stock edge"):
                    finish.copied(
                        dict(previous_map="FAR_A", depth=1, attack_direction=direction, shift=bad), 838, 560, 31
                    )

    def test_frame_cut_is_bounded_by_stock(self):
        edge = dict(
            previous_playable_max_y=13660,
            stock_frame_rows=8,
            copy_rows=226,
            overlap_playable_rows=195,
            overlap_units=7800,
            captured_seam_y=5860,
        )
        layout = dict(previous_map="FAR_A", depth=1, attack_direction="south", shift=edge)
        self.assertEqual(finish.copied(layout, 745, 480, 31), 226)
        self.assertEqual(
            finish.copied(
                layout | dict(attack_direction="north", shift=edge | dict(captured_seam_y=-5860)), 745, 480, 31
            ),
            226,
        )
        for bad in (
            dict(stock_frame_rows=True),
            dict(previous_playable_max_y=13661),
            dict(overlap_units=8120),
            dict(copy_rows=234),
        ):
            with self.assertRaises(ValueError):
                finish.copied(layout | dict(shift=edge | bad), 745, 480, 31)
        with self.assertRaises(ValueError):
            finish.copied(layout | dict(shift=dict(stock_frame_rows=8)), 745, 480, 31)
        with self.assertRaises(ValueError):
            finish.copied(layout | dict(depth=2), 745, 480, 31)

    def test_dry_stock_bank(self):
        edge = dict(
            previous_playable_max_y=13660,
            stock_frame_rows=8,
            stock_bank_rows=20,
            copy_rows=206,
            overlap_playable_rows=175,
            overlap_units=7000,
            captured_seam_y=6660,
        )
        layout = dict(previous_map="FAR_A", depth=1, attack_direction="south", shift=edge)
        self.assertEqual(finish.copied(layout, 745, 480, 31), 206)
        for bad in (False, 0, 32, 19):
            with self.assertRaises(ValueError):
                finish.copied(layout | dict(shift=edge | dict(stock_bank_rows=bad)), 745, 480, 31)
        del edge["stock_frame_rows"]
        with self.assertRaisesRegex(ValueError, "bank without frame"):
            finish.copied(layout, 745, 480, 31)
        z = np.zeros((12, 12))
        black = np.zeros_like(z, dtype=bool)
        wet = np.zeros_like(black)
        black[1:4, 3] = True
        finish._frame(z, black, wet, 2, (2, 2))
        for layer in (wet, black):
            layer[5, 4] = True
            with self.assertRaises(ValueError):
                finish._frame(z, black, wet, 2, (2, 2))
            layer[5, 4] = False

    def test_join_at_stock_frame(self):
        for direction in ("north", "south"):
            for bank in (0, 1):
                with self.subTest(direction=direction, bank=bank), tempfile.TemporaryDirectory() as directory:
                    self._stock_join(Path(directory), direction, bank)

    def _stock_join(self, root, direction, bank):
        sign = 1 if direction == "north" else -1
        stop = 6 - bank
        edge = dict(
            previous_playable_max_y=220,
            stock_frame_rows=1,
            copy_rows=stop,
            rows=5,
            overlap_playable_rows=stop - 1,
            overlap_units=40 * (stop - 1),
            captured_seam_y=sign * (40 * stop - 260),
        )
        if bank:
            edge["stock_bank_rows"] = bank
        layout = dict(depth=1, previous_map="FAR_A", shift=edge, rim_cells=1, attack_direction=direction)
        parent = root / "FAR_A_1916.TED"
        (root / "FAR_A_SHARED.SOB").write_bytes(_scene(220, rows=13))
        meta = dict(
            depth=1,
            parent_ted_path=str(parent),
            attack_direction=direction,
            shape=[13, 4],
            seam_row=stop,
            border_frame_paint_lock_row=stop,
            wall_foot_safe_start=None,
        )
        colours = np.zeros((13, 4), np.uint8)
        colours[::-sign][:2, 1:3] = 1
        art = _sample(
            shape=(4, 13),
            heights=[0] * 52,
            colour=bytes(208),
            material=colours.tobytes(),
            tints={"two": pack("<BB3f", 10, 12, 0, 0, 0)},
        )
        parent.write_bytes(art)
        field = ted.Terrain(art)
        grid = finish.cpd.Passability(_surface(9, rows=13))
        records = np.zeros_like(grid.primary)
        edge_rows = records[:, ::-sign]
        edge_rows[:, 0, 1] = finish.cpd.OUTSIDE
        edge_rows[:, 1:4, finish.cpd.RESERVE_LANE] = finish.cpd.RESERVE
        paths = parent.with_suffix(".CPD"), root / "FAR_A_SHARED.CPD"
        for path in paths:
            path.write_bytes(grid._primary(records))
        finish.join(layout, meta, field, parent)
        with self.assertRaisesRegex(ValueError, "retained frame changed"):
            finish.join(layout, dict(meta, wall_foot_safe_start=stop - 1), field, parent)
        for path in paths:
            for row, lane, message in [(0, 1, "missing outside"), (2, finish.cpd.RESERVE_LANE, "exposed stock")]:
                broken = records.copy()
                broken[:, ::-sign][1, row, lane] = 0
                path.write_bytes(grid._primary(broken))
                with self.assertRaisesRegex(ValueError, message):
                    finish.join(layout, meta, field, parent)
                path.write_bytes(grid._primary(records))

    def test_only_exterior_paint_and_liquid(self):
        z = np.zeros((12, 12))
        black = np.zeros(z.shape, dtype=bool)
        black[1:4, 3] = True
        wet = np.zeros_like(black)
        wet[1:3, 5] = wet[6, 5] = True
        finish._frame(z, black, wet, 2, (2, 0))
        for layer, y, x, message in (
            (wet, 3, 5, "interior"),
            (wet, 2, 8, "interior"),
            (black, 4, 3, "width"),
            (black, 3, 8, "detached"),
            (z, 2, 3, "extruded"),
        ):
            layer[y, x] = 1
            with self.assertRaisesRegex(ValueError, message):
                finish._frame(z, black, wet, 2, (2, 0))
            layer[y, x] = 0

    def test_shorter_play_rectangle(self):
        render = production.Render.__new__(production.Render)
        render.family = "FAR_A_1916"
        render.style = SimpleNamespace(groups={1: _tree(1, [(259, _rectangle(200))])})
        render.spec = SimpleNamespace(raw_json={}, playable_bounds=((-60, -200), (60, 200)))
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            path = base / (render.family + ".CPD")
            layer = finish.cpd.Passability(_surface(9))
            records = layer.primary.copy()
            records[:, 0, 1] = finish.cpd.OUTSIDE
            original = layer._primary(records)
            path.write_bytes(original)
            self.assertEqual(render._perimeter(path, base), path)
            self.assertFalse((base / "perimeter.cpd").exists())
            render.spec.playable_bounds = ((-60, -160), (60, 160))
            records[:, [1, 11], 1] = finish.cpd.OUTSIDE
            target = render._perimeter(path, base)
            expected = layer._primary(records)
            self.assertEqual(target.read_bytes(), expected)
            target.unlink()
            render.spec.raw_json = dict(region=dict(stock_map_family="FAR_A", stock_variant="V1"))
            blank = finish.cpd.Passability(expected).blank()
            self.assertNotEqual(blank, expected)
            self.assertEqual(render._perimeter(path, base).read_bytes(), blank)
            self.assertEqual(path.read_bytes(), original)

    def test_variant_layers(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory).resolve()
            name = "FAR_A_1916"
            parent = base / (name + ".TED")
            parent.write_bytes(_art(range(48)))
            parent.with_suffix(".CPD").write_bytes(_surface(9, outside=True))
            (base / "FAR_A_V1_SHARED.CPD").write_bytes(_surface(5, outside=True))
            (base / "FAR_A_V1_SHARED.SOB").write_bytes(_scene(200))
            raw = dict(
                region=dict(stock_map_family="FAR_A", stock_variant="V1"),
                attack_direction="south",
                shift_rows=7,
                rim_cells=1,
                depth=1,
                previous_map="FAR_A",
                shift=dict(previous_playable_max_y=200, copy_rows=4, captured_seam_y=80),
            )
            spec = SimpleNamespace(**raw, raw_json=raw, raster_rows=12, raster_cols=4)
            old = production.Overlap(spec, parent)
            self.assertEqual(old.primary.shape, (4, 12, 5))
            self.assertTrue(old.wood[8, 2])
            meta = dict(
                attack_direction="south",
                depth=1,
                shape=[12, 4],
                border_frame_paint_lock_row=2,
                wall_foot_safe_start=3,
                parent_ted_path=str(parent),
                seam_row=4,
            )
            finish.join(raw, meta, ted.Terrain(_art([0] * 36 + list(range(8, 16)) + [0] * 4)), parent)
            self._check_blank(base, spec, old, name)

    def _check_blank(self, base, spec, old, name):
        engine = Mock()

        def grid(path, *args, **kwargs):
            plane = finish.cpd.Passability(path.read_bytes())
            self.assertFalse(plane.primary[:, :, 2:].any())
            self.assertEqual(plane.movement.sum(), finish.cpd.OUTSIDE)
            return b"new"

        engine.build_shared_cpd.side_effect = grid
        engine.build_ctrl_sob.return_value = engine.build_shared_sob.return_value = b"objects"
        (base / "stock_CTRL.sob").touch()
        (base / "stock_SHARED.sob").touch()
        mask = np.zeros((12, 4), bool)
        engine.nd.binary_dilation.return_value = mask
        spec.playable_bounds = ((-60, -200), (60, 200))
        render = production.Render.__new__(production.Render)
        vars(render).update(
            style=SimpleNamespace(groups={1: _tree(1, [(259, _rectangle(200))])}),
            engine=engine,
            spec=spec,
            old=old,
            wet=mask,
            gap=mask,
            channel=mask,
            reserve=mask,
            roads=SimpleNamespace(mask=mask),
            woods=mask,
            brush=mask,
            z=mask,
            shape=mask.shape,
            stats={},
            stock=base,
            family=name,
            cfg={"sob_templates_dir": base},
        )
        grid = render.controls(lambda suffix: base / ("new" + suffix))
        self.assertEqual(grid, b"new")
        self.assertEqual((base / "new_SHARED.cpd").read_bytes(), b"new")
        water = engine.build_shared_sob.call_args.args[3]
        self.assertEqual(np.argwhere(water).tolist(), [[9, 1]])
        self.assertFalse(mask.any())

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
        self.assertEqual(finish.span(layout, meta, 12), (1, 4, 7))
        for bad in ({"seam_row": 0}, {"attack_direction": "north"}, {"seam_row": 5}):
            with self.assertRaises(ValueError):
                finish.span(layout, meta | bad, 12)
        grid = {"grid": {"playable_rows": 693}, "shift": {"rows": 480}}
        self.assertEqual(finish.span(grid, {"attack_direction": "north", "seam_row": 239}, 745), (26, 239, 480))

    def test_easing_only_on_stock_unbuildable_ground(self):
        meta = dict(border_frame_paint_lock_row=2, wall_foot_safe_start=3, attack_direction="south", shape=[12, 4])
        with tempfile.TemporaryDirectory() as path:
            parent = Path(path) / "FAR_X_1916.TED"
            shared = parent.with_name("FAR_X_SHARED.CPD")
            for stride in (5, 9):
                shared.write_bytes(_surface(stride))
                self.assertEqual(finish._limits(parent, meta, (1, 4, 7))[ted.HEIGHT], 3)
                shared.write_bytes(_surface(stride, gap=True))
                with self.assertRaisesRegex(ValueError, "buildable border"):
                    finish._limits(parent, meta, (1, 4, 7))
            with self.assertRaisesRegex(ValueError, "not a stock wall"):
                finish._limits(Path("V2_X.ted"), meta, (1, 4, 7))

    def test_stock_and_generated_predecessors(self):
        with tempfile.TemporaryDirectory() as path:
            base = Path(path).resolve()
            parent = base / "FAR_A_1916.TED"
            parent.write_bytes(_art(range(48), bytes(range(48))))
            (base / "FAR_A_SHARED.CPD").write_bytes(_surface(5))
            first = dict(
                leaf="V2_A",
                depth=1,
                map_id="a",
                shape=[12, 4],
                style_parent=parent.stem,
                parent_ted_path=str(parent),
                seam_row=4,
                previous_map="FAR_A",
                shift_rows=7,
                rim_cells=1,
                attack_direction="south",
                border_frame_paint_lock_row=2,
                wall_foot_safe_start=3,
                region_id=5,
            )
            # Relax only the last unbuildable row, never a whole captured end.
            heights = np.zeros((12, 4), dtype=int)
            heights[9:11] = np.arange(8, 16).reshape(2, 4)
            source, layout, _ = _candidate(base, first, _art(heights.flat))
            with self.assertRaisesRegex(ValueError, "wrong predecessor"):
                finish.finish(source, layout, base, base / "one", None)
            layout.write_text(json.dumps(first | {"previous_map": "FAR_B"}))
            with self.assertRaisesRegex(ValueError, "wrong stock parent"):
                finish.finish(source, layout, base, base / "one", parent)
            layout.write_text(json.dumps(first))
            finish.finish(source, layout, base, base / "one", parent)
            prior = base / "one/V2_A.ted"
            second = first | dict(
                leaf="V2_B",
                depth=2,
                parent_ted_path=str(prior),
                map_id="b",
                previous_map="a",
                wall_foot_safe_start=None,
                border_frame_paint_lock_row=4,
            )
            source, layout, _ = _candidate(base, second, _art([0] * 48))
            layout.write_text(json.dumps(second | {"previous_map": "x"}))
            with self.assertRaisesRegex(ValueError, "wrong parent layout"):
                finish.finish(source, layout, base, base / "two", prior)
            layout.write_text(json.dumps(second))
            finish.finish(source, layout, base, base / "two", prior)
            self.assertIn("V2_B.ted", finish.members(base / "two", "V2_B"))

    def test_new_directory_and_digest(self):
        art = _art(range(48))
        with tempfile.TemporaryDirectory() as path:
            base = Path(path)
            target = base / "out"
            meta = dict(
                leaf="V2_A", depth=0, map_id="a", shape=[12, 4], style_parent="FAR_A", parent_ted_path=None, seam_row=0
            )
            source, layout, data = _candidate(base, meta, art)
            (base / "FAR_A.TED").write_bytes(art)
            finish.finish(source, layout, base, target, None)
            output = finish.members(target, "V2_A")
            self.assertNotEqual(output.pop("V2_A.ted"), data.pop("V2_A.ted"))
            self.assertEqual(output, data)
            with self.assertRaises(FileExistsError):
                finish.finish(source, layout, base, target, None)
            (source / "V2_A.ted").write_bytes(b"bad")
            with self.assertRaisesRegex(ValueError, "changed input"):
                finish.finish(source, layout, base, base / "fresh", None)
            self.assertFalse((base / "fresh").exists())


load_tests = registered(FinishTest)
