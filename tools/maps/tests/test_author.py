"""Synthetic editor inputs, saved companion gates and source replacement checks."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps import grid, mapio
from tools.maps.mapformat import identity
from tools.maps.tests.test_reserve import empty
from tools.maps.tests.test_territory import chunk, field, fixture
from tools.maps.thionville import author, readback
from tools.maps.thionville.plan import windows
from tools.maps.thionville.territory import paint
from tools.twwf.tests import registered


def layer(name, shared=True):
    root, _ = fixture()
    root.remove(root.find("Raw"))
    header = root.find("Chunk")
    for suffix, point in zip(("MIN", "MAX"), readback.DEFAULT, strict=True):
        x, y = point
        field(header, "GameModeClass::MAP_" + suffix + "_BOUNDS_CHUNK", 12, "Vector3", f"{x:.6f} {y:.6f} 0.000000")
    mapio.prop(root, "SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK").text = name
    for idx, key in enumerate(("NAME", "DESC", "TED_NAME")):
        field(root, "SOB_INSTANCE_DATA_" + key + "_MICROCHUNK", idx, "String", author.TITLE + ".ted")
    group = chunk(root, "140", 140)
    if not shared:
        mapio.group(root, "TERRAIN_REGION_INSTANCE_LIST_CHUNK").clear()
        marker = chunk(group, "125", 125)
        meta = chunk(marker, "126", 126)
        for key, value in [("EDITOR_ID", 1), ("TYPE_NAME", "MARKER_PLAYER_START"), ("FACTION_NAME", "HUMANPLAYER")]:
            field(meta, "GameModeClass::MAP_OBJECT_" + key + "_MICROCHUNK", 0, "String", value)
        fields = chunk(chunk(marker, "141", 141), "DATA", 1)
        field(fields, "NAME_DATAPACK_MICROCHUNK", 0, "String", "MARKER_PLAYER_START_000")
        field(fields, "POSITION_DATAPACK_CHUNK", 1, "Vector3", "0 0 0")
        field(fields, "FACING_DATAPACK_CHUNK", 2, "Vector3", "0 0 45.010986")
    return root


class Author(unittest.TestCase):
    def setUp(self):
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.dry = self.root / (grid.NAME + "_SHARED.sob")
        for module in (author, readback):
            self.enterContext(patch.multiple(module, MAPS=self.root, DRY=self.dry))
        self.visit = windows()[0]
        self.visit["anchors"] = {}

    def save(self, path, data):
        path.write_bytes(data)
        path.chmod(0o600)

    def test_offsets_and_frame(self):
        item = ET.Element("Child")
        for idx in range(2):
            field(item, "POSITION_DATAPACK_CHUNK", idx, "Vector3", "0 0 0")
        mapio.position(item, "SPAWN", (10, 20), lambda x, y: x + y)
        self.assertEqual(
            [v.text for v in item.iter("Vector3")], ["10.000000 20.000000 30.010000", "85.000000 95.000000 180.010000"]
        )
        with self.assertRaisesRegex(ValueError, "MARKER"):
            mapio.position(item, "MARKER_", (10, 20), None)
        for ext in (".gpd", ".cpd"):
            self.save(self.dry.with_suffix(ext), b"original")
        name = "MARKER_PLAYER_START_000"
        self.visit["anchors"][name] = (-4300, -1180)
        raw = ET.tostring(layer("test.sob", shared=False))
        self.assertEqual(author.seed("RIDGE", self.visit, grid.CTRL, raw, author.image()[1]), {name})
        path = self.root / (author.TITLE + "_RIDGE_SRC_CTRL.sob")
        self.assertEqual(path.with_suffix(".cpd").read_bytes(), b"original")
        with self.assertRaisesRegex(ValueError, "unexpected frame"):
            mapio.inventory(path, self.visit["anchors"], [], lattice=grid.lattice)

    def test_fresh_pair_only(self):
        self.save(self.root / (author.TITLE + ".ted"), b"terrain")
        self.save(self.root / (grid.NAME + ".ted"), b"terrain")
        for ext in (".sob", ".cpd", ".gpd"):
            self.save(self.dry.with_suffix(ext), b"dry")
        for label in ("RIDGE", "VALE"):
            for ext in (".sob", ".cpd", ".gpd"):
                self.save(self.root / (author.TITLE + "_" + label + "_SRC_SHARED" + ext), b"dry")
        first = self.root / (author.TITLE + "_RIDGE_SRC_SHARED.cpd")
        last = self.root / (author.TITLE + "_VALE_SRC_SHARED.cpd")
        self.save(last, b"existing")
        with patch.object(author, "band", return_value=b"reserved"):
            with self.assertRaisesRegex(ValueError, "fresh dry"):
                author.reserves()
            self.assertEqual(first.read_bytes(), b"dry")
            self.save(last, b"dry")
            author.reserves()
            self.assertEqual([p.read_bytes() for p in (first, last)], [b"reserved"] * 2)

    def test_evidence(self):
        self.save(self.dry, ET.tostring(layer("before.sob")))
        source = self.root / "input.png"
        self.enterContext(patch.object(author, "INPUT", source))
        self.save(source, b"pixels")
        raw, z = author.image()
        with (
            patch.object(mapio, "readback", return_value=self.root),
            patch.object(author, "overview", return_value=np.ones((40, 40))),
            patch.object(author, "pixels", side_effect=[raw, np.rint(z * 255 / z.max()), raw, np.zeros(raw.shape)]),
        ):
            np.testing.assert_array_equal(author.dry(), z)
            with self.assertRaisesRegex(ValueError, "height transfer"):
                author.dry()

    def test_native_rebake(self):
        self.save(self.root / "console", b"Tctl 1 55000\n")
        self.enterContext(patch.object(mapio, "readback", return_value=self.root))
        path = self.root / (author.TITLE + "_RIDGE_SHARED.sob")
        base = layer(path.name)
        self.save(path, ET.tostring(base))

        def verify():
            return readback._layer("RIDGE", self.visit, shared=True)

        with self.assertRaisesRegex(ValueError, "editor changed claims"):
            verify()
        paint(base, self.visit["zones"])
        self.save(path, ET.tostring(base))
        dry = empty()
        self.save(self.dry.with_suffix(".cpd"), dry)
        self.save(path.with_suffix(".cpd"), b"other")
        self.enterContext(patch.object(readback, "band", return_value=b"reserve"))
        with self.assertRaisesRegex(ValueError, "changed CPD"):
            verify()
        self.save(path.with_suffix(".cpd"), b"reserve")
        self.save(path.with_suffix(".gpd"), b"mesh")
        self.save(self.dry.with_suffix(".gpd"), b"source")
        changes = {
            key: dict(metadata=False, added=True, removed=False, nonlink=False) for key in (0, 13, 14, 16, 18, 19)
        }
        with patch.object(readback, "compare_gpd", return_value=dict(after=identity(b"mesh"), meshes=changes)):
            self.assertEqual(len(verify()), 3)
            del changes[14]
            with self.assertRaisesRegex(ValueError, "wrong navigation rebake"):
                verify()

    def test_control_links_only(self):
        self.save(self.root / "console", b"Tctl 1 55000\n")
        self.enterContext(patch.object(mapio, "readback", return_value=self.root))
        path = self.root / (author.TITLE + "_RIDGE_CTRL.sob")
        base = layer(path.name, shared=False)
        name, item = next(mapio.objects(base))
        xy = self.visit["anchors"][name] = (-4300, -1180)
        mapio.position(item, name, xy, lambda x, y: 1)
        self.save(path, ET.tostring(base))
        self.save(self.dry.with_suffix(".cpd"), b"dry")
        self.save(path.with_suffix(".cpd"), b"other")
        self.save(path.with_suffix(".gpd"), b"mesh")
        self.save(self.dry.with_suffix(".gpd"), b"source")
        change = dict(metadata=False, added=False, removed=False, nonlink=False)
        result = dict(after=identity(b"mesh"), meshes={0: change})
        with patch.object(readback, "compare_gpd", return_value=result):
            with self.assertRaisesRegex(ValueError, "changed CPD"):
                readback._layer("RIDGE", self.visit, shared=False)
            self.save(path.with_suffix(".cpd"), b"dry")
            self.assertEqual(len(readback._layer("RIDGE", self.visit, shared=False)), 3)
            change["nonlink"] = True
            with self.assertRaisesRegex(ValueError, "wrong navigation rebake"):
                readback._layer("RIDGE", self.visit, shared=False)

    def test_terrain_identity(self):
        title = author.TITLE + ".ted"
        self.save(self.root / title, b"original")
        portal = self.root / (grid.NAME + ".ted")
        self.save(portal, b"original")
        with patch.object(readback, "dry"), patch.object(readback, "_layer", return_value={}) as layers:
            self.assertEqual(readback.assets(), {title: b"original"})
            self.assertEqual(layers.call_count, 4)
            self.save(portal, b"changed")
            with self.assertRaisesRegex(ValueError, "changed terrain"):
                readback.assets()


load_tests = registered(Author)
