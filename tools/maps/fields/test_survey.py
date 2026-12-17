import hashlib
import json
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import numpy as np

from tools.maps.screen import scale
from tools.twwf.tests import registered

from . import deploy
from . import survey as s
from .test_relief import png

EDGE_X = 11400
EDGE_Y = 14500


class SavedPlacement(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.object(deploy, "reference", return_value=960))
        self.stem = s.BOURLON
        self.marks = s.positions(self.stem)
        self.xy = {k: dict(xy=list(xy)) for k, xy in self.marks.items()}
        self.magnets = list(s.approaches(self.stem))
        for i, (_role, start, _end) in enumerate(self.magnets):
            self.xy[f"M{i:03}"] = dict(xy=list(start))
        self.parents = {k: [v + 75 for v in a["xy"]] for k, a in self.xy.items() if k not in ("S", "N")}
        self.grid = np.zeros((1600, 1600, 3), np.uint8)
        for key, (x, y) in self.marks.items():
            i, j = round(1067 + 0.03796 * x), round(828 - 0.03796 * y)
            self.grid[j - 1 : j + 2, i - 1 : i + 2] = (0, 0, 255) if key in ("S", "N") else (0, 122, 0)
        self.regions = np.zeros((377, 306, 3), np.uint8)
        self.moves = np.zeros((385, 312, 3), np.uint8)
        self.moves[:] = s.CLEAR
        # Independent synthetic map, with play bands and straight sector edges.
        for a in (self.regions, self.moves):
            h, w = a.shape[:2]
            x, y = np.meshgrid(np.linspace(-13660, 13660, w), np.linspace(16760, -16760, h))
            if a is self.regions:
                for k, (_, left, b, r, t) in s.plan("saddles")["regions"].items():
                    a[(x > left) & (x < r) & (y > b) & (y < t)] = s.REGION[k]
            else:
                a[(abs(x) > EDGE_X) | (abs(y) > EDGE_Y)] = s.ZONE
        self.views = self.grid, self.regions, self.moves

    def run_check(self):
        return s.placements(self.stem, self.xy, self.parents, self.views)

    def test_full_and_partial(self):
        self.assertEqual(len(self.run_check()), 5)
        self.grid[:] = 0
        with self.assertRaisesRegex(ValueError, "not visible"):
            self.run_check()

    def test_broken_pairs(self):
        self.parents["A"][1] += 5
        with self.assertRaisesRegex(ValueError, "offset A"):
            self.run_check()
        self.parents["A"][1] -= 5
        self.xy["M008"]["xy"][0] += 1
        with self.assertRaisesRegex(ValueError, "magnet"):
            self.run_check()

    def test_reversed_entries(self):
        for p in self.xy, self.parents:
            p["M004"], p["M001"] = p["M001"], p["M004"]
        with self.assertRaisesRegex(ValueError, "reserve alias"):
            self.run_check()

    def test_joins(self):
        # Western A pair's front turns at (-9100,-2780).
        for a, kind in [(self.regions, "territory"), (self.moves, "movement")]:
            h, w = a.shape[:2]
            col, row = round((w - 1) / 2 - 9100 * w / 27320), round((h - 1) / 2 + 2780 * h / 33520)
            before = a[row, col].copy()
            a[row, col] = 0
            with self.assertRaisesRegex(ValueError, kind + " A"):
                self.run_check()
            a[row, col] = before

    def test_moved_marker(self):
        self.xy["S"]["xy"][0] += 1
        with self.assertRaisesRegex(ValueError, "placement S"):
            self.run_check()

    def test_waist(self):
        rows = list(s.approaches(s.WAIST))
        self.assertEqual("".join(r[0] for r in rows), "SSSNNNABXY")
        self.assertEqual(len(set(r[1] for r in rows)), 10)

    def test_waist_skirt(self):
        moves = self.moves
        moves[:10] = moves[-10:] = s.SKIRT
        moves[:, :10] = moves[:, -10:] = s.SKIRT
        moves[:2] = 0
        moves[::2, -3:] = 255
        s.border(s.WAIST, moves)
        with self.assertRaisesRegex(ValueError, "movement"):
            s.border(s.BOURLON, moves)
        moves[120, 1] = s.CLEAR
        with self.assertRaisesRegex(ValueError, "viewport"):
            s.border(s.WAIST, moves)
        moves[120, 1] = 0
        moves[3, 120] = 255
        with self.assertRaisesRegex(ValueError, "skirt"):
            s.border(s.WAIST, moves)

    def test_waist_field_revision(self):
        marks = s.positions(s.WAIST)
        self.assertEqual([marks[k] for k in "SN"], [[-3820, -11580], [4340, 11620]])
        self.assertEqual(s.WAIST_REGION["N"], s.PALETTE[5])
        self.assertEqual(s.WAIST_REGION["X"], s.PALETTE[2])
        tail = []
        s.scripts(s.WAIST, lambda wing, p: tail.append(p) if wing == "B" else None)
        self.assertIn((5780, -8380), tail)
        self.assertGreater(min(y for _, y in tail), -9000)

    def test_unused_rows_off_route(self):
        for c in [(213, 162, 213), (202, 156, 0)]:
            self.regions[60, 150] = c
            with self.assertRaisesRegex(ValueError, "unused sector"):
                self.run_check()

    def test_reopen_policy(self):
        data = json.loads((s.ROOT / "maps/bourlon/editor/reopens.json").read_text())
        row = data["selected"]
        for change in (
            dict(selected=dict(row, directory="../outside")),
            dict(selected=dict(row, views={})),
            dict(selected=dict(row, receipt=[True, "0" * 64])),
            dict(before=row),
        ):
            with patch.object(Path, "read_text", return_value=json.dumps(data | change)), self.assertRaises(ValueError):
                deploy.recipe("sparse")

    def test_paired_recipe(self):
        data = json.loads((s.ROOT / "maps/belleau/editor/reopens.json").read_text())
        for change in (
            dict(frame=True),
            dict(peak=False),
            dict(elevations="weak"),
            dict(commands=dict(data["commands"], N=[0, -17000])),
            dict(runs={}),
            dict(runs=dict(data["runs"], A=[])),
            dict(runs=dict(data["runs"], A=[[0, 0, True], [0, 0, 1]])),
            dict(runs=dict(data["runs"], A=[[0, 0, 0], [0, 0, 1]])),
            dict(window=[0, 1, 0, 2]),
            dict(counts={}),
            dict(neck=[0, False]),
            dict(counts=dict(data["counts"], selected={"ground": -1, "vehicle": 2})),
            dict(targets={}),
            dict(card=dict(data["card"], reserves="four")),
            dict(before=data["card"]),
        ):
            with patch.object(Path, "read_text", return_value=json.dumps(data | change)), self.assertRaises(ValueError):
                deploy.recipe("sealed")
        for key in ("a/b", "../grid", "grid.png"):
            with self.assertRaisesRegex(ValueError, "view name"):
                s.read(s.WAIST, None, None, {key: None})

    def test_paired_refusals(self):
        work = Path("independent")
        before = s.SEALED["before"]
        old = {s.mapio.asset(k): b"old" for k in s.mapio.COMPANIONS}
        changed = dict.fromkeys(old, b"new")
        raw = dict(grid=None, regions=None, movement=None, height=b"dry")
        with (
            patch.object(s, "read", return_value=(old, raw)) as read,
            patch.object(s, "panes", return_value=self.views),
        ):
            for files, height, reason in (
                (old, b"dry", "companions"),
                (changed, b"bad", "terrain"),
                (changed, b"dry", "lip"),
            ):
                with self.assertRaisesRegex(ValueError, reason):
                    s.compare(s.SEALED, work, files, dict(raw, height=height), None)
            read.assert_called_with(s.WAIST, work / before.directory, before.receipt, before.views)

    def test_class_identity(self):
        image = np.zeros_like(self.grid)
        label = hashlib.sha256(image[794:817, 100:206].tobytes()).hexdigest()
        spec = {"labels": {"vehicle": label}}
        raw = {"vehicle": png(image)}
        moves = s.crop(image, s.MOVE)
        s.classes(spec, raw, moves)
        with self.assertRaisesRegex(ValueError, "class mismatch"):
            s.classes(spec, raw, moves + 1)
        counts = {"before": {"vehicle": 1}, "selected": {"vehicle": 0}}
        spec.update(before=True, counts=counts, frame=0, window=s.SEALED["window"])
        residual = Mock()
        s.classes(spec, raw, moves, residual=residual)
        residual.assert_called_once()
        with self.assertRaisesRegex(ValueError, "detail"):
            s.classes(spec, raw, moves, "before")
        with self.assertRaisesRegex(ValueError, "frame"):
            s.classes(dict(spec, frame=1), raw, moves)
        image[794, 100] = 1
        with self.assertRaisesRegex(ValueError, "label"):
            s.classes(spec, {"vehicle": png(image)}, moves)

    def test_bourlon_second_view_required(self):
        with self.assertRaisesRegex(ValueError, "evidence"):
            s.verified(s.BOURLON, None, None, dict.fromkeys(("grid", "movement", "regions", "height")))

    def test_bourlon_sparse_only(self):
        a = self.moves
        for view in a, a.transpose(1, 0, 2):
            view[16:-16, 17:23] = s.ZONE
            view[16:-16, -23:-17] = s.ZONE
        s.sparse_ground(self.regions, a)
        a[17, 120] = s.CLEAR
        with self.assertRaisesRegex(ValueError, "ring"):
            s.sparse_ground(self.regions, a)
        a[17, 120] = s.ZONE
        self.regions[190, 75] = s.REGION["A"]
        with self.assertRaisesRegex(ValueError, "gap"):
            s.sparse_ground(self.regions, a)
        self.regions[190, 75] = 0
        a[36, 156] = 0
        with self.assertRaisesRegex(ValueError, "shoulder e4"):
            s.sparse_ground(self.regions, a)

    def test_waist_zoom(self):
        with self.assertRaisesRegex(ValueError, "silhouette"):
            scale(self.grid)
        for width in (945, 964, 958):
            self.grid.fill(0)
            self.grid[810:850, 550 : 550 + width, 1] = 35
            z = scale(self.grid)
            self.assertAlmostEqual(z, 0.03796 * width / 945)
            self.grid[824, 550 + width + 6, 1] = 40
            with self.assertRaisesRegex(ValueError, "silhouette"):
                scale(self.grid)
        self.grid[810:850, 550 + 958 : 550 + 970, 1] = 40
        with self.assertRaisesRegex(ValueError, "silhouette"):
            scale(self.grid)

    def test_waist_requires_fitted_views(self):
        for key in "ground", "vehicle":
            evidence = dict.fromkeys({"grid", "movement", "regions", "height", "ground", "vehicle"} - {key})
            with self.assertRaisesRegex(ValueError, "evidence"):
                s.verified(s.WAIST, None, None, evidence)


load_tests = registered(SavedPlacement)
