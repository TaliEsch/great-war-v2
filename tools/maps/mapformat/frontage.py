"""Reserve ground for the two armies before looking for rural scenery sites."""

import numpy as np

from tools.maps.fields.deploy import EDGE_MARGIN

from . import hamlet, scenery, street
from .cpd import CELL_SIZE

# Keep command and entrance pads. FRONT leaves a setback for digging along the line.
# BUFFER pads occupied cells (including the inherited end), not protected sites.
COMMAND, APPROACH = 1960, 840
FRONT, BUFFER = 260, 4


def protected(spec, x, y):
    """Leave both trench lines, the flag cells and the ways in and out open."""
    xs, south, north = np.array(spec.front_lines).T
    # A road between the lines can still have houses. Reserve each line independently.
    blocked = np.abs(y - np.interp(x, xs, south)) <= FRONT
    blocked |= np.abs(y - np.interp(x, xs, north)) <= FRONT
    for sites, radius in (
        (spec.hqs.values(), COMMAND),
        (spec.entrances_south + spec.entrances_north, APPROACH),
    ):
        for site in sites:
            blocked |= (x - site.xy[0]) ** 2 + (y - site.xy[1]) ** 2 <= radius**2
    for site in spec.flags_south + spec.flags_north:
        dx, dy = site.xy[0] - x, site.xy[1] - y
        half = CELL_SIZE / 2
        blocked |= (dx >= -half) & (dx < half) & (dy >= -half) & (dy < half)
    return blocked


def masks(render):
    """Return blocked ground and paint separately: a group must adjoin, not cover, a road."""
    spec = render.spec
    play, _, _ = render.engine.compute_territory_masks(spec)
    h, w = render.shape
    x = (np.arange(w)[None, :] - (w - 1) / 2) * CELL_SIZE
    y = (np.arange(h)[:, None] - (h - 1) / 2) * CELL_SIZE
    (left, bottom), (right, top) = spec.playable_bounds
    half = CELL_SIZE / 2
    outside = (x - half < left) | (x + half > right) | (y - half < bottom) | (y + half > top)
    back = render.reserve & ((y < bottom + spec.back_margin_u) | (y >= top - spec.back_margin_u))
    taken = render.woods | render.open | render.wet | render.stream | render.channel | render.gap | back
    if render.old.count:
        side = taken if render.old.south else taken[::-1]
        # Allow a full HQ clearance beyond inherited tents, poles and other
        # stock decorations for which a donor building radius is unavailable.
        side[: render.old.count + COMMAND // CELL_SIZE + 1] = True
    blocked = render.engine.nd.maximum_filter(taken, size=2 * BUFFER + 1, mode="constant", cval=1)
    # Keep the no-dig strip intact. Protect the actual spawn lanes rather than
    # excluding the entire side strip and another four cells on either side.
    arrivals = street.arrivals(spec, play, render.reserve)
    if arrivals.any():
        blocked |= render.engine.nd.maximum_filter(arrivals, size=2 * (EDGE_MARGIN // CELL_SIZE + 1) + 1)
    blocked |= outside | ~play | (render.movement != 0)
    return blocked | protected(spec, x, y), render.roads.surface()


def settle(render, nodes, count, places):
    """Request intact decorative groups from the qualified stock collection."""
    if not places:
        return nodes
    anchors, sources = places
    donor = hamlet.stock(*sources)
    boundary = len(nodes) - count
    # Keep inherited stock effects (not farmstead donors) outside the new
    # search entirely. Repeating the round permits a second house per village.
    streets = street.Survey(render, sources[0], donor[0])
    scene, report = hamlet.place(donor, nodes[boundary:], anchors * 2, render.z, (*masks(render), streets))
    if not count and boundary:
        last = max(map(scenery.uid, nodes))
        scene = [scenery.with_uid(node, last + i) for i, node in enumerate(scene, 1)]
        for entry in report:
            for prop in entry["placed"]:
                prop["uid"] += last
    render.stats["settlements"] = report
    return nodes[:boundary] + scene
