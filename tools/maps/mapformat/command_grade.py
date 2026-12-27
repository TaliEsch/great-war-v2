"""Compare finished HQ pads to every 1916 campaign start. Keep the original flag limit."""

import argparse
import json
import re
from hashlib import sha256
from math import hypot, isfinite
from pathlib import Path

import numpy as np

from tools.maps.editor import parse_sob
from tools.maps.skirmish import MARKER
from tools.twwf.validation import number, require, unique

from . import ch, finish, scene, ted, ted_container, ted_content
from .cpd import CELL_SIZE

# Sorted basename, NUL, raw SHA-256 per file. Bind the measurements to the
# 13 dated terrains and 31 control layers, not just a plausible file count.
STOCK = "72a50c0ab456492f4b6994b8def8a2d474dc23a85cd6dc75694a77e06b8da88a"
TERRAINS, CONTROLS, STOCK_FLAGS = 13, 31, 141
FLAG_CLEARANCE = 5000
LEGACY = 0.085
RADIUS = 3
SPAWN_LIST = 3799588479
FLAG = re.compile(r"CAPTURE_POINT_(ALLIED|GERMAN)_0[123]")


def _inventory(stock):
    paths = [*stock.glob("FAR_*_1916.TED"), *stock.glob("FAR_*_CTRL.SOB")]
    digest = sha256()
    files = {}
    for path in sorted(paths):
        require(path.is_file() and not path.is_symlink(), f"not a stock file: {path.name}")
        data = path.read_bytes()
        digest.update(path.name.encode() + b"\0" + sha256(data).digest())
        files[path.name] = data
    require(digest.hexdigest() == STOCK, "changed or incomplete 1916 terrain/control set")
    return files


def _records(data):
    # Binary CTRL: headers and leaf bytes are interleaved, unlike TED's separate TOC.
    raw = ch.first_part(data)[2]
    cursor = 0

    def read(depth):
        nonlocal cursor
        require(depth < ted_container.DEPTH and cursor + ch.PAIR.size <= len(raw), "short SOB record")
        tag, size = ch.PAIR.unpack_from(raw, cursor)
        cursor += ch.PAIR.size
        if size >= ted_container.BRANCH:
            return tag, [read(depth + 1) for _ in range(size - ted_container.BRANCH)]
        cursor += size
        require(cursor <= len(raw), "short SOB payload")
        return tag, raw[cursor - size : cursor]

    while cursor < len(raw):
        yield read(0)


def _one(nodes, *path):
    for tag in path:
        (nodes,) = [value for key, value in nodes if key == tag]
    return nodes


def _object(nodes, child=False):
    header, key, component = (3, 11, 4) if child else (126, 3, scene.COMPONENT)
    name = ted_content.fields(_one(nodes, header))[key]
    require(len(name) >= ted_content.SHORT.size, "truncated control type")
    require(ted_content.SHORT.unpack_from(name)[0] == len(name) - ted_content.SHORT.size, "bad type length")
    kind = name[ted_content.SHORT.size :].decode("ascii")
    parts = [item for tag, group in nodes if tag == component for item in group]
    if not child and kind == "SPAWNER":
        # The parent's transform is offset. Only the typed capture child is a pad.
        return _object(_one(parts, SPAWN_LIST, 1, 2), child=True)
    require(bool(FLAG.fullmatch(kind)) if child else kind == MARKER, "unexpected stock control type")
    xyz = scene.XYZ.unpack(ted_content.fields(_one(parts, scene.TRANSFORM))[0])
    require(all(map(isfinite, xyz)), "invalid stock coordinate")
    return kind, xyz[:2]


def _stock_sites(data):
    for tag, nodes in _one(_records(data), 140):
        require(tag == scene.OBJECT, "unexpected control record")
        yield _object(nodes)


def _gradient(data):
    layer = ted.Terrain(data)
    z = layer.heights[ted.BASE].astype(np.float64) * ted.STEP
    require(z.shape == layer.shape and np.isfinite(z).all(), "invalid height plane")
    dy, dx = np.gradient(z, CELL_SIZE)
    return np.hypot(dx, dy)


def _pad(gradient, xy):
    x, y = xy
    rows, cols = gradient.shape
    row = round(number(y, -1e7) / CELL_SIZE + (rows - 1) / 2)
    col = round(number(x, -1e7) / CELL_SIZE + (cols - 1) / 2)
    require(RADIUS <= row < rows - RADIUS and RADIUS <= col < cols - RADIUS, f"clipped pad {xy}")
    patch = gradient[row - RADIUS : row + RADIUS + 1, col - RADIUS : col + RADIUS + 1]
    value = float(patch.mean())
    require(isfinite(value), "invalid pad gradient")
    return dict(xy=xy, row=row, column=col, mean=value)


def spacing(hqs, flags):
    """Compare every capture centre to both command posts in the deployment plane."""
    require(hqs.keys() == {"S", "N"} and flags, "missing command or flag positions")
    pairs = []
    for side, (x, y) in hqs.items():
        for flag, (a, b) in flags.items():
            distance = hypot(x - a, y - b)
            require(isfinite(distance), "invalid flag spacing")
            pairs.append((distance, flag, side))
    minimum, flag, hq = min(pairs)
    return dict(
        minimum=minimum,
        required=FLAG_CLEARANCE,
        flag=flag,
        hq=hq,
        status="PASS" if minimum >= FLAG_CLEARANCE else "FAIL",
    )


