"""Original field diagrams. Not an editor preview, selector entry or cover map."""

from math import dist

from tools.twwf.package import manager_frame, manager_jpeg

from .deploy import BOURLON, WAIST, D, plan, positions
from .waist_cores import OUTER, inset

RING_CLEARANCE = 44


CARDS = {
    WAIST: (
        "Belleau",
        "The waist",
        "Allies hold the south field and shoulder. Central Powers"
        " hold the north wood and east rim. Test the two dark cores. "
        "Push through the narrow middle or skirt the wood toward Bouresches?",
    ),
    BOURLON: (
        "Bourlon",
        "Two saddles",
        "Allies hold the road bend and southern spur. Central Powers hold the village gate and eastern fold. "
        "Fight for the western lanes or cross the eastern shoulder?",
    ),
}


def briefing(stem, *, sparse=False):
    name, title, choice = CARDS[stem]
    if sparse:
        return (
            f"V2 | Setup only: {name}",
            "Deployment check only. No woodland cover. Green patches are paint only. Check both starts and reserves. "
            "Each side starts with two points plus HQ. Optional layout: eight basic trenches.",
        )
    return (
        f"V2 | {name} Wood: {title}",
        f"Skirmish. {choice} Each side starts with two points plus HQ. Optional layout: eight basic trenches.",
    )


def project(xy):
    # Full frame, not playable bounds. No distortion and no data from a
    # generated preview, which is square even on these tall maps.
    x, y = xy
    return 914 + round(x / 68), 427 - round(y / 68)


def tile(stem, anchors, *, sparse=False):
    name, title, _ = CARDS[stem]
    targets = positions(stem)
    if any(tuple(anchors[k]) != tuple(xy) for k, xy in targets.items()):
        raise ValueError("diagram differs from deployment")
    ground = D if stem == WAIST else plan("saddles")
    roads = ground["lanes" if stem == WAIST else "roads"]
    trees = ground["woods" if stem == WAIST else "stands"]
    ink, sea, gold, ivory = "#172e33", "#244347", "#e9bc75", "#fff2d8"
    image, draw, caption = manager_frame()
    caption(76, 267, 99, name, face="Serif", limit=590)
    caption(80, 368, 46, "SETUP ONLY" if sparse else "WOOD", gold, limit=590)
    caption(80, 486, 55, "No forest cover" if sparse else title, limit=590)
    caption(80, 604, 41, "4 points  ·  2 HQs", limit=590)
    caption(80, 718, 30, "SINGLE FIELD    /    SKIRMISH", gold, limit=590)
    draw.rectangle([project((-13660, 16760)), project((13660, -16760))], fill=sea)
    for step in range(-12000, 12001, 4000):
        for a, b in [((step, -16760), (step, 16760)), ((-13660, step), (13660, step))]:
            draw.line((project(a), project(b)), fill="#305357", width=2)
    if not sparse:
        for points in trees.values():
            draw.polygon(list(map(project, points)), fill="#59846d", outline="#89aa81", width=3)
        if stem == WAIST:
            # Show where to check mechanical behaviour, not every coloured patch.
            for rect in OUTER.values():
                left, b, r, t = inset(rect, 720)
                draw.rectangle([project((left, t)), project((r, b))], fill="#132b2c", outline="#b8df92", width=3)
    for path in roads:
        draw.line(list(map(project, path)), fill="#bfab87", width=5, joint="curve")
    if stem == BOURLON:
        draw.line(list(map(project, ground["rail"])), fill="#97a5a4", width=3)
        for left, b, r, t in ground["village"]:
            draw.rectangle((project((left, t)), project((r, b))), fill="#d78562")
    rings = []
    for key in "ABXY":
        x, y = project(anchors[key])
        assert all(dist((x, y), ring) > RING_CLEARANCE for ring in rings)
        rings.append((x, y))
        draw.ellipse((x - 18, y - 18, x + 18, y + 18), ink, gold, 6)
        draw.ellipse((x - 6, y - 6, x + 6, y + 6), ivory)
    return manager_jpeg(image)
