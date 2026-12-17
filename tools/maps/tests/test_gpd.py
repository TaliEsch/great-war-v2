"""GPD flag, structure and controlled navigation comparisons without game content."""

import os
import struct
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.maps import mapio
from tools.maps.mapformat import ch, identity
from tools.maps.mapformat.cpd import Passability
from tools.maps.mapformat.gpd import Navigation
from tools.maps.skirmish import MAGNET
from tools.twwf.tests import registered

from .test_cpd import packed, raster
from .test_mapformat import sample
from .test_probes import cli


def fixture(flag=1, link=0, vertex=2, empty=False, **options):
    mesh = options.get("mesh", 9)
    points = options.get("points")
    meta = struct.pack("<HIH3fH3fHfHfHB", 1045, mesh, 3095, 0, 0, 0, 3096, 8, 0, 4, 1049, 4, 1050, 4, 283, 1)
    header = struct.pack(
        "<15I10f", 0x444E4156, 7, 1, 0, 0, 0, 1, 3, 1, 1, 0, 1, 2, 0, 1, 2, 3, 2, 4, 0, 0, 8, 0, 4, 0.025
    )
    vertices = struct.pack("<9f", *(points or (4, 0, 0, 4, 0, 4, 8, 0, 4)))
    polygon = struct.pack("<I7HBBII", link, 0, 1, vertex, 0, 0, 0, flag, 3, 63, 5, 12)
    tile = header + vertices + polygon + bytes([link]) * 12 + bytes(range(48))
    body = struct.pack("<HI", 0x41D, 0) + struct.pack("<HI", 0x41D, 0 if empty else len(tile))
    if not empty:
        body += tile
    return struct.pack("<II", 22, len(meta)) + meta + struct.pack("<II", 28, len(body)) + body


def stored(**kwargs):
    return ch.encode(fixture(**kwargs), ch.STORED)


