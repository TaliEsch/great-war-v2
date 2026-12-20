"""F1b: compare grid hypotheses to stock transforms. No native joins or placement."""

import re
import xml.etree.ElementTree as ET
from collections import Counter
from itertools import product
from math import cos, dist, hypot, radians, sin
from pathlib import Path

GRID_CELLS = 2
VARIANT_COUNT = 5
SOURCE_FILES = 136
POSITION_TOLERANCE = 0.04
PAIRED_FILES = 24
EXPECTED_COUNTS = 5361
EXPECTED_OFFSETS = 2008
SAMPLE_PIECES = 78


SRC = Path("work/game/ModTools/src")
BASE = "FIRING_TRENCH_BASIC"
LINK = "COMMUNICATION_TRENCH_TRIANGLE_TEST"
# Fit to the separate 20x22 and 20x25 template families; check on remaining sizes.
PHASES = {(500, 420), (20, 1220)}
PERIOD = (960, 1600)
V, T = (-3360, 2520), (3360, -2520)
R, F = (3360, 2320), (6800, -1600)


def dimensions(src=SRC):
    root = src / "xml"
    cells = ET.parse(root / "GameConstants.xml").findall(".//StructureTriangleGridCellSize")
    assert len(cells) == GRID_CELLS
    assert all(tuple(int(e.findtext(k)) * 2 for k in "XY") == PERIOD for e in cells)
    radii = {}
    for kind, filename, grid in [
        (BASE, "Trench_Firing_Basic", "TriangleGridDoubleSize"),
        (LINK, "Com_Trench_Triangle_Test", "TriangleGrid"),
    ]:
        xml = ET.parse(root / f"Objects/Prototype_Test/{filename}.xml")
        base, *variants = xml.findall("ObjectTypeClass")
        assert base.get("Name").upper() == kind
        assert base.findtext("StructureComponent/PlacementPositioningType") == grid
        assert len(variants) == VARIANT_COUNT and not any(v.findall(".//ConnectorPoints") for v in variants)
        ends = base.findall("TrenchComponent/ConnectorPoints/Entry")
        assert sorted(int(e.findtext("ZAngleDegrees")) for e in ends) == [-90, 90]
        (size,) = {int(e.findtext("Offset/X")) for e in ends}
        assert all(int(e.findtext("Offset/Y")) == 0 for e in ends)
        radii[kind] = size
    assert radii == {BASE: 960, LINK: 480}
    return radii


def positions(path):
    # Only the plain, nested export used by the specified private reference set.
    text = path.read_text()
    assert "--[" not in text
    text = re.sub(r"--[^\n]*", "", text)
    seen = 0
    for row in re.split(r"\n\s*\},\s*\n\s*\{\s*\n", text):
        data = dict(re.findall(r'\["(\w+)"\]\s*=\s*"?([-.\w]+)', row))
        name = data.get("ObjectType", "")
        if not name.startswith((BASE, LINK)):
            continue
        kind = BASE if name.startswith(BASE) else LINK
        assert re.fullmatch(kind + r"(?:_0[1-5])?", name)
        assert row.count('"ObjectType"') == 1
        seen += 1
        yield kind, (float(data["X"]), float(data["Y"])), float(data["Facing"])
    assert seen == text.count('"' + BASE) + text.count('"' + LINK)


def endpoints(point, angle, size, mode):
    # Perpendicular to facing. Compare integer-grid and literal rotations;
    # reflecting the diagonals is a deliberately different convention.
    theta = radians(angle + 90)
    dx, dy = size * cos(theta), size * sin(theta)
    if mode != "literal":
        dx, dy = round(dx / 240) * 240, round(dy / 400) * 400
        if mode == "mirror":
            dy = -dy
    x, y = point
    return [(x + s * dx, y + s * dy) for s in (-1, 1)]


def span(point):
    """Return both endpoints of a horizontal HQ or Basic on the connector grid."""
    x, y = point
    if (x % PERIOD[0], y % PERIOD[1]) not in PHASES:
        raise ValueError(f"off lattice: {point}")
    return endpoints(point, 90, PERIOD[0], "grid")


def survey():
    sizes = dimensions()
    counts, paired, fort, offsets = Counter(), Counter(), Counter(), Counter()
    paths = sorted((SRC / "lua/lua/TrenchTemplates").glob("FAR_*x*_MAP_*TMP*.lua"))
    assert len(paths) == SOURCE_FILES
    for path in paths:
        sm09 = path.name.startswith("FAR_20x25_MAP_02_TMP_FORT_")
        family = "20" if path.name.startswith("FAR_20x") else "other"
        entries = list(positions(path))
        for kind, pos, angle in entries:
            x, y = map(round, pos)
            if kind == BASE:
                assert max(abs(x - pos[0]), abs(y - pos[1])) <= POSITION_TOLERANCE
                phase = (x % PERIOD[0], y % PERIOD[1])
                assert phase in PHASES
                counts[family, phase] += 1
                paired[family, phase, round(angle)] += 1
            else:
                offsets[min((y - 20) % 400, (20 - y) % 400)] += 1
        if not sm09:
            continue
        for mode in ("grid", "literal", "mirror"):
            ends = [endpoints(p, a, sizes[k], mode) for k, p, a in entries]
            for i, (kind, _, _) in enumerate(entries):
                if kind != BASE:
                    continue
                nearest = [min(dist(pt, q) for j, other in enumerate(ends) if j != i for q in other) for pt in ends[i]]
                for tolerance in (0.1, 2, 64):
                    fort[mode, tolerance, sum(gap < tolerance for gap in nearest)] += 1
    assert (
        len(paired) == PAIRED_FILES
        and sum(counts.values()) == EXPECTED_COUNTS
        and sum(offsets.values()) == EXPECTED_OFFSETS
    )
    print("Basic centre phases", counts, "other segment Y residuals", offsets)
    for mode, tolerance in product(("grid", "literal", "mirror"), (0.1, 2, 64)):
        bins = [fort[mode, tolerance, n] for n in range(3)]
        assert sum(bins) == SAMPLE_PIECES
        print("SM09: mode, tolerance, 0/1/2 ends near another", mode, tolerance, bins)


def closest(site):
    # For each phase a nearest lattice point uses a nearest value on each axis.
    points = []
    for phase in PHASES:
        axes = []
        for value, start, period in zip(site, phase, PERIOD, strict=False):
            index = (value - start) // period
            axes.append([start + period * i for i in (index, index + 1)])
        points.extend(product(*axes))
    best, second = sorted(points, key=lambda p: dist(p, site))[:2]
    assert dist(best, site) < dist(second, site)
    print("site, nearest, shift, runner-up shift", site, best, dist(best, site), dist(second, site))
    for size in [803.28, hypot(875, 250), hypot(2050, 300) / 2, hypot(2050, 300)]:
        print("buffer, village and fort margins", size, *(dist(best, c) - 2200 - size for c in (V, T)))
    return best


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("assertions required")
    survey()
    r, f = closest(R), closest(F)
    assert (r, f) == ((3380, 2020), (6740, -1980))
    # Even allowing 64 units per join and using the longest projected offset,
    # the same fixed basic/communication segment cannot reach both positions.
    assert dist(r, f) > 4 * 960 + 2 * 64
    print("R-F distance, excess over common-neighbour bound", dist(r, f), dist(r, f) - 4 * 960)
    print("R-T, F-T, contrast", dist(r, T), dist(f, T), dist(r, T) - dist(f, T))
