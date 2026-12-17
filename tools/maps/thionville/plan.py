"""Two TEST visits on one north-up Thionville field. No terrain or save edits."""

from itertools import combinations
from math import dist, hypot

from tools.maps import skirmish
from tools.maps.fort_grid import PERIOD, PHASES, endpoints
from tools.maps.mapio import MODEL, SECTORS, require

X = skirmish.PLAYABLE_X
HALF_END = 3200
STEP = 11200  # seven full triangle periods, leaving a 4800-unit neutral belt
RING = 1040  # manual p69: nominal 26 cells, not proof of a build restriction
EXIT = 1680  # sample 16 cells beyond the proposed reserve band
PARENT = 75  # Belleau child-to-parent offset on both axes (fields.survey)
# Belleau survey buffers (fields.deploy and woodland.terrain), not engine radii.
EDGE, COMMAND, FLAG, ARRIVAL, SPACING = 360, 2700, 1350, 1200, 4000
WITNESS = (2420, -1180)
NAMES = {**skirmish.STARTS, **{name + "_000": role for name, role in skirmish.CLAIMS.items()}}
REGION = {role: "Capturable_Region_" + SECTORS[role] for role in NAMES.values()}

# Local Y is relative to the seam between Home and its two forward sectors.
SITES = {
    "S": (-4300, -1180),
    "N": (4820, 1220),
    "A": (-7660, 1220),
    "B": (7700, 1220),
    "X": (-8140, -1180),
    "Y": (8180, -1180),
}
# Inward normals: three per rear (west to east), then the four switching flanks.
RESERVES = (
    *(("S", x, -HALF_END, 0, 1) for x in (-10240, -960, 10240)),
    *(("N", x, HALF_END, 0, -1) for x in (-10240, 960, 10240)),
    ("A", -X, 1440, 1, 0),
    ("B", X, 1440, -1, 0),
    ("X", -X, -1440, 1, 0),
    ("Y", X, -1440, -1, 0),
)


def margin(box, point):
    left, bottom, right, top = box
    x, y = point
    return min(x - left, y - bottom, right - x, top - y)


def _parent(point):
    return tuple(v + PARENT for v in point)


def span(point):
    # Horizontal HQ / Basic connector hypothesis (start_alignment, fort_grid).
    x, y = point
    require((x % PERIOD[0], y % PERIOD[1]) in PHASES, f"off lattice: {point}")
    return endpoints(point, 90, PERIOD[0], "grid")


def gap(first, second):
    # Separation of bounding boxes; exact for axis-aligned works and lanes.
    gaps = []
    for a, b in zip(zip(*first, strict=True), zip(*second, strict=True), strict=True):
        gaps.append(max(0, min(a) - max(b), min(b) - max(a)))
    return hypot(*gaps)


def survey(window):
    """Validate one visit and return exit targets in magnet order, without mutating it."""
    (left, low), (right, high) = window["bounds"]
    bounds = left, low, right, high
    require(low in (-HALF_END, -STEP - HALF_END), "unknown visit offset")
    require((left, right, high - low) == (-X, X, STEP + 2 * HALF_END), "wrong visit size")
    anchors, zones = window["anchors"], window["zones"]
    require(zones.keys() == skirmish.REGIONS, "sector names")
    require(len(set(anchors.values())) == len(anchors) == skirmish.ANCHOR_COUNT, "duplicate or missing anchor")
    sites = {role: anchors[name] for name, role in NAMES.items()}
    require(all(dist(a, b) >= SPACING for a, b in combinations(sites.values(), 2)), "control spacing")

    def interior(role, point):
        require(margin(zones[REGION[role]], point) >= EDGE, f"sector edge: {role} {point}")
        require(margin(bounds, point) >= RING + EDGE, f"reserve conflict: {point}")

    lanes = []
    for index, (role, _, _, dx, dy) in enumerate(RESERVES):
        point = anchors[f"{skirmish.MAGNET}_{index:03}"]
        for mark in (point, _parent(point)):
            inset = margin(bounds, mark)
            require(EDGE <= inset <= RING - EDGE, f"reserve band: {mark}")
            require(margin(zones[REGION[role]], mark) >= EDGE, f"wrong reserve sector: {role}")
        x, y = point
        run = EXIT - RING // 2
        target = x + dx * run, y + dy * run
        interior(role, target)
        require(margin(bounds, target) == EXIT, "exit depth")
        lanes.append((point, target))
    require(all(gap(a, b) >= 2 * ARRIVAL for a, b in combinations(lanes, 2)), "crowded exits")

    work = span(window["witness"])
    roles = "SAB" if low == -HALF_END else "NXY"
    sectors = [role for role in roles if margin(zones[REGION[role]], window["witness"]) > 0]
    require(len(sectors) == 1, "wrong witness owner")
    for tip in work:
        interior(sectors[0], tip)
    for role, point in sites.items():
        structure = role in "SN"
        tips = span(point)
        for mark in tips if structure else (point, _parent(point)):
            interior(role, mark)
        centre = (point,)
        require(gap(centre, work) >= (COMMAND if structure else FLAG), f"work near {role}")
        for lane in lanes:
            require(gap(lane, tips if structure else centre) >= ARRIVAL, f"blocked exit near {role}")
    require(all(gap(p, work) >= ARRIVAL for p in lanes), "work blocks exit")
    return [target for _, target in lanes]


def _window(south):
    north = south + STEP
    low, high = south - HALF_END, north + HALF_END
    centres = {role: south if role in "SAB" else north for role in REGION}
    local = {
        "S": (-X, low, X, south),
        "A": (-X, south, 0, south + HALF_END),
        "B": (0, south, X, south + HALF_END),
        "X": (-X, north - HALF_END, 0, north),
        "Y": (0, north - HALF_END, X, north),
        "N": (-X, north, X, high),
    }
    anchors = {name: (SITES[role][0], centres[role] + SITES[role][1]) for name, role in NAMES.items()}
    for index, (role, x, y, dx, dy) in enumerate(RESERVES):
        anchors[f"{skirmish.MAGNET}_{index:03}"] = (x + dx * (RING // 2), centres[role] + y + dy * (RING // 2))
    return {
        "bounds": ((-X, low), (X, high)),
        "anchors": anchors,
        "zones": {REGION[role]: box for role, box in local.items()},
        "witness": WITNESS,
    }


def windows():
    """Return RIDGE then VALE geometry (not play order) with one fixed world-space witness."""
    width, height = MODEL["world"]
    require(width > 2 * X and height > 2 * (STEP + HALF_END) and STEP % PERIOD[1] == 0, "world or phase")
    pair = _window(0), _window(-STEP)
    for window in pair:
        window["exits"] = survey(window)
    return pair


# Keep the original geometry names available to the separate window fixtures.
_margin, _span, _gap, _survey = margin, span, gap, survey
