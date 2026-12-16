"""F1b: falsify an 'always adjacent' assumption, not a legal placement check."""

from collections import Counter
from math import dist
import re
from editor import read_sob
from fort_grid import BASE, LINK, SRC, dimensions, endpoints, positions


def inventory(path):
    # Count all rows, including other objects, when looking for a clear neighbourhood.
    text = path.read_text()
    assert "--[" not in text
    text = re.sub(r"--[^\n]*", "", text)
    rows = []
    for row in re.split(r"\n\s*\},\s*\n\s*\{\s*\n", text):
        data = dict(re.findall(r'\["(\w+)"\]\s*=\s*"?([-.\w]+)', row))
        name = data["ObjectType"]
        kind = BASE if name.startswith(BASE) else LINK if name.startswith(LINK) else "other"
        rows.append((kind, (float(data["X"]), float(data["Y"])), float(data["Facing"])))
    assert len(rows) == text.count('"ObjectType"')
    assert [r for r in rows if r[0] != "other"] == list(positions(path))
    return rows


def margins(rows, radii):
    data = [
        (i, endpoints(p, a, radii[k], mode))
        for i, (k, p, a) in enumerate(rows)
        if k in radii
        for mode in ("grid", "literal")
    ]
    for i, (k, p, a) in enumerate(rows):
        if k != BASE:
            continue
        # Conservative: permit a mix of conventional and grid endpoints on adjacent pieces.
        own = [pt for j, ends in data if i == j for pt in ends]
        other = [pt for j, ends in data if i != j for pt in ends]
        separation = min(dist(p, q) for j, (_, q, _) in enumerate(rows) if j != i)
        endgap = min(dist(u, v) for u in own for v in other)
        if separation > 2048:
            assert endgap > 128 - 1.0e-6
        yield p, endgap, separation


def sample(radii):
    base = SRC.parents[1] / "SampleMods/SkirmishTestMap/Data"
    (sob,) = (base / "Art/Maps/ServerObjects").glob("*_CTRL.sob")
    claims = [
        o["xyz"][:2] for o in read_sob(sob)["objects"] if o["parent"] and (o["name"] or "").startswith("CAPTURE_POINT_")
    ]
    assert len(claims) == 4
    files = sorted((base / "luaversions/current/lua/TrenchTemplates").glob("*_PLAYER.lua"))
    assert len(files) == 2
    for path in files:
        assert path.read_bytes() == path.with_name(path.name.replace("_PLAYER", "")).read_bytes()
        rows = inventory(path)
        gaps = [min(dist(p, c) for c in claims) for k, p, _ in rows if k == BASE]
        print(
            path.name,
            "nearest child; counts <= 2200/3004/3236/3423",
            min(gaps),
            [sum(d <= limit for d in gaps) for limit in (2200, 3004, 3236, 3423)],
            "of",
            len(gaps),
        )
        print("sample endgap >64, separation >2048", Counter((g > 64, s > 2048) for _, g, s in margins(rows, radii)))


def survey():
    radii = dimensions()
    test = [(BASE, (0, 0), 90), (BASE, (1920, 0), 90), (LINK, (5000, 0), 90)]
    assert all(g < 0.1 and s == 1920 for _, g, s in margins(test, radii))
    test.append(("other", (0, 10), 0))
    assert next(margins(test, radii))[2] == 10
    root = SRC / "lua/lua/TrenchTemplates"
    text = (root / "INSTANCE_TRENCH_LIST.lua").read_text()
    refs = re.findall(r'\["(PLAYER|AI)_TrenchData(North|South)(?:_00[012])?"\]\s*=\s*"TrenchTemplates\.(\w+)"', text)
    assert len(refs) == len({name for _, _, name in refs}) == 120
    available = list(root.glob("FAR_*x*_MAP_*TMP*.lua"))
    by_name = {p.stem.upper(): p for p in available}
    assert len(by_name) == len(available) == 136
    counts, files = Counter(), Counter()
    for role, side, name in refs:
        assert "_TMP_" + side.upper() + "_" in name and name.endswith("_PLAYER") == (role == "PLAYER")
        path = by_name[name.upper()]
        if name != path.stem:
            print("case only", name)
        rows = inventory(path)
        occupied = False
        for point, gap, nearest in margins(rows, radii):
            counts[role, side, "total"] += 1
            counts[role, side, "no end"] += gap > 64
            counts[role, side, "clear"] += nearest > 2048
            occupied |= nearest > 2048
            if nearest > 2048 and role == "PLAYER":
                print(name, "clear player case", point, round(nearest, 1))
        files[role, side, "total"] += 1
        files[role, side, "clear"] += occupied
    for role in ("PLAYER", "AI"):
        for side in ("North", "South"):
            print(
                role,
                side,
                "total / no end / clear; files total / clear",
                [counts[role, side, k] for k in ("total", "no end", "clear")],
                [files[role, side, k] for k in ("total", "clear")],
            )
    sample(radii)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("assertions required")
    survey()
