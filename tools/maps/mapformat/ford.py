"""Surveyed waterways with visible, passable road crossings. South-first CPD masks."""

import numpy as np

from tools.twwf.validation import require

from . import banks, cpd, street, ted

FLAG_CLEARANCE, HQ_CLEARANCE = 200, 800
LIQUID = 4


def _axes(shape):
    y, x = (cpd.CELL_SIZE * (np.arange(size) - (size - 1) / 2) for size in shape)
    return x[None, :], y[:, None]


def _near(axes, xy, radius):
    x, y = axes
    a, b = xy
    return np.square(x - a) + np.square(y - b) <= radius**2


def _bridge(axes, visits, crossing, bed):
    point = crossing["xy"]
    width = crossing["width_u"]
    road = visits[0]
    require(all(r["width_u"] == road["width_u"] for r in visits), "inconsistent road width")
    require(width >= road["width_u"] + 2 * cpd.CELL_SIZE, "crossing narrower than the road and shoulders")
    # Catmull samples are at most half a cell apart. A label at a paper
    # control point cannot open a route once the finished road has moved.
    gap = np.linalg.norm(np.concatenate([r["curve_xy"] for r in visits]) - point, axis=1)
    require(gap.min() <= road["width_u"] / 2, "crossing missed finished road")
    require((bed & _near(axes, point, cpd.CELL_SIZE)).any(), "crossing missed water")
    return _near(axes, point, width / 2)


def _water(axes, stream, minimum=2):
    points = np.asarray(stream["pts_xy"], dtype=float)
    width = stream["width_u"]
    require(width >= cpd.CELL_SIZE * minimum and len(points) > 1 and np.isfinite(points).all(), "invalid channel")
    x, y = axes
    channel = np.zeros((y.size, x.size), bool)
    for (a, b), (dx, dy) in zip(points[:-1], np.diff(points, axis=0), strict=True):
        length_sq = dx * dx + dy * dy
        require(length_sq > 0, "duplicate water knot")
        t = np.clip(((x - a) * dx + (y - b) * dy) / length_sq, 0, 1)
        # Half-open at equal distance so cardinal reaches are exactly the
        # requested number of cells, including even widths on odd grids.
        east, north = x - a - dx * t, y - b - dy * t
        d2 = east**2 + north**2
        channel |= (d2 < (width / 2) ** 2) | ((d2 == (width / 2) ** 2) & ((east < 0) | ((east == 0) & (north < 0))))
    return channel


def shallow(streams, shape):
    """Continue a measured shallow water region without making it a movement Pit."""
    axes = _axes(shape)
    mask = np.zeros(shape, bool)
    for stream in streams:
        if stream.get("movement", "open") == "open" and "width_u" in stream:
            mask |= _water(axes, stream, 1)
    return mask


def _captured(render, footprint):
    """A single inherited reach, including the actual dry road through it."""
    old = render.old
    play, _, _ = render.engine.compute_territory_masks(render.spec)
    inside = play & ~render.reserve
    movement = old.primary[:, :, 1].T
    pit = movement == cpd.PIT
    wet = old.copy(np.zeros_like(inside), old.field.layers[37, ted.SURFACE] == LIQUID)
    bed = footprint & inside
    require((bed & pit).any() and np.array_equal(wet & inside, pit & inside), "missing inherited water")
    require(not (pit & inside & ~bed).any(), "inherited channel moved")
    # A dry interval is legal only at a real inherited causeway. A clipped
    # bend, an absent tributary or a dry obstruction cannot stand in for it.
    gap = bed & ~wet
    require(not (movement[gap] != 0).any(), "blocked inherited crossing")
    slots, count = render.engine.nd.label(gap, np.ones((3, 3)))
    require(len(np.unique(slots[gap & render.roads.surface()])) == count, "missing inherited road")


def _pools(render, count, held):
    """Reconcile a whole captured marsh, including arms continuing onto fresh ground."""
    old = render.old
    play, _, _ = render.engine.compute_territory_masks(render.spec)
    captured = play.copy()
    view = captured if old.south else captured[::-1]
    view[old.count :] = False
    inside = captured & ~render.reserve
    primary = old.primary.swapaxes(0, 1)
    wet = old.copy(np.zeros_like(inside), old.field.layers[37, ted.SURFACE] == LIQUID)
    # Former reserve is still wet. It has no movement bit until retired_bank
    # verifies the parent region, water plane and freedom from obstructions.
    ring = primary[:, :, cpd.RESERVE_LANE] == cpd.RESERVE
    motion = primary[:, :, 1]
    require(np.array_equal(wet & captured, (count > 0) & captured), "captured marsh moved")
    require((motion[inside & wet & ring] == 0).all(), "blocked former pool")
    require(np.array_equal((motion == cpd.PIT) & inside, wet & inside & ~ring), "missing marsh movement")
    # A surveyed arm can run wholly inside a wider flood. Do not discard
    # its centreline: streams.trace still checks it against the parent.
    nested = render.spec.raw_json.get("nested_pools", [])
    require(isinstance(nested, list) and all(type(k) is int for k in nested), "nested pool indices")
    require(nested == sorted(set(nested)) and set(nested) <= held.keys(), "unknown nested pool")
    cover = np.zeros_like(captured)
    for index, patch in held.items():
        require(not (patch & play & ~captured).any(), "held pool enters fresh ground")
        if index not in nested:
            require((patch & captured & wet & (count == 1)).any(), "missing inherited pool")
            cover |= patch & captured & wet
    for index in nested:
        patch = held[index] & captured
        require(patch.any() and not (patch & ~cover).any(), "uncovered nested pool")
        for other, arm in held.items():
            if other != index:
                require(not np.array_equal(patch, arm & captured), "duplicate pool")


