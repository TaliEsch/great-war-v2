"""Negative controls for the sketch; no selector, AI, map or game claims."""

import sys
import unittest
from copy import deepcopy
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from tools.twwf.sim import choices, group, probe

from .control import directory, scenario
from .models import Grid, Mesh, compile_grid, grid_search, hit, sample
from .terrain import CASES, GOALS, OLD, TITLE, WITHHELD, D, Z, check, layers, layout, pixel, plan, surface

BLOCKED = 10


def orientation(player, side_b_location):
    # Player is Side A. Side B is the other faction; test the proposed fixed S/N.
    ai = 3 - player
    north = ai if side_b_location == "NORTH" else player
    ordered = (3 - north, north)
    if tuple("Faction" + str(i) for i in ordered) != tuple(D["commands"][k][1] for k in "SN"):
        raise ValueError("reversed control")
    return ("NorthPlayer", "South") if player == north else ("SouthPlayer", "North")


class Field(unittest.TestCase):
    tag = None

    @classmethod
    def setUpClass(cls):
        if cls.tag:
            cls.search = compile_grid(directory(cls.tag))
        else:
            with TemporaryDirectory() as build:
                cls.search = compile_grid(Path(build))

    def test_roles(self):
        d = plan("saddles")
        self.assertEqual(d["prefix"], TITLE)
        self.assertEqual(set(d["stands"]), {"back", "crown", "lip", "spur"})
        for field in ("commands", "claims", "regions", "exits", "roads", "village", "rail"):
            self.assertEqual(D[field], d[field])
        points, _ = check("saddles")
        self.assertEqual(len(points), 26)
        self.assertEqual(points["N"]["role"], "MARKER_PLAYER_START_001")
        self.assertEqual(points["Y"]["role"], "CAPTURE_POINT_GERMAN_02_000")
        self.assertEqual(orientation(1, "NORTH"), ("SouthPlayer", "North"))
        self.assertEqual(orientation(2, "SOUTH"), ("NorthPlayer", "South"))
        for a, b in [(2, "NORTH"), (1, "SOUTH")]:
            with self.assertRaises(ValueError):
                orientation(a, b)
        for k in "ABXY":
            seat = "allied" if k in "AB" else "central"
            self.assertEqual(len(group(scenario({}).starts(k), seat)), 4)
            self.assertEqual(len(group(scenario(CASES["fixed"]).starts(k), seat)), 3)

    def test_negative(self):
        wood, _, town = layers("saddles")
        d = dict(plan("saddles"), prefix=OLD)
        for error, key, k, i, v in [
            ("tracking", "claims", "A", 2, -2160),
            ("grid", "commands", "N", 2, 1920),
            ("overlap", "regions", "B", 1, -280),
            ("band", "exits", 1, 2, -14600),
            ("magnet", "exits", 9, 0, "X"),
            ("seat", "commands", "S", 1, "Faction2"),
        ]:
            bad = deepcopy(d)
            bad[key][k][i] = v
            with self.assertRaisesRegex(ValueError, error):
                layout(bad, Z, wood | town)
        for p in [(-11200, -8560), (4640, -2880), (-1900, -11580)]:
            block = wood | town
            block[pixel(p)[::-1]] = True
            with self.assertRaisesRegex(ValueError, "obstruction"):
                layout(d, Z, block)

    def test_corners(self):
        w = np.zeros((5, 5), "uint8")
        w[1, 1] = w[2, 2] = 1
        for expected in [np.inf, 80]:
            d = np.full(w.shape, np.inf)
            d[1, 1] = 0
            grid_search(self.search, 40, w, d, [12])
            self.assertEqual(d[2, 2], expected)
            w[1, 2] = 1
        mask = np.zeros(Z.shape, bool)
        mask[pixel((0, 40))[::-1]] = True
        self.assertTrue(hit(mask, sample({"a": (0, 0), "b": (40, 40)}, [("a", "b")]))[0])

    def test_no_pad_transit(self):
        w = surface("saddles", {})
        for model in (Grid("saddles", {}, 40, self.search), Grid("saddles", {}, 80, self.search), Mesh("saddles", {})):
            for g in GOALS:
                routes = model.solve(g, 2200, scenario({}).starts())
                self.assertEqual(len(routes), 10)
                for _, path in routes.values():
                    xy = dict(enumerate(path))
                    idx = sample(xy, [(i, i + 1) for i in range(len(path) - 1)])
                    self.assertFalse(hit((w == 0) | (w >= BLOCKED), idx).any())
            self.assertEqual(model.blocked, [])

    def test_transfer(self):
        self.assertEqual(choices(7001, 7000), ["trade", "both", "both"])
        self.assertEqual(choices(8000, 11000), ["neither", "restore", "both"])
        for case in [{}, WITHHELD]:
            for model in (Mesh("saddles", case), Grid("saddles", case, 40, self.search)):
                result = probe(model, scenario(case), 2200)
                if case:
                    self.assertEqual(result["unavailableReserve"], ["g26"])
                    self.assertNotIn("g26", result["costs"])
                    self.assertEqual(set(scenario(case).starts()), set(scenario({}).starts()) - {"e1", "e4"})
                else:
                    self.assertGreater(result["lost"]["X"]["race"][0], result["opening"]["X"][0])
                    self.assertLessEqual(max(a["bypass"]["multiple"] for a in result["attacks"].values()), 1.35)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        Field.tag = sys.argv.pop(1)
    unittest.main()
