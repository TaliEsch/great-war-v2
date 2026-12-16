"""F1: measure the supplied guide and exported local points. Not a placement test."""

import re
import xml.etree.ElementTree as ET
from collections import Counter
from math import dist, hypot
from pathlib import Path

from editor import read_sob
from PIL import Image

EXPECTED_LABELS = 4
SAMPLE_FILES = 6
SAMPLE_PIECES = 78


def xy(node):
    return tuple(float(node.findtext(axis)) for axis in "XY")


def guide(sample):
    im = Image.open(sample / "Color_ControlPoints.tga").convert("RGB")
    raw = read_sob(next(sample.glob("Phase01*/Art/Maps/ServerObjects/*_CTRL.sob")))
    w, h = im.size
    assert raw["size"] == [w * 40, h * 40]
    labels = [o for o in raw["objects"] if o["parent"] and (o["name"] or "").startswith("CAPTURE_POINT_")]
    assert len(labels) == EXPECTED_LABELS
    px = im.load()
    for o in labels:
        x, y = o["xyz"][:2]
        u, v = (w - 1) / 2 + x / 40, (h - 1) / 2 - y / 40
        result = []
        for color in [(255, 251, 64), (255, 63, 16)]:
            pixels = [
                (i, j)
                for i in range(round(u) - 80, round(u) + 81)
                for j in range(round(v) - 80, round(v) + 81)
                if px[i, j] == color
            ]
            xs, ys = zip(*pixels, strict=False)
            box = min(xs), min(ys), max(xs), max(ys)
            centre = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
            result.append(
                (
                    len(pixels),
                    box,
                    40 * (box[2] - box[0] + 1),
                    40 * (box[3] - box[1] + 1),
                    round(40 * dist(centre, (u, v)), 1),
                )
            )
        print(o["name"], u, v, *result)


def geometry(src):
    xml = src / "xml"
    grid = ET.parse(xml / "GameConstants.xml").findall(".//StructureTriangleGridCellSize")
    print("grids", list(map(xy, grid)))
    doc = ET.parse(xml / "Objects/Prototype_Test/Trench_Firing_Basic.xml")
    base, *variants = doc.findall("ObjectTypeClass")
    for v in variants:
        assert not v.findall(".//AttachPoint") and not v.findall(".//TrenchOuterBoundaryPoints")
        assert not v.findall(".//PassabilityExtent")
    print(base.get("Name"), len(variants))
    radii = []
    for tag in ["AttachPoint", "TrenchBoundaryPoints/Entry/Entry", "TrenchOuterBoundaryPoints/Entry/Entry"]:
        pts = [xy(node) for node in base.findall(".//" + tag)]
        radii.append(max(hypot(*p) for p in pts))
        print(tag, len(pts), [(min(a), max(a)) for a in zip(*pts, strict=False)], radii[-1])
    for tag in ["PassabilityExtent", "PlacementPlanningDecalCollisionExtents"]:
        p = xy(base.find("StructureComponent/" + tag))
        print(tag, p, hypot(*p))
        radii.append(hypot(*p))
    # Test alternative interpretations, not asserted engine bounds.
    for radius in [max(radii[:3]), radii[-2], radii[-1] / 2, radii[-1]]:
        print("outer buffer", radius, "R F gaps", *[round(d - radius - 2200, 2) for d in (4840, hypot(3440, 920))])
    cases = Counter()
    files = 0
    for path in sorted((src / "lua/lua/TrenchTemplates").glob("FAR_20x25_MAP_02_TMP_FORT_*.lua")):
        files += 1
        text = path.read_text()
        rows = re.findall(
            r'\["Facing"\]\s*=\s*([-\d.]+),\s*'
            r'(?:\["Position"\] = \{[^}]*\},\s*)?\["ObjectType"\]\s*=\s*"(FIRING_TRENCH_BASIC\w*)"',
            text,
        )
        assert len(rows) == text.count('"FIRING_TRENCH_BASIC')
        cases.update((kind, round(float(angle))) for angle, kind in rows)
    assert files == SAMPLE_FILES and sum(cases.values()) == SAMPLE_PIECES
    print("rounded template headings, not attachments", cases)


if __name__ == "__main__":
    root = Path("work/game")
    guide(root / "TerrainEditorData/ModSampleFiles/MyNewMap_01_00")
    geometry(root / "ModTools/src")
