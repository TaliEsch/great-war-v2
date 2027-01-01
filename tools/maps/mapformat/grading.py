"""Grade the fresh side of an advance before painting or quantizing the terrain."""

from typing import NamedTuple

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view

from tools.twwf.validation import require

CELL = 40
RASTER_DIMENSIONS = 2
# The ground-detail gate compares two thirty-row samples clear of the join.
SAMPLE, GAP = 30, 2
SHADE_SKIRT = 6
# Leave the copied strip, the outer wall and the first dry bank untouched.
RAMP, SHORE = 16, 2
PAD_SLOPE = 0.07
# Below 87% in any colour channel, regard a turf tint as a scar or shadow.
NEUTRAL = 222
# Keep a 48 m glade (12 cells) inside even the widest deployment lane.
# Allow for two waves of amplitude 6 and 4 cells.
# Include the width of the widest surveyed lane (34 cells) even on
# narrower strips, so the scallops reach past straight survey cutoffs.
LANE, GLADE, SWELL, RIPPLE = 34, 12, 6, 4


def _blur(z, rows, cols):
    # Separable Gaussian with reflected half-cell boundaries, in raster cells.
    for axis, sigma in enumerate((rows, cols)):
        if not sigma:
            continue
        radius = 4 * sigma
        weights = np.exp(-0.5 * (np.arange(-radius, radius + 1) / sigma) ** 2)
        pad = [(0, 0)] * z.ndim
        pad[axis] = (radius, radius)
        windows = sliding_window_view(np.pad(z, pad, mode="symmetric"), len(weights), axis=axis)
        z = np.einsum("...j,j->...", windows, weights / weights.sum())
    return z


def _unit(a):
    return np.clip(a, 0, 1)


def _fade(distance, start, end):
    t = _unit((np.asarray(distance, dtype=np.float64) - start) / (end - start))
    return t * t * (3.0 - 2.0 * t)


def worked_fade(site, edge, span, *, copied_is_south, next_north):
    """Weight only the little folds of worked ground, on a south-first raster.

    Pass the original site and rim weights, not a combined geology mask.
    For a northbound parent only the shape of edge matters: the original
    four-sided ramp would erase the detail that the next field inherits.
    The first fresh row has offset zero. No fresh detail in copied cells.
    """
    rim, join = span
    height, width = site.shape
    require(edge.shape == site.shape and 0 < rim < min(height, width) / 2, "invalid field rim")
    require(0 <= join < height - rim and (not next_north or not join or copied_is_south), "invalid advance")
    y, x = np.ogrid[:height, :width]
    if next_north:
        # Carry folds to the last playable row. Fade over eight outer rows
        # instead, keeping the usual setback on both sides and at the rear.
        # Round 4 w_rim_feat starts two cells inside play and ends at 12.
        inside = np.minimum(np.minimum(x, width - 1 - x), y) - rim + 1
        edge = _fade(inside, 2, 12) * _fade(height - rim - 1 - y, -8, 0)
    weight = site * edge
    if not join:
        return weight
    distance = (y if copied_is_south else height - 1 - y) - join
    return weight * _fade(distance, 1, 9)


def _blend_detail(field, rim, join, blend):
    # Match the amplitudes of ruts and small folds separately. Do not repeat the
    # old surface or amplify a quiet patch without bound.
    fine = field - _blur(field, 2, 2)
    small = field - fine - _blur(field, 8, 8)
    border = rim + 4
    for layer in (fine, small):
        before = layer[join - SAMPLE - GAP : join - GAP, border:-border].std()
        after = layer[join + GAP : join + GAP + SAMPLE, border:-border].std()
        ratio = np.clip(before / max(0.05, after), 0.35, 2.1)
        field += blend * layer * (ratio - 1)