def channels(streams, roads, editable, shoulders=None, *, inherited=None):
    """Return blocking water and separate approach masks on new ground only."""
    axes = _axes(editable.shape)
    pools = inherited.spec.raw_json.get("held_pools", ()) if inherited else ()
    pits = np.zeros_like(editable)
    clear = np.zeros_like(editable)
    held = {}
    count = np.zeros(editable.shape, dtype=np.int32) if pools else None
    routes = {}
    for road in roads:
        routes.setdefault(road["id"], []).append(road)
    for index, stream in enumerate(streams):
        mode = stream.get("movement", "open")
        require(mode in ("open", "Pit"), "unknown stream movement")
        if mode == "open":
            continue
        footprint = _water(axes, stream, 4 if pools else 2)
        if pools:
            count += footprint
        bed = footprint & editable
        if not bed.any():
            require(inherited is not None and not stream.get("crossings"), "channel missed field")
            if pools:
                require(stream.get("kind") == "marsh", "expected marsh")
                held[index] = footprint
            else:
                _captured(inherited, footprint)
            continue
        opened = np.zeros_like(editable)
        for entry in stream.get("crossings", ()):
            visits = routes.get(entry["road"])
            require(visits is not None, "missing bridge road")
            opened |= _bridge(axes, visits, entry, bed) & editable
        if shoulders is not None:
            opened &= shoulders
        require((bed & ~opened).any(), "crossing removed entire channel")
        pits |= bed & ~opened
        clear |= opened
    if pools:
        require(list(held) == pools, "wrong inherited pools")
        _pools(inherited, count, held)
    require(not (pits & clear).any(), "water blocks another crossing")
    return pits, clear


def _in_reserve(render, reach, play, shoulders):
    """Water crossing the far margin is real liquid but cannot close a playable lane."""
    old = render.old
    require(reach["reserve_water"] is True and reach.get("movement") == "Pit", "expected reserve water")
    require(old.count and not old.stock and shoulders is not None and not reach.get("crossings"), "reserve crossing")
    require(render.spec.raw_json["river"].get("freeze_next") is False, "frozen reserve water")
    bed = _water(_axes(play.shape), reach, 4)
    forward = 1 if old.south else -1
    require(not bed[::forward][: old.count].any() and not (bed & play & ~render.reserve).any(), "water outside reserve")
    edge = np.flatnonzero(play[::forward].any(axis=1))[-1]
    across = bed[::forward]
    require(
        edge + 1 < len(bed) and (across[edge] & play[::forward][edge] & across[edge + 1]).any(), "missed outer edge"
    )
    lanes = street.arrivals(render.spec, play, render.reserve)
    require(not (bed & (shoulders | lanes)).any(), "blocked arrival or road")


def apply(render):
    """Give the channel priority over new forest, not retained works or deployment."""
    spec = render.spec
    playable, _, _ = render.engine.compute_territory_masks(spec)
    editable = playable & ~render.reserve
    if render.old.count:
        view = editable if render.old.south else editable[::-1]
        view[: render.old.count] = False
    roads = render.roads.plan.roads if render.roads.plan else render.roads.inputs
    shoulders = banks.shoulders(render)
    reaches = []
    for reach in banks.reaches(spec.raw_json):
        if "reserve_water" in reach:
            _in_reserve(render, reach, playable, shoulders)
        else:
            reaches.append(reach)
    single = sum(reach.get("movement") == "Pit" for reach in reaches) == 1
    pools = spec.raw_json.get("held_pools", ())
    if "nested_pools" in spec.raw_json:
        require(pools and spec.raw_json["nested_pools"], "empty pool list")
    if "held_pools" in spec.raw_json:
        require(isinstance(pools, list) and all(type(k) is int for k in pools), "held pool indices")
        require(pools and len(reaches) == len(spec.raw_json["streams"]), "pool list")
        require("river" in spec.raw_json and render.old.count and not render.old.stock, "expected generated marsh")
    carry = render if "river" in spec.raw_json and render.old.count and (single or pools) else None
    pit, gap = channels(reaches, roads, editable, shoulders, inherited=carry)
    if "river" in spec.raw_json:
        banks.join_forks(render.engine.nd, pit, gap, editable)
    if not pit.any():
        return pit, gap
    axes = _axes(render.shape)
    for place in spec.hqs.values():
        require(not (pit & _near(axes, place.xy, HQ_CLEARANCE)).any(), "water too close to HQ")
    for flag in [*spec.flags_north, *spec.flags_south]:
        require(not (pit & _near(axes, flag.xy, FLAG_CLEARANCE)).any(), "water too close to flag")
    require(not (pit & render.roads.surface()).any(), "water blocks a road; declare its crossing")
    render.woods[pit | gap] = False
    render.open[pit | gap] = False
    render.brush[pit | gap] = 0
    return pit, gap


def verify(data, pit, gap):
    """Read back what units will see, including the approaches to each bridge."""
    if pit.any():
        movement = cpd.Passability(data).movement.T
        require((movement[pit] == cpd.PIT).all(), "channel missing from movement grid")
        require((movement[gap] == 0).all(), "blocked crossing approach")
