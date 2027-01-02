"""Cut a surveyed river under one flat liquid plane without moving a crossing."""

import struct
from typing import NamedTuple

import numpy as np

from tools.twwf.validation import integer, number, require

from . import banks, cpd, ford, grading, scene, ted, ted_container, ted_content, water_region

LIQUID = ford.LIQUID
APRON = 6
SHELF = 2


class Reach(NamedTuple):
    """World height, easing span in cells and the far bank of a signed pair."""

    level: float
    span: int
    freeze_next: bool

    @classmethod
    def read(cls, recipe):
        """Compare against the stored float32 datum, including fractional stock levels."""
        require(isinstance(recipe, dict) and set(recipe) == {"level_u", "blend_cells", "freeze_next"}, "river recipe")
        require(type(recipe["freeze_next"]) is bool, "river join")
        return cls(
            float(np.float32(number(recipe["level_u"], -1500, 1500))),
            integer(recipe["blend_cells"], 20, 30),
            recipe["freeze_next"],
        )


def level(terrain):
    """Editor water settings are a single grid record, independent of surface paint."""
    levels = [
        ted_content.fields(data).get(54, b"")
        for tags, _, data in ted_container.leaves(terrain.groups)
        if tags == (*ted_content.GRID, 40, 41)
    ]
    require(len(levels) == 1 and len(levels[0]) == struct.calcsize("<f"), "missing or ambiguous water plane")
    return number(struct.unpack("<f", levels[0])[0], -1e7)


def grade_level(layout, old, default):
    """Shape new land against a measured incoming river instead of the dry style datum."""
    if "grade_at_parent_water" not in layout:
        return default
    require(layout["grade_at_parent_water"] is True and old.prior and not old.stock, "expected generated parent")
    liquid = old.field.layers[37, ted.SURFACE] == LIQUID
    region, paper = water_region._parent(layout, old.prior, liquid.shape)
    require(paper and "river" in paper and "river" in layout, "missing river survey")
    height = level(old.field)
    require(Reach.read(paper["river"]).level == height == Reach.read(layout["river"]).level, "different river levels")
    require(old.copy(np.zeros_like(liquid), liquid & region).any(), "no captured river")
    return height


def _setting(root):
    grid = (257, scene._child(root, 257))
    return (40, scene._child(grid, 40))


def datum(style, level, donor=None):
    """Take river appearance, not the donor's land, paths, water height or dimensions."""
    groups = list(style.groups)
    root = ted_container.tree(*groups[1])
    grid = (257, scene._child(root, 257))
    water = _setting(root)
    ref = _setting(ted_container.tree(*donor.groups[1])) if donor is not None else water
    fields = ted_content.fields(scene._child(ref, 41))
    require(len(fields.get(54, b"")) == struct.calcsize("<f"), "river plane")
    require(fields.keys() == ted_content.fields(scene._child(water, 41)).keys(), "water setting schema")
    fields[54] = struct.pack("<f", level)
    if donor is not None:
        # Retain both stock water tints and alpha; mute blue most for the surveyed silt.
        for tag in (59, 60):
            require(len(fields.get(tag, b"")) == struct.calcsize("<4f"), "river tint")
            red, green, blue, alpha = struct.unpack("<4f", fields[tag])
            fields[tag] = struct.pack("<4f", red * 0.83, green * 0.81, blue * 0.76, alpha)
    patch = b"".join(bytes((key, len(value))) + value for key, value in fields.items())
    updated = scene._replace(water, 41, patch)
    grid = scene._replace(grid, 40, updated[1])
    groups[1] = ted_container.streams(scene._replace(root, 257, grid[1]))
    return ted.Terrain(ted_container.encode(groups))


def masks(shape, streams):
    """Continue the same banks through the unplayable skirt; canals have straight sides."""
    axes = ford._axes(shape)
    channel = np.zeros(shape, bool)
    natural = channel.copy()
    for stream in streams:
        if stream.get("movement") == "Pit":
            reach = ford._water(axes, stream, 4)
            channel |= reach
            if stream.get("kind") != "canal":
                natural |= reach
    require(channel.any(), "missing river")
    return channel, natural


def _depth(nd, wet, bends, gaps):
    # Round bends and vary the submerged contour, never the collision footprint.
    y, x = np.indices(wet.shape)
    contour = nd.distance_transform_edt(wet) - nd.distance_transform_edt(~wet)
    edge = contour - 0.5 * np.sign(contour)
    ripple = (
        0.42 * np.sin(x * 0.15 + y * 0.048) + 0.33 * np.cos(y * 0.091 - 0.123 * x) + 0.21 * np.sin(y * 0.27 + x * 0.33)
    )
    curve = nd.gaussian_filter(edge, 3.6) - edge + ripple
    moving = bends & ~nd.binary_dilation(gaps, iterations=4)
    depth = 0.88 + (edge + np.where(moving, np.clip(curve, -0.565, 0.65), 0.0))
    # Feather the canal shelf on its true side of the waterline.
    smooth = nd.gaussian_filter(edge, 1.2) - edge
    return depth - 1 + np.where(~bends, np.clip(smooth, -0.35, 0.35), 0)


