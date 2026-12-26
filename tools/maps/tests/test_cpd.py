"""Synthetic CPD geometry, record preservation and integrity."""

import os
import struct
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

from tools.maps.mapformat import calibration, ch, cpd, files, identity, integrity
from tools.maps.mapformat.cpd import META, Passability
from tools.twwf.tests import registered

from .test_probes import cli


def raster():
    header = struct.pack("<9IfIf", 0, 0x80000003, 1, 32, 0x22050033, 2, 0x22050133, 3, 0x24050233, 40, 0x24050333, 40)
    primary = b"".join(bytes([i, 0]) + bytes(range(7)) for i in range(6))
    return header + struct.pack("<II", 4, 54) + primary + struct.pack("<II", 3, 30) + bytes(range(30))


def packed(raw):
    return wrapped(zlib.compress(raw))


def wrapped(body):
    directory = struct.pack("<4I", 8, len(body), 0, 0)
    return struct.pack("<III", 0x01024843, 0xFFFFFF21, zlib.crc32(body + directory)) + directory + bytes(8) + body


class Movement(unittest.TestCase):
    def test_single_cell(self):
        raw = raster()
        layer = Passability(packed(raw))
        self.assertEqual(layer.movement.shape, (3, 2))
        self.assertEqual(layer.paint(2, 0, 3, 1), packed(raw[:93] + b"\x04" + raw[94:]))
        self.assertEqual(layer.serialize(), packed(raw))
        with self.assertRaises(ValueError):
            layer.movement[1, 1] = 4

    def test_reserve(self):
        raw = raster()
        layer = Passability(packed(raw))
        changed = layer.reserve(2, 0, 3, 1)
        self.assertEqual(changed, packed(raw[:94] + b"\x02" + raw[95:]))
        self.assertEqual(layer.serialize(), packed(raw))
        for data in (changed, layer.paint(2, 0, 3, 1)):
            with self.assertRaises(ValueError):
                Passability(data).reserve(1, 0, 3, 2)

    def test_shorter_rear(self):
        def template(borders):
            records = b"".join(bytes([i, v, 0, 0, 1, 2, 3, 4, 5]) for i, v in enumerate(borders))
            primary = struct.pack("<II", 4, len(records)) + records
            secondary = struct.pack("<II", 3, 90) + bytes(range(90))
            return Passability(packed(cpd._metadata(3, 6) + primary + secondary))

        wall = [8] * 6
        layer = template([*wall, 8, 0, 0, 4, 0, 0, *wall])
        expected = template([*wall, 8, 8, 0, 4, 0, 8, *wall])
        self.assertEqual(layer.shorter_rear(40), expected.serialize())
        for top in (0, 39, 80, 120):
            with self.assertRaises(ValueError):
                layer.shorter_rear(top)
        for bad in (wall, [8, 8, 0, 0, 0, 0], [8, 0, 0, 8, 0, 0]):
            with self.assertRaises(ValueError):
                template(wall + bad + wall).shorter_rear(40)

    def test_private_reserve(self):
        if "TWWF_RESERVE_RUNS" not in os.environ:
            self.skipTest("private matched editor saves not provisioned")
        root = Path(os.environ["TWWF_RESERVE_RUNS"])
        a, b = [(root / f"reserve-{name}" / "copy" / calibration.SHARED).read_bytes() for name in ("control", "edit")]
        self.assertEqual(
            identity(a), dict(bytes=50677, sha256="8a8b82663b9f89cbeff7fbcb4d7f6e0be972b5c06562a6154be41360e5bb01d1")
        )
        self.assertEqual(
            identity(b), dict(bytes=50942, sha256="a7683159924ed46b802a0fbf11747b526be86ca198aca7f92c5418dbd7e064a8")
        )
        self.assertEqual(Passability(a).reserve(273, 459, 311, 512), b)

    def test_rectangle(self):
        layer = Passability(Passability(packed(raster())).paint(1, 0, 3, 2))
        self.assertEqual(layer.movement.tolist(), [[0, 0], [4, 4], [4, 4]])
        for bounds in [(0, 0, 2, 1), (-1, 0, 1, 1), (0, 0, 4, 1), (0, 1, 1, 1), (False, 0, 1, 1)]:
            with self.assertRaises(ValueError):
                layer.paint(*bounds)

    def test_wrong_format(self):
        raw = raster()
        for offset in (0, 20, 28, 36, 48, 52, 110, 114):
            bad = bytearray(raw)
            bad[offset] ^= 1
            with self.assertRaises(ValueError):
                Passability(packed(bad))
        data = packed(raw)
        for bad in (
            data[:-1],
            data + b"!",
            data[:8] + bytes(4) + data[12:],
            ch.encode(raw, ch.STORED),
            packed(raw[:-1]),
        ):
            with self.assertRaises(ValueError):
                Passability(bad)

    def test_private_cpd(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        paths = list(files([Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap"], {".cpd"}))
        self.assertEqual(len(paths), 2)
        for path in paths:
            data = path.read_bytes()
            layer = Passability(data)
            self.assertEqual(layer.serialize(), data)
            if path.name.endswith("_SHARED.cpd"):
                self.assertEqual(
                    identity(data)["sha256"], "28ed26316f51055226a7a0898854563647d56f99a78bda5e5df3040b52e31118"
                )
                # Pick a cell sampled by an overview pixel centre under nearest-neighbour scaling.
                left, top, right, bottom = calibration.mapio.MODEL["movement"]
                x = int(124.5 * layer.movement.shape[0] / (right - left))
                y = int(211.5 * layer.movement.shape[1] / (bottom - top))
                self.assertEqual((x, y), (272, 460))
                changed = layer.paint(x, y, x + 1, y + 1)
                self.assertEqual(
                    identity(changed)["sha256"], "acb7ee7c3ea23362e84464104c10d4bff1b6bb84c699d9f781c54f43079a8804"
                )

    def test_container_modes(self):
        raw = raster()
        self.assertEqual(ch.decode(ch.encode(raw, ch.STORED), ch.STORED), raw)
        stream = zlib.compressobj()
        partial = stream.compress(raw) + stream.flush(zlib.Z_SYNC_FLUSH)
        for part in [partial, zlib.compress(raw, 1)]:
            with self.assertRaisesRegex(ValueError, "noncanonical"):
                ch.decode(wrapped(part), ch.PACKED)


class Commands(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.source = self.root / "sample.CPD"
        self.source.write_bytes(packed(raster()))

    def test_paint(self):
        (record,) = cli("cpd", self.root)
        self.assertTrue(record["roundtrip"])
        self.assertEqual(record["shape"], [3, 2])
        self.assertEqual(record["movement"], {"0": 6})
        folder = self.root / "output"
        folder.mkdir(mode=0o700)
        target = folder / "edited.cpd"
        with patch.object(calibration.mapio, "DROPS", self.root):
            (report,) = cli("paint", self.source, 2, 0, 3, 1, "--output", target)
        self.assertEqual(report["after"], identity(target.read_bytes()))
        self.assertEqual(cli("cpd", target)[0]["movement"], {"0": 5, "4": 1})
        other = self.source.with_suffix(".sob")
        for args in [("paint", other, 2, 0, 3, 1), ("calibrate", other)]:
            with self.assertRaisesRegex(ValueError, "expected .cpd"):
                cli(*args)

    def test_reserve_command(self):
        folder = self.root / "reserve"
        folder.mkdir(mode=0o700)
        target = folder / "edited.cpd"
        with patch.object(calibration.mapio, "DROPS", self.root):
            (result,) = cli("reserve", self.source, 1, 0, 3, 2, "--output", target)
        (delta,) = cli("cpd-diff", self.source, target)
        self.assertEqual(result["after"], delta["after"])
        self.assertEqual(
            delta["changes"], [dict(section="primary", lane=2, bounds=[1, 0, 3, 2], count=4, old=[0], new=[2])]
        )

    def test_record_comparison(self):
        target = self.root / "other.cpd"
        self.assertEqual(calibration.compare_records(self.source, self.source)["changes"], [])
        raw = raster()
        target.write_bytes(packed(raw[:-1] + b"\xff"))
        self.assertEqual(
            calibration.compare_records(self.source, target)["changes"],
            [dict(section="secondary", lane=4, count=1, bounds=[2, 1, 3, 2], old=[29], new=[255])],
        )
        # Swap row and column counts, keeping the same record count.
        target.write_bytes(packed(raw[:20] + raw[28:32] + raw[24:28] + raw[20:24] + raw[32:]))
        with self.assertRaisesRegex(ValueError, "different CPD shapes"):
            calibration.compare_records(self.source, target)

    def test_probes(self):
        data = self.source.read_bytes()
        (record,) = cli("ranges", self.root)
        self.assertIn(["stored", 0, [12, 28], data[12:28].hex(), 0], record["matches"])
        with patch.object(integrity.ctypes, "CDLL") as lib:
            for name in ("XXH32", "XXH64", "XXH3_64bits"):
                getattr(lib.return_value, name).return_value = 0
            (record,) = cli("residuals", self.source)
        self.assertEqual(record["head"], list(ch.HEADER.unpack_from(data)))
        self.assertIn("stored_crc32c", record["residuals"])
        self.source.write_bytes(data[:35])
        with self.assertRaisesRegex(ValueError, "short CH header"):
            cli("ranges", self.source)
        truncated = packed(raster()[:112])
        names = [name for name, _ in integrity._coverage(*ch.first_part(truncated))]
        self.assertEqual(names, ["plain", "stored", "deflate", "stream"])

    def test_calibrate(self):
        fields = list(META.unpack_from(raster()))
        fields[5], fields[7] = 513, 312
        cells = fields[5] * fields[7]
        raw = META.pack(*fields) + b"".join(
            ch.PAIR.pack(tag, cells * n) + bytes(cells * n) for tag, n in [(4, 9), (3, 5)]
        )
        data = packed(raw)
        painted = Passability(data).paint(272, 460, 312, 513)
        self.source.write_bytes(painted)
        with (
            patch.object(calibration, "baseline", return_value=(data, {})),
            patch.object(calibration, "PATCH_SIZE", len(painted)),
            patch.object(calibration, "PATCH", identity(painted)["sha256"]),
        ):
            (result,) = cli("calibrate", self.source)
            self.assertEqual(result["count"], 2120)
            self.assertEqual(result["planes"], [dict(tag=4, low=[272, 460, 1], high=[311, 512, 1], old=[0], new=[4])])
            self.source.write_bytes(data)
            with self.assertRaisesRegex(ValueError, "not W26"):
                cli("calibrate", self.source)


load_tests = registered(Movement, Commands)
