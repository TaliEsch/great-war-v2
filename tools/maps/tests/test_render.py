"""Offline analytic terrain controls. No editor or game inputs."""

import tempfile
import unittest
from pathlib import Path

from tools.maps.mapformat.design import Design, design, encode
from tools.maps.mapformat.render import render
from tools.maps.mapio import ROOT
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
            with self.assertRaises(FileExistsError):
                render(field, folder, [])
            link = folder / "link"
            link.symlink_to(folder)
            with self.assertRaises(ValueError):
                render(field, link, ["guide"])

    def test_bounds(self):
        field = Design(dict(round="offset", level=541, hills=[], anchors=[["a", -14000, 0, {}]]))
        z = field.relief()
        with self.assertRaisesRegex(ValueError, "height range"):
            encode(z)
        with self.assertRaisesRegex(ValueError, "anchor"):
            field.graph(encode(z - 1))


load_tests = registered(Render)
