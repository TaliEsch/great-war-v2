"""A small advance must preserve the whole shared end, including scenery and the exit road."""

import struct
import unittest

from tools.maps.mapformat import scene, ted_container
from tools.maps.mapformat.ted import BASE, STEP, Terrain
from tools.twwf.tests import registered

from .test_ted import _groups, _micro, _tree

VERTICES = 258
RECIPE = {"rim": 1, "shift": 7, "resume": 9, "extra_rows": 1, "roads": [[1, 0]]}


def _road(name, start, end, x=0):
    return 256, [
        (257, _micro(19, name) + _micro(6, 2)),
        (VERTICES, b"".join(struct.pack("<BBfff", 7, 12, x, y, y / 2) for y in (start, end))),
        (260, b"".join(struct.pack("<BBf", 8, 4, w) for w in (20, 32))),
        (280, b"road info"),
    ]


def _prop(name, uid, y):
    return 125, [
        (126, _micro(3, name) + _micro(30, uid)),
        (141, [(142, b"other")]),
        (141, [(4014671577, struct.pack("<BBfff", 0, 12, 0, y, 11) + _micro(4, 42))]),
    ]


def _field(roads, props, offset):
    # Four by twelve, 40 units per cell. Source rows [7,11) match destination [1,5) before the extra step.
    groups = _groups(
        shape=(4, 12),
        heights=range(offset, offset + 48),
        colour=bytes(192),
        material=bytes(48),
        extras=[(9, roads)],
    )
    groups[2] = _tree(140, props)
    return Terrain(ted_container.encode(groups))


def _fixtures(x=0, uid=2):
    old = _field([_road("lane", 0, 240)], [_prop("outside", 0, 0), _prop("prior", 1, 160)], 0)
    base = _field(
        [_road("discard", -200, -40), _road("approach", -40, 120, x), _road("far", 120, 180)],
        [_prop("duplicate", 1, -80), _prop("north", uid, 150)],
        24,
    )
    return old, base


class AdvanceTest(unittest.TestCase):
    def test_strip_only_unchanged_style_decals(self):
        def art(placements, name):
            return ted_container.encode(_groups(extras=[(15, name), (16, placements)]))

        decal = [(256, [(257, bytes(12)), (264, b"mesh")])]
        donor = Terrain(art(decal, b"old"))
        field = Terrain(art(decal, b"new"))
        clean = art(b"", b"new")
        self.assertEqual(scene.without_parent_decals(field, donor), clean)
        self.assertEqual(scene.without_parent_decals(Terrain(clean), Terrain(clean)), clean)
        with self.assertRaisesRegex(ValueError, "unexpected decal"):
            scene.without_parent_decals(field, Terrain(clean))
        for invalid in ([(261, b"other")], b"opaque"):
            unknown = Terrain(art(invalid, b"new"))
            with self.assertRaisesRegex(ValueError, "unknown decal"):
                scene.without_parent_decals(unknown, unknown)

    def test_join(self):
        old, base = _fixtures()
        dest = Terrain(scene.advance(old, base, RECIPE))
        for key, raster in dest.layers.items():
            self.assertEqual(raster[1:4].tobytes(), old.layers[key][8:11].tobytes())
            self.assertEqual(raster[9:].tobytes(), base.layers[key][9:].tobytes())
        self.assertEqual(dest.names["paths"], ["lane", "approach", "far"])
        self.assertEqual(dest.groups[2], _tree(140, [_prop("prior", 1, -120), _prop("north", 2, 150)]))
        leaves = [raw for tags, _, raw in ted_container.leaves(dest.groups) if tags[-1] == VERTICES]
        lane, connection, far = [list(struct.iter_unpack("<BBfff", raw)) for raw in leaves]
        self.assertEqual(lane, [(7, 12, 0, -240, 20), (7, 12, 0, -80, 100)])
        self.assertEqual(connection[0], lane[-1])
        self.assertEqual(far[0], (7, 12, 0, 120, 60))

    def test_aligned(self):
        old = _field([_road("lane", 40, 200)], [_prop("prior", 1, 160)], 0)

        # New path runs south. Its last knot is the first copied tip, not
        # an extra road mouth just beside the shared stretch.
        def connect(name, x):
            base = _field([_road(name, 120, -80, x)], [_prop("hut", 2, 150)], 48)
            return Terrain(scene.advance(old, base, RECIPE | {"extra_rows": 0, "roads": [[0, 0]]}))

        result = connect("lane", 1)
        self.assertEqual(result.names["paths"], ["lane", "lane"])
        lane, far = [scene.knots(node) for node in scene.splines(result)]
        self.assertEqual(lane[-1], far[-1])
        self.assertEqual(far[0][:2], (1, 120))
        for key, raster in result.layers.items():
            self.assertEqual(raster[1:4].tobytes(), old.layers[key][8:11].tobytes())
        with self.assertRaisesRegex(ValueError, "road mouth mismatch"):
            connect("lane", 40)
        with self.assertRaisesRegex(ValueError, "different road texture"):
            connect("ditch", 1)

    def test_shuffled_roads_and_warped_prop(self):
        old, _ = _fixtures()
        roads = [_road("far", 120, 180), _road("approach", -40, 120), _road("drop", -180, -100)]
        base = _field(roads, [_prop("hut", 22, 40)], 24)
        dest = Terrain(scene.advance(old, base, RECIPE))
        self.assertEqual(dest.names["paths"], ["lane", "far", "approach"])
        hut = list(scene._props(dest))[-1]
        self.assertEqual(hut[:2], (22, (0, 20, float(dest.heights[BASE][6, 2]) * STEP)))
        with self.assertRaisesRegex(ValueError, "missing inherited"):
            scene.advance(old, base, RECIPE | {"roads": [[1, 2]]})
        roads[1] = _road("long", -40, 180)
        with self.assertRaisesRegex(ValueError, "must end"):
            scene.advance(old, _field(roads, [_prop("far", 22, 150)], 24), RECIPE)

    def test_refusal(self):
        with self.assertRaisesRegex(ValueError, "road mouth"):
            scene.advance(*_fixtures(x=41), RECIPE)
        with self.assertRaisesRegex(ValueError, "duplicate key"):
            scene.advance(*_fixtures(uid=1), RECIPE)
        for changes in ({"extra_rows": 2}, {"roads": []}, {"roads": [[1, 0], [1, 0]]}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                scene.advance(*_fixtures(), RECIPE | changes)

    def test_interpolation(self):
        points = [(0, 40, 10, 20), (4, 0, 2, 4)]
        self.assertEqual(scene.clip(points, 10, 30), [(1, 30, 8, 16), (3, 10, 4, 8)])
        with self.assertRaisesRegex(ValueError, "disconnected"):
            scene.clip([*points, (0, 40, 10, 22)], 10, 30)


load_tests = registered(AdvanceTest)
