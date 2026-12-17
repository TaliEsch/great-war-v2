"""Independently sample all four sides and the translated neutral interior."""

import unittest
from xml.etree import ElementTree as ET

import numpy as np

from tools.maps.mapformat import ch
from tools.maps.mapformat.cpd import PRIMARY, SECONDARY, Passability, _metadata
from tools.maps.mapformat.sob import Objects
from tools.maps.tests.test_mapformat import SOB
from tools.maps.tests.test_territory import field, fixture
from tools.maps.thionville.plan import RING, windows
from tools.maps.thionville.readback import restore
from tools.maps.thionville.reserve import band
from tools.twwf.tests import registered


def empty():
    data = _metadata(683, 838)
    for tag, width in ((4, PRIMARY), (3, SECONDARY)):
        count = 683 * 838 * width
        data += ch.PAIR.pack(tag, count) + bytes(count)
    return ch.encode(data, ch.PACKED)


class Reserves(unittest.TestCase):
    def test_lost_frame(self):
        root, _ = fixture()
        root.remove(root.find("Raw"))
        header = root.find("Chunk")
        for name, point in (("MIN", "-12440.000000 -15540.000000"), ("MAX", "12440.000000 15540.000000")):
            field(header, "GameModeClass::MAP_" + name + "_BOUNDS_CHUNK", 12, "Vector3", point + " 0.000000")
        ET.SubElement(root, "Unknown").text = "15540.000000"
        data = ET.tostring(root)
        doc = Objects(SOB, data)
        for visit, low, high in zip(windows(), (b"-3200", b"-14400"), (b"14400", b"3200"), strict=True):
            edited = restore(doc, visit["bounds"])
            self.assertEqual(
                edited, data.replace(b" -15540.", b" " + low + b".").replace(b" 15540.", b" " + high + b".")
            )
            with self.assertRaisesRegex(ValueError, "editor bounds"):
                restore(Objects(SOB, edited), visit["bounds"])
        self.assertEqual(data, doc.serialize())

    def test_both(self):
        original = empty()
        for visit, low in zip(windows(), (-3200, -14400), strict=True):
            raw = band(original, visit["bounds"])
            layer = Passability(raw)
            x, y = np.ogrid[-13640:13660:40, -16740:16760:40]
            distance = np.minimum(np.minimum(x + 12440, 12439 - x), np.minimum(y - low, low + 17599 - y))
            mask = (distance >= 0) & (distance < RING)
            np.testing.assert_array_equal(layer.primary[:, :, 2], 2 * mask)
            self.assertEqual(np.count_nonzero(layer.primary), mask.sum())
            self.assertFalse(layer.secondary.any())
            with self.assertRaisesRegex(ValueError, "clear reserve"):
                band(raw, visit["bounds"])
        with self.assertRaisesRegex(ValueError, "reserve width"):
            band(original, ((0, 0), (2080, 4000)))


load_tests = registered(Reserves)
