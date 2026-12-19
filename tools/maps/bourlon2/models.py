"""Two independent searches; shared 40-unit design paint, not observed access."""

import ctypes as c
import subprocess
from functools import lru_cache
from math import dist, inf, isfinite
from pathlib import Path

import numpy as np

from tools.maps.topology import path_to, shortest

from .terrain import GOALS, Z, height, origins, require, surface

BLOCKED = 10
PAD_RADIUS = 800
LINK_RADIUS = 2100


class GridArgs(c.Structure):
    """Mirror of GridArgs in grid.cpp; one struct keeps the C call free of swappable int arguments."""

    _fields_ = (
        ("width", c.c_int32),
        ("size", c.c_int32),
        ("step", c.c_int32),
        ("count", c.c_int32),
        ("weight", c.POINTER(c.c_uint8)),
        ("distance", c.POINTER(c.c_double)),
        ("next", c.POINTER(c.c_int32)),
        ("starts", c.POINTER(c.c_int32)),
    )


def compile_grid(out):
    so = out / "grid.so"
    subprocess.run(
        [
            "g++",
            "-std=c++20",
            "-Wall",
            "-Wextra",
            "-O3",
            "-fPIC",
            "-shared",
            str(Path(__file__).with_name("grid.cpp")),
            "-o",
            str(so),
        ],
        check=True,
        cwd=out,
    )
    search = c.CDLL(str(so)).search_grid
    search.restype = None
    signature = [c.POINTER(GridArgs)]
    search.argtypes = signature
    so.unlink()
    require(search.restype is None and search.argtypes == signature, "grid search ABI")
    return search


def _pointer(array, dtype, ctype):
    require(array.dtype == np.dtype(dtype) and array.flags["C_CONTIGUOUS"], "grid search array")
    return array.ctypes.data_as(c.POINTER(ctype))


def grid_search(search, step, weights, d, starts):
    require(
        d.shape == weights.shape
        and not weights[[0, -1], :].any()
        and not weights[:, [0, -1]].any()
        and max(starts) < d.size
        and min(starts) >= 0,
        "guard",
    )
    paths = np.full(d.shape, -1, "int32")
    start_array = np.array(starts, "int32")
    args = GridArgs(
        width=d.shape[1],
        size=d.size,
        step=step,
        count=len(starts),
        weight=_pointer(weights, "uint8", c.c_uint8),
        distance=_pointer(d, "float64", c.c_double),
        next=_pointer(paths, "int32", c.c_int32),
        starts=_pointer(start_array, "int32", c.c_int32),
    )
    search(c.byref(args))
    return paths.ravel()