class Meshes(unittest.TestCase):
    def test_private_skirmish(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        root = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap/Data/Art/Maps"
        (source,) = (root / "Passability").glob("*_SHARED.gpd")
        data = source.read_bytes()
        self.assertEqual(
            identity(data),
            dict(bytes=3404797, sha256="59817aad6923c37c2a4415638d9b5d45dea8a75a58f9450871bda3278cd04b16"),
        )
        layer = Navigation(data)
        self.assertEqual(len(layer.meshes), 13)
        self.assertEqual({len(mesh.slots) for mesh in layer.meshes.values()}, {546})
        self.assertEqual(layer.serialize(), data)
        changed = layer.clear(0, (0, 0, 0), 0)
        self.assertEqual(
            identity(changed),
            dict(bytes=len(data), sha256="2ecc10352e5935f1f7e4a6cba9ef6795b9ba63b86cb1dfc9db33402fa0f808ed"),
        )
        self.assertEqual(sum(a != b for a, b in zip(data[12:], changed[12:], strict=True)), 1)
        (report,) = cli("zones", root / "ServerObjects" / source.with_suffix(".sob").name, source.with_suffix(".cpd"))
        self.assertEqual(len(report["points"]), 10)
        self.assertEqual(report["lanes"][2]["2"], 65121)
        for point in report["points"]:
            self.assertEqual(point["primary"][:3], [35, 0, 2])
            self.assertTrue(point["regions"])

    def test_triangle(self):
        layer = Navigation(stored())
        self.assertEqual(layer.serialize(), stored())
        self.assertEqual(layer.clear(9, (1, 0, 0), 0), stored(flag=0))
        self.assertEqual(layer.serialize(), stored())
        for args in [(0, (1, 0, 0), 0), (9, (0, 0, 0), 0), (9, (1, 0, 0), -1), (9, (1, 0, 0), True)]:
            with self.assertRaises(ValueError):
                layer.clear(*args)
        for key in (1, [1, 0, 0], (1, 0), (True, 0, 0)):
            with self.assertRaisesRegex(ValueError, "invalid tile key"):
                layer.clear(9, key, 0)
        with self.assertRaisesRegex(ValueError, "expected flag"):
            Navigation(stored(flag=0)).clear(9, (1, 0, 0), 0)

    def test_bad_mesh(self):
        body = fixture()
        for raw in (body * 2, body[:-1], body + b"!", fixture(vertex=3)):
            with self.assertRaises(ValueError):
                Navigation(ch.encode(raw, ch.STORED))
        for offset in (0, 8, 14, 57, 65, 71, 73, 77, 81, 85, 101):
            damaged = bytearray(body)
            damaged[offset] ^= 64
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                Navigation(ch.encode(bytes(damaged), ch.STORED))
        with self.assertRaisesRegex(ValueError, "checksum"):
            Navigation(stored()[:-1] + b"!")

    def test_commands(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        before, after = root / "input.gpd", root / "diff.gpd"
        with self.assertRaisesRegex(ValueError, "expected .gpd"):
            cli("unflag", before.with_suffix(".sob"), 9, 1, 0, 0, 0)
        before.write_bytes(stored())
        after.write_bytes(stored(mesh=10))
        with self.assertRaisesRegex(ValueError, "different GPD mesh sets"):
            cli("mesh-diff", before, after)
        self.assertEqual(cli("gpd", before)[0]["meshes"]["9"]["occupied"], 1)
        folder = root / "scratch"
        folder.mkdir(mode=0o700)
        with patch.object(mapio, "DROPS", root):
            (record,) = cli("unflag", before, 9, 1, 0, 0, 0, "--output", folder / "edited.gpd")
        self.assertEqual(record["after"], identity(stored(flag=0)))
        for kwargs, changes, nonlink in [
            ({"link": 1}, {"links": 1, "first_link": 1}, []),
            ({"flag": 0}, {"polygons": 1}, [[1, 0, 0]]),
        ]:
            after.write_bytes(stored(**kwargs))
            mesh = cli("mesh-diff", before, after)[0]["meshes"]["9"]
            self.assertEqual(mesh["counts"], changes)
            self.assertEqual(mesh["nonlink"], nonlink)
        after.write_bytes(stored(empty=True))
        self.assertEqual(cli("mesh-diff", before, after)[0]["meshes"]["9"]["removed"], [[1, 0, 0]])

    def test_occupancy(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        a, b, c, d = (root / name for name in ("a.cpd", "a.gpd", "b.cpd", "b.gpd"))
        a.write_bytes(packed(raster()))
        c.write_bytes(Passability(a.read_bytes()).reserve(2, 0, 3, 1))
        # Centres (-40,0,40) x (-20,20). Include both vertices and shared edges.
        corners = ((-40, 0, -20), (-40, 0, 20), (40, 0, -20))
        points = sum(corners, ())
        b.write_bytes(stored(points=points))
        d.write_bytes(stored(empty=True))
        (report,) = cli("occupancy", c, d, "--before", a, b)
        self.assertEqual(report["changed"], 1)
        mesh = report["meshes"]["9"]
        self.assertEqual(mesh["overlap"], {"0": [0, 5], "512": [0, 1]})
        self.assertEqual(
            mesh["transition"],
            dict(lost=4, gained=0, before_inside=1, after_inside=0, lost_outside=3, gained_outside=0),
        )
        (reverse,) = cli("occupancy", a, b, "--before", c, d)
        full = reverse["meshes"]["9"]
        self.assertEqual(full["transition"]["gained_outside"], 3)
        self.assertEqual(full["overlap"], {"0": [4, 6]})
        d.write_bytes(stored(points=sum(reversed(corners), ())))
        self.assertEqual(cli("occupancy", a, d)[0]["meshes"]["9"]["digest"], full["digest"])
        d.write_bytes(stored(points=points, link=1))
        (match,) = cli("occupancy", a, d, "--reference", a, b)
        self.assertEqual(match["reference"]["gpd"], identity(b.read_bytes()))
        with self.assertRaisesRegex(ValueError, "reference CPD"):
            cli("occupancy", c, d, "--reference", a, b)
        for kwargs in ({"empty": True}, {"flag": 0, "points": points}, {"points": sum(reversed(corners), ())}):
            d.write_bytes(stored(**kwargs))
            with self.assertRaisesRegex(ValueError, "non-link"):
                cli("occupancy", a, d, "--reference", a, b)
        d.write_bytes(stored(vertex=1))
        with self.assertRaisesRegex(ValueError, "degenerate"):
            cli("occupancy", a, d)

    def test_incompatible_pairs(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        cpd, gpd, other = (root / name for name in ("a.cpd", "a.gpd", "other.gpd"))
        cpd.write_bytes(packed(raster()))
        gpd.write_bytes(stored())
        other.write_bytes(stored(mesh=10))
        with self.assertRaisesRegex(ValueError, "different GPD mesh sets"):
            cli("occupancy", cpd, gpd, "--before", cpd, other)
        shifted = bytearray(fixture())
        for value in (1.0, -0.0):
            struct.pack_into("<f", shifted, 16, value)  # first origin component
            other.write_bytes(ch.encode(bytes(shifted), ch.STORED))
            self.assertTrue(cli("mesh-diff", gpd, other)[0]["meshes"]["9"]["metadata"])
            with self.assertRaisesRegex(ValueError, "different GPD metadata"):
                cli("occupancy", cpd, gpd, "--reference", cpd, other)
        header = bytearray(fixture())
        struct.pack_into("<f", header, 77 + 19 * 4, -0.0)  # second component of tile minimum
        other.write_bytes(ch.encode(bytes(header), ch.STORED))
        self.assertEqual(cli("mesh-diff", gpd, other)[0]["meshes"]["9"]["counts"], {"header": 1})
        swapped = bytearray(raster())
        struct.pack_into("<I", swapped, 20, 3)
        struct.pack_into("<I", swapped, 28, 2)
        other_cpd = other.with_suffix(".cpd")
        other_cpd.write_bytes(packed(swapped))
        with self.assertRaisesRegex(ValueError, "different CPD shapes"):
            cli("occupancy", cpd, gpd, "--before", other_cpd, gpd)

    def test_placement(self):
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        sob, cpd = root / "a.sob", root / "a.cpd"
        sob.write_bytes(sample().replace(b"Example", MAGNET.encode(), 1))
        cpd.write_bytes(packed(raster()))
        with self.assertRaisesRegex(ValueError, "grid mismatch"):
            cli("zones", sob, cpd)
        sob.write_bytes(sob.read_bytes().replace(b">10<", b">40<").replace(b">30<", b">120<").replace(b">20<", b">80<"))
        (record,) = cli("zones", sob, cpd)
        self.assertEqual(record["points"][0]["cell"], [1, 1])
        self.assertEqual(record["points"][0]["regions"], ["Example"])
        self.assertEqual(record["points"][0]["primary"][0], 3)
        sob.write_bytes(sob.read_bytes().replace(b"1  2  3", b"100  2  3", 1))
        with self.assertRaisesRegex(ValueError, "magnet outside grid"):
            cli("zones", sob, cpd)


load_tests = registered(Meshes)