def _break_ridge(field, rim, level):
    # Detect the same transverse profile carried on for 1,200 units. Trim only
    # the persistent component: a single ravine or hill should keep its relief.
    cross = field - _blur(field, 0, 10)
    width = cross[:, rim + 5 : -rim - 5]
    profile = width - width.mean(axis=1, keepdims=True)
    norm = profile / np.maximum(1e-5, np.linalg.norm(profile, axis=1, keepdims=True))
    repeat = np.sum(norm[SAMPLE:] * norm[:-SAMPLE], axis=1)
    risk = _unit((repeat - 0.35) / 0.15)
    # Centre the comparison halfway between samples. Extend to the flanks,
    # then feather to avoid trading a repeated ridge for a pair of new edges.
    band = SAMPLE + GAP
    covered = sliding_window_view(np.pad(risk, SAMPLE // 2 + band), 2 * band + 1).max(axis=1)
    strength = _blur(covered, 12, 0)
    return field - level * _blur(cross, 28, 2) * 0.72 * strength[:, None]


def _interior(z, rim, join, plane):
    rows, cols = np.ogrid[: len(z), : z.shape[1]]
    margin = np.minimum(np.minimum(cols, z.shape[1] - 1 - cols), len(z) - 1 - rows) - rim
    return _unit(margin / RAMP) * _unit((rows - join - 3) / 8) * _unit((z - plane - SHORE) / 15)


def shelter(field, sites, span, plane, *, copied_is_south):
    """Keep the 7x7 HQ and objective pads below the playable slope on newly graded ground."""
    step = 1 if copied_is_south else -1
    rim, join = span
    level = _interior(field[::step], rim, join, plane)[::step]
    # A four-cell core covers the pad and the neighbours used for the gradient.
    # Ease back into the old relief over another eight cells.
    radius = 12
    result = field.copy()
    for row, col in sites:
        require(radius <= row < len(field) - radius and radius <= col < field.shape[1] - radius, "site outside")
        tile = np.s_[row - radius : row + radius + 1, col - radius : col + radius + 1]
        z = result[tile]
        slope = np.hypot(*np.gradient(z, CELL))[radius - 3 : radius + 4, radius - 3 : radius + 4].mean()
        if slope > PAD_SLOPE:
            i, j = np.ogrid[-radius : radius + 1, -radius : radius + 1]
            ease = _unit((radius - np.maximum(abs(i), abs(j))) / 8)
            z += level[tile] * ease * (1 - 0.065 / slope) * (field[row, col] - z)
    require(np.array_equal(result < plane, field < plane), "levelling moved the water's edge")
    return result


def skirts(field, rim, join, plane, *, copied_is_south):
    """Round the shelf between the old-style wall and the side of the new play area."""
    if not join:
        return field
    step = 1 if copied_is_south else -1
    z = field[::step]
    y, x = np.ogrid[: len(z), : z.shape[1]]
    side = np.minimum(x, z.shape[1] - 1 - x)
    # Leave the outer six cells intact. Ease the last eight interior cells,
    # staying clear of the overlapping strip and either end of the new wall.
    band = _unit((rim + 8 - side) / 9) * _unit((side - 6) / 9)
    taper = _unit((y - join) / 18) * _unit((len(z) - y - 8) / 20)
    soft = _blur(z, 0, 5)
    dry = _unit((np.minimum(z, soft) - plane - SHORE) / 15)
    return (z + taper * band * dry * (soft - z))[::step]


def tufts(x):
    """Depth in tiles of the irregular grass fringe along a cut."""
    return np.rint(1.5 + np.sin(x / 1.7) + 0.5 * np.cos(x / 3.5)).astype(int)


def fringe(material, protected, join, *, copied_is_south):
    """Avoid a ruler-straight cut between the parent's last tile and the fresh grass."""
    step = 1 if copied_is_south else -1
    tiles = material[::step]
    width = tiles.shape[1]
    # Build out the existing fringe by up to three cells, in short irregular
    # tufts. Never paint across a path, wood or wet bank on either side.
    span = 8
    source = tiles[join - 1]
    band = tiles[join : join + span]
    free = ~protected[::step][join - 1 : join + span]
    same = np.logical_and.accumulate((band == source) & free[1:], axis=0)
    x = np.arange(width)
    extra = tufts(x)
    carry = np.arange(len(band))[:, None] < (same.sum(axis=0) + extra)
    np.copyto(band, source, where=carry & np.logical_and.accumulate(free, axis=0)[1:])


def undergrowth(paint, pasture, clear, floor, join):
    """Carry a stock wood floor past a straight cut, not the trees or their blocking cells."""
    # Both views face the advance. Ignore individual trees and broken hedges.
    # Follow only wide stands running right up to the last inherited row.
    wood, moss = floor
    tiles, tint = paint
    edge = tiles[join - 1] == wood
    corners = np.flatnonzero(np.diff(np.r_[False, edge, False]))
    for left, right in corners.reshape(-1, 2):
        if right - left < SAMPLE:
            continue
        x = np.arange(left, right)
        # Bow the verge out into the grass with smaller bays along its edge.
        spread = _unit(np.minimum(x - left, right - 1 - x) / RAMP)
        length = spread * (15 + 6 * np.sin(x / 9) + 3 * np.cos(x / 3))
        target = slice(join, join + SAMPLE), slice(left, right)
        band, grass = tiles[target], pasture[target]
        cover = grass | ((band == moss) & clear[target])
        reach = np.logical_and.accumulate(cover | ((band == wood) & clear[target]), axis=0)
        use = cover & reach & (np.arange(len(band))[:, None] < length)
        # The copied stand casts a broad shadow, not just a different tile.
        # Ease its actual edge light into the new ground along the same bays.
        # Keep alpha, darker scars, the first obstruction and everything beyond.
        rgb = tint[target][:, :, :3]
        shade = tint[join - 1, left:right, :3].astype(float)
        along = (np.arange(len(band))[:, None] + 1) / (length + SHADE_SKIRT)
        # Keep full shade through the first third, then taper into open grass.
        fade = spread * _unit(1.5 - 1.5 * along)
        cap = np.rint(255 - (255 - shade) * fade[:, :, None])
        dry = np.logical_and.accumulate(clear[target], axis=0)
        shaded = dry & (cap < rgb).any(axis=2)
        rgb[dry] = np.minimum(rgb[dry], cap[dry])
        band[use] = wood
        grass[use | shaded] = False


def meadow(render, material, colour, playable, pavement):
    """Lay down intact swathes of the style parent's pasture, not coloured noise."""
    profile, old = render.profile, render.old
    if not profile.is_untinted_vc:
        return
    # Work away from the previous battle. Sample the centre of the stock
    # meadow for the fresh rear, never its painted border or its roads.
    step = 1 if old.south else -1
    tiles, tint = material[::step], colour[::step]
    free = playable & ~(render.woods | render.wet | render.stream | render.channel | pavement)
    grass = [profile.base_slot, *profile.alt_grass_slots]
    pasture = free[::step] & np.isin(tiles, grass)
    rows, cols = np.indices(material.shape)
    side = -1 if render.spec.depth % 2 else 1
    first = max(old.count, render.spec.rim_cells)
    origin = max(first + 64, len(rows) // 3)
    source = np.maximum(rows - origin + render.spec.rim_cells, 0)
    style = render.style
    donor = style.material[:, ::side][source, cols]
    # Bring the turf in on a broken edge, away from the captured bank.
    start = origin + 32 + 21 * np.sin(cols / 31) + 8 * np.sin(cols / 13)
    use = pasture & (rows > start) & np.isin(donor, grass)
    tiles[use] = donor[use]
    # Save the source lighting for the far meadows. Leave the existing
    # shadows alone across the fought-over ground.
    light = use & (rows > start + len(rows) // 3) & (tint[:, :, :3].min(axis=2) >= NEUTRAL)
    tint[light] = style.bgra[:, ::side][source[light], cols[light]]
    if old.count:
        # Where meadow meets meadow, fade the actual old vertex colour into
        # the adjacent near-neutral grass without recolouring any marks.
        edge = old.count
        span = min(96, edge, len(rows) - edge)
        old_rows, new_rows = slice(edge - span, edge), slice(edge, edge + span)
        near, far = tint[old_rows][::-1, :, :3], tint[new_rows, :, :3]
        same = pasture[old_rows][::-1] & pasture[new_rows]
        neutral = same & (near.min(axis=2) >= NEUTRAL) & (far.min(axis=2) >= NEUTRAL)
        # Do not cast a second shadow from the captured treeline.
        neutral &= near.min(axis=2) > far.min(axis=2)
        gain = _unit((span - np.arange(span)) / (span / 2))[:, None, None]
        mix = np.rint(near * gain + far * (1 - gain)).astype(far.dtype)
        far[neutral] = mix[neutral]
        # Apply the shadow last: brighter inherited pasture must not fill
        # in the dimmer outer fringe of a clearing behind the trees.
        if old.stock:
            undergrowth((tiles, tint), pasture, free[::step], (profile.wood_slot, profile.moss_slot), edge)


def scallop(reserve, join, *, copied_is_south):
    """Let the forest edge follow the actual two deployment lanes, with glades."""
    rows, cols = np.indices(reserve.shape)
    # The middle row crosses both side strips without either rear strip.
    # Use each inner edge independently, not the north/south terrain rim.
    centre = reserve.shape[1] // 2
    strip = reserve[len(rows) // 2]
    left, right = np.flatnonzero(strip[:centre]), np.flatnonzero(strip[centre:])
    require(left.size and right.size and not strip[centre], "missing side reserves")
    west = max(left[0] + LANE, left[-1] + 1)
    east = min(right[-1] - LANE, right[0] - 1) + centre
    clearance = np.minimum(cols - west, east - cols)
    waves = SWELL * np.sin(rows / 9 + 2 * (cols > centre)) + RIPPLE * np.sin(rows / 4)
    fresh = rows if copied_is_south else rows[::-1]
    return (fresh >= join) & (clearance < GLADE + SWELL + RIPPLE + waves)


class Relief(NamedTuple):
    """Survey contrast and protection against inherited shore detail."""

    corridor: bool = False
    stock_river: bool = False


STANDARD = Relief()


def grade(heights, span, plane, *, copied_is_south, relief=STANDARD):
    """Return world heights. The first field has no join and keeps the survey as generated."""
    rim, join = span
    z = np.asarray(heights, dtype=float)
    require(z.ndim == RASTER_DIMENSIONS and np.isfinite(z).all() and np.isfinite(plane), "invalid relief")
    if not join:
        return z.copy()
    require(0 < rim < z.shape[1] / 2 - 5 and rim + SAMPLE + GAP <= join <= len(z) - rim - SAMPLE - GAP, "short advance")
    step = 1 if copied_is_south else -1
    z = z[::step]
    rows = np.arange(len(z))[:, None] - join
    level = _interior(z, rim, join, plane)
    # Reduce texture on flats, retain it on steep ground beyond the join.
    hills = _blur(np.hypot(*np.gradient(z, CELL)), 6, 6)
    factor = np.clip((hills - 0.118) * (6.3 if relief.corridor else 5.2), -0.42, 0.24)
    field = z + level * factor * (z - _blur(z, 5, 5)) * _unit((rows - 34) / 36)
    _blend_detail(field, rim, join, _unit((72 - rows) / 42) * level)
    if relief.stock_river:
        # Strong detail in the old strip can drag a shallow dry bank under
        # water. Past half the available clearance, roll off the downward
        # correction smoothly instead of flattening the bank at one height.
        half = np.maximum(z - plane - SHORE, 0) / 2
        excess = np.maximum(z - field - half, 0)
        field += excess * np.divide(excess, half + excess, out=np.zeros_like(field), where=excess > 0)
    # Suppress the long straight cuts made by dragging a road profile uphill.
    cut = np.maximum(0.0, _blur(field, 1, 11) - field)
    weight = _blur(_unit((_blur(cut, 13, 2) - 14) / 12), 2, 2)
    field += _unit((rows - 60) / 40) * level * weight * cut * 0.65
    field = _break_ridge(field, rim, np.minimum(level, _interior(field, rim, join, plane)) * _unit((rows - 60) / 40))
    # The fresh survey detail comes up all at once past the copied road bed.
    # Graduate only its fine component over the first 60 rows, leaving the
    # large folds, the first three rows and the old terrain intact.
    ramp = _unit(np.minimum((rows - 14) / 19, (57 - rows) / 24))
    field += ramp * level * (_blur(field, 2, 2) - field) * 0.55
    # Do not let fresh noise crowd out the older rear craters. Soften the
    # narrowest gullies between the armies, not either rear or the old strip.
    middle = _unit((rows - 55) / 55) * _unit((len(z) * 0.68 - rows - join) / 65)
    field += middle * level * (_blur(field, 1, 1) - field) * 0.18
    require(np.array_equal(field < plane, z < plane), "grading moved the water's edge")
    return field[::step]