def _samples(gradient, sites):
    hqs, flags = {}, {}
    positions = set()
    for kind, xy in sites:
        sample = _pad(gradient, xy)
        require(xy not in positions, "duplicate pad")
        positions.add(xy)
        if kind == MARKER:
            require(xy[1] != 0, "unassigned HQ")
            key = "S" if xy[1] < 0 else "N"
            require(key not in hqs, "duplicate HQ")
            hqs[key] = sample
        else:
            require(FLAG.fullmatch(kind) and kind not in flags, "invalid capture point")
            flags[kind] = sample
    require(hqs.keys() == {"S", "N"} and flags, "missing command or flag pads")
    gap = spacing({k: p["xy"] for k, p in hqs.items()}, {k: p["xy"] for k, p in flags.items()})
    return dict(hqs=hqs, flags=flags, spacing=gap)


def calibrate(stock):
    """Measure both control sides and V1s on their family's 1916 terrain, without deduplication."""
    files = _inventory(stock)
    layers = []
    terrains = [name for name in files if name.endswith("_1916.TED")]
    for name in terrains:
        family = name.removesuffix("_1916.TED")
        gradient = _gradient(files[name])
        for ctrl in files:
            if ctrl.startswith(family + "_") and ctrl.endswith("_CTRL.SOB"):
                pads = _samples(gradient, _stock_sites(files[ctrl]))
                layers.append(dict(terrain=name, control=ctrl, **pads))
    require(len(terrains) == TERRAINS and len(layers) == CONTROLS, "incomplete stock coverage")
    require(sum(len(layer["flags"]) for layer in layers) == STOCK_FLAGS, "missing stock flags")
    starts = [
        dict(terrain=layer["terrain"], control=layer["control"], side=side, **pad)
        for layer in layers
        for side, pad in layer["hqs"].items()
    ]
    winner = max(starts, key=lambda sample: sample["mean"])
    return dict(sha256=STOCK, layers=layers, minimum=min(s["mean"] for s in starts), winner=winner)


def _actual(doc):
    parents = {o["id"] for o in doc["objects"] if o["type"] == "SPAWNER" and o["parent"] is None}
    for obj in doc["objects"]:
        kind = obj["type"]
        if kind == "SPAWNER":
            require(obj["parent"] is None, "nested spawner")
            continue
        if kind == MARKER:
            require(obj["parent"] is None, "nested HQ")
        else:
            require(obj["parent"] in parents, "missing or reused capture spawner")
            parents.remove(obj["parent"])
        yield kind, tuple(obj["xyz"][:2])
    require(not parents, "empty capture spawner")


def _layout(spec, counts, pads):
    def point(item):
        x, y = item["xy"]
        return number(x, -1e7), number(y, -1e7)

    hqs = {side: point(item) for side, item in spec["hqs"].items()}
    require(hqs == {k: p["xy"] for k, p in pads["hqs"].items()}, "HQ mismatch")
    flags = spec["flags"]
    require(flags.keys() in ({"attacker", "defender"}, {"south", "north"}), "missing flag side")
    require(counts in ([2, 2], [3, 3]), "unexpected flag counts")
    expected = []
    for group in flags.values():
        require(len(group) == counts[0], "missing layout flag")
        expected.extend(point(f) for f in (group.values() if isinstance(group, dict) else group))
    actual = pads["flags"]
    names = {f"CAPTURE_POINT_{side}_0{i}" for side in ("ALLIED", "GERMAN") for i in range(1, counts[0] + 1)}
    require(actual.keys() == names and sorted(expected) == sorted(p["xy"] for p in actual.values()), "flag mismatch")


def _check(value, limit):
    return dict(maximum=value, limit=limit, status="PASS" if value <= limit else "FAIL")


def _review(folder, limit):
    clean = folder / "clean"
    spec = json.loads((folder / "input" / (folder.name + ".json")).read_bytes(), object_pairs_hook=unique)
    meta = json.loads((clean / finish.META).read_bytes(), object_pairs_hook=unique)
    require(
        spec["map_id"] == folder.name and all(spec[k] == meta[k] for k in ("map_id", "leaf", "depth")), "wrong field"
    )
    leaf = spec["leaf"]
    require(re.fullmatch(r"V2_[A-Z0-9_]+_1916", leaf), "invalid field name")
    files = finish.members(clean, leaf)
    terrain, ctrl = files[leaf + ".ted"], leaf + "_CTRL.sob"
    gradient = _gradient(terrain)
    doc = parse_sob(clean / ctrl, files[ctrl])[1]
    require(list(gradient.shape) == meta["shape"], "wrong terrain dimensions")
    require(doc["size"] == [n * CELL_SIZE for n in reversed(gradient.shape)], "wrong control dimensions")
    pads = _samples(gradient, _actual(doc))
    _layout(spec, meta["flags_per_side"], pads)
    hq, flag = (max(p["mean"] for p in pads[k].values()) for k in ("hqs", "flags"))
    checks = dict(hq=_check(hq, limit), flag=_check(flag, LEGACY), spacing=pads["spacing"])
    return dict(
        field=folder.name,
        terrain_sha256=sha256(terrain).hexdigest(),
        control_sha256=doc["sha256"],
        **pads,
        checks=checks,
        legacy_site_pad_max_slope=_check(max(hq, flag), LEGACY),
        status="PASS" if all(c["status"] == "PASS" for c in checks.values()) else "FAIL",
    )


def main():
    """Emit a single JSON report. A numerical failure never hides the remaining fields."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock", type=Path)
    parser.add_argument("fields", type=Path, nargs="+")
    args = parser.parse_args()
    require(len({p.name for p in args.fields}) == len(args.fields), "duplicate field")
    calibration = calibrate(args.stock)
    fields = [_review(p, calibration["winner"]["mean"]) for p in args.fields]
    print(json.dumps(dict(calibration=calibration, fields=fields), allow_nan=False, indent=2))
    return int(any(f["status"] != "PASS" for f in fields))


if __name__ == "__main__":
    raise SystemExit(main())
