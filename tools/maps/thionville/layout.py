"""Paid AI requests for two TEST visits; never place or reconstruct a trench."""

from tools.maps import fort_grid, skirmish
from tools.maps.fields import deploy
from tools.maps.mapio import require

from . import plan

# One short front per claim. Y is relative to that end's Home seam, not to
# the playable edge. On reversal, the shared fronts fall behind the new HQs.
PADS = {"A": (-7660, 2820), "B": (7700, 2820), "X": (-7180, -2780), "Y": (7220, -2780)}


def _routes(window):
    anchors = window["anchors"]
    exits = window["exits"]
    for i, end in enumerate(exits):
        yield anchors[f"{skirmish.MAGNET}_{i:03}"], end
    for i, name in enumerate(skirmish.CLAIMS):
        # Bound both the lateral and the outer rear approach to this flag.
        yield anchors[name + "_000"], exits[6 + i], exits[(0, 2, 3, 5)[i]]


def _clear(span, window, routes, *, restored):
    require(all(plan.gap(span, lane) >= plan.ARRIVAL for lane in routes), "blocked approach")
    for name, role in plan.NAMES.items():
        site = window["anchors"][name]
        if role not in "SN":
            require(plan.gap(span, (site,)) >= plan.FLAG, "near claim")
        elif restored:
            # A surviving work can now be on the rear lip. Check the whole
            # horizontal HQ footprint, not the new-build centre exclusion.
            require(plan.gap(span, plan.span(site)) >= plan.ARRIVAL, "return HQ conflict")
        else:
            require(plan.gap(span, (site,)) >= plan.COMMAND, "near command")


def layout(*, advance=False):
    """Return four AI-only templates keyed by relative Lua path, without writing files."""
    windows = plan.windows()
    routes = [tuple(_routes(window)) for window in windows]
    require(windows[0]["witness"] == windows[1]["witness"], "witness moved")
    occupied = [plan.span(windows[0]["witness"])]
    files = {}
    for visit, (stem, window) in enumerate(zip(("RIDGE", "VALE"), windows, strict=True)):
        low, high = window["bounds"]
        for side, claims, heading in (("SOUTH", "AB", 90), ("NORTH", "XY", 270)):
            suffix, angle = deploy.FACING[side[0]][0]
            require(round(angle) == heading, "wrong firing direction")
            records = []
            if advance and stem == "VALE" and side == "NORTH":
                # plan.survey already checks the facing-independent pad in both windows.
                # Keep it first, distinct from every other offer and absent from RIDGE.
                for index, other in enumerate(windows):
                    _clear(occupied[0], other, routes[index], restored=index != visit)
                records.append((fort_grid.BASE + suffix, window["witness"], angle))
            for role in claims:
                box = window["zones"][plan.REGION[role]]
                x, y = PADS[role]
                centre = x, y + (box[1] if side == "SOUTH" else box[3])
                span = plan.span(centre)
                require(all(plan.gap(span, old) > deploy.PIECE_GAP for old in occupied), "overlapping work")
                require(all(plan.margin(box, tip) >= plan.EDGE for tip in span), "outside claim")
                require(all(plan.margin((*low, *high), tip) >= plan.RING + plan.EDGE for tip in span), "reserve build")
                for index, other in enumerate(windows):
                    _clear(span, other, routes[index], restored=index != visit)
                occupied.append(span)
                records.append((fort_grid.BASE + suffix, centre, angle))
            files[f"TrenchTemplates/V2_THIONVILLE_{stem}_TMP_{side}_000.lua"] = deploy.template(records)
    return files
