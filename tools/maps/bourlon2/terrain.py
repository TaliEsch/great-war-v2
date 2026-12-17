"""Frozen design geometry and raster layers for the Bourlon comparisons."""

import json
import re
from copy import deepcopy
from functools import lru_cache
from itertools import combinations
from math import dist
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from tools.maps.mapformat.design import COLS, HIGH, LOW, ROWS, design, encode
from tools.maps.mapformat.design import pixel as sample_pixel
from tools.maps.topology import require

HALF_WIDTH = 13660
HALF_HEIGHT = 16760
TRACKING_GAP = 5200
REQUIRED_MARGIN = 400
MIN_OFFSET = 1200
MAX_OFFSET = 1600
XY_AXES = 2
RESERVE_LIMIT = 11400
MAX_BUFFER = 2000
BLOCKED = 10
MAX_SLOPE = 0.18


ROOT = Path(__file__).resolve().parents[3]
SPEC = ROOT / "maps/bourlon/field.json"
D = json.loads(SPEC.read_text())
SIZE = COLS, ROWS
OLD = "V2_BOURLON_00"


def pixel(p):
    """Convert world coordinates to the north-up design raster."""
    return sample_pixel(*p)


def height(z, p):
    """Decode the design height at one point."""
    c, r = pixel(p)
    return round(LOW + int(z[r, c]) * (HIGH - LOW) / 255, 2)


def box(rect):
    """Convert world bounds to inclusive raster corners."""
    a, b, c, d = rect
    return pixel((a, d)), pixel((c, b))


def clearance(p, rect):
    """Minimum signed distance to a rectangle edge."""
    x, y = p
    a, b, c, d = rect
    return min(x - a, c - x, y - b, d - y)


def validate_regions(d, z):
    frame = dict(
        patches=[22, 27],
        pixels=[COLS, ROWS],
        origin=[341, 419],
        step=40,
        north="+Y",
        half=[13660, 16760],
        skirt=1220,
        band=1040,
        range=[LOW, HIGH],
        water=0,
    )
    require(d["prefix"] == OLD and d["frame"] == frame, "frame")
    require(z.shape == (ROWS, COLS) and z.dtype == np.uint8 and height(z, (0, 0)) > 0, "height")
    zones = d["regions"]
    require(set(zones) == set("SNABXY"), "region plan")
    for k, suffix in zip(
        "SABXYN", ("Allied_Home", "Allied_01", "Allied_02", "German_01", "German_02", "German_Home"), strict=False
    ):
        name, a, b, c, e = zones[k]
        require(
            name == suffix and -HALF_WIDTH <= a < c <= HALF_WIDTH and -HALF_HEIGHT <= b < e <= HALF_HEIGHT,
            "region role",
        )
    for (_, a, b, c, e), (_, i, j, u, v) in combinations(zones.values(), 2):
        require(c <= i or u <= a or e <= j or v <= b, "overlapping regions")
    require(set(d["claims"]) == set("ABXY") and set(d["commands"]) == set("SN"), "roles")
    return zones


def point_records(d, z, points, pads, zones):
    records = {}
    for k, p in points.items():
        if k in ("S", "N"):
            role = "MARKER_PLAYER_START_" + d["commands"][k][0]
        elif k in d["claims"]:
            role = "CAPTURE_POINT_" + zones[k][0].upper() + "_000"
        elif k.startswith("m"):
            role = f"REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT_{int(k[1:]):03d}"
        else:
            role = "survey anchor only; do not place"
        records[k] = dict(xy=p, pixel=pixel(p), height=height(z, p), pad=pads[k], role=role)
    return records