def _ease(distance, nearest, limits, span):
    # Shorten the blend, not the inherited ground, where the bank approaches a join.
    low, high = limits
    y = np.arange(distance.shape[0])[:, None]
    u = np.clip((distance - 1) / span, 0, 1)
    weight = 1 - u * u * (3 - 2 * u)
    for boundary in (low - 1 if low else None, high if high < len(y) else None):
        if boundary is not None:
            weight *= np.clip(abs(boundary - y) / np.maximum(1, abs(boundary - nearest)), 0, 1)
    return 1 - weight


def _bank(nd, terrain, level, roll, zone):
    distance, active = zone
    detail = np.clip(terrain - nd.gaussian_filter(terrain, 1.65), -3, 3)
    target = level + 9 + 0.4 * detail + roll * (terrain - level - 9 - 0.4 * detail)
    bed = np.where(active, target, terrain)
    bridge = (distance == 0) & active
    bed[bridge] = level + 7 + 0.25 * detail[bridge]
    return bed, target, detail


def cut(nd, terrain, recipe, channel, limits):
    """Project and quantize a new reach. Keep the incoming and any signed outgoing rows."""
    full, bends, gaps = channel
    level = recipe.level
    low, high = limits
    require(0 <= low < high <= len(terrain), "river strip")
    distance, nearest = nd.distance_transform_edt(~full, return_indices=True)
    roll = _ease(distance, nearest[0], limits, recipe.span)
    active = distance < recipe.span + 1
    active[:low] = active[high:] = False
    bed, target, detail = _bank(nd, terrain, level, roll, (distance, active))
    wet = full & ~gaps
    depth = _depth(nd, wet, bends, gaps)
    water = wet & active
    # Smooth banks against a shallow shelf first. A deeper final channel
    # must not pull the farm tracks or crossing approaches down with it.
    bed[water] = level - np.minimum(14, 2.8 + 5.8 * depth[water]) + 0.14 * detail[water]
    dry = active & ~full
    shore = nd.binary_dilation(wet, structure=np.ones((3, 3))) & dry
    weight = 0.997 - 0.10 * roll
    for _ in range(72):
        avg = nd.uniform_filter(bed, 3)
        bed[dry] = (weight * avg + (1 - weight) * target)[dry]
        bed[shore] = np.clip(bed[shore], level + 6.05, level + 10)
    # Fade raised dry steps over two cells on canal banks, not crests.
    shoulder = dry & (distance <= SHELF) & ~nd.binary_dilation(bends, iterations=SHELF)
    bed[shoulder] = np.clip(nd.gaussian_filter(bed, 1.2)[shoulder], level + 3, level + 10)
    bed[water] = level - np.clip(6.0 + 10.5 * depth[water], 3.0, 15.6) + 0.14 * detail[water]
    return np.trunc(bed / ted.STEP) * ted.STEP, (distance < APRON) & gaps & active


def verify(wet, expected, blocked, gaps):
    """Both directions matter: not a single dry Pit cell or wet causeway."""
    require(not (blocked & ~wet).any(), "dry river blockage")
    require(not (wet & gaps).any(), "submerged crossing")
    require(not (wet & ~expected).any(), "stray river flood")
    require(not (expected & ~wet).any(), "missing river water")


def _limits(render, recipe):
    n = len(render.z)
    stop = render.spec.shift_rows if recipe.freeze_next else n
    start = render.old.count
    return (start, stop) if render.old.south else (n - stop, n - start)


def _stock_bank(render, terrain, channel, level, available):
    """Keep the stock wall's last submerged notches from echoing as new ponds."""
    step = 1 if render.old.south else -1
    join = render.old.count
    require(available > 0, "no new stock bank")
    end = join + min(available, 2 * grading.SAMPLE)
    bank = terrain[::step][join:end]
    free = ~channel[::step][join:end]
    start = np.zeros_like(free)
    captured = render.old.copy(np.zeros_like(channel), render.old.field.layers[37, ted.SURFACE] == LIQUID)
    edge = captured[::step][join - 1] & ~captured[::step][join - 2]
    start[0] = edge & (bank[0] < level) & free[0]
    if not start.any():
        return terrain
    # Only the low hollows connected to a submerged edge, never survey
    # channels or the old field. Roll off below one bank's worth of relief.
    span = grading.SAMPLE
    distance = render.engine.nd.distance_transform_edt(~start)
    mask = free & (distance < 2 * span) & (bank < level + grading.SHORE + span)
    echo = render.engine.nd.binary_propagation(start, mask=mask)
    depth = level + grading.SHORE + span - bank[echo]
    result = terrain.copy()
    result[::step][join:end][echo] += depth**2 / (span + depth)
    return result


