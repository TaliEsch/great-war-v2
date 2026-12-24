"""Synthetic scenery identities, including a previously renumbered header."""

import unittest

from tools.maps.mapformat import scene, scenery
from tools.twwf.tests import registered

from .test_scene import _field
from .test_ted import _micro


def _item(header, nested, kind="tree", xyz=(0, 0, 4)):
    blocks = [
        _micro(2, 0),
        _micro(0, "repeated") + _micro(3, nested) + _micro(7, 999),
        bytes([0, 12]) + scene.XYZ.pack(*xyz) + _micro(3, -1.25),
    ]
    return 125, [
        (126, _micro(3, kind) + _micro(30, header)),
        *(
            (141, [(142, _micro(0, label)[2:]), (tag, block)])
            for (tag, label), block in zip(scenery.COMPONENTS, blocks, strict=True)
        ),
    ]


class IdentityTest(unittest.TestCase):
    def test_fresh_and_repaired_roundtrip(self):
        original = _item(1, 42)
        with self.assertRaisesRegex(ValueError, "inconsistent"):
            scenery.uid(original)
        placed = [scenery.with_uid(original, i) for i in (1, 65537)]
        self.assertEqual(original, _item(1, 42))
        terrain = _field([], placed, 0)
        self.assertEqual([scenery.uid(o) for _, _, o, _ in scene._props(terrain)], [1, 65537])
        self.assertEqual(placed, [_item(1, 1), _item(65537, 65537)])

    def test_fail_closed(self):
        obj, nodes = _item(4, 4)
        for value in (-1, True, 1 << 32):
            with self.assertRaises(ValueError):
                scenery.with_uid((obj, nodes), value)
        wrong = scene._replace(nodes[2], 142, _micro(0, "MissionComponent")[2:])
        short = scene._replace(nodes[2], scenery.NAME, b"\x03\x01\x01")
        for children in (nodes[:-1], [*nodes, nodes[2]], [*nodes[:2], wrong, nodes[3]], [*nodes[:2], short, nodes[3]]):
            with self.assertRaises(ValueError):
                scenery.with_uid((obj, children), 5)
            with self.assertRaises(ValueError):
                scenery.uid((obj, children))


load_tests = registered(IdentityTest)