def layout(d, z, blocked):
    """Check regions, control pads, reinforcement strips and spacing."""
    zones = validate_regions(d, z)
    interior = [-11400, -14500, 11400, 14500]
    playable = [-12440, -15540, 12440, 15540]
    points, pads = {}, {}

    def pad(key, zone, p, radius):
        """Reject wet, blocked or misplaced pads before recording their centres."""
        require(all(type(v) is int for v in p), "coordinate")
        require(
            clearance(p, d["regions"][zone][1:]) >= radius and clearance(p, interior) >= radius, "zone clearance " + key
        )
        x, y = p
        (left, t), (r, b) = box((x - radius, y - radius, x + radius, y + radius))
        require(not blocked[t : b + 1, left : r + 1].any(), "obstruction " + key)
        require(LOW + int(z[t : b + 1, left : r + 1].min()) * (HIGH - LOW) / 255 > 0, "wet pad")
        points[key], pads[key] = p, radius

    for k, (start, faction, x, y) in d["commands"].items():
        require([start, faction] == (["000", "Faction1"] if k == "S" else ["001", "Faction2"]), "seat")
        require((x - 20) % 960 == (y - 1220) % 1600 == 0, "grid hypothesis")
        pad(k, k, (x, y), 1600)
    for k, (label, x, y) in d["claims"].items():
        require(label == D["claims"][k][0], "claim role")
        pad(k, k, (x, y), 800)
    for a, b in combinations(d["claims"], 2):
        require(max(abs(x - y) for x, y in zip(points[a], points[b], strict=False)) > TRACKING_GAP, "tracking spacing")
    require([e[0] for e in d["exits"]] == list("SSSNNNABXY"), "magnet roles")
    for i, (zone, x, y, u, v) in enumerate(d["exits"]):
        flag = (x, y)
        for p in (flag, (x + 75, y + 75)):
            require(
                clearance(p, playable) >= REQUIRED_MARGIN
                and clearance(p, interior) <= -REQUIRED_MARGIN
                and clearance(p, d["regions"][zone][1:]) >= REQUIRED_MARGIN,
                "band",
            )
        require((x == u) != (y == v) and MIN_OFFSET <= dist(flag, (u, v)) <= MAX_OFFSET, "offset")
        (left, t), (r, b) = box((min(x, u) - 400, min(y, v) - 400, max(x, u) + 400, max(y, v) + 400))
        require(not blocked[t : b + 1, left : r + 1].any(), "exit obstruction")
        require(LOW + int(z[t : b + 1, left : r + 1].min()) * (HIGH - LOW) / 255 > 0, "wet exit")
        # Sweep a disc down the flag-to-interior segment, not just endpoints.
        for k, radius in pads.items():
            a, b = points[k]
            nearest = (max(min(x, u), min(a, max(x, u))), max(min(y, v), min(b, max(y, v))))
            require(dist((a, b), nearest) >= radius + 400, "exit spacing " + k)
        pad("e" + str(i), zone, (u, v), 400)
        points["m" + str(i)], pads["m" + str(i)] = flag, 400
    for a, b in combinations(points, 2):
        require(dist(points[a], points[b]) >= pads[a] + pads[b], "spacing " + a + b)
    return point_records(d, z, points, pads, zones)


def routes(d, widths, inks):
    """Draw the planned roads in pass order."""
    for width, ink in zip(widths, inks, strict=True):
        for i, road in enumerate(D["roads"]):
            d.line(list(map(pixel, road)), ink, width + (2 if i in (0, 1) else 0), joint="curve")


def road_mask():
    """Rasterize the required clear road footprint."""
    im = Image.new("L", SIZE)
    routes(ImageDraw.Draw(im), [7], [255])
    return np.asarray(im, bool)


OPTIONS = ROOT / "maps/bourlon2/options.json"
VARIANTS = json.loads(OPTIONS.read_text())
TITLE = "V2_BOURLON_01"
Z = encode(design("cambrai").relief())
GOALS = {k: tuple(v[1:]) for k, v in D["claims"].items()}
SCENARIOS = ROOT / "maps/bourlon2/scenarios.json"
CONFIG = json.loads(SCENARIOS.read_text())
SEATS = CONFIG["seats"]
RESERVES = {k: tuple(xy) for k, xy in CONFIG["reserves"].items()}
CASES = CONFIG["cases"]
WITHHELD = CONFIG["withheld"]
require(
    VARIANTS
    and CASES
    and "withheld" not in CASES
    and all(re.fullmatch("[a-z][a-zA-Z0-9]*", name) for name in VARIANTS.keys() | CASES.keys()),
    "unsafe experiment label",
)
require(
    list(SEATS.items()) == [("allied", "AB"), ("central", "XY")] and "".join(SEATS.values()) == "".join(GOALS),
    "control roles",
)
require(
    set(RESERVES) == {"g22", "g62", "g26", "g66"}
    and all(
        len(p) == XY_AXES and all(type(v) is int and abs(v) < RESERVE_LIMIT and v % 40 == 0 for v in p)
        for p in RESERVES.values()
    ),
    "reserve positions",
)
for case in [*CASES.values(), WITHHELD]:
    require(
        case.keys() <= {"factor", "cut", "hq", "buffer", "fixed", "porous", "short"}
        and all(type(case[k]) is bool for k in case.keys() & {"fixed", "porous", "short"})
        and all(
            type(case[k]) is int and 0 < case[k] <= MAX_BUFFER and case[k] % 40 == 0
            for k in case.keys() & {"hq", "buffer"}
        )
        and ("cut" not in case or case["cut"] in D["stress"])
        and type(case.get("factor", 1)) is int
        and 1 <= case.get("factor", 1) < BLOCKED,
        "scenario",
    )


