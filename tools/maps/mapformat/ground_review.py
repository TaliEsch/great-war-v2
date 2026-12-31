"""Read-only review of the join, surface detail and road ends in the direction of advance."""

import argparse
import json
import re
from hashlib import sha256
from importlib import import_module
from itertools import combinations, pairwise
from math import atan2, degrees, dist, pi
from pathlib import Path

import numpy as np

from tools.twwf.validation import integer, label, require, unique

from . import finish, scene, ted

# Geometry is in world units; 40 units per height cell. These use the original
# road review tolerances so visual exceptions remain visible in production.
CELL = 40
BEND_SPAN, MIN_RUN, BEND_DEGREES = 250, 60, 50
MOUTH_BAND, CLOSE_ROAD, ROAD_WIDTH, SAME_EXIT = 450, 300, 300, 60
RIDGE_RMS, RIDGE_CORRELATION, DETAIL_LOOK = 3, 0.5, 6
STOCK_COUNT, MEASUREMENTS = 13, 20
REFERENCE_RIM, REFERENCE_ROW = 31, 247
# A slightly more uniform whole field needs a rendered comparison, not a reroll.
FIELD_CV, FRESH_CV, MAX_CV = 0.51, 0.54, 1.50


def _smooth(values):
    # 31-cell box used in the original ridge and ground-detail comparisons.
    return np.convolve(np.pad(values, 15, mode="edge"), np.ones(31) / 31, "valid")


def _detail(z):
    smooth = np.apply_along_axis(_smooth, 0, np.apply_along_axis(_smooth, 1, z))
    return float((z - smooth).std())


def _ridges(z, rim, join):
    # Keep the original eight 2,000-unit belts (+880 after the join on the
    # large fields). On shorter advances move the last belt back inside play.
    a = z[:, rim + 5 : -rim - 5]
    hp = a - np.apply_along_axis(_smooth, 1, a)
    y = (np.arange(len(z)) - (len(z) - 1) / 2) * 40
    edge = min(join + 16000 + 880, y[-rim - 1] + 20)
    for start in range(join + 880, int(edge), 2000):
        lo = min(start, edge - 2000)
        i = np.searchsorted(y, lo + 200)
        u, v = hp[i], hp[i + 30]
        corr = float(np.corrcoef(u, v)[0, 1]) if u.std() and v.std() else 0.0
        rms = float(hp[(y >= lo) & (y < lo + 2000)].std())
        yield dict(start=float(lo), rms=rms, corr=corr, failed=bool(rms > RIDGE_RMS and corr >= RIDGE_CORRELATION))


def _turns(points):
    path = [p[:2] for p in points]
    for j, here in enumerate(path[1:-1], 1):
        before = next((p for p in reversed(path[:j]) if dist(p, here) >= BEND_SPAN), path[0])
        after = next((p for p in path[j + 1 :] if dist(p, here) >= BEND_SPAN), path[-1])
        if min(dist(before, here), dist(after, here)) < MIN_RUN:
            continue
        delta = atan2(after[1] - here[1], after[0] - here[0]) - atan2(here[1] - before[1], here[0] - before[0])
        turn = abs(degrees((delta + pi) % (2 * pi) - pi))
        if turn >= BEND_DEGREES:
            yield here, round(turn)


def _centres(paths):
    # A wheel track painted over a gravel road is not a junction. Use the
    # wider layer for the tip but keep every original index for the seam review.
    centre = {}
    for i, path in enumerate(paths):
        xy = tuple((p[0], p[1]) for p in path)
        key = min(xy, xy[::-1])
        if key not in centre or max(p[3] for p in path) > max(p[3] for p in paths[centre[key]]):
            centre[key] = i
    return {i: paths[i] for i in centre.values()}


def _open_tip(lines, index, tip):
    # Preserve the original 300-unit proximity check. Also report smaller
    # distances when neither painted half-width can reach the other road.
    for k, path in lines.items():
        if k == index or not any(dist(tip[:2], p[:2]) <= CLOSE_ROAD for p in path):
            continue
        for a, b in pairwise(path):
            x, y = b[0] - a[0], b[1] - a[1]
            dot = (tip[0] - a[0]) * x + (tip[1] - a[1]) * y
            t = min(1, max(0, dot / (x * x + y * y))) if x or y else 0
            reach = (tip[3] + a[3] + t * (b[3] - a[3])) / 2
            if dist(tip[:2], (a[0] + t * x, a[1] + t * y)) <= reach:
                return False
    return True


