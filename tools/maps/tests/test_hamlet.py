"""Synthetic donor, clearance and whole-group transfer controls."""

import struct
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

from tools.maps.mapformat import cpd, farmstead, hamlet, scene, scenery, ted_container
from tools.twwf.tests import registered

from .test_cpd import packed
from .test_scene import _field
from .test_scenery import _item
from .test_ted import _groups, _micro, _tree

KIND = "P_FARMS_HOUSE_01"
PROPS = f'''<Objects><ObjectTypeClass Name="{KIND}" Classification="Decoration">
<ActorAnimationComponent><AssetName>p_farms_House_01A.alo</AssetName><Scale>2</Scale></ActorAnimationComponent>
</ObjectTypeClass></Objects>'''
BOUNDS = """<Models><ModelBoundsTypeClass Name="P_FARMS_HOUSE_01A.ALO">
<Extent><X>30</X><Y>40</Y></Extent><Center><X>-6</X><Y>8</Y></Center></ModelBoundsTypeClass></Models>"""
ANCHOR = dict(xy=[3.25, 5.5], name="Fork", source="survey")


def _raw(*values):
    return b"".join(bytes([k, len(v)]) + v for k, v in enumerate(values))


def _house(uid, x, dz=0):
    scale = scene.XYZ.pack(0.5, 0.25, 0.25)
    actor = _raw(bytes(1), bytes(1), bytes(4), bytes(1)) + b"\x05\x01\x00\x06\x0c" + scale + b"\x07\x01\x01"
    name = _raw(
        _micro(0, "A")[2:],
        bytes(2),
        bytes(2),
        scene.UINT.pack(uid),
        scale,
        scene.UINT.pack(33),
        bytes(1),
        bytes([255]) * 4,
    )
    pos = _raw(scene.XYZ.pack(x, 0, 784), scene.XYZ.pack(0, 0, 52), bytes(1), struct.pack("<f", dz))
    obj, children = _item(uid, uid, KIND)
    children[0] = (126, children[0][1] + _micro(32, "HUMANPLAYER"))
    for i, block in enumerate((actor, name, pos), 1):
        children[i] = scene._replace(children[i], children[i][1][-1][0], block)
    return obj, children


def _donor(root):
    w, h = 40, 24
    size = w * h
    groups = _groups(bytes(size), bytes(4 * size), bytes(size), shape=(w, h))
    groups[2] = _tree(140, [_house(2, -200), _house(3, 200), _house(4, 0, -5), _item(5, 5, "Mission")])
    (root / "Demo_1916.TED").write_bytes(ted_container.encode(groups))
    data = cpd._metadata(w, h) + b"".join(struct.pack("<II", tag, size * 5) + bytes(size * 5) for tag in (2, 3))
    for suffix in ("1916", "SHARED"):
        (root / f"Demo_{suffix}.CPD").write_bytes(packed(data))
    props, models = root / "props.xml", root / "bounds.xml"
    props.write_text(PROPS)
    models.write_text(BOUNDS)
    return root, props, models


