"""Compare markers with a stock layout hypothesis. Never assign or snap starts."""

import argparse
import json
import xml.etree.ElementTree as ET
from itertools import product
from math import dist
from pathlib import Path

from editor import read_sob
from fort_grid import PERIOD, PHASES, SRC, dimensions, endpoints, positions
from skirmish import check

EXPECTED_FACING = 90
HOME_EDGE = 9600


GAME = SRC.parents[1]
SAMPLE = GAME / "SampleMods/SkirmishTestMap/Data"
TUTORIAL = GAME / "TerrainEditorData/ModSampleFiles/MyNewMap_01_00"
HISTORY = GAME / "SampleMods/HistoricVimyRidge/Data/Art/Maps/ServerObjects"


def nearest(pt):
    # The two best points might be in one phase (including exact half-period ties).
    points = []
    for phase in PHASES:
        axes = []
        for value, offset, step in zip(pt, phase, PERIOD, strict=True):
            i = int((value - offset) // step)
            axes.append([offset + n * step for n in range(i - 1, i + 3)])
        points.extend(product(*axes))
    return sorted((dist(pt, q), q) for q in points)[:2]


def report(label, point):
    (r, p), (s, q) = nearest(point)
    print(label, tuple(point), "nearest", p, round(r, 2), "second", q, round(s, 2))
    return p


def reference():
    sizes = dimensions()
    doc = ET.parse(SRC / "xml/Objects/Prototype_Test/Trench_HQ_Triangle.xml")
    for faction in (1, 2):
        name = f"Structure_Faction{faction}_HQ_00_Spawn_Object"
        (obj,) = doc.findall(f'ObjectTypeClass[@Name="{name}"]')
        structure = obj.find("StructureComponent")
        assert structure.findtext("PlacementPositioningType") == "TriangleGridDoubleSize"
        assert structure.findtext("PlacementFacingType") == "TriangleGrid"
        assert float(structure.findtext("OverrideFixedDefaultFacing")) == EXPECTED_FACING
        assert sorted(
            (int(e.findtext("Offset/X")), int(e.findtext("Offset/Y")), int(e.findtext("ZAngleDegrees")))
            for e in obj.findall("TrenchComponent/ConnectorPoints/Entry")
        ) == [(960, 0, -90), (960, 0, 90)]
    tutorial = [check(TUTORIAL / f"Phase{i:02}Mod_Data/Art/Maps/ServerObjects", TUTORIAL.name) for i in (1, 2)]
    pub = check(SAMPLE / "Art/Maps/ServerObjects", "PUB_20x25_MAP_01_00")
    for role, screen, side in [("S", (-8617, -9977), "SOUTH"), ("N", (-1417, 11623), "NORTH")]:
        report("manual " + role, screen)
        (m,) = {tuple(data["anchors"][role]["xy"]) for data in tutorial}
        report("tutorial " + role, m)
        original = pub["anchors"][role]["xy"]
        candidate = report("PUB " + role, original)
        directory = SAMPLE / "luaversions/current/lua/TrenchTemplates"
        (file,) = directory.glob("*_" + side + "_000.lua")
        assert file.read_bytes() == file.with_name(file.stem + "_PLAYER.lua").read_bytes()
        rows = list(positions(file))
        for mode in ("grid", "literal"):
            targets = [e for k, pos, angle in rows for e in endpoints(pos, angle, sizes[k], mode)]
            for xy in (original, candidate):
                gaps = [min(dist(e, t) for t in targets) for e in endpoints(xy, 90, 960, mode)]
                print("PUB", role, len(rows), mode, tuple(xy), "end gaps", sorted(round(g, 2) for g in gaps))
    for seat, name in [("ALLY", "PLAYER_COMMAND_TRENCH"), ("CP", "GERMAN_COMMAND_TRNCH")]:
        (path,) = HISTORY.glob("*_StartObjects_" + seat + "_001.sob")
        sob = read_sob(path)
        (marker,) = [o for o in sob["objects"] if o["type"] == "MARKER_PLAYER_START"]
        (child,) = [o for o in sob["objects"] if o["name"] == name]
        assert child["parent"] and not marker["parent"] and child["xyz"][:2] == marker["xyz"][:2]
        angles = {}
        root = ET.parse(path)
        for tag, comp in [("125", "141"), ("SPAWNER_OBJECT_CHUNK", "SPAWNER_OBJECT_COMPONENT_CHUNK")]:
            for node in root.findall(f'.//Chunk[@Name="{tag}"]'):
                prefix = f'Chunk[@Name="{comp}"]/Chunk/MicroChunk'
                label = node.findtext(prefix + '[@Name="NAME_DATAPACK_MICROCHUNK"]/String')
                if label in (name, marker["name"]):
                    assert label not in angles
                    angles[label] = float(node.findtext(prefix + '[@Name="FACING_DATAPACK_CHUNK"]/Facing').split()[2])
        assert angles == {name: 90.022003, marker["name"]: 45.010986}
        report("Vimy " + seat, child["xyz"][:2])


def proposals(bellicourt):
    wood = json.loads(Path("maps/belleau/design.json").read_text())
    farm = json.loads(Path("maps/bourlon/field.json").read_text())
    for role, zone in [("S", "south"), ("N", "north")]:
        report("W12 " + role, farm["commands"][role][-2:])
        home = wood["zones"][zone]
        actual = home["command"]
        near = report("W7 " + role, actual)
        assert abs(home["box"][1 if role == "N" else 3]) == HOME_EDGE
        for pos in (actual, near):
            ends = endpoints(pos, 90, 960, "grid")
            print(
                "W7",
                role,
                tuple(pos),
                "centre to Home seam, reserve (1043), nearest exit; closest end to exit",
                abs(pos[1]) - 9600,
                15540 - 1043 - abs(pos[1]),
                *(
                    round(min(dist(e, exit_) for e in points for tag, _, exit_ in wood["exits"] if tag == zone), 2)
                    for points in ([pos], ends)
                ),
            )
    if bellicourt:
        sob = read_sob(bellicourt / "V2_BELLICOURT_00_CENTRAL_CTRL.sob")
        for suffix in ("000", "001"):
            (marker,) = [o for o in sob["objects"] if o["name"] == "MARKER_PLAYER_START_" + suffix]
            report("W5 " + suffix, marker["xyz"][:2])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bellicourt", type=Path, help="private W5 ServerObjects directory")
    args = parser.parse_args()
    if not __debug__:
        parser.error("assertions required")
    assert nearest((-460, -380)) == [(480, (-940, -380)), (480, (20, -380))]
    assert nearest((-460, 420))[0] == (0, (-460, 420))
    reference()
    proposals(args.bellicourt)
