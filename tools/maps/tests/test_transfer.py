"""Exact shape translation, independently of centre coverage or pathfinding."""

import os
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools.maps.mapformat import identity, transfer
from tools.maps.mapformat.cpd import Passability
from tools.maps.mapformat.gpd import Navigation
from tools.twwf.tests import registered

from .test_cpd import packed, raster
from .test_gpd import stored
from .test_probes import cli
from .test_ted import _sample


def mesh(**options):
    return Navigation(stored(**options)).meshes[options.get("mesh", 9)]


class Transfer(unittest.TestCase):
    def test_geometry(self):
        base = mesh()
        a = mesh(points=(5, 0, 0, 5, 0, 1, 6, 0, 1))
        b = mesh(points=(6, 0, 3, 5, 0, 2, 5, 0, 3), link=1)
        result = transfer.displacement(base, a, b, 2)
        self.assertEqual(result["vertices"], dict(vale=3, ridge=3, fixed=0, translated=3))
        self.assertEqual(result["triangles"], dict(vale=1, ridge=1, fixed=0, translated=1))
        self.assertEqual(result["shift"], (0, 2))
        self.assertEqual(transfer.displacement(base, a, b, 1)["triangles"]["translated"], 0)
        with self.assertRaisesRegex(ValueError, "different GPD metadata"):
            transfer.displacement(base, mesh(mesh=3), b, 2)
        for index, message in ((18, "tile key"), (23, "tile end")):
            tile = b.slots[1]
            header = list(tile.header)
            header[index] += 1
            changed = replace(b, slots=(None, replace(tile, header=tuple(header))))
            with self.assertRaisesRegex(ValueError, message):
                transfer.displacement(base, a, changed, 2)

    def test_masks(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        pins = {}

        def save(name, data):
            path = root / (transfer.STEM + name)
            path.write_bytes(data)
            path.chmod(0o600)
            pins[path.name] = identity(data)["sha256"]

        base = Passability(packed(raster()))
        start = base.reserve(1, 0, 2, 1)
        end = base.reserve(1, 1, 2, 2)
        save(".ted", _sample())
        for key, data in (("_VALE_CTRL", base.serialize()), ("_VALE_SHARED", start), ("_RIDGE_SHARED", end)):
            save(key + ".gpd", stored())
            save(key + ".cpd", data)
        with (
            patch.object(transfer.edge, "PINS", pins),
            patch.object(transfer.plan, "STEP", 40),
            patch.object(transfer.relief, "height", return_value=np.ones((2, 3), dtype=np.uint8)),
        ):
            (report,) = cli("transfer", root)
            self.assertEqual((report["reserve"], report["common"]), (1, 0))
            self.assertFalse(report["synthetic"]["exact"])
            self.assertEqual(report["meshes"]["9"]["unchanged_occupied"], 1)
            save("_RIDGE_SHARED.cpd", start)
            with self.assertRaisesRegex(ValueError, "different translated reserve"):
                cli("transfer", root)
            save("_VALE_SHARED.cpd", end)
            with self.assertRaisesRegex(ValueError, "out of bounds"):
                cli("transfer", root)
            save("_VALE_SHARED.cpd", start)
            save("_RIDGE_SHARED.cpd", Passability(end).paint(0, 0, 1, 1))
            with self.assertRaisesRegex(ValueError, "different dry base"):
                cli("transfer", root)

    @unittest.skipUnless("TWWF_SLICE_MAPS" in os.environ, "private controls not provisioned")
    def test_native(self):
        (report,) = cli("transfer", os.environ["TWWF_SLICE_MAPS"])
        self.assertEqual(report["synthetic"], dict(exact=True, different={"36": 0, "37": 0, "38": 450471, "39": 0}))
        self.assertEqual(
            (report["world_y"], report["cells_y"], report["reserve"], report["common"]), (11200, 280, 52520, 8320)
        )
        meshes = report["meshes"]
        self.assertEqual(len(meshes), 13)
        self.assertEqual(meshes["0"]["vertices"], dict(vale=112, ridge=108, fixed=6, translated=84))
        self.assertEqual(meshes["0"]["triangles"], dict(vale=212, ridge=206, fixed=8, translated=0))
        for key, mesh_data in meshes.items():
            self.assertEqual(mesh_data["origin"], [-12420, -15500])
            self.assertEqual(mesh_data["pitch"], [1200, 1200])
            self.assertEqual(mesh_data["grid"], [21, 26])
            self.assertEqual(mesh_data["extent"], [24880, 31080])
            self.assertEqual(mesh_data["shift"], [9, 400])
            self.assertFalse(any(frame["outside"] for frame in mesh_data["frames"]))
            self.assertEqual(mesh_data["triangles"]["translated"], 0)
            changed = key not in {"1", "2", "15", "17", "20"}
            self.assertEqual(bool(mesh_data["vertices"]["translated"]), changed)
            self.assertEqual(bool(mesh_data["triangles"]["vale"]), changed)


load_tests = registered(Transfer)
