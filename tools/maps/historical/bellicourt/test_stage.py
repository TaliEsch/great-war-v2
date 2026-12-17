"""Original shape fixtures only. No game files, no production fixture mode."""

import csv
import io
import os
import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

from PIL import Image

from tools.twwf.tests import registered

from . import cards, field, stage

WEST_MAGNETS = 5
TEXT_COLUMNS = 23


def layer(shared):
    tree = ET.Element("ChunkFile")

    def chunk(node, name):
        return ET.SubElement(node, "Chunk", Name=name)

    def put(node, name, value):
        ET.SubElement(ET.SubElement(node, "MicroChunk", Name=name), "String").text = str(value)

    def item(node, idx, name, position, faction=None):
        x, y = position
        top = node is tree
        obj = chunk(node, "125" if top else "SPAWNER_OBJECT_CHUNK")
        meta = chunk(obj, "126" if top else "SPAWNER_OBJECT_VARIABLES_CHUNK")
        prefix = "GameModeClass::MAP_OBJECT_" if top else "SPAWNER_OBJECT_"
        put(meta, prefix + "EDITOR_ID_MICROCHUNK", idx)
        put(meta, prefix + "TYPE_NAME_MICROCHUNK", name if name == "SPAWNER" else name[:-4])
        if faction:
            put(meta, prefix + "FACTION_NAME_MICROCHUNK", faction)
        comp = chunk(chunk(obj, "141" if top else "SPAWNER_OBJECT_COMPONENT_CHUNK"), "test")
        put(comp, "NAME_DATAPACK_MICROCHUNK", name)
        put(comp, "POSITION_DATAPACK_CHUNK", f"{x} {y} 0")
        if name.startswith("MARKER"):
            put(comp, "FACING_DATAPACK_CHUNK", "0 0 45.010986")
        return obj

    def pair(idx, name, x, y):
        flag = item(tree, idx + 1, "SPAWNER", (x + 75, y + 75), "ENVIRONMENTPLAYER" if shared else "ENEMYPLAYER")
        item(flag, idx, name, (x, y))

    if shared:
        for region in (
            "Allied_01",
            "Allied_02",
            "Allied_03",
            "German_01",
            "German_02",
            "German_03",
            "Allied_Home",
            "German_Home",
        ):
            ET.SubElement(chunk(tree, "TERRAIN_REGION_INSTANCE_NAME"), "String").text = "Capturable_Region_" + region
        for i, y in enumerate((11760, 8600, 400, -9220, -12300) * 2):
            pair(
                12 + 3 * i, f"REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{i:03d}", -11920 if i < WEST_MAGNETS else 11920, y
            )
    else:
        item(tree, 3, "MARKER_PLAYER_START_000", (8660, -380), "HUMANPLAYER")
        item(tree, 5, "MARKER_PLAYER_START_001", (-8620, -380), "HUMANPLAYER")
        pair(7, "CAPTURE_POINT_ALLIED_01_000", -280, 8600)
        pair(14, "CAPTURE_POINT_GERMAN_01_000", 320, 400)
        pair(17, "CAPTURE_POINT_GERMAN_02_000", 0, -9220)
    return ET.tostring(tree)


def fixture(folder):
    pins = {}
    for rel in field.PINS:
        path = folder / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        data = layer("SHARED" in rel) if rel.endswith(".sob") else b"fixture " + path.name.encode()
        path.write_bytes(data)
        pins[rel] = len(data), stage.digest(data)
    return pins