def plan(name):
    """Apply one named option without mutating the base design."""
    d = deepcopy(D)
    d.pop("gaps")
    if name != "lane":
        d["prefix"] = TITLE
    opt = VARIANTS[name]
    for key in opt["omit"]:
        del d["stands"][key]
    d["stands"].update(deepcopy(opt.get("stands", {})))
    for i, y in enumerate(opt.get("sideY", []), 6):
        d["exits"][i][2] = d["exits"][i][4] = y
    return d


def origins(name):
    """Collect the active exit and reserve positions."""
    return {f"e{i}": tuple(row[-2:]) for i, row in enumerate(plan(name)["exits"])} | RESERVES


@lru_cache(None)
def layers(name):
    """Rasterize separate wood, plug and village footprints."""
    wood = Image.new("L", SIZE)
    plug = Image.new("L", SIZE)
    for key, pts in plan(name)["stands"].items():
        ImageDraw.Draw(wood).polygon(list(map(pixel, pts)), 1)
        if key.endswith("plug"):
            ImageDraw.Draw(plug).polygon(list(map(pixel, pts)), 1)
    town = Image.new("L", SIZE)
    for rect in D["village"]:
        ImageDraw.Draw(town).rectangle(box(rect), 1)
    return tuple(np.asarray(im, bool) for im in (wood, plug, town))


def clearances(name, blocked, *, preserve_village=False):
    """Apply the same design corridors and anchors to planned and measured grids."""
    d = plan(name)
    points = layout(dict(d, prefix=OLD), Z, blocked)
    require(not (blocked & road_mask()).any(), "road seam")
    seams = [
        (-2720, -320, -2200, 800),
        (-200, -4400, 200, 4400),
        (-5640, -3600, -4760, 3200),
        (4200, -3600, 5080, 3200),
    ]
    if name != "lane":
        seams.append((1880, -480, 2840, 680))
    for rect in seams + (d["village"] if preserve_village else []):
        (a, b), (c, e) = box(rect)
        require(not blocked[b : e + 1, a : c + 1].any(), f"blocked seam {rect}")
    return points


def check(name):
    """Check planned clearances and relief against the calibrated design."""
    d = plan(name)
    wood, _, town = layers(name)
    require(d["prefix"] == (OLD if name == "lane" else TITLE), "prefix")
    points = clearances(name, wood | town)
    dz = (HIGH - LOW) / 255
    y, x = np.diff(Z.astype(int), axis=0), np.diff(Z.astype(int), axis=1)
    slope = float(np.hypot(x[:-1, :], y[:, :-1]).max() * dz / 40)
    require(LOW + int(Z.min()) * dz > 0 and slope < MAX_SLOPE, "relief")
    anchors = [(-7600, 7800), (4640, -2880), (-5200, -2720), (0, 0), (4640, 2640)]
    stats = dict(
        levels=[int(Z.min()), int(Z.max())],
        max_gradient=slope,
        anchors=[dict(xy=p, pixel=pixel(p), gray=int(Z[pixel(p)[1], pixel(p)[0]]), z=height(Z, p)) for p in anchors],
    )
    return points, stats


@lru_cache(None)
def dilation(name, buffer, porous):
    """Buffer villages and any solid plugs on the design grid."""
    _, plug, town = layers(name)

    def expand(layer, width):
        """Expand one footprint by the requested world distance."""
        return np.asarray(
            Image.fromarray(layer.astype("uint8")).filter(ImageFilter.MaxFilter(1 + 2 * (width // 40))), bool
        )

    hard = expand(town, buffer)
    return hard if porous else hard | expand(plug, 240)


def surface(name, case):
    """Build model costs and labelled terminal pads for this scenario."""
    wood = layers(name)[0]
    cost = np.where(wood, case.get("factor", 1), 1).astype("uint8")
    cost[dilation(name, case.get("buffer", 240), case.get("porous", False))] = 0

    def close(rect):
        """Close a rectangular stress area on this cost raster."""
        (a, b), (c, e) = box(rect)
        cost[b : e + 1, a : c + 1] = 0

    if "cut" in case:
        close(D["stress"][case["cut"]])
    if "hq" in case:
        r = case["hq"]
        for _, _, x, y in D["commands"].values():
            close((x - r, y - r, x + r, y + r))
    # Pads uniquely labelled, so only an artificial last leg to that very
    # centre can enter one. Never remove an existing obstruction.
    for i, (x, y) in enumerate(GOALS.values(), 10):
        (a, b), (c, e) = box((x - 800, y - 800, x + 800, y + 800))
        pad = cost[b : e + 1, a : c + 1]
        pad[pad > 0] = i
    return cost
