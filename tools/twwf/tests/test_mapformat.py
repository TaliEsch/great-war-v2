"""Native layer round trips without private content or an editor."""

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tools.twwf.mapformat import identity
from tools.twwf.mapformat.__main__ import difference, emit
from tools.twwf.mapformat.sob import Objects
from tools.twwf.tests import registered

SOB = Path("test.sob")


def field(name, value, kind="Int32"):
    return f'<MicroChunk Name="{name}"><{kind}>{value}</{kind}></MicroChunk>'


def sample():
    header = "".join(
        field("GameModeClass::MAP_" + name + "_CHUNK", value)
        for name, value in [("WIDTH", 30), ("HEIGHT", 20), ("MIN_BOUNDS", "-15 -10 0"), ("MAX_BOUNDS", "15 10 0")]
    )
    grid = "".join(
        field("TERRAIN_REGION_" + key + "_MC", value) for key, value in [("WIDTH", 3), ("HEIGHT", 2), ("CELLSIZE", 10)]
    )
    raw = (bytes(32) + (2**63 + 7).to_bytes(8, "little") + bytes(8)).hex()
    return f"""<ChunkFile>\r\n<Chunk>{header}</Chunk>
    <Chunk Name="125"><Chunk Name="126">
    {field("GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK", 4)}
    {field("GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK", "Example", "String")}</Chunk>
    <Chunk Name="141"><Chunk>{field("POSITION_DATAPACK_CHUNK", "1  2  3", "Vector3")}</Chunk></Chunk></Chunk>
    <Chunk Name="TERRAIN_REGION_VARS_CHUNK">{grid}</Chunk>
    <Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK"><Raw>{raw}</Raw></Chunk>
    <Chunk Name="TERRAIN_REGION_INSTANCE_CHUNK">
    <Chunk Name="TERRAIN_REGION_INSTANCE_NAME"><String>Example</String></Chunk>
    {field("TERRAIN_REGION_INSTANCE_BITINDEX_MC", 63)}</Chunk>
    <!-- untouched --> <Unknown>1  2  3</Unknown></ChunkFile>""".encode()


class ServerObjects(unittest.TestCase):
    def test_lossless(self):
        data = sample()
        layer = Objects(SOB, data)
        self.assertEqual(layer.serialize(), data)
        moved = layer.move(4, "x", -8)
        self.assertEqual(moved, data.replace(b"1  2  3", b"-8.000000  2  3", 1))
        erased = layer.clear("Example", 1, 1)
        self.assertEqual(difference(data, erased)["changed_offsets"], 1)
        self.assertEqual(Objects(SOB, erased).cells.tolist(), [[0, 0, 0], [0, 7, 0]])
        self.assertEqual(layer.serialize(), data)

    def test_refusal(self):
        layer = Objects(SOB, sample())
        for args in [(4, "x", 16), (4, "y", 2), (5, "z", 0), (4, "xy", 0), (4, "z", float("nan"))]:
            with self.assertRaises(ValueError):
                layer.move(*args)
        for args in [("Example", -1, 1), ("Example", 0, 0), ("Other", 1, 1), ("Example", 1, 2)]:
            with self.assertRaises(ValueError):
                layer.clear(*args)
        for data in [
            sample().replace(b"<Raw>", b"<Raw>00"),
            sample().replace(b"63<", b"64<"),
            sample().replace(b"<!-- untouched -->", b"<!-- <Vector3>1  2  3</Vector3> -->"),
        ]:
            with self.assertRaises(ValueError):
                Objects(SOB, data)

    def test_independent_output(self):
        with tempfile.TemporaryDirectory() as tmp, patch("tools.twwf.mapio.DROPS", Path(tmp)):
            base = Path(tmp) / "private"
            base.mkdir(mode=0o700)
            path = base / SOB
            self.assertEqual(emit(SOB.name, b"data", path), str(path))
            with self.assertRaises(FileExistsError):
                emit(SOB.name, b"other", path)
            self.assertEqual(path.read_bytes(), b"data")
            alias = Path(tmp) / "link"
            alias.symlink_to(base)
            for target in (alias / "new", base / ".." / "escape", Path(tmp) / "outside"):
                with self.assertRaises(ValueError):
                    emit(SOB.name, b"data", target)
            self.assertEqual(Path(emit(SOB.name, b"other")).read_bytes(), b"other")

    def test_private_sob(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        root = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects"
        path = root / "PUB_20x25_MAP_01_00_ALLIED_CTRL.sob"
        data = path.read_bytes()
        layer = Objects(path, data)
        self.assertEqual(layer.serialize(), data)
        self.assertEqual(identity(data)["sha256"], "a76dbe7524ef039ac4db416b103f755b831afd5037027396e3cdc6f7dd1a2fd7")
        moved = layer.move(3, "x", -8591.274414)
        self.assertEqual(identity(moved)["sha256"], "3c8c0f8704732344110026964bf874304c2314c58fe8933562a9dcf66c32f8b5")


load_tests = registered(ServerObjects)