def apply(render):
    """Lower only the new ground, retaining existing liquid in the captured strip."""
    layout = render.spec.raw_json
    if "river" not in layout:
        return
    recipe = Reach.read(layout["river"])
    channel, bends = masks(render.shape, banks.reaches(layout))
    # A channel may continue through the scenery outside the map. A road
    # leaving by the same edge must still reach it on dry ground. Never cut
    # a playable channel here: ford checks its signed openings separately.
    play, _, _ = render.engine.compute_territory_masks(render.spec)
    channel &= (play & ~render.reserve) | ~banks.shoulders(render)
    survey = channel, bends & channel
    low, high = _limits(render, recipe)
    land = _stock_bank(render, render.z, channel, recipe.level, high - low) if render.old.stock else render.z
    bed, crest = cut(render.engine.nd, land, recipe, (*survey, render.gap), (low, high))
    expected = survey[0] & ~render.gap
    expected[:low] = render.wet[:low]
    expected[high:] = render.wet[high:]
    if render.old.prior:
        render.old.copy(expected, render.old.field.layers[37, ted.SURFACE] == LIQUID)
    # Blend can reach an otherwise flat flag pad. Use the same dry-pad
    # correction as a new join, restricted to the rows owned by this field.
    pads = grading.shelter(
        bed, render.sites, (render.spec.rim_cells, render.old.count), recipe.level, copied_is_south=render.old.south
    )
    if recipe.freeze_next:
        edge = high - 1 if render.old.south else low
        require(np.array_equal(bed[edge], pads[edge]), "pad touches frozen edge")
    bed[low:high] = pads[low:high]
    render.planes = render.old.quantize(bed)
    render.z = render.planes[ted.BASE].astype(float) * ted.STEP
    render.water = recipe.level
    render.wet = render.z < recipe.level
    verify(render.wet, expected, render.channel, render.gap)
    require(not (render.wet & render.roads.mask).any(), "flooded road")
    fresh = render.wet[low:high]
    for vegetation in (render.woods, render.open, render.brush):
        require(not vegetation[low:high][fresh].any(), "flooded trees")
    # Stock uses the truncated plane, not a rounded waterline. Preserve both
    # the captured ground and any signed outgoing rows, including their envelopes.
    waterline(render.planes, render.water, (low, high), render.engine.nd, render.old)
    # River & Fields has a verified reflective channel, unlike the dry style parents.
    donor = ted.Terrain((render.stock / "FAR_30X22_MAP_01_1918.TED").read_bytes())
    render.style = datum(render.style, recipe.level, donor)
    render.fresh_water = np.zeros_like(render.wet)
    render.fresh_water[low:high] = fresh
    render.causeway = crest


def waterline(planes, height, limits, nd, old=None):
    """Separate the liquid surface from the bed. Lift the upper envelope locally."""
    low, high = limits
    surface = planes[39]
    flat = int(height / ted.STEP)
    np.maximum(surface[low:high], flat, out=surface[low:high])
    wet = planes[ted.BASE] * ted.STEP < height
    # A smooth upper envelope must not cut into the surface or change dry joins.
    above = nd.maximum_filter(surface, 9)
    upper = planes[38][low:high]
    np.maximum(upper, np.where(wet[low:high], np.maximum(above[low:high], flat + 1), upper), out=upper)
    check_surface(planes, height, wet, old)


def check_surface(planes, height, wet, old=None):
    """Refuse a dry channel posing as water, including in the inherited strip."""
    require(np.all(planes[39][wet] == int(height / ted.STEP)), "missing flat water surface")
    invalid = wet & (planes[38] <= planes[39])
    if old and old.stock and invalid.any():
        # Some shipped river interiors have a ceiling exactly at water level.
        # Accept equality only at matching liquid samples copied from stock.
        source = old.field.heights
        touch = old.field.layers[37, ted.SURFACE] == LIQUID
        touch &= (source[38] == source[39]) & (source[39] == int(height / ted.STEP))
        captured = old.copy(np.zeros_like(wet), touch, old.wall)
        invalid &= ~captured | (planes[38] != planes[39])
    require(not invalid.any(), "submerged upper envelope")


