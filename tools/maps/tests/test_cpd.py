"""Synthetic CPD geometry, record preservation and integrity."""

import os
import struct
import unittest
import zlib
from pathlib import Path

from tools.maps.mapformat import ch, files, identity
from tools.maps.mapformat.cpd import Passability
from tools.twwf.tests import registered


def raster():
    header = struct.pack("<9IfIf", 0, 0x80000003, 1, 32, 0x22050033, 2, 0x22050133, 3, 0x24050233, 40, 0x24050333, 40)
    primary = b"".join(bytes([i, 0]) + bytes(range(7)) for i in range(6))
    return header + struct.pack("<II", 4, 54) + primary + struct.pack("<II", 3, 30) + bytes(range(30))


def packed(raw):
    body = zlib.compress(raw)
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
                changed = layer.paint(272, 460, 273, 461)
                self.assertEqual(
                    identity(changed)["sha256"], "acb7ee7c3ea23362e84464104c10d4bff1b6bb84c699d9f781c54f43079a8804"
                )


load_tests = registered(Movement)