class Grid:
    def __init__(self, name, case, step, search):
        self.step, self.search = step, search

        def axis(m):
            return np.arange(-(m // step) - 1, m // step + 2) * step

        self.x, self.y = x, y = axis(11400), axis(14500)
        self.idx = np.ix_(419 - y // 40, 341 + x // 40)
        w = surface(name, case)[self.idx]
        w[w >= BLOCKED] = 0
        w[[0, -1], :] = w[:, [0, -1]] = 0
        self.w = w
        self.start = {k: int(abs(y - b).argmin() * len(x) + abs(x - a).argmin()) for k, (a, b) in origins(name).items()}
        self.blocked = [k for k, i in self.start.items() if not w.ravel()[i]]
        self.xy = {k: self.coord(i) for k, i in self.start.items()}

    def coord(self, i):
        r, c = divmod(i, len(self.x))
        return int(self.x[c]), int(self.y[r])

    def solve(self, g, radius, ids, mask=None):
        w = self.w if mask is None else np.where(mask[self.idx], 0, self.w).astype("uint8")
        x, y = GOALS[g]
        dx, dy = abs(self.x - x), abs(self.y[:, None] - y)
        sq = dx**2 + dy**2
        if radius:
            d = np.where((w > 0) & (sq <= radius**2), 0.0, inf)
        else:
            # Flat terminal charge only, from first legal row along a pad face.
            edge = ((dx <= PAD_RADIUS) & (dy <= 800 + self.step)) | ((dy <= PAD_RADIUS) & (dx <= 800 + self.step))
            d = np.where((w > 0) & edge, np.sqrt(sq), inf)
        paths = grid_search(self.search, self.step, w, d, [self.start[k] for k in ids])
        results = {}
        for k in ids:
            i = self.start[k]
            cost = float(d.flat[i])
            path = []
            while i >= 0:
                path.append(self.coord(i))
                i = int(paths[i])
            if not radius:
                path.append(GOALS[g])
            if isfinite(cost):
                results[k] = cost, path
        return results


@lru_cache(None)
def links(side_y):
    # Regular lattice, eight headings, plus nearby direct links from every
    # stipulated origin. No snapping to a junction, including at the village.
    xy = {f"p{i}_{j}": (i * 960, j * 960) for i in range(-11, 12) for j in range(-15, 16)}
    fixed = list(xy.items())
    pairs = []
    for i in range(-11, 12):
        for j in range(-15, 16):
            for u, v in [(1, 0), (0, 1), (1, 1), (1, -1)]:
                b = f"p{i + u}_{j + v}"
                if b in xy:
                    pairs.append((f"p{i}_{j}", b))
    for key, x, y in side_y:
        xy[key] = x, y
        pairs.extend((key, k) for k, p in fixed if dist(p, (x, y)) <= LINK_RADIUS)
    return xy, pairs, sample(xy, pairs)


def sample(xy, pairs):
    # Supercover on nearest-pixel sampling with a conservative corner test.
    # Padded last samples are ignored for cost; all repeated endpoints legal.
    a, b = np.array([(xy[i], xy[j]) for i, j in pairs]).transpose(1, 0, 2)
    lengths = np.linalg.norm(a - b, axis=1)
    count = np.ceil(lengths / 16).astype(int)
    t = np.arange(count.max() + 1)[None, :] / np.maximum(1, count[:, None])
    x, y = (a[:, None, :] + np.minimum(t, 1)[:, :, None] * (b - a)[:, None, :]).transpose(2, 0, 1)
    r, c = 419 - np.rint(y / 40).astype(int), 341 + np.rint(x / 40).astype(int)
    diag = np.nonzero((np.diff(r) != 0) & (np.diff(c) != 0))
    i, j = diag
    return r, c, (i, r[i, j], c[i, j + 1], r[i, j + 1], c[i, j]), lengths, t <= 1


def hit(mask, indices):
    r, c, (i, y, x, v, u), _, _ = indices
    bad = mask[r, c].any(1)
    bad[i[mask[y, x] | mask[v, u]]] = True
    return bad


def weights(cost, indices, g=None):
    r, c, _, lengths, use = indices
    w = cost.copy()
    if g:
        w[w == 10 + list(GOALS).index(g)] = 1
    bad = hit((w == 0) | (w >= BLOCKED), indices)
    costs = lengths * (w[r, c] * use).sum(1) / use.sum(1)
    costs[bad] = inf
    return costs


class Mesh:
    def __init__(self, name, case):
        self.name, self.case = name, case
        self.xy = origins(name)
        self.cost = surface(name, case)
        self.blocked = [
            k for k, (x, y) in self.xy.items() if not 0 < self.cost[419 - round(y / 40), 341 + round(x / 40)] < BLOCKED
        ]
        self.nodes, self.pairs, self.samples = links(tuple((k, *p) for k, p in self.xy.items()))
        self.costs = weights(self.cost, self.samples)
        self.cache = {}

    def terminal(self, g, radius):
        if (g, radius) in self.cache:
            return self.cache[g, radius]
        # Virtual sink: charge only to first touch on a straight final spoke.
        # Empty spoke is epsilon (W2 requires positive weights).
        x, y = GOALS[g]
        xy, ends = {}, {}
        for k, p in self.nodes.items():
            length = dist(p, (x, y))
            if length > radius + 2000:
                continue
            t = max(0, 1 - radius / length) if length else 0
            xy[k] = p
            xy["@" + k] = ends[k] = tuple(a + (b - a) * t for a, b in zip(p, (x, y), strict=False))
        idx = sample(xy, [(k, "@" + k) for k in ends])
        costs = weights(self.cost, idx, g if not radius else None)
        # Do not start a centre spoke from inside a pad.
        for i, _key in enumerate(ends):
            if self.cost[idx[0][i, 0], idx[1][i, 0]] >= BLOCKED:
                costs[i] = inf
        self.cache[g, radius] = ends, idx, costs
        return ends, idx, costs

    def edges(self, g, radius, mask=None):
        edges = {}
        ends, idx, values = self.terminal(g, radius)
        for pairs, costs, samples in [(self.pairs, self.costs, self.samples), ([(k, g) for k in ends], values, idx)]:
            active = costs if mask is None else np.where(hit(mask, samples), inf, costs)
            for pair, v in zip(pairs, active, strict=False):
                if isfinite(v):
                    edges[pair] = max(0.00001, round(float(v), 5))
        return edges

    def graph(self, g, radius, starts):
        edges = self.edges(g, radius)
        used = {k for pair in edges for k in pair}
        nodes = []
        for k, p in (self.nodes | {g: GOALS[g]}).items():
            if k not in used:
                continue
            n = dict(id=k, x=p[0], y=p[1], height=height(Z, p))
            if k == g:
                n["objective"] = g
            if k in starts:
                n["spawn"] = starts[k]
            nodes.append(n)
        require(set(starts) | {g} <= used, "missing graph start or terminal")
        return dict(
            version=1,
            scope="partial",
            units="design units",
            name=self.name + " " + g,
            sources=["maps/bourlon/field.json", "maps/bourlon2/options.json", "tools/maps/bourlon2/models.py"],
            provenance=dict(geometry="W14 lattice, +Y north", height="W5 40 pitch design raster"),
            notes=f"{self.case}, {radius} terminal at centre represents first contact; "
            "virtual spokes, not literal drawn length. No survey.",
            nodes=nodes,
            edges=[dict(a=a, b=b, cost=v) for (a, b), v in edges.items()],
        )

    def solve(self, g, radius, ids, mask=None):
        adj = {k: {} for k in self.nodes}
        adj[g] = {}
        for (a, b), v in self.edges(g, radius, mask).items():
            adj[a][b] = adj[b][a] = v
        costs, prev = shortest(adj, [g])
        ends = self.terminal(g, radius)[0]
        out = {}
        for k in ids:
            if k in costs:
                route = path_to(prev, k)[:0:-1]
                out[k] = costs[k], [self.nodes[n] for n in route] + [ends[route[-1]]]
        return out
