"""Cross-field controls: asymmetric grids, byte preservation and native mesh comparisons."""

import json
import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools.maps import mapio
from tools.maps.mapformat import elevation, identity
from tools.maps.mapformat.cpd import Passability
from tools.maps.mapformat.ted import HEIGHT, Terrain
from tools.twwf.tests import registered
from tools.twwf.validation import unique

from .test_cpd import packed, raster
from .test_gpd import stored
from .test_probes import cli
from .test_ted import _sample


def _cpd(values):
    raw = raster()
    # Secondary prefix deliberately varies and must survive replacement.
    suffix = b"".join(struct.pack("<Bf", 5 * i, value) for i, value in enumerate(values))
    return packed(raw[:-30] + suffix)


def _inputs():
    data = {mapio.STEM + ".ted": _sample(), elevation.STEM + ".ted": _sample(heights=(1, 2, 3, 4, 5, 6))}
    left = _cpd([n * 0.048828125 for n in (1, 4, -2, 5, 3, 6)])
    right = _cpd([n * 0.048828125 for n in (1, 4, 2, 5, 3, 6)])
    for layer in ("ALLIED_CTRL", "SHARED"):
        stem = mapio.STEM + "_" + layer
        data[stem + ".cpd"] = left
        data[stem + ".gpd"] = stored()
    for visit in ("RIDGE", "VALE"):
        prefix = elevation.STEM + "_" + visit
        data[prefix + "_CTRL.cpd"] = right
        data[prefix + "_CTRL.gpd"] = stored(link=1)
        data[prefix + "_SHARED.cpd"] = Passability(right).reserve(0, 0, 1, 1)
        data[prefix + "_SHARED.gpd"] = stored(points=(4, -2, 0, 4, 0, 4, 8, 5, 4))
    return data