class Staging(unittest.TestCase):
    def setUp(self):
        # Use a disposable 0700 root even in a clean checkout without private data.
        scratch = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(patch.object(stage, "PRIVATE", Path(scratch).resolve()))
        with stage.directory(stage.PRIVATE) as fd:
            self.assertEqual(os.fstat(fd).st_mode & 0o777, 0o700)
        tmp = tempfile.TemporaryDirectory(dir=stage.PRIVATE)
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.source = self.root / "in"
        self.dest = self.root / "blocked-first"
        self.pins = fixture(self.source)
        self.start = self.source / (field.OBJECTS + field.CTRL + ".sob")
        self.preview = self.source / (field.TEXTURES + field.STEM + ".tga")
        self.stock = field.PINS
        self.enterContext(patch.object(stage, "PRIVATE", self.root))
        self.enterContext(patch.object(field, "PINS", self.pins))

    def cli(self, *args):
        out = io.StringIO()
        with redirect_stdout(out):
            stage.main([str(self.source), "first", *args])
        return out.getvalue()

    def refuse(self, path=None, tag="first"):
        with self.assertRaises((OSError, ValueError)):
            stage.stage(str(path or self.source), tag, False)
        self.assertFalse(self.dest.exists())

    def test_production_pins(self):
        with patch.object(field, "PINS", self.stock):
            self.refuse()
            with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as ctx:
                self.cli("--dry-run", "--fixture")
            self.assertEqual(ctx.exception.code, 2)
            self.assertEqual(sum(size for size, _ in self.stock.values()), 30254625)
            report = (stage.HERE.parents[3] / "docs/tests/bellicourt-layers.md").read_text()
            rows = re.findall(r"^([a-f0-9]{64}) (\d+) (V2_BELLICOURT_00\S+)$", report, re.M)
            self.assertEqual(
                {Path(k).name: v for k, v in self.stock.items()},
                {name: (int(length), sha) for sha, length, name in rows},
            )

    def test_complete(self):
        dry = self.cli("--dry-run")
        self.assertFalse(self.dest.exists())
        actual = self.cli()
        self.assertEqual(dry.replace("dry run", "staged"), actual)
        self.assertTrue(actual.startswith("BLOCKED staged"))
        manifest = (self.dest / "SHA256SUMS").read_bytes()
        self.assertIn(stage.digest(manifest), actual)
        self.assertEqual(len(manifest.splitlines()), 18)
        for row in manifest.decode().splitlines():
            sha, name = row.split("  ")
            self.assertEqual(sha, stage.digest((self.dest / name).read_bytes()))
        self.assertTrue((self.dest / "BLOCKED.txt").is_file())
        self.assertEqual(list(self.dest.rglob("ModConfig.xml")), [])
        self.assertTrue((self.dest / stage.FRAGMENT).is_file())
        payload = self.dest / "overlay"
        self.assertEqual(len([p for p in payload.rglob("*") if p.is_file()]), 16)
        for path in self.pins:
            self.assertEqual((payload / path).read_bytes(), (self.source / path).read_bytes())
            self.assertFalse((payload / path).samefile(self.source / path))
        self.assertTrue((payload / "Data/luaversions/current/lua/MapScripts" / stage.SCRIPT).is_file())
        for label, w, h in cards.ART.values():
            with Image.open(payload / field.TEXTURES / cards.filename(label)) as image:
                self.assertEqual((image.size, image.mode), ((w, h), "RGBA"))
                self.assertNotEqual(*image.getextrema()[0])
        with (payload / "Data/Text/V2_Bellicourt.csv").open(encoding="utf-16", newline="") as text:
            header, *rows = csv.reader(text)
        self.assertEqual(len(header), 23)
        self.assertTrue(all(len(row) == TEXT_COLUMNS and len(set(row[3:])) == 1 for row in rows))
        self.assertEqual({row[0]: row[3] for row in rows}, cards.LABELS)
        self.assertIn("29 September 1918", cards.LABELS.values())
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as ctx:
            self.cli()
        self.assertEqual(ctx.exception.code, 2)
        self.assertEqual((self.dest / "SHA256SUMS").read_bytes(), manifest)

    def test_aliases(self):
        for path in (
            "in",
            str(self.root) + "/./in",
            str(self.root) + "//in",
            str(self.source) + "/",
            str(self.source) + "/../in",
            str(self.source) + "/Data",
            "/",
        ):
            with self.subTest(path=path):
                self.refuse(path)
        for tag in ("../escape", "bad/tag", "..", "UPPER", "/tmp", "a" * 49, "a\\b"):
            with self.subTest(tag=tag):
                self.refuse(tag=tag)
        (self.root / "blocked-FIRST").mkdir()
        self.refuse()

    def test_symlink_ancestor_and_root(self):
        link = self.root / "alias"
        link.symlink_to(self.root)
        self.refuse(link / "in")
        with patch.object(stage, "PRIVATE", link):
            self.refuse()
        link.unlink()
        link.symlink_to(self.source)
        self.refuse(link)

    def test_private_mode(self):
        self.root.chmod(0o755)
        self.refuse()

    def test_linked_entry(self):
        copy = self.root / "mirror"
        self.preview.rename(copy)
        self.preview.symlink_to(copy)
        self.refuse()
        self.preview.unlink()
        os.link(copy, self.preview)
        self.refuse()
        self.preview.unlink()
        os.mkfifo(self.preview)
        self.refuse()

    def test_linked_directory(self):
        maps = self.source / "Data/Art/Maps"
        maps.rename(self.root / "maps")
        maps.symlink_to(self.root / "maps")
        self.refuse()

    def test_missing_foreign_and_wrong_seat(self):
        extra = self.preview.parent / "unused"
        extra.mkdir()
        self.refuse()
        extra.rmdir()
        wrong = self.start.with_name(self.start.name.replace("CENTRAL", "ALLIED"))
        self.start.rename(wrong)
        self.refuse()
        wrong.unlink()
        self.refuse()

    def test_corruption(self):
        data = self.preview.read_bytes()
        self.preview.write_bytes(data[:-1])
        self.refuse()
        self.preview.write_bytes(data[::-1])
        self.refuse()

    def test_roles_even_after_repin(self):
        shared = self.source / (field.OBJECTS + field.SHARED + ".sob")
        for path, old, new in (
            (self.start, b"8660 ", b"-8620 "),
            (self.start, b"45.010986", b"45"),
            (self.start, b"ENEMYPLAYER", b"HUMANPLAYER"),
            (self.start, b"GERMAN_02_000", b"GERMAN_01_000"),
            (shared, b"11995 ", b"12000 "),
            (shared, b"Allied_Home", b"German_Home"),
            (shared, b"MAGNET_OBJECT_009", b"MAGNET_OBJECT_010"),
        ):
            with self.subTest(old=old):
                data = path.read_bytes()
                self.assertIn(old, data)
                bad = data.replace(old, new, 1)
                path.write_bytes(bad)
                with patch.dict(self.pins, {str(path.relative_to(self.source)): (len(bad), stage.digest(bad))}):
                    self.refuse()
                path.write_bytes(data)

    def test_wiring(self):
        sources = {n: (stage.HERE / n).read_bytes() for n in (stage.FRAGMENT, stage.FIELD, stage.LIST)}
        for name, old, new in (
            (stage.FRAGMENT, b"AdditionalInstances", b"AdditionalGameObject"),
            (stage.FIELD, b"Faction2", b"Faction1"),
            (stage.FIELD, b"_000", b"_001"),
            (stage.FIELD, b"_SHARED<", b"_CENTRAL_CTRL<"),
            (stage.FIELD, b"</Instance>", b"<StartingUnits/></Instance>"),
            (stage.LIST, b"append", b"modify"),
            (stage.LIST, b"_1918", b"_1916"),
            (stage.LIST, b"Key.tga", b"Other.tga"),
        ):
            with self.subTest(old=old), self.assertRaises(ValueError):
                stage.registration({**sources, name: sources[name].replace(old, new)})


load_tests = registered(Staging)
