"""Independent tiny descriptor trees and optional private terrain calibration."""

import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np

from tools.maps.bourlon2.build import earth
from tools.maps.mapformat import identity, ted_container, ted_content
from tools.maps.mapformat.cpd import Passability
from tools.maps.mapformat.design import HIGH, LOW, design, encode
from tools.maps.mapformat.ted import HEIGHT, STEP, Terrain, surface_mismatch
from tools.twwf.tests import registered

from .test_cpd import packed, raster
from .test_mapformat import field, job_scratch, sample
from .test_probes import cli


def _tree(tag, children):
    if isinstance(children, bytes):
        return children, struct.pack("<II", tag, len(children))
    parts = [_tree(t, c) for t, c in children]
    return b"".join(r for r, _ in parts), struct.pack("<II", tag, 0x80000000 + len(parts)) + b"".join(
        t for _, t in parts
    )


def _micro(key, value):
    if isinstance(value, str):
        value = struct.pack("<H", len(value)) + value.encode("ascii")
    elif isinstance(value, float):
        value = struct.pack("<f", value)
    else:
        value = struct.pack("<I", value)
    return bytes([key, len(value)]) + value


COLOUR = bytes(range(24))
BASE, SECOND = 36, 37


def _groups(heights=(1, -2, 3, 4, 5, 6), colour=COLOUR, material=bytes(6), unknown=b"unchanged", **options):
    w, h = options.get("shape", (3, 2))
    size = w * h
    surface, overlay = options.get("surface", 2), options.get("overlay", 2)
    meta = b"".join(_micro(k, v) for k, v in [(0, w), (1, h), (49, 40.0), (4, size), (5, 2)])
    header = b"".join(_micro(k, v) for k, v in enumerate((1, w, h, 40.0, 0.048828125)))
    blocks = [(0, meta)]
    planes = {BASE: heights, **options.get("planes", {})}
    for plane in range(36, 40):
        z = struct.pack(f"<{size}h", *planes[plane]) if plane in planes else bytes(2 * size)
        grids = [(819, header), (820, z), (821, options.get("masks", {}).get(plane, bytes(size)))]
        if plane == BASE:
            grids.extend([(822, colour), (823, material), (824, bytes([2]) * size), (825, bytes(size))])
        if plane == SECOND:
            grids.append((824, bytes([overlay]) * size))
        blocks.append((plane, grids))
    textures = [
        (
            3,
            _micro(12, name)
            + _micro(19, "b")
            + _micro(73, "s")
            + _micro(20, value)
            + options.get("tints", {}).get(name, b""),
        )
        for name, value in (("one", 2), ("two", surface))
    ]
    blocks.extend([(45, [(2, textures)]), (options.get("tag", 999), unknown)])
    blocks.extend(options.get("extras", ()))
    return [
        _tree(0, b"a"),
        _tree(1, [(257, blocks)]),
        _tree(140, [(125, [(126, _micro(3, "example"))])]),
        _tree(7000, []),
        _tree(8000, b""),
    ]


def _sample(**kwargs):
    return ted_container.encode(_groups(**kwargs))