def _has_pit_stream(doc):
    return bool(doc) and ("river" in doc or any(s.get("movement") == "Pit" for s in doc.get("streams", ())))


def _pit_bed(shape, paper):
    if "river" in paper:
        return masks(shape, banks.reaches(paper))[0]
    axes = ford._axes(shape)
    bed = np.zeros(shape, bool)
    for stream in paper.get("streams", ()):
        if stream.get("movement") == "Pit":
            bed |= ford._water(axes, stream)
    require(bed.any(), "missing river")
    return bed


def retired_bank(render):
    """Restore only a generated river or Pit channel's submerged bed when its deployment strip expires."""
    old, layout = render.old, render.spec.raw_json
    empty = np.zeros_like(render.wet)
    if old.stock or not old.prior or not _has_pit_stream(layout):
        return empty
    primary = old.primary.swapaxes(0, 1)
    play, _, _ = render.engine.compute_territory_masks(render.spec)
    retired = (primary[:, :, cpd.RESERVE_LANE] == cpd.RESERVE) & play & ~render.reserve
    restore = retired & old.copy(empty.copy(), old.field.layers[37, ted.SURFACE] == LIQUID)
    if not restore.any():
        return empty
    region, paper = water_region._parent(layout, old.prior, render.wet.shape)
    require(_has_pit_stream(paper) and level(old.field) == render.water, "unverified former river")
    bed = _pit_bed(render.wet.shape, paper)
    verified = old.copy(empty.copy(), bed & region)
    require((verified & render.wet)[restore].all(), "unmapped former river")
    require(not primary[restore, 1].any() and not primary[restore, 3].any(), "occupied former river")
    for layer in (render.gap, render.roads.surface(), render.woods, render.brush, render.open):
        require(not layer[restore].any(), "obstructed former river")
    return restore


def pave(render, layers):
    """Finish each road crest on both approaches without painting the liquid."""
    if "river" in render.spec.raw_json:
        centre = render.roads.centre(3.0, 3.0) & render.causeway
        require(not (centre & render.wet).any(), "wet pavement")
        layers["material"][centre] = render.profile.road_soil_slot
        layers["bgra"][centre] = render.profile.road_soil_bgra
        layers["material"][render.fresh_water] = render.profile.stream_mud_slot
        mud = render.profile.stream_mud_bgra.copy()
        # Darken only submerged soil by a fifth, leaving the stock opacity intact.
        mud[:3] = np.asarray(mud[:3]) * 0.8
        layers["bgra"][render.fresh_water] = mud
        verify(layers["surf37"] == LIQUID, render.wet, render.channel, render.gap)
    return layers


def check(render, terrain, grid, shared):
    """Reconcile encoded liquid, physical movement and shared water after export."""
    if "river" not in render.spec.raw_json:
        return
    require(level(terrain) == render.water, "river plane changed")
    liquid = terrain.layers[37, ted.SURFACE] == LIQUID
    height = terrain.heights[ted.BASE].astype(float) * ted.STEP
    require(np.array_equal(height < render.water, liquid), "river level and paint disagree")
    check_surface(terrain.heights, render.water, liquid, render.old)
    movement = cpd.Passability(grid).movement.T
    pit = (movement & cpd.PIT) != 0
    verify(liquid, render.wet, pit, render.gap)
    region = water_region._xml(shared, terrain.shape)
    missing = liquid & ~region
    if render.old.stock:
        missing &= ~_stock_liquid(render, terrain, movement, region)
    require(not missing.any(), "missing river region")


def _stock_liquid(render, terrain, movement, region):
    """Only stock liquid with no shared water mask may stay unmarked."""
    old = render.old
    source, paper = water_region._parent(render.spec.raw_json, old.prior, terrain.shape)
    require(paper == {}, "expected stock water region")
    if source.any():
        return np.zeros_like(region)
    wet = old.copy(np.zeros_like(region), old.field.layers[37, ted.SURFACE] == LIQUID, old.wall)
    copied = old.copy(np.zeros_like(region), np.ones_like(region))
    painted = terrain.layers[37, ted.SURFACE] == LIQUID
    require(np.array_equal(wet, painted & copied), "changed stock liquid")
    require(not region[copied].any(), "changed stock water region")
    for plane in (ted.BASE, 38, 39):
        original = old.copy(np.zeros_like(terrain.heights[plane]), old.field.heights[plane], old.wall)
        require(np.array_equal(original[wet], terrain.heights[plane][wet]), "changed stock river height")
    prior = old.primary[:, :, 1].T
    require(np.array_equal(movement[wet], prior[wet]), "changed stock river movement")
    return wet
