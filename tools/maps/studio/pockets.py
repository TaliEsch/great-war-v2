"""Command ends on the reopened skirmish ground. No native snapping or transit claim."""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import xml.etree.ElementTree as ET
from itertools import pairwise
from math import ceil, dist

import numpy as np

from tools.maps.fort_grid import BASE, PHASES, SRC, dimensions
from tools.maps.screen import GREEN, MOVE, TERRITORY, panel
from tools.maps.studio.bundle import field, patch, require
from tools.maps.studio.crossing import ROLES, STARTS
from tools.maps.studio.scenery import reviewed

EXPECTED_WIDTH = 960


# Half horizontal Basic, then the two possible rising/falling diagonals.
AXES = ((960, 0), (480, 800), (480, -800))


def verify_axes():
    require(dimensions()[BASE] == EXPECTED_WIDTH, "layout change")
    doc = ET.parse(SRC / "xml/Objects/Prototype_Test/Trench_HQ_Triangle.xml")
    for side in (1, 2):
        (obj,) = doc.findall(f'ObjectTypeClass[@Name="Structure_Faction{side}_HQ_00_Spawn_Object"]')
        sc = obj.find("StructureComponent")
        require(
            [
                sc.findtext(key)
                for key in (
                    "AffectsPassability",
                    "PlacementPositioningType",
                    "PlacementFacingType",
                    "OverrideFixedDefaultFacing",
                )
            ]
            == ["false", "TriangleGridDoubleSize", "TriangleGrid", "90.0"],
            "revisit command assumptions",
        )
        require(
            sorted(
                (int(v.findtext("Offset/X")), int(v.findtext("Offset/Y")), int(v.findtext("ZAngleDegrees")))
                for v in obj.findall("TrenchComponent/ConnectorPoints/Entry")
            )
            == [(960, 0, -90), (960, 0, 90)],
            "revisit command ends",
        )


def fits(home, clear, start, end):
    """Exact midpoint, midpoint with one pixel margin, whole sampled centreline."""

    def inside(p, r):
        return all(patch(data, *p, r).all() for data in (home, clear))

    midpoint = tuple((a + b) // 2 for a, b in zip(start, end, strict=False))
    require((midpoint[0] % 960, midpoint[1] % 1600) in PHASES, "off proposed grid")
    return (
        inside(midpoint, 0),
        inside(midpoint, 1),
        all(inside(p, 0) for p in np.linspace(start, end, 1 + ceil(dist(start, end) / 40))),
    )


def add(a, b, n=1):
    return a[0] + n * b[0], a[1] + n * b[1]


def turns(home, clear, command, outward):
    joint = add(command, outward)
    options = [add((0, 0), axis, sign) for axis in AXES for sign in (1, -1)]
    return {d: fits(home, clear, joint, add(joint, d, 2)) for d in options if add(joint, d) != command}


def distance(p, a, b):
    v = np.subtract(b, a)
    t = min(1, max(0, np.dot(v, np.subtract(p, a)) / np.dot(v, v)))
    return dist(p, a + v * t)


def approach(command, magnet, flank):
    # W5's two sketch branches from the magnet plus the wide south variant.
    sketch = field.graph(field.encode(field.relief()))
    nodes = {n["id"]: (n["x"], n["y"]) for n in sketch["nodes"]}
    base = flank + "_Village"
    sign = 1 if flank == "E" else -1
    for target, via in [("N", []), ("S", []), ("S", [(10200 * sign, -2100)])]:
        path = [magnet, nodes[base], *via, nodes[base + "_" + target]]
        print(
            flank,
            "wide" if via else "direct",
            target,
            "closest to centre",
            round(min(distance(command, a, b) for a, b in pairwise(path))),
        )


def check():
    verify_axes()
    _, ground = reviewed()  # Includes inventory of both SOBs and exact coordinate checks.
    clear = (panel(ground / "movement.png", MOVE) == GREEN).all(axis=2)
    regions = panel(ground / "regions.png", TERRITORY)
    failures = []
    for side, (flank, colour, mid) in enumerate([("W", (18, 92, 40), 2), ("E", (0, 121, 121), 7)]):
        command = STARTS[f"MARKER_PLAYER_START_{side:03}"]
        magnet = ROLES["SHARED"][f"REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{mid:03}"]
        home = (regions == colour).all(axis=2)
        for axis in AXES:
            hq = fits(home, clear, add(command, axis, -1), add(command, axis))
            print(flank, axis, "command", hq)
            for sign in (-1, 1):
                outward = add((0, 0), axis, sign)
                opts = turns(home, clear, command, outward)
                print(
                    " ",
                    sign,
                    "straight",
                    opts[outward],
                    "of five including straight",
                    tuple(map(int, np.sum(list(opts.values()), axis=0))),
                    "not fully clear:",
                    {k: v for k, v in opts.items() if not all(v)},
                )
                if axis == AXES[0] and not (hq[0] and opts[outward][0]):
                    failures.append((flank, sign))
        approach(command, magnet, flank)
    require(not failures, f"review nominal extensions {failures}")


if __name__ == "__main__":
    check()