def _road_ends(paths, inside, join):
    lines = _centres(paths)
    ends, mouths = [], []
    for i, path in enumerate(paths):
        for e, rest in ((path[0], path), (path[-1], reversed(path))):
            if not inside(e):
                continue
            side = 0
            if join is not None and abs(e[1] - join) < MOUTH_BAND:
                # An exact clip can end directly on the seam. Follow it inwards
                # until its own side is known; a line along the seam is neither.
                side = next((np.sign(p[1] - join).item() for p in rest if p[1] != join), 0)
                mouths.append((i, round(e[0]), round(e[3]), side))
            if (join is None or e[1] > join or (e[1] == join and side > 0)) and i in lines and _open_tip(lines, i, e):
                ends.append((i, round(e[0]), round(e[1])))
    return ends, mouths


def roads(paths, shape, rim, join, side=None):
    """Return LOOKs including side exits. Do not turn an unexplained cluster into an automatic pass."""
    h, w = shape

    def inside(p):
        return abs(p[0]) < w * 20 and abs(p[1]) < (h - rim * 2) * 20

    turns = [
        (i, d, round(p[0]), round(p[1]))
        for i, path in enumerate(paths)
        for p, d in _turns(path)
        if inside(p) and (join is None or p[1] > join)
    ]
    ends, mouths = _road_ends(paths, inside, join)
    opposite = [
        (a, b)
        for a in mouths
        if a[2] >= ROAD_WIDTH
        for b in mouths
        if a[0] != b[0] and a[3] * b[3] < 0 and abs(a[1] - b[1]) < SAME_EXIT
    ]
    paired = {a for a, b in opposite if b[2] >= ROAD_WIDTH}
    alone = [a[:3] for a in mouths if a[2] >= ROAD_WIDTH and a not in paired]
    # Ignore a rut overlay only if there really is a main road on the other side.
    odd = [
        (a[:3], b[:3])
        for a, b in opposite
        if (a[0] < b[0] and b[2] >= ROAD_WIDTH and abs(a[2] - b[2]) > 0.05 * max(a[2], b[2]))
        or (a not in paired and b[2] < ROAD_WIDTH)
    ]
    # A road that runs out at the last grid vertex is not cut off in the
    # middle of the country. Keep the coordinates on the visual review list.
    edge = (w - 1) * CELL / 2 if side is None else side
    interior = [e for e in ends if abs(e[1]) < edge]
    cuts = [(a, b) for a, b in combinations(interior, 2) if abs(a[2] - b[2]) < CELL or abs(a[1] - b[1]) < CELL]
    # An approach tapering to a point on the first new cell is still a
    # severed road. It can escape both the broad-mouth and paired-cut tests.
    gaps = [e for e in interior if join is not None and abs(e[2] - join) <= CELL]
    return dict(turns=turns, ends=ends, mouths=mouths, widths=odd, cuts=cuts, unpaired=alone, gaps=gaps)