class Elevations(unittest.TestCase):
    def test_campaign_recipe(self):
        folder = mapio.ROOT / "maps" / mapio.MODEL["route"]
        doc = json.loads((folder / "campaign.json").read_bytes(), object_pairs_hook=unique)
        pins = doc.pop("pins")
        self.assertEqual(doc, dict(rim=31, shift=480, resume=469))
        self.assertTrue(all(type(v) is int for v in doc.values()))
        self.assertEqual(pins.keys(), {"opening.ted", "next.ted", "CTRL.cpd", "SHARED.cpd"})
        self.assertEqual(len(set(pins.values())), len(pins))
        for pin in pins.values():
            self.assertRegex(pin, r"^[0-9a-f]{64}\Z")
        reference = json.loads((folder / "route.json").read_bytes(), object_pairs_hook=unique)["pins"]
        stem = mapio.MODEL["files"][mapio.MODEL["route"]]
        for key in ("CTRL.cpd", "SHARED.cpd"):
            self.assertEqual(reference[stem + "_" + key], pins[key])

    def test_shared_ground(self):
        # One shared row, one corrected row and two untouched rows on an asymmetric grid.
        shape = (2, 4)
        source = _sample(shape=shape, heights=range(8, 16), colour=bytes(32), material=bytes(8))
        target = _sample(shape=shape, heights=range(8), colour=bytes(32), material=bytes(8))
        raw = bytearray(raster()[:48])
        struct.pack_into("<I", raw, 20, 4)
        struct.pack_into("<I", raw, 28, 2)
        primary = struct.pack("<II", 4, 72) + bytes(72)
        secondary = struct.pack("<II", 3, 40) + bytes(40)
        plain = packed(bytes(raw) + primary + secondary)
        reserved = Passability(plain).reserve(1, 0, 2, 3)
        parts = {"opening.ted": source, "next.ted": target, "CTRL.cpd": plain, "SHARED.cpd": reserved}
        recipe = dict(pins={key: identity(data)["sha256"] for key, data in parts.items()}, rim=0, shift=3, resume=2)
        result = elevation.shared_ground(json.dumps(recipe), parts)
        self.assertEqual(result.keys(), {"next.ted", "CTRL.cpd", "SHARED.cpd"})
        expected = [[14, 15], [9, 10], [4, 5], [6, 7]]
        np.testing.assert_array_equal(Terrain(result["next.ted"]).heights[36], expected)
        for key in ("CTRL.cpd", "SHARED.cpd"):
            grid = Passability(result[key])
            np.testing.assert_array_equal(grid.primary, Passability(parts[key]).primary)
            np.testing.assert_array_equal(grid.elevations, np.array(expected) * 0.048828125)
        for bad in [
            parts | {"next.ted": None},
            parts | {"CTRL.cpd": bytearray(plain)},
            parts | {"next.ted": source},
            parts | {"CTRL.cpd": reserved},
            parts | {"mesh": b""},
            {},
        ]:
            with self.assertRaisesRegex(ValueError, "ground"):
                elevation.shared_ground(json.dumps(recipe), bad)
        for bad in [{}, recipe | {"shift": True}, recipe | {"allow_build": True}]:
            with self.assertRaises(ValueError):
                elevation.shared_ground(json.dumps(bad), parts)
        with self.assertRaisesRegex(ValueError, "duplicate key"):
            elevation.shared_ground('{"rim":0,"rim":1}', parts)

    def test_secondary(self):
        data = packed(raster())
        plane = Passability(data)
        z = np.array([[0.0, 1, -2], [-0.0, 3.5, 0.25]], dtype="<f4")
        self.assertEqual(plane.with_elevations(z), _cpd([0.0, -0.0, 1, 3.5, -2, 0.25]))
        self.assertEqual(plane.serialize(), data)
        with self.assertRaises(ValueError):
            plane.elevations[0, 0] = 2.0
        for invalid in [None, z.T, z.astype(float), np.full_like(z, np.nan), np.full_like(z, np.inf)]:
            with self.assertRaisesRegex(ValueError, "invalid CPD elevation grid"):
                plane.with_elevations(invalid)

    def test_synthetic(self):
        data = _inputs()
        root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        checkpoint, pins = {}, {}
        for name, raw in data.items():
            path = root / name
            path.write_bytes(raw)
            path.chmod(0o600)
            pin = identity(raw)["sha256"]
            if name.startswith(mapio.STEM):
                checkpoint[path] = pin
            else:
                pins[name] = pin

        def paint(grid, _bounds):
            return Passability(grid).reserve(0, 0, 1, 1)

        with (
            patch.object(mapio, "checkpoint", return_value=checkpoint),
            patch.object(elevation.edge, "PINS", pins),
            patch.object(elevation.reserve, "band", side_effect=paint),
        ):
            (report,) = cli("elevation", root, root)
            self.assertEqual(report["height_changes"], 1)
            self.assertTrue(all(v["exact"] for v in report["layers"].values()))
            for visit, v in report["visits"].items():
                self.assertEqual(v["dry_nonlink"], {})
                self.assertEqual(v["reserve_nonlink"]["9"]["nonlink"], 1)
                self.assertTrue(all(v[k] for k in ("band", "w20_band", "to_w20", "from_w20")))
                key = elevation.STEM + "_" + visit + "_SHARED"
                self.assertEqual(report["layers"][key]["vertical"]["vertex_range"], [-2, 5])
            pins[elevation.STEM + ".ted"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "wrong elevation input"):
                cli("elevation", root, root)

    def test_candidate(self):
        data = _inputs()
        planes = {p: (0, p, 0, -p, 0, 2 * p) for p in (37, 38, 39)}
        donor = _sample(heights=(7, 2, 3, 4, 5, 6), planes=planes, colour=bytes(24), unknown=b"donor only")
        data[mapio.STEM + ".ted"] = donor
        cpd = _cpd([n * 0.048828125 for n in (7, 4, 2, 5, 3, 6)])
        data[mapio.STEM + "_ALLIED_CTRL.cpd"] = cpd
        trial = "V2_ELEVATION_VALE"
        prefix = trial + "_SRC_SHARED"
        expected = {
            trial + ".ted": _sample(heights=(7, 2, 3, 4, 5, 6), planes=planes),
            prefix + ".cpd": Passability(cpd).reserve(0, 0, 1, 1),
            prefix + ".sob": b"original refs",
            prefix + ".gpd": stored(),
        }
        root = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        pins = {k: identity(v)["sha256"] for k, v in expected.items()}
        original = {}
        for ext in (".sob", ".gpd"):
            path = root / (elevation.STEM + "_VALE_SRC_SHARED" + ext)
            path.write_bytes(expected[prefix + ext])
            path.chmod(0o600)
            original[ext] = pins[prefix + ext]
        before = set(root.iterdir())
        with (
            patch.object(elevation, "_inputs", return_value=data),
            patch.object(elevation, "PINS", pins),
            patch.object(elevation, "ORIGINAL", original),
            patch.object(elevation.reserve, "band", return_value=expected[prefix + ".cpd"]) as paint,
        ):
            self.assertEqual(elevation.candidate(root, root), expected)
            self.assertEqual(set(root.iterdir()), before)
            self.assertEqual(
                cli("elevation", root, root, "--candidate"), [{k: identity(v) for k, v in expected.items()}]
            )
            for changed in [{}, {**expected, "extra": b""}, {**expected, prefix + ".sob": b"changed"}]:
                with self.assertRaisesRegex(ValueError, "VALE"):
                    elevation.verify(changed)
            paint.return_value = cpd
            with self.assertRaisesRegex(ValueError, "different VALE dry mask"):
                elevation.candidate(root, root)
            data[mapio.STEM + ".ted"] = _sample()
            with self.assertRaisesRegex(ValueError, "wet elevation donor"):
                elevation.candidate(root, root)
            original[".gpd"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "wrong elevation input"):
                elevation.candidate(root, root)
        with self.assertRaisesRegex(ValueError, "different TED shapes"):
            Terrain(donor).with_heights(Terrain(_sample(shape=(2, 3))))

    @unittest.skipUnless(
        {"TWWF_SLICE_MAPS", "TWWF_W20_CHECKPOINT"} <= os.environ.keys(), "private controls not provisioned"
    )
    def test_native(self):
        (report,) = cli("elevation", os.environ["TWWF_SLICE_MAPS"], os.environ["TWWF_W20_CHECKPOINT"])
        self.assertEqual(len(report["layers"]), 6)
        self.assertEqual(report["height_changes"], 569571)
        self.assertEqual(report["ridge_to_vale_primary"], [0, 0, 88400, 0, 0, 0, 0, 0, 0])
        self.assertEqual(set(report["ridge_to_vale_nonlink"]), {"0", "3", "13", "14", "16", "18", "19", "21"})
        for visit in report["visits"].values():
            self.assertFalse(visit["dry_nonlink"])
            self.assertTrue(all(visit[k] for k in ("band", "w20_band", "to_w20", "from_w20")))
        for layer in report["layers"].values():
            self.assertEqual(layer["unequal"], 0)
            self.assertTrue(layer["exact"])
            vertical = layer["vertical"]
            self.assertEqual(vertical["meshes"], 13)
            for key in ("vertex_range", "tile_range", "meta_range"):
                self.assertEqual(vertical[key], [0, 0])
            self.assertEqual((vertical["extra_vertices"], vertical["connections"]), (0, 0))
        root = Path(os.environ["TWWF_SLICE_MAPS"])
        checkpoint = Path(os.environ["TWWF_W20_CHECKPOINT"])
        parts = elevation.candidate(root, checkpoint)
        self.assertEqual(report["visits"]["VALE"]["candidate"], identity(parts["V2_ELEVATION_VALE_SRC_SHARED.cpd"]))
        original = Terrain((root / "V2_THIONVILLE.ted").read_bytes())
        donor = Terrain((checkpoint / "Data/Art/Maps/V2_BOURLON_01.ted").read_bytes())
        trial = Terrain(parts["V2_ELEVATION_VALE.ted"])
        for key, layer_grid in trial.layers.items():
            reference = donor if key[1] == HEIGHT else original
            np.testing.assert_array_equal(layer_grid, reference.layers[key])


load_tests = registered(Elevations)
