"""Candidate centre lines, W2 v1 and area-removal stress; no pathfinding claims."""

from itertools import combinations

from tools.maps.topology import analyse, shortest, validate
from tools.woodland.terrain import D, sample

# Irregularly spaced survey transects. Crossings explicitly meet, with both
# diagonals split at each cell centre; no orientation-dependent diagonal bias.
XS = (-10800, -8000, -5600, -2960, 0, 2640, 5200, 7840, 10800)
YS = (-13600, -10400, -7200, -6000, -4400, -2120, 0, 2120, 4400, 6000, 7200, 10400, 13600)


def graph(layout, z, fine=False):
    def subdivide(axis):
        return sorted([*axis, *((a + b) // 2 for a, b in zip(axis, axis[1:]))]) if fine else axis

    xs, ys = subdivide(XS), subdivide(YS)
    sites = {tuple(pt): k for k, pt in D["layouts"][layout].items()}
    spawns = {tuple(p): "allied" if p[1] < 0 else "central" for _, _, p in D["exits"]}
    nodes, edges = [], []

    def add(name, x, y):
        p = (x, y)
        item = dict(id=name, x=x, y=y, height=sample(z, p))
        if p in sites:
            item["objective"] = sites[p]
        if p in spawns:
            item["spawn"] = spawns[p]
        nodes.append(item)

    for i, x in enumerate(xs):
        for j, y in enumerate(ys):
            here = f"p{i}_{j}"
            add(here, x, y)
            if i:
                edges.append(dict(a=here, b=f"p{i - 1}_{j}"))
            if j:
                edges.append(dict(a=here, b=f"p{i}_{j - 1}"))
            if i and j:
                center = f"c{i}_{j}"
                add(center, (x + xs[i - 1]) // 2, (y + ys[j - 1]) // 2)
                for a in (i - 1, i):
                    for b in (j - 1, j):
                        edges.append(dict(a=center, b=f"p{a}_{b}"))
    return dict(
        version=1,
        name="Belleau / " + layout,
        units="design units",
        scope="partial",
        nodes=nodes,
        edges=edges,
        pairs=[["A", "Y"], ["B", "X"]],
        sources=["maps/belleau/design.json", "docs/research/belleau-design.md"],
        notes="Hypothetical open graph, starting owners. Exits are inboard proxies. "
        "N up, XY planar cost. No measured access or travel time.",
        provenance=dict(
            geometry="W7 fixed design transects, 40-unit raster",
            height="Nearest BW.png design sample decoded at -570..540",
        ),
    )


def touches(p, q, rect, pad=0):
    """Closed segment against an axis-aligned rectangle with optional L-infinity dilation."""
    lo, hi = 0, 1
    for a, b, low, high in zip(p, q, rect[:2], rect[2:], strict=True):
        if a == b:
            if not low - pad <= a <= high + pad:
                return False
        else:
            t1, t2 = (low - pad - a) / (b - a), (high + pad - a) / (b - a)
            lo, hi = max(lo, min(t1, t2)), min(hi, max(t1, t2))
    return lo <= hi


def stress(data):
    _, xy, starts, goals, _, adj = validate(data)
    scenarios = {}
    for pad in (0, 800):
        cuts = {
            name: {(a, b) for a, nbr in adj.items() for b in nbr if a < b and touches(xy[a], xy[b], rect, pad)}
            for name, rect in D["stress_boxes"].items()
        }
        for n in range(1, 4):
            for names in combinations(cuts, n):
                edges = set().union(*(cuts[k] for k in names))
                scenarios["+".join(names) + f"/{pad}"] = (edges, starts)
    # Remove only origin eligibility, not access to a point as a transit node.
    scenarios["rear-only"] = (set(), {s: [v for v in vs if abs(xy[v][1]) == 13600] for s, vs in starts.items()})
    for key, _, pt in D["exits"]:
        if key in "ABXY":
            scenarios["lose-" + key] = (set(), {s: [v for v in vs if xy[v] != tuple(pt)] for s, vs in starts.items()})
    out = {}
    for name, (edges, origins) in scenarios.items():
        result = dict(removed_edges=len(edges))
        for side, vs in origins.items():
            d = shortest(adj, vs, omit_edges=edges)[0]
            result[side] = {k: d.get(v) for k, v in sorted(goals.items())}
        out[name] = result
    return out


def contrast(data):
    """Retain literal races and the less favourable comparisons on each flank."""
    summary = {}
    for key, pairs in [("literal", []), ("flank", [["A", "X"], ["B", "Y"]])]:
        r = analyse(dict(data, pairs=pairs))
        summary[key] = {k: r[k] for k in ("movement_symmetry", "comparisons", "gate")}
    return summary


def decision(data):
    """One hypothetical already present commitment, not a reinforcement time model."""
    _, xy, _, goals, _, adj = validate(data)
    by_pos = {pos: v for v, pos in xy.items()}
    result = {}
    for seat, home, away, y in [("allied", "AB", "XY", -2120), ("central", "XY", "AB", 2120)]:
        rows = []
        for x in (-5600, -2960, 0, 2640, 5200):
            p = by_pos[x, y]
            if p in goals.values():
                continue
            cost = shortest(adj, [p])[0]
            rows.append(dict(xy=[x, y], home={k: cost[goals[k]] for k in home}, away={k: cost[goals[k]] for k in away}))
        result[seat] = rows
    return result


def overlap(data, report, radius=400):
    """Illustrative strip overlap on a 40-unit mesh; trim endpoint neighbourhoods."""
    import numpy as np
    from tools.woodland.terrain import CX, CY, H, UNIT, W, world

    _, xy, _, _, _, _ = validate(data)
    x, y = world(np.arange(W)[None, :], np.arange(H)[:, None])

    def strip(route):
        mask = np.zeros((H, W), dtype=bool)
        for a, b in zip(route, route[1:]):
            u, v = xy[a]
            dx, dy = xy[b][0] - u, xy[b][1] - v
            # Only evaluate the bounding box of this short segment.
            cols = slice(max(0, CX + (min(u, u + dx) - radius) // UNIT), CX + (max(u, u + dx) + radius) // UNIT + 1)
            rows = slice(max(0, CY - (max(v, v + dy) + radius) // UNIT - 1), CY - (min(v, v + dy) - radius) // UNIT + 1)
            xx, yy = x[:, cols] - u, y[rows, :] - v
            t = np.clip((xx * dx + yy * dy) / (dx**2 + dy**2), 0, 1)
            mask[rows, cols] |= (xx - t * dx) ** 2 + (yy - t * dy) ** 2 <= radius**2
        return mask

    rows = []
    for goal, sides in report["objectives"].items():
        for side, route in sides.items():
            if not route.get("bypass"):
                continue
            a, b = route["path"], route["bypass"]["path"]
            first, second = strip(a), strip(b)
            for endpoint in (a[0], b[0], a[-1]):
                u, v = xy[endpoint]
                keep = (x - u) ** 2 + (y - v) ** 2 > 1200**2
                first &= keep
                second &= keep
            rows.append(
                dict(
                    goal=goal,
                    seat=side,
                    radius=radius,
                    step=UNIT,
                    common=int((first & second).sum()),
                    union=int((first | second).sum()),
                )
            )
    return rows
