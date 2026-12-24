"""Reserve ground for the two armies before looking for rural scenery sites."""

import numpy as np

from . import hamlet, scenery
from .cpd import CELL_SIZE

# Keep at least the layout's blocking-wood clearance around each playable site,
# plus the footprint. FRONT leaves a setback for digging along the line.
# BUFFER pads occupied cells (including the inherited end), not protected sites.
COMMAND, OBJECTIVE, APPROACH = 1960, 960, 840
FRONT, BUFFER = 260, 4


def protected(spec, x, y):
    """Leave both trench lines, the flag pads and the ways in and out open."""
    xs, south, north = np.array(spec.front_lines).T
    blocked = (y >= np.interp(x, xs, south) - FRONT) & (y <= np.interp(x, xs, north) + FRONT)
    for sites, radius in (
        (spec.hqs.values(), COMMAND),
        (spec.flags_south + spec.flags_north, OBJECTIVE),
        (spec.entrances_south + spec.entrances_north, APPROACH),
    ):
        for site in sites:
            blocked |= (x - site.xy[0]) ** 2 + (y - site.xy[1]) ** 2 <= radius**2
    return blocked


def corridors(render):
    """Clear each road at its widest, including curved approaches between knots."""
    roads = render.roads.mask.copy()
    widths = {}
    # Captured splines are entirely behind the protected strip. The extended
    # strip also shields their mouths, including any width taper.
    plan = render.roads.plan
    for road in plan.roads if plan else render.roads.inputs:
        widths.setdefault(road["width_u"], []).append(road["curve_xy"])
    for width, lines in widths.items():
        line = render.engine._rasterize_polylines(render.shape, lines)
        if line.any():
            roads |= render.engine.nd.distance_transform_edt(~line) <= width / (2 * CELL_SIZE) + 1
    return roads


def masks(render):
    """Return blocked ground and paint separately: a group must adjoin, not cover, a road."""
    spec = render.spec
    play, _, _ = render.engine.compute_territory_masks(spec)
    h, w = render.shape
    x = (np.arange(w)[None, :] - (w - 1) / 2) * CELL_SIZE
    y = (np.arange(h)[:, None] - (h - 1) / 2) * CELL_SIZE
    taken = render.woods | render.open | render.wet | render.stream | render.reserve | ~play
    if render.old.count:
        side = taken if render.old.south else taken[::-1]
        # Allow a full HQ clearance beyond inherited tents, poles and other
        # stock decorations for which a donor building radius is unavailable.
        side[: render.old.count + COMMAND // CELL_SIZE + 1] = True
    blocked = render.engine.nd.maximum_filter(taken, size=2 * BUFFER + 1, mode="constant", cval=1)
    return blocked | protected(spec, x, y), corridors(render)


def settle(render, nodes, count, places):
    """Request intact decorative groups from the qualified stock collection."""
    if not places:
        return nodes
    anchors, sources = places
    donor = hamlet.stock(*sources)
    boundary = len(nodes) - count
    # Keep inherited stock effects (not farmstead donors) outside the new
    # search entirely. Repeating the round permits a second house per village.
    scene, report = hamlet.place(donor, nodes[boundary:], anchors * 2, render.z, masks(render))
    if not count and boundary:
        last = max(map(scenery.uid, nodes))
        scene = [scenery.with_uid(node, last + i) for i, node in enumerate(scene, 1)]
        for entry in report:
            for prop in entry["placed"]:
                prop["uid"] += last
    render.stats["settlements"] = report
    return nodes[:boundary] + scene
