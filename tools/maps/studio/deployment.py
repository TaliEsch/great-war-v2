"""Compare one redacted [V2CHK] observation with the ordinary editor control.

No log discovery, file search or game requests. Raw runs are not inputs.
"""

if __name__ == "__main__" and not __package__:
    from _cli import as_module

    as_module(__file__)

import argparse
import re
import sys
from decimal import Decimal
from itertools import pairwise
from pathlib import Path

from tools.maps.historical.bellicourt.field import OBJECTS, PINS
from tools.maps.skirmish import parse_sob, records, scalar
from tools.maps.studio.bundle import NAMES, ROLES, SECTORS
from tools.maps.studio.cross_bundle import EXPORT
from tools.maps.studio.crossing import OUTPUT, TARGETS, TITLE, digest, require

MASK_BITS = 32
EXPECTED_ALIASES = 15
REPORT_LINES = 22
LINE_LIMIT = 160
REPORT_BYTES = 4096


COMMANDS = ("PLAYER_COMMAND_TRENCH", "GERMAN_COMMAND_TRNCH")
PHASES = ("entry", "start", "deployment", "offer", "reply", "battle")


def reference(folder):
    """Map Lua role to saved XY, expected single capture mask, team group or None."""
    objects = {}
    expected = {**TARGETS, **ROLES["SHARED"]}
    for shared, stem in enumerate((OUTPUT, TITLE + "_SHARED")):
        rel = OBJECTS + stem + ".sob"
        path = folder / rel
        raw = path.read_bytes()
        require((len(raw), digest(raw)) == (PINS[rel] if shared else EXPORT[".sob"]), "wrong skirmish pair")
        root, doc = parse_sob(path, raw)
        review = []
        for role, obj in records(root, doc, shared, review):
            key = obj["name"]
            require(key not in objects and tuple(obj["xyz"][:2]) == expected[key], "anchor drift")
            objects[key] = role
        require(not review, "unreviewed object")
    require(objects.keys() == expected.keys() and doc["regions"] == NAMES, "territory list")
    bits = [
        int(scalar(node, "TERRAIN_REGION_INSTANCE_BITINDEX_MC"))
        for node in root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_CHUNK"]')
    ]
    require(len(set(bits)) == len(bits) == len(NAMES) and min(bits) >= 0 and max(bits) < MASK_BITS, "bit indices")
    result = {}
    for key, sector in zip(expected, [6, 7, 0, 3, 4] + SECTORS["SHARED"], strict=True):
        role = objects[key]
        name = COMMANDS["SN".index(role)] if role in ("S", "N") else key
        faction = None if role.startswith("M") else int(role in ("N", "X", "Y"))
        result[name] = (*expected[key], 1 << bits[sector], faction)
    require(tuple(result)[:2] == COMMANDS and len(result) == EXPECTED_ALIASES, "command aliases")
    return result, sum(1 << bit for bit in bits)


def compare(rows, ref, seat, reply):
    """No silent tolerances: native rounding or a relocated HQ require review."""
    require(seat in ("allied", "german") and reply in ("accept", "decline"), "lobby inputs")
    require(
        len(rows) == REPORT_LINES and all(len(r) <= LINE_LIMIT and r.isascii() for r in rows),
        "need one complete redacted run",
    )
    require(rows[0] == "entry early human=? ai=?" and rows[2] == "human=" + seat, "entry or seat mismatch")
    anchors, mask = ref
    teams = {}
    extra = {}
    for row, (key, (x, y, bit, group)) in zip(rows[3:18], anchors.items(), strict=True):
        team = "" if group is None else r" team=(\d+)"
        m = re.fullmatch(key + r" x=(-?\d+(?:\.\d+)?) y=(-?\d+(?:\.\d+)?) bits=(-?\d+)" + team, row)
        require(m, "missing, wrong order or unknown: " + key)
        require((Decimal(m[1]), Decimal(m[2])) == (x, y), "review position: " + key)
        value = int(m[3])
        require(-(2**31) <= value < 2**32 and value & mask == bit, "review territory: " + key)
        if other := value & ~mask & 0xFFFFFFFF:
            extra[key] = other
        if group is not None:
            require(teams.setdefault(group, int(m[4])) == int(m[4]), "review owner: " + key)
    require(teams[0] != teams[1], "opposing teams merged")
    supply = []
    for stage, row in zip(("start", "deployment", "offer", reply, "battle"), [rows[1], *rows[18:]], strict=True):
        m = re.fullmatch(stage + r" ready human=(\d+(?:\.\d+)?) ai=(\d+(?:\.\d+)?)", row)
        require(m, "review ordering, choice or supply: " + stage)
        supply.append(tuple(map(float, m.groups())))
    changes = {
        f"{a} to {b}": (h2 - h1, c2 - c1)
        for (a, b), (h1, c1), (h2, c2) in zip(pairwise(PHASES[1:]), supply[:-1], supply[1:], strict=True)
    }
    return dict(allied=teams[0], german=teams[1], start=supply[0], human_ai_changes=changes, other_bits=extra)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("seat", choices=["allied", "german"])
    parser.add_argument("reply", choices=["accept", "decline"])
    args = parser.parse_args()
    # Fixed private probe only. Input must have been reduced to the marker lines already.
    data = sys.stdin.buffer.read(4097)
    require(len(data) <= REPORT_BYTES, "not one short report")
    rows = data.decode("ascii").splitlines()
    require(all(row.startswith("[V2CHK] ") for row in rows), "only redacted [V2CHK] lines")
    folder = Path(__file__).resolve().parents[3] / "work/lead-editor/observe-solo-smoke-8iks5m7v/V2"
    print(compare([row[8:] for row in rows], reference(folder), args.seat, args.reply))
    print("Review only: not evidence of live exits, purchases or grants.")
