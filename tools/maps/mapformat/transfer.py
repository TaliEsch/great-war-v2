"""Can one fixed Thionville reserve bake be translated to the other? No mesh writes."""

from collections import Counter
from math import ceil

import numpy as np

from tools.maps.thionville import plan, relief
from tools.twwf.validation import require

from . import edge
from .cpd import CELL_SIZE, RESERVE, RESERVE_LANE, Passability
from .elevation import STEM, pinned
from .gpd import META, Navigation
from .mesh_diff import compare_mesh
from .ted import Terrain


def _masks(dry, vale, ridge, shift):
    source, target = (p.primary[:, :, RESERVE_LANE] for p in (vale, ridge))
    require(0 < shift < source.shape[1] and not source[:, -shift:].any(), "reserve translation out of bounds")
    require(np.array_equal(np.roll(source, shift, axis=1), target), "different translated reserve")
    for plane in (vale, ridge):
        records = plane.primary.copy()
        lane = records[:, :, RESERVE_LANE]
        require(set(np.unique(lane)) == {0, RESERVE} and not plane.movement[lane != 0].any(), "expected dry ring")
        lane[:] = 0
        require(
            np.array_equal(records, dry.primary) and np.array_equal(plane.secondary, dry.secondary),
            "different dry base",
        )
    return dict(reserve=int(np.count_nonzero(source)), common=int(np.count_nonzero(source & target)))


def _geometry(mesh):
    ox, oy = mesh.meta[3:6:2]
    sx, sy = mesh.meta[11:14:2]
    triangles = Counter()
    vertices = set()
    ends = Counter()
    outside = 0
    for tile in mesh.slots:
        if tile is None:
            continue
        x, y, _ = tile.key
        a, b, c, d = tile.header[18], tile.header[20], tile.header[21], tile.header[23]
        require((a, b) == (ox + x * sx, oy + y * sy), "tile key disagrees with origin")
        require((c, d) == (min(a + sx, ox + mesh.meta[7]), min(b + sy, oy + mesh.meta[9])), "wrong tile end")
        ends[(c - a, d - b)] += 1
        outside += sum(not (a <= u <= c and b <= v <= d) for u, _, v in tile.vertices)
        vertices.update(tile.vertices)
        triangles.update(tuple(sorted(tile.vertices[i] for i in p[1:4])) for p in tile.polygons)
    require(vertices, "empty mesh")
    return dict(tiles=sum(ends.values()), sizes=ends.most_common(), outside=outside), vertices, triangles


def _matches(left, right, move):
    shifted = Counter({move(k): n for k, n in left.items()})
    return dict(
        vale=left.total(), ridge=right.total(), fixed=(left & right).total(), translated=(shifted & right).total()
    )


def displacement(dry, vale, ridge, dy):
    """Measure exact vertex and unordered triangle translations after removing dry background."""
    require(META.pack(*dry.meta) == META.pack(*vale.meta) == META.pack(*ridge.meta), "different GPD metadata")
    first, base, plain = _geometry(dry)
    second, left, a = _geometry(vale)
    third, right, b = _geometry(ridge)
    delta = compare_mesh(vale, ridge)
    pitch = dry.meta[11:14:2]

    def move(point):
        x, z, y = point
        return x, z, y + dy

    return dict(
        origin=dry.meta[3:6:2],
        extent=dry.meta[7:10:2],
        pitch=pitch,
        grid=[ceil(n / size) for n, size in zip(dry.meta[7:10:2], pitch, strict=True)],
        shift=divmod(dy, pitch[1]),
        frames=[first, second, third],
        unchanged_occupied=second["tiles"] - len(delta["removed"]) - len(delta["nonlink"]),
        added=len(delta["added"]),
        removed=len(delta["removed"]),
        nonlink=len(delta["nonlink"]),
        vertices=_matches(Counter(left - base), Counter(right - base), move),
        triangles=_matches(a - plain, b - plain, lambda t: tuple(map(move, t))),
    )


def _synthetic(data):
    terrain = Terrain(data)
    z = relief.LOW + relief.height()[::-1].astype(float) * (relief.HIGH - relief.LOW) / 255
    trial = terrain.with_elevation_grids(dict.fromkeys((36, 37, 39), z))
    encoded = Terrain(trial).heights[36]
    return dict(
        exact=trial == data, different={p: int(np.count_nonzero(raw != encoded)) for p, raw in terrain.heights.items()}
    )


def transfer(slices):
    """Compare pinned VALE→RIDGE at the precise cell offset, without sampling triangle interiors."""
    root = slices.resolve(strict=True)

    def read(suffix):
        name = STEM + "_" + suffix
        return pinned(root / name, edge.PINS[name])

    step, remaining = divmod(plan.STEP, CELL_SIZE)
    require(not remaining, "non-cell translation")
    labels = ("VALE_CTRL", "VALE_SHARED", "RIDGE_SHARED")
    masks = _masks(*(Passability(read(k + ".cpd")) for k in labels), step)
    dry, vale, ridge = (Navigation(read(k + ".gpd")).meshes for k in labels)
    require(dry.keys() == vale.keys() == ridge.keys(), "different GPD meshes")
    require(dry, "empty transfer mesh set")
    return dict(
        synthetic=_synthetic(pinned(root / (STEM + ".ted"), edge.PINS[STEM + ".ted"])),
        world_y=plan.STEP,
        cells_y=step,
        **masks,
        meshes={k: displacement(m, vale[k], ridge[k], plan.STEP) for k, m in dry.items()},
    )