class HamletTest(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.sources = _donor(Path(folder.name))
        self.donor = hamlet.stock(*self.sources)
        self.z = np.zeros((80, 100))
        self.blocked = np.zeros_like(self.z, bool)
        self.road = self.blocked.copy()
        self.road[:, 50] = True

    def place(self, nodes=(), anchors=(ANCHOR,)):
        return hamlet.place(self.donor, nodes, anchors, self.z, (self.blocked, self.road))

    def test_move_pair(self):
        groups, counts = self.donor
        self.assertEqual((counts[KIND], len(groups), len(groups[0])), (3, 1, 2))
        self.assertEqual(groups[0][0].radius, 100)
        self.z[:] = np.arange(80)[:, None] + np.arange(100) / 2
        tree = _item(57, 57, "P_TREE_TEST", (0, 600, 0))
        nodes, report = self.place([tree])
        self.assertEqual(nodes[0], tree)
        read = list(scene._props(_field([], nodes, 0)))
        self.assertEqual([scenery.uid(i) for _, _, i, _ in read], [57, 58, 59])
        self.assertEqual(read[2][1][0] - read[1][1][0], 400)
        for prop, (uid, (x, y, z), node, component) in zip(groups[0], read[1:], strict=True):
            self.assertAlmostEqual(z, 39.5 + y / 40 + (49.5 + x / 40) / 2, places=4)
            restored = scene._move(node, component, (*prop.xy, 784))
            self.assertEqual(scenery.with_uid(restored, scenery.uid(prop.item)), prop.item)
            self.assertEqual(uid, report[0]["placed"][uid - 58]["uid"])
        self.assertEqual((nodes, report), self.place([tree]))

    def test_only_slot(self):
        self.blocked[:] = True
        for col in (45, 55):
            self.blocked[37:44, col - 3 : col + 4] = False
        self.assertEqual(len(self.place()[0]), 2)
        tree = _item(8, 8, "P_TREE_TEST", (280, 110, 0))
        self.assertEqual(self.place([tree])[0], [tree])
        self.assertEqual(len(self.place(anchors=[ANCHOR, ANCHOR])[0]), 2)
        self.blocked[37, 58] = True
        self.assertFalse(self.place()[0])
        self.blocked[37, 58] = False
        self.road[37, 58] = True
        self.assertFalse(self.place()[0])
        self.road[37, 58] = False
        self.z[40, 55] = 9
        self.assertFalse(self.place()[0])

    def test_bilinear_support(self):
        # Disc radius 60, off-grid origin: lateral sample 96.75 away still influences the rim.
        self.blocked[:] = True
        for col in (45, 55):
            self.blocked[37:44, col - 3 : col + 4] = False
        self.z[40, 57] = 5
        self.assertEqual(len(self.place()[0]), 2)
        for z in (-5.01, 5.01):
            self.z[40, 57] = z
            self.assertFalse(self.place()[0])
        self.z[40, 57] = 0
        self.z[40, 58] = 80  # Inside the safety margin but cannot affect the actual foundation.
        self.assertEqual(len(self.place()[0]), 2)

    def test_float32_rim(self):
        prop = self.donor[0][0][0]
        for dx, dy in [(1, 0), (-1, 0), (0, 1), (0, -1)]:
            with self.subTest(dx=dx, dy=dy):
                # A sample 100 units away is exactly on the support boundary after TED rounding.
                target = (400 - dx * 1e-6, 400 - dy * 1e-6)
                delta = np.subtract(target, prop.xy)
                x, y = hamlet._origin(prop, delta[:, None])
                node, record = hamlet._move(prop, delta, self.z, 20)
                xyz = scene.XYZ.unpack(scene.fields(scenery.components(node)[-1])[0])
                self.assertEqual((x[0], y[0]), xyz[:2])
                self.assertEqual(xyz, record["xyz"])
                self.z[50 + (2 if dy > 0 else -3 if dy else 0), 60 + (2 if dx > 0 else -3 if dx else 0)] = 9
                self.assertGreater(hamlet._deviation(self.z, prop, x, y)[0], hamlet.FOUNDATION)
                self.z[:] = 0

    def test_repeated_place(self):
        first, _ = self.place()
        second, report = self.place(first)
        self.assertEqual(first, second[:2])
        self.assertEqual([scenery.uid(n) for n in second], [1, 2, 3, 4])
        self.assertEqual(second, self.place(anchors=[ANCHOR, ANCHOR])[0])
        self.assertGreater(report[0]["trials"][0]["counts"]["occupied"], 0)
        bad = _house(5, 0, 1)
        with self.assertRaisesRegex(ValueError, "unknown existing footprint"):
            self.place([bad])

    def test_repeated_singles_if_row_will_not_fit(self):
        # A separate, intact single-house donor; no breaking up a rejected row.
        groups, counts = self.donor
        single = farmstead.Prop(KIND, (0, 0), _house(22, 0), 100)
        self.donor = ([*groups, (single,)], counts)
        self.blocked[:] = True
        for row in (32, 48):
            self.blocked[row - 3 : row + 4, 52:59] = False
        first, _ = self.place()
        second, report = self.place(first)
        self.assertEqual(len(first), 1)
        self.assertEqual(second[:1], first)
        self.assertEqual(len(second), 2)
        self.assertEqual(report[0]["trials"][0]["counts"]["safe"], 0)
        self.assertEqual(second, self.place(second)[0])

    def test_unknown_or_incomplete(self):
        self.road[:] = False
        self.assertFalse(self.place()[0])
        tree = _item(7, 7, "P_TREE_TEST")
        for existing in [[tree, tree], [_item(1, 1, "unknown")], [_item(1, 7, "P_TREE_TEST")]]:
            with self.assertRaises(ValueError):
                self.place(existing)
        self.z[0, 0] = np.nan
        with self.assertRaises(ValueError):
            self.place()
        self.z[0, 0] = 0
        self.road = self.road.T
        with self.assertRaises(ValueError):
            self.place()

    def test_unknown_models_and_gameplay(self):
        _, props, bounds = self.sources
        for doc in [
            PROPS.replace("Decoration", "DestructibleProp"),
            PROPS.replace("01A", "01A_FRAG"),
            PROPS.replace("</ObjectTypeClass>", "<Script/></ObjectTypeClass>"),
        ]:
            props.write_text(doc)
            with self.assertRaises(ValueError):
                hamlet.stock(*self.sources)
        props.write_text(PROPS)
        bounds.write_text(BOUNDS.replace("30", "0"))
        with self.assertRaises(ValueError):
            hamlet.stock(*self.sources)

    def test_footprint_on_either_cpd(self):
        for which in range(2):
            grids = [np.zeros((20, 30, 5), np.uint8) for _ in range(2)]
            grids[which][12, 17, 1] = cpd.MOVEMENT
            self.assertFalse(farmstead._clear(grids, (0, 0), 70))
            self.assertFalse(farmstead._clear(grids, (390, 0), 70))


load_tests = registered(HamletTest)
