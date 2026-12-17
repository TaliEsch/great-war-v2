"""Offline probes must never report a partial decode as a whole first part."""

import io
import json
import struct
import sys
import tempfile
import unittest
import zlib
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

from tools.maps.mapformat import ch, files, identity
from tools.maps.mapformat.__main__ import main
from tools.maps.mapformat.probe import survey
from tools.twwf.tests import registered

from .test_mapformat import sample


def cli(*args):
    with patch.object(sys, "argv", ["mapformat", *map(str, args)]), redirect_stdout(io.StringIO()) as output:
        main()
    return [json.loads(line) for line in output.getvalue().splitlines()]


def container(part, compressed=True, check=0):
    return struct.pack("<9I", 0, int(compressed), check, 0, len(part), 0, 0, 0, 0) + part


class Probes(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.sob = self.root / "sample.SOB"
        self.sob.write_bytes(sample())
        self.binary = self.root / "candidate.gpd"
        self.chunk = struct.pack("<II", 3, 2) + b"ab"
        self.binary.write_bytes(container(self.chunk, False, zlib.crc32(self.chunk)))

    def test_cli(self):
        other = self.root / "other.txt"
        other.touch()
        self.assertEqual(list(files([self.root])), [self.binary, self.sob])
        binary, objects = cli("inventory", "--layout", self.root)
        self.assertEqual(binary["decoded"], identity(self.chunk))
        self.assertIn(["payload", "crc32"], binary["match"])
        self.assertEqual(objects["grid"], dict(columns=3, rows=2, cell=10))
        self.assertEqual(objects["positions"], {"Vector3": 1})
        self.assertTrue(cli("sob", self.root)[0]["roundtrip"])
        (result,) = cli("trace", self.root)
        self.assertEqual(result["chunks"], [[3, 2, "6162"]])
        self.assertIn(["raw", 36, "", 0, 0], result["matches"])
        self.assertEqual(cli("diff", self.sob, self.sob)[0]["changed_offsets"], 0)
        for verb, path in [("inventory", other), ("trace", self.sob), ("sob", self.binary)]:
            with self.assertRaisesRegex(ValueError, "suffix"):
                cli(verb, path)
        with self.assertRaises(FileNotFoundError):
            cli("inventory", self.root / "absent.sob")

    def test_edit_cli(self):
        dest = self.root / "edits"
        dest.mkdir(mode=0o700)
        with patch("tools.maps.mapio.DROPS", self.root):
            for command in [("move", 4, "x", 3), ("clear", "Example", 1, 1)]:
                target = dest / (command[0] + ".sob")
                (record,) = cli(command[0], self.sob, *command[1:], "--output", target)
                self.assertEqual(record["after"], identity(target.read_bytes()))
                self.assertGreater(record["changed_offsets"], 0)
        self.assertEqual(self.sob.read_bytes(), sample())

    def test_layouts(self):
        empty = sample().replace(b"<Unknown>", b"<Raw/><Unknown>")
        self.assertIn(((0, False), 1), survey(self.sob, empty)["raw"])
        sync = zlib.compressobj()
        flushed = sync.compress(self.chunk) + sync.flush(zlib.Z_SYNC_FLUSH)
        for part in [zlib.compress(self.chunk, 1), zlib.compress(self.chunk), flushed]:
            self.binary.write_bytes(container(part))
            self.assertEqual(ch.trace(self.binary)["plain"], len(self.chunk))
            self.assertEqual(survey(self.binary, self.binary.read_bytes())["decoded"], identity(self.chunk))
        stored = b"\x78\x9c" + self.chunk
        self.assertEqual(ch.first_part(container(stored, False))[2], stored)

    def test_bounds(self):
        part = zlib.compress(self.chunk)
        for data in [
            b"",
            container(b""),
            container(part)[:-1],
            container(part[:-1]),
            container(part + b"x"),
            container(b"z"),
        ]:
            self.binary.write_bytes(data)
            with self.assertRaises(ValueError):
                ch.trace(self.binary)
            with self.assertRaises(ValueError):
                survey(self.binary, data)
        with patch.object(ch, "MAX_PLAIN", 3), self.assertRaisesRegex(ValueError, "limit"):
            ch.first_part(container(part))
        self.binary.write_bytes(container(self.chunk[:-1], False))
        self.assertEqual(ch.trace(self.binary)["chunks"], [])
        self.binary.write_bytes(container(self.chunk * 10, False))
        self.assertEqual(len(ch.trace(self.binary)["chunks"]), 8)


load_tests = registered(Probes)
