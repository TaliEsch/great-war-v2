import hashlib
import json
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

from tools.maps.mapformat.evidence import collect
from tools.maps.mapio import targets, territory_rows
from tools.twwf.tests import registered

from .deploy import BOURLON, WAIST


def digest(data):
    return hashlib.sha256(data).hexdigest()


class Receipt(unittest.TestCase):
    def setUp(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        self.root = Path(tree.name).resolve()
        self.doc = self.root / "index.json"
        self.rows = []
        for target in sorted(targets(WAIST)):
            f = self.root / Path(target).name
            data = target.encode()
            f.write_bytes(data)
            self.rows.append(dict(source=str(f), target=target, bytes=len(data), sha256=digest(data)))

    def read(self, stem=WAIST, sha=None):
        raw = json.dumps(dict(files=self.rows)).encode()
        self.doc.write_bytes(raw)
        return collect(stem, self.root, self.doc, len(raw), sha or digest(raw))

    def test_complete(self):
        self.assertEqual(len(self.read()), 8)
        with self.assertRaises(ValueError):
            self.read(BOURLON)
        with self.assertRaises(ValueError):
            self.read(sha="0" * 64)
        self.rows.append(self.rows[-1])
        with self.assertRaises(ValueError):
            self.read()
        self.rows = self.rows[1:-1]
        with self.assertRaises(ValueError):
            self.read()

    def test_tamper(self):
        row = self.rows[0]
        f = Path(row["source"])
        f.write_bytes(b"0" * row["bytes"])
        with self.assertRaisesRegex(ValueError, "content drift"):
            self.read()
        row["source"] = str(self.root / ".." / self.root.name / f.name)
        with self.assertRaisesRegex(ValueError, "outside"):
            self.read()

    def test_links(self):
        f = Path(self.rows[0]["source"])
        g = f.with_name("elsewhere")
        g.hardlink_to(f)
        with self.assertRaisesRegex(ValueError, "single file"):
            self.read()
        f.unlink()
        f.symlink_to(g)
        with self.assertRaises(OSError):
            self.read()


class Sectors(unittest.TestCase):
    @staticmethod
    def sample(names):
        root = ET.Element("ChunkFile")
        for i, name in enumerate(names.split(), 20):
            item = ET.SubElement(root, "Chunk", Name="TERRAIN_REGION_INSTANCE_CHUNK")
            data = ET.SubElement(item, "Chunk", Name="TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK")
            bit = ET.SubElement(data, "MicroChunk", Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC")
            ET.SubElement(bit, "Int32").text = str(i)
            label = ET.SubElement(item, "Chunk", Name="TERRAIN_REGION_INSTANCE_NAME")
            ET.SubElement(label, "String").text = "Capturable_Region_" + name
        return root

    def test_layouts(self):
        for stem, other, which in [(WAIST, BOURLON, "01 02"), (BOURLON, WAIST, "01 02 03")]:
            names = " ".join(f"{team}_{n}" for team in ("Allied", "German") for n in which.split())
            root = self.sample(names + " Allied_Home German_Home")
            territory_rows(stem, root)
            with self.assertRaisesRegex(ValueError, "count"):
                territory_rows(other, root)
            for path in ["String", "Int32"]:
                a, b = root.findall(".//" + path)[:2]
                a.text, b.text = b.text, a.text
                with self.assertRaisesRegex(ValueError, "index 20"):
                    territory_rows(stem, root)
                a.text, b.text = b.text, a.text
            a.text = "21"
            with self.assertRaisesRegex(ValueError, "index 20"):
                territory_rows(stem, root)
            a.text = "20"
            label = root.find(".//String")
            label.text = label.text.lower()
            with self.assertRaisesRegex(ValueError, "index 20"):
                territory_rows(stem, root)


load_tests = registered(Receipt, Sectors)
