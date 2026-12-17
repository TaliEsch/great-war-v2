"""Offline analytic terrain controls. No editor or game inputs."""

import json
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from tools.maps.grid import pixels
from tools.maps.mapformat.design import Design, design, encode
from tools.maps.mapformat.render import render
from tools.maps.mapio import ROOT
from tools.maps.tests.replay import normalize
from tools.twwf.tests import registered


class Render(unittest.TestCase):
    def test_registration(self):
        self.assertEqual(design("cambrai").pixel(20, 20), (341, 419))
        self.assertEqual(design("quentin").pixel(20, 20), (342, 418))
        with tempfile.TemporaryDirectory() as root:
            folder = Path(root).resolve()
            field = design("quentin")
            render(field, folder, [])
            self.assertEqual((folder / "portal.json").read_bytes(), (ROOT / "maps/quentin/portal.json").read_bytes())
            render(field, folder, ["guide", "tint"])
            for name in ("V2_QC_GUIDE", "V2_BELLICOURT", "V2_BELLICOURT_00"):
                with Image.open(folder / (name + ".tga")) as im:
                    expected = ("RGBA", (1024, 1024)) if name.endswith("_00") else ("RGB", (683, 838))
                    self.assertEqual((im.mode, im.size), expected)
            with self.assertRaises(FileExistsError):
                render(field, folder, [])
            link = folder / "link"
            link.symlink_to(folder)
            with self.assertRaises(ValueError):
                render(field, link, ["guide"])

    def test_study(self):
        field = design("cambrai")
        with tempfile.TemporaryDirectory() as root:
            folder = Path(root).resolve()
            render(field, folder, [])
            raster = pixels(folder / "relief.png")
            field.graph(raster)["sources"].clear()
            self.assertEqual(field.graph(raster), json.loads((folder / "corridors.json").read_text()))
            for invalid in (raster.T, raster.astype(float)):
                with self.assertRaisesRegex(ValueError, "raster"):
                    field.graph(invalid)

    def test_basenames(self):
        bad = Design(dict(round="offset", hills=[], level=0, output=["subdir/z.png", "a.json"]))
        with tempfile.TemporaryDirectory() as root, self.assertRaisesRegex(ValueError, "output basename"):
            render(bad, Path(root).resolve(), [])
        for key, name in [("output", "../bad.tga"), ("preview", "dir/a.tga"), ("output", "a.png")]:
            style = dict(design("quentin").recipe["paint"]["tint"])
            style[key] = name
            field = Design(dict(round="absolute", paint={"tint": style}))
            with tempfile.TemporaryDirectory() as root, self.assertRaisesRegex(ValueError, "colour basename"):
                render(field, Path(root).resolve(), ["tint"])

    def test_attestation(self):
        sources = {"original": "a", "fixed": "b"}
        data = json.dumps(dict(inputs=sources, map=7), indent=2).encode()
        result = normalize(data, sources, ["original"])
        self.assertEqual(json.loads(result), dict(inputs={"fixed": "b"}, map=7))
        for altered in (dict(reversed(sources.items())), dict(sources, original="c"), dict(sources, extra="d")):
            with self.assertRaisesRegex(ValueError, "source list"):
                normalize(data, altered, ["original"])
        self.assertNotEqual(result, normalize(data + b" ", sources, ["original"]))

    def test_bounds(self):
        field = Design(dict(round="offset", level=541, hills=[], anchors=[["a", -14000, 0, {}]]))
        z = field.relief()
        with self.assertRaisesRegex(ValueError, "height range"):
            encode(z)
        with self.assertRaisesRegex(ValueError, "anchor"):
            field.graph(encode(z - 1))


load_tests = registered(Render)