def review(field, rim, seam, direction, side=None):
    """Review oriented heights; report roads in actual field coordinates even on southward advances."""
    require(
        direction in ("north", "south") and rim > 0 and (not seam or rim < seam < field.shape[0] // 2),
        "invalid advance",
    )
    sign = 1 if direction == "north" else -1
    z = field.heights[ted.BASE][::sign].astype(float) * ted.STEP
    paths = [[(x, sign * y, h, width) for x, y, h, width in scene.knots(n)] for n in scene.splines(field)]
    join = (seam * 2 - len(z)) * 20 if seam else None
    report = roads(paths, z.shape, rim, join, side)
    if sign < 0:
        report["cuts"] = [[(i, x, -y) for i, x, y in pair] for pair in report["cuts"]]
        for key in ("turns", "ends", "gaps"):
            report[key] = [(*row[:-1], -row[-1]) for row in report[key]]
    report["ridge"] = list(_ridges(z, rim, join)) if seam else []
    # Keep the original 520u run-in, 280u run-out and 2,400u flanks out of the roughness sample.
    report["detail"] = _detail(z[(seam or rim) + 13 : -rim - 7, 60:-60])
    report["old"] = _detail(z[rim:seam, 60:-60]) if seam else None
    report["failed"] = bool(
        report["gaps"] or report["cuts"] or report["widths"] or any(r["failed"] for r in report["ridge"])
    )
    report["look"] = bool(report["turns"] or report["ends"] or report["unpaired"] or report["detail"] < DETAIL_LOOK)
    return report


# Keep the independent probes pinned. On 31 Dec the Coordinator applied Tali's
# 23 Dec rule (believable, not exact) to whole-field slope variation only:
# [0.51, 0.54) needs a named visual review. Stock and fresh rows stay at 0.54.
# Stock, accepted and rejected controls: maps/ground-review.md.
PROBES = {
    "check_terrain_features": "47cbee4be60e808b506c71bc028efe259696d84d0751521ec5d80aeab4a36277",
    "check_terrain_join": "e47f81337f0dde73db92bc84bc1594e6e0e18ecb812dc4ac0c883beb6bcba450",
}


def _probes():
    cam = import_module("check_generated_maps").cam
    for probe in (cam.ctf, cam.ctj):
        path = Path(probe.__file__)
        require(sha256(path.read_bytes()).hexdigest() == PROBES[path.stem], "review measurements changed")
    return cam.ctf, cam.ctj


def read_reviews(path):
    """Read explicit private approvals keyed by map ID, rejecting duplicate entries."""
    reviews = json.loads(Path(path).read_bytes(), object_pairs_hook=unique)
    require(isinstance(reviews, dict), "expected named field reviews")
    return reviews


def _approval(identity, reviews):
    name, digest = identity
    if name not in reviews:
        return None
    entry = reviews[name]
    keys = {"reviewer", "terrain", "comparison", "approved"}
    require(isinstance(entry, dict) and entry.keys() == keys, "wrong slope review fields")
    require(entry["terrain"] == digest and re.fullmatch("[0-9a-f]{64}", label(digest)), "stale slope review")
    require(re.fullmatch("[0-9a-f]{64}", label(entry["comparison"])), "comparison digest")
    require(entry["approved"] is True, "slope review not approved")
    label(entry["reviewer"])
    return entry


def whole_field_checks(checks, *, identity=None, reviews=None):
    """Apply the playable-field rule to pinned terrain results, never the fresh rows or join."""
    checks = list(checks)
    (slope,) = (item for item in checks if item["metric"] == "s_loc_cv")
    require((slope["min"], slope["max"]) == (FRESH_CV, MAX_CV), "unexpected slope variation limits")
    value = slope["value"]
    expected = "PASS" if FRESH_CV <= value <= MAX_CV else "FAIL"
    require(slope["status"] == expected, "unexpected slope verdict")
    record = dict(slope, min=FIELD_CV, render_review=FIELD_CV <= value < FRESH_CV)
    if record["render_review"]:
        approval = _approval(identity, reviews) if reviews and identity else None
        record.update(status="PASS" if approval else "LOOK", approval=approval)
    return [record if item is slope else item for item in checks]


def _windows(z, rim, row, probes):
    terrain, join = probes
    whole = terrain.evaluate_metrics(terrain.measure_window(z[rim:-rim, rim:-rim]))
    checks = {"whole": whole}
    if row:
        checks["new"] = terrain.evaluate_metrics(terrain.measure_window(z[row:-rim, rim:-rim]))
        # Its fixed 31-cell probe has no rim argument. Reflect the outermost
        # cells just as its Gaussian filter does, so the playable rectangle,
        # the seam and every real skirt cell stay in the measurement window.
        pad = REFERENCE_RIM - rim
        require(0 <= pad <= rim and join.RIM == REFERENCE_RIM, "unsupported probe rim")
        aligned = np.pad(z, pad, mode="symmetric") if pad else z
        checks["join"] = join.evaluate_metrics(join.measure_join_and_rims(aligned, row + pad))
    return checks


def calibration(stock, probes):
    """Report actual ranges and limits so the operator can audit the safety margins."""
    fields = sorted(stock.glob("FAR_*_1916.TED"))
    require(len(fields) == STOCK_COUNT, "need all 13 stock fields")
    ranges = {}
    for path in fields:
        z = ted.Terrain(path.read_bytes()).heights[ted.BASE].astype(float) * ted.STEP
        # Stock has no real join. Reproduce the probe authors' fixed sample
        # on every sheet. For production we must use the actual join instead.
        gates = _windows(z, REFERENCE_RIM, REFERENCE_ROW, probes)
        for item in gates["whole"] + gates["join"]:
            key = item["metric"]
            require(item["status"] == "PASS" and not item.get("render_review"), f"stock {path.name} failed {key}")
            record = ranges.setdefault(key, {"limits": [item["min"], item["max"]], "stock": []})
            record["stock"].append(item["value"])
    require(len(ranges) == MEASUREMENTS, "expected 12 terrain and 8 join measurements")
    for record in ranges.values():
        values = record["stock"]
        require(len(values) == len(fields), "incomplete calibration")
        record["stock"] = [min(values), max(values)]
    slope = ranges["s_loc_cv"]
    require(slope["limits"] == [FRESH_CV, MAX_CV], "stock slope limits changed")
    slope.update(stock_limits=slope["limits"], fresh_limits=[FRESH_CV, MAX_CV], limits=[FIELD_CV, MAX_CV])
    return ranges


def inspect(folder, layout, probes, *, reviews=None):
    """Review the finished bytes, not a northern proxy or a possibly stale generation report."""
    meta = json.loads((folder / finish.META).read_bytes())
    spec = json.loads(layout.read_bytes())
    require(all(meta[k] == spec[k] for k in ("map_id", "leaf", "depth")), "wrong field")
    files = finish.members(folder, meta["leaf"])
    data = files[meta["leaf"] + ".ted"]
    field = ted.Terrain(data)
    require(list(field.shape) == meta["shape"], "wrong field dimensions")
    direction = meta["attack_direction"]
    require(direction == spec.get("attack_direction", "north"), "wrong direction")
    row = meta["seam_row"]
    if integer(meta["depth"]):
        rim, _, _ = finish.span(spec, meta, field.shape[0])
        parent = Path(meta["parent_ted_path"]) if meta["parent_ted_path"] else None
        require(finish.join(spec, meta, field, parent) == data, "captured masks changed")
    else:
        require(not row and meta["parent_ted_path"] is None, "unexpected predecessor")
        height = field.shape[0]
        playable = integer(
            spec.get("grid", {}).get("playable_rows", height - 2 * spec.get("rim_cells", 0)), 1, height - 2
        )
        rim, extra = divmod(height - playable, 2)
        require(not extra, "unequal end margins")
    bounds = spec.get("full_bounds")
    if bounds is None:
        bounds = spec.get("grid", {}).get("full_bounds_xy")
    side = _edge(bounds, field.shape) if bounds is not None else None
    return _assess(data, meta, (rim, side), probes, reviews)


def _edge(bounds, shape):
    # Surveys can run from cell edge to edge or centre to centre. The spline
    # author stops half a cell inside that declared extent in *both* cases.
    (west, south), (east, north) = bounds
    h, w = shape
    require(east == -west and north == -south, "asymmetric paper bounds")
    require(2 * east in ((w - 1) * CELL, w * CELL) and 2 * north in ((h - 1) * CELL, h * CELL), "wrong paper bounds")
    return east - CELL / 2


def surface(data, meta, rim, probes, side=None):
    """Measure one surface, including older visual controls without a current recipe stamp."""
    return _assess(data, meta, (rim, side), probes, None)


def _assess(data, meta, bounds, probes, reviews):
    rim, side = bounds
    field = ted.Terrain(data)
    direction, row = meta["attack_direction"], meta["seam_row"]
    report = review(field, rim, row, direction, side)
    z = field.heights[ted.BASE].astype(float) * ted.STEP
    identity = meta["map_id"], sha256(data).hexdigest()
    oriented = finish.seen(z, direction == "north")
    windows = _windows(oriented, rim, row, probes)
    windows["whole"] = whole_field_checks(windows["whole"], identity=identity, reviews=reviews)
    report["failed"] |= any(c["status"] != "PASS" for checks in windows.values() for c in checks)
    if any(c.get("render_review") for c in windows["whole"]):
        report["look"] = True
    report.update(metrics=windows, field=identity[0], sha256=identity[1])
    return report


def main():
    """Print JSON evidence for the whole batch even if a numerical check fails."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock", type=Path)
    parser.add_argument("layouts", type=Path)
    parser.add_argument("folders", nargs="+", type=Path)
    parser.add_argument("--reviews", type=read_reviews)
    args = parser.parse_args()
    probes = _probes()
    print(json.dumps({"calibration": calibration(args.stock, probes)}, allow_nan=False))
    failed = False
    for folder in args.folders:
        report = inspect(folder, args.layouts / (folder.name + ".json"), probes, reviews=args.reviews)
        print(json.dumps(report, allow_nan=False))
        failed |= report["failed"]
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