class TerrainTests(unittest.TestCase):
    def test_layers(self):
        data = _sample()
        layer = Terrain(data)
        self.assertEqual(layer.serialize(), data)
        self.assertEqual(layer.heights[36].tolist(), [[1, -2, 3], [4, 5, 6]])
        self.assertEqual(layer.bump(36, 1, 0), _sample(heights=(1, -1, 3, 4, 5, 6)))
        self.assertEqual(layer.tint(2, 1, 9, 8, 7), _sample(colour=bytes(range(20)) + bytes([7, 8, 9, 23])))
        self.assertEqual(layer.names, {"props": ["example"]})
        self.assertEqual(layer.palette[1].diffuse, "two")
        self.assertEqual(layer.serialize(), data)
        with self.assertRaises(ValueError):
            layer.material[0, 0] = 1

    def test_independent_heights(self):
        auxiliary = (6, 5, 4, 3, 2, 1)
        original = _sample(planes={38: auxiliary})
        layer = Terrain(original)
        height = np.array([[-32768, -4.75, -0.9], [1.99, 0, 32767]]) * STEP
        extra = np.zeros((2, 3), dtype=int)
        extra[0, 1] = 1
        edited = layer.with_elevation_grids({36: height, 39: extra})
        self.assertEqual(
            edited, _sample(heights=(-32768, -4, 0, 1, 0, 32767), planes={38: auxiliary, 39: (0, 20, 0, 0, 0, 0)})
        )
        self.assertEqual(layer.serialize(), original)
        for bad in (None, {}, {36.0: height}, {40: height}, {36: None}, {36: height.T}, {37: extra.astype(bool)}):
            with self.assertRaises(ValueError):
                layer.with_elevation_grids(bad)
        for invalid in (np.inf, np.nan, -32769 * STEP, 32768 * STEP):
            with self.assertRaisesRegex(ValueError, "invalid TED elevation grid"):
                layer.with_elevation_grids({36: height, 38: np.full_like(height, invalid)})

    def test_shared_end(self):
        # Play rows [1,7), shifted four: north [5,7) becomes south [1,3).
        def field(level, mask, **options):
            grid = list(range(level, level + 16))
            return Terrain(
                _sample(
                    shape=(2, 8),
                    heights=grid,
                    colour=bytes([mask]) * 64,
                    material=bytes([mask]) * 16,
                    masks={37: bytes([mask]) * 16},
                    planes={38: [-z for z in grid]},
                    **options,
                )
            )

        old = field(8, 1, overlay=7, unknown=b"old")
        new = field(0, 0, unknown=b"new")
        original = new.serialize()
        spec = dict(rim=1, shift=4, resume=6)
        joined = Terrain(new.with_shared_end(old, **spec))
        self.assertEqual(new.serialize(), original)
        for key, layer in joined.layers.items():
            np.testing.assert_array_equal(layer[1:3], old.layers[key][5:7])
            np.testing.assert_array_equal(layer[:1], new.layers[key][:1])
            np.testing.assert_array_equal(layer[6:], new.layers[key][6:])
            if key[1] != HEIGHT:
                np.testing.assert_array_equal(layer[3:], new.layers[key][3:])
        # The two independent adjustments are +16 and -16 at row 2, then 3/4, 2/4 and 1/4.
        self.assertEqual(joined.heights[36][3:6].tolist(), [[18, 19], [16, 17], [14, 15]])
        np.testing.assert_array_equal(joined.heights[36], -joined.heights[38])
        self.assertIn(b"new", joined.groups[1][0])
        self.assertNotIn(b"old", joined.groups[1][0])
        for invalid in [dict(rim=True), dict(rim=-1), dict(shift=6), dict(shift=0), dict(resume=7), dict(resume=3)]:
            with self.assertRaises(ValueError):
                new.with_shared_end(old, **(spec | invalid))
        with self.assertRaisesRegex(ValueError, "palettes"):
            new.with_shared_end(field(0, 0, surface=4), **spec)
        with self.assertRaisesRegex(ValueError, "shapes"):
            new.with_shared_end(Terrain(_sample()), **spec)
        steep = Terrain(
            _sample(shape=(2, 8), heights=[-32000] * 6 + [32000] * 10, colour=bytes(64), material=bytes(16))
        )
        with self.assertRaisesRegex(ValueError, "overflow"):
            steep.with_shared_end(old, **spec)

    def test_texture(self):
        layer = Terrain(_sample())
        self.assertEqual(layer.texture(1, 1, 1), _sample(material=bytes([0, 0, 0, 0, 1, 0])))
        self.assertEqual(layer.texture(1, 1, 0), _sample())
        pixels = np.array([[1, 0, 1], [0, 0, 0]], dtype=np.uint8)
        self.assertEqual(layer.textures(pixels), _sample(material=pixels.tobytes()))
        self.assertEqual(layer.serialize(), _sample())
        for x, y, i in [(1, 2, 1), (-1, 0, 1), (0, 0, -1), (2, 0, 2), (1, 0, True), (1, 0, 1.0)]:
            with self.assertRaises(ValueError):
                layer.texture(x, y, i)
        for bad in [pixels.T, pixels.astype(float), pixels * 2]:
            with self.assertRaises(ValueError):
                layer.textures(bad)
        with self.assertRaisesRegex(ValueError, "different TED surface"):
            Terrain(_sample(surface=5)).texture(1, 1, 1)
        overlay = Terrain(_sample(overlay=0))
        self.assertEqual(surface_mismatch(overlay), {36: 0, 37: 6})
        with self.assertRaisesRegex(ValueError, "ambiguous TED surface"):
            overlay.texture(1, 1, 1)
        self.assertEqual(overlay.textures(overlay.material), _sample(overlay=0))

    def test_private_texture(self):
        if "TWWF_TEXTURE_RUNS" not in os.environ:
            self.skipTest("private W20 texture pair not provisioned")
        root = Path(os.environ["TWWF_TEXTURE_RUNS"])
        control, edit = [root / f"texture-{n}" / "copy" / "V2_BOURLON_01.ted" for n in ("control", "edit")]
        (delta,) = cli("terrain-diff", control, edit)
        self.assertEqual(
            delta["before"],
            dict(bytes=1093182, sha256="bcfeb6dc99c33165b1c193ad4b4f6f8c8499404c0c3cea05a3dbde8aa48f50ed"),
        )
        self.assertEqual(
            delta["after"],
            dict(bytes=1093193, sha256="73019cb3746a8eb9bff4fb85f02eea9b95fd56ae472928d30ea222e540372b58"),
        )
        self.assertEqual(delta["grids"], {"36:823": dict(count=1, bounds=[352, 420, 353, 421], old=[0], new=[17])})
        self.assertEqual(delta["directories"], [])
        self.assertEqual(delta["other"], [])
        layer = Terrain(control.read_bytes())
        self.assertEqual(layer.palette[17].diffuse, "wt_grass_02_d")
        self.assertEqual(layer.texture(352, 420, 17), edit.read_bytes())
        self.assertEqual(Terrain(edit.read_bytes()).texture(352, 420, 0), control.read_bytes())

    def test_guards(self):
        layer = Terrain(_sample())
        for key in [(40, 0, 0), (36.0, 1, 1), (36, -1, 0), (36, 0, 2), (36, 3, 0), (36, True, 0)]:
            with self.assertRaises(ValueError):
                layer.bump(*key)
        with self.assertRaisesRegex(ValueError, "overflow"):
            Terrain(_sample(heights=(32767,) * 6)).bump(36, 0, 0)
        for rgb in [(-1, 0, 0), (0, True, 0), (256, 0, 0)]:
            with self.assertRaises(ValueError):
                layer.tint(0, 0, *rgb)
        for a in [np.zeros((3, 2, 3), dtype=np.uint8), np.zeros((2, 3, 3))]:
            with self.assertRaises(ValueError):
                layer.colour(a)
        for data in [_sample(colour=bytes(23)), _sample(material=bytes([2]) * 6)]:
            with self.assertRaises(ValueError):
                Terrain(data)

    def test_container(self):
        for empty in [[(b"", b"abc")] * 5, [(b"x", b"")] * 5]:
            with self.assertRaisesRegex(ValueError, "empty TED"):
                ted_container.encode(empty)
        data = _sample()
        for offset in (0, 8, 12, 25, 28, 36, -13, -12, -1):
            edited = bytearray(data)
            edited[offset] ^= 1
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                Terrain(bytes(edited))
        for bad in [data[:15], data[:-2], data + b"!"]:
            with self.assertRaises(ValueError):
                Terrain(bad)
        with patch.object(ted_container, "LIMIT", 64), self.assertRaisesRegex(ValueError, "expansion"):
            Terrain(data)

    def test_descriptors(self):
        for part in [
            _tree(99, b""),
            (b"x", b"!"),
            (b"", struct.pack("<II", 0, 1)),
            (b"a", struct.pack("<II", 0, 0)),
            (b"", struct.pack("<II", 0, 0x80000001)),
        ]:
            groups = _groups()
            groups[0] = part
            with self.assertRaises(ValueError):
                Terrain(ted_container.encode(groups))
        for block in [b"!", bytes([1, 3, 4]), bytes([1, 0, 1, 0])]:
            with self.assertRaises(ValueError):
                ted_content.fields(block)

    def test_scene_names(self):
        def decal(block):
            return (15, [(256, [(256, block)])])

        group = [decal(b"\x03\x00mud"), (32, [(33, [(0, [(0, _micro(0, "field"))])])])]
        layer = Terrain(_sample(extras=group))
        self.assertEqual(layer.names["decals"], ["mud"])
        self.assertEqual(layer.names["grass"], ["field"])
        self.assertIsInstance(layer.groups, tuple)
        for item in (decal(b"\x02\x00mud"), (45, [(2, [(3, _micro(12, "missing"))])])):
            with self.assertRaises(ValueError):
                Terrain(_sample(extras=[item]))

    def test_commands(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        folder = root / "out"
        folder.mkdir(mode=0o700)
        before = root / "sample.ted"
        before.write_bytes(_sample())
        (terrain,) = cli("terrain", before)
        self.assertTrue(terrain["roundtrip"])
        self.assertEqual(terrain["surface_mismatch"], {"36": 0, "37": 0})
        self.assertEqual(terrain["palette"][0], dict(diffuse="one", bump="b", specular="s", surface=2))
        with job_scratch(root):
            for verb, args, key in [
                ("bump", [36, 2, 0], "36:820"),
                ("tint", [2, 0, 1, 2, 3], "36:822"),
                ("texture", [2, 0, 1], "36:823"),
            ]:
                after = folder / (verb + ".ted")
                (report,) = cli(verb, before, *args, "--output", after)
                (delta,) = cli("terrain-diff", before, after)
                self.assertEqual(report["after"], delta["after"])
                self.assertEqual(delta["other"], [])
                self.assertEqual(list(delta["grids"]), [key])
                self.assertEqual(delta["grids"][key]["bounds"], [2, 0, 3, 1])
                if verb == "tint":
                    self.assertEqual(delta["grids"][key]["old"], [[8, 9, 10, 11]])
                    self.assertEqual(delta["grids"][key]["new"], [[3, 2, 1, 11]])
        for reason, other in [("dimensions", _sample(shape=(2, 3))), ("layouts", _sample(tag=998))]:
            after.write_bytes(other)
            with self.assertRaisesRegex(ValueError, reason):
                cli("terrain-diff", before, after)
        after.write_bytes(_sample(unknown=b"replaced"))
        (delta,) = cli("terrain-diff", before, after)
        self.assertEqual(delta["other"][0]["tags"], [1, 257, 999])
        self.assertEqual(delta["directories"], [1])
        with self.assertRaisesRegex(ValueError, "expected .ted"):
            cli("bump", before.with_suffix(".sob"), 36, 2, 0)

    def test_registration(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        sob, cpd, ted = (root / ("test." + ext) for ext in ("sob", "cpd", "ted"))
        sob.write_bytes(sample().replace(b">10<", b">40<").replace(b">30<", b">120<").replace(b">20<", b">80<"))
        ted.write_bytes(_sample())

        def elevation(values):
            cpd.write_bytes(packed(raster()[:-30] + b"".join(struct.pack("<Bf", 36, z * STEP) for z in values)))

        elevation([1, 4, -2, 5, 3, 6])
        (report,) = cli("registration", sob, cpd, ted)
        self.assertEqual(report["deltas"]["36"]["offsets"], [[6, 6, 6], [6, 0, 6], [6, 6, 6]])
        self.assertEqual(report["deltas"]["37"]["unequal"], 6)
        self.assertEqual(report["blank"], {"count": 0})
        elevation([1, 4, float("inf"), 5, 3, 6])
        with self.assertRaisesRegex(ValueError, "invalid CPD elevation"):
            cli("registration", sob, cpd, ted)

    def test_ownership(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        sob, cpd, ted = (root / ("test." + ext) for ext in ("sob", "cpd", "ted"))
        declarations = "".join(
            '<Chunk Name="TERRAIN_REGION_INSTANCE_CHUNK"><Chunk Name="TERRAIN_REGION_INSTANCE_NAME">'
            f"<String>Capturable_Region_{i}</String></Chunk>"
            f"{field('TERRAIN_REGION_INSTANCE_BITINDEX_MC', i)}</Chunk>"
            for i in (0, 1)
        )
        source = sample().replace(b">10<", b">40<").replace(b">30<", b">120<").replace(b">20<", b">80<")
        sob.write_bytes(source.replace(b"</ChunkFile>", declarations.encode() + b"</ChunkFile>"))
        ted.write_bytes(_sample())
        first = Passability(packed(raster())).reserve(1, 1, 2, 2)
        cpd.write_bytes(Passability(first).reserve(2, 0, 3, 1))
        (report,) = cli("registration", sob, cpd, ted)
        self.assertEqual(report["ambiguous"], dict(count=1, bounds=[1, 1, 2, 2], world=[-20, 0, 20, 40]))
        self.assertEqual(report["blank"], dict(count=1, bounds=[2, 0, 3, 1], world=[20, -40, 60, 0]))
        self.assertEqual(report["axes"], [[[0, 1], [3, 1], [0, 1]], [[0, 1], [3, 1]]])
        (z,) = cli("zones", sob, cpd)
        ring = z["ring"]
        self.assertEqual(ring["footprint"], dict(count=2, bounds=[1, 0, 3, 2], world=[-20, -40, 60, 40]))
        for i in (0, 1):
            self.assertEqual(ring["regions"][f"Capturable_Region_{i}"]["reserve"], report["ambiguous"])

    def test_private_skirmish(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        root = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap/Data/Art/Maps"
        (source,) = root.glob("*.ted")
        data = source.read_bytes()
        self.assertEqual(
            identity(data),
            dict(bytes=903234, sha256="2d50b25d44329344d404a2ca8cae2299c0523349cd8e64a5d53fcf6bd4dad49f"),
        )
        layer = Terrain(data)
        self.assertEqual(layer.serialize(), data)
        self.assertEqual(layer.shape, (838, 683))
        self.assertEqual(len(layer.palette), 96)
        self.assertEqual(len(layer.names["props"]), 54)
        self.assertEqual(
            identity(layer.bump(36, 341, 419)),
            dict(bytes=903235, sha256="687f4ec125be9de66f588fca8da9fb7aab7d44a641a9fa2c26556a52dcf76499"),
        )
        self.assertEqual(
            identity(layer.tint(341, 419, 64, 128, 192)),
            dict(bytes=903231, sha256="6be31e43a16b889c4e464a7b2594b704d0b958fff2d052acd515832a7fc3c625"),
        )

    def test_private_import(self):
        if "TWWF_BOURLON_TED" not in os.environ:
            self.skipTest("private W20 checkpoint not provisioned")

        data = Path(os.environ["TWWF_BOURLON_TED"]).read_bytes()
        self.assertEqual(
            identity(data),
            dict(bytes=1093182, sha256="bcfeb6dc99c33165b1c193ad4b4f6f8c8499404c0c3cea05a3dbde8aa48f50ed"),
        )
        layer = Terrain(data)
        z = encode(design("cambrai").relief()).astype(float) * (HIGH - LOW) / 255 + LOW
        for plane in (36, 37, 39):
            np.testing.assert_array_equal(layer.heights[plane], (z[::-1] / STEP).astype("<i2"))
        self.assertFalse(np.array_equal(layer.heights[36], layer.heights[38]))
        rgb = np.asarray(earth())[::-1]
        np.testing.assert_array_equal(layer.bgra[:, :, 2::-1], rgb)
        self.assertEqual(layer.colour(rgb), data)
        file = Path(os.environ["TWWF_BOURLON_TED"])
        (sob,) = (file.parent / "ServerObjects").glob("*SHARED.sob")
        (cpd,) = (file.parent / "Passability").glob("*SHARED.cpd")
        (record,) = cli("registration", sob, cpd, file)
        self.assertEqual(record["deltas"]["36"]["unequal"], 0)
        self.assertEqual(record["ambiguous"]["count"], 2055)
        self.assertEqual(record["blank"]["count"], 1320)
        (result,) = cli("zones", sob, cpd)
        self.assertEqual(result["ring"]["footprint"]["bounds"], [30, 31, 653, 808])
        self.assertEqual(len(result["points"]), 10)
        for point in result["points"]:
            self.assertEqual(point["primary"][1:3], [0, 2])
            self.assertEqual(len(point["regions"]), 1)


load_tests = registered(TerrainTests)
