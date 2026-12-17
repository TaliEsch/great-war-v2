"""SOB-bound W2 hypotheses. Exit links are not observations or legal travel costs."""

import argparse
import json

from tools.maps.studio.survey import editor, read_sob
from tools.maps.topology import shortest, validate
from tools.maps.woodland.access import graph, touches
from tools.maps.woodland.terrain import decode, encode, surface

from .seed import CTRL, MAPS, ROLES, SHARED, TITLE, WORK, D, require

ANCHOR_COUNT = 16
REAR_LINE = 13600


CASES = {
    "opening": {},
    "fan": {"fan": True},
    "literal": {},
    "flank": {},
    "west": {"cut": ["west"]},
    "east": {"cut": ["east"]},
    "wood": {"cut": ["wood"]},
    "east-only": {"cut": ["west", "wood"]},
    "west-only": {"cut": ["wood", "east"]},
    "closure": {"cut": ["west", "wood", "east"]},
    "rear": {"off": "ABXY"},
    **{k + "-off": {"off": k} for k in "ABXY"},
    **{k + "-switch": {"flip": k} for k in "ABXY"},
}


def layers(docs, case):
    opts = CASES[case]
    by_name = {o["name"]: o for d in docs for o in d["objects"] if o["type"] != "SPAWNER"}
    require(
        len(by_name) == ANCHOR_COUNT
        and all(by_name[k]["xyz"][:2] == list(xy) for roles in ROLES.values() for k, xy in roles.items()),
        "object drift",
    )
    g = graph("waist", decode(encode(surface())))
    g.update(
        name=f"{TITLE} {case}",
        units="game",
        files={d["file"]: d["sha256"] for d in docs},
        notes="Planar distances from assumed active markers via"
        " unverified stubs; fan adds links to adjacent boundary nodes. "
        "N up, no movement observations. Cuts close intersecting links, not nodes.",
        inactive={},
    )
    g["provenance"].update(geometry="SOB XY plus W7 survey mesh", height="W7 PNG samples; magnet and claim Z from SOB")
    if case in ["literal", "flank"]:
        g["pairs"] = [] if case == "literal" else [["A", "X"], ["B", "Y"]]
    xy = {n["id"]: (n["x"], n["y"]) for n in g["nodes"]}
    at = {v: k for k, v in xy.items()}
    g["edges"] = [
        e
        for e in g["edges"]
        if not any(touches(xy[e["a"]], xy[e["b"]], D["stress_boxes"][k]) for k in opts.get("cut", []))
    ]
    for n in g["nodes"]:
        n.pop("spawn", None)
        if "objective" in n:
            (key,) = [k for k, p in ROLES[CTRL].items() if p == xy[n["id"]]]
            n["anchor"] = by_name[key]["id"]
            n["height"] = by_name[key]["xyz"][2]
            del n["x"], n["y"]
    for i, (key, (region, _, exit_)) in enumerate(zip(ROLES[SHARED], D["exits"], strict=True)):
        marker = by_name[key]
        if region in opts.get("off", ""):
            g["inactive"][marker["id"]] = "assume contested, no reserve"
            continue
        allied = (exit_[1] < 0) != (region == opts.get("flip"))
        label = f"M{i}"
        g["nodes"].append(
            dict(id=label, anchor=marker["id"], height=marker["xyz"][2], spawn="allied" if allied else "central")
        )
        base = at[tuple(exit_)]
        g["edges"].append(dict(a=label, b=base))
        if opts.get("fan"):
            # Optimistic stress only. Allow movement along protected strip
            # to the next regular mesh point either side of the exit.
            axis = 1 if abs(exit_[1]) == REAR_LINE else 0
            peers = [k for k, pt in xy.items() if pt[axis] == exit_[axis]]
            peers.sort(key=lambda k: xy[k])
            j = peers.index(base)
            require(0 < j < len(peers) - 1, "unexpected corner")
            for k in (peers[j - 1], peers[j + 1]):
                g["edges"].append(dict(a=label, b=k))
    return g


def competition(data, report):
    # Bind intermediate nodes in a copy so the comparison uses the very same
    # positions as W2. Compare already-present commitments (not new spawns).
    g = dict(data, nodes=[n.copy() for n in data["nodes"]])
    del g["files"], g["inactive"]
    for n in g["nodes"]:
        if "anchor" in n:
            bound = report["bindings"][n["id"]]
            n["x"], n["y"] = bound["x"], bound["y"]
            del n["anchor"]
    _, xy, starts, goals, _, adj = validate(g)
    answers = {}
    for side, y in [("allied", -2120), ("central", 2120)]:
        rows = []
        for start in sorted(starts[side]):
            # Point pair is available only if both contacts remain reachable.
            dist = shortest(adj, [start])[0]
            rows.append(dict(origin=start, xy=xy[start], costs={k: dist.get(v) for k, v in goals.items()}))
        for x in (-5600, -2960, 0, 2640, 5200):
            (key,) = (k for k, p in xy.items() if p == (x, y))
            if key not in goals.values():
                dist = shortest(adj, [key])[0]
                rows.append(dict(origin=key, xy=xy[key], costs={k: dist.get(v) for k, v in goals.items()}))
        answers[side] = rows
    return answers


def main():
    require(MAPS.resolve() == MAPS and not WORK.stat().st_mode & 0o077, "private clone required")
    parser = argparse.ArgumentParser()
    parser.add_argument("--south", action="store_true", help="audit the saved two-region checkpoint, not a candidate")
    partial = parser.parse_args().south
    out = WORK / ("competition-south" if partial else "competition")
    out.mkdir()
    require(out.resolve() == out, "unsafe path")
    paths = [MAPS / f"{TITLE}_{layer}.sob" for layer in (CTRL, "SOUTH" if partial else SHARED)]
    docs = [read_sob(f) for f in paths]
    for case in CASES:
        data = layers(docs, case)
        if partial:
            data["name"] += " SOUTH checkpoint"
            data["notes"] += " SOUTH has two painted regions only: assumes the missing four, not a bundle."
        report = editor(paths, data)
        for suffix, value in [("layers", data), ("w2", report), ("race", competition(data, report))]:
            (out / f"{case}.{suffix}.json").write_text(json.dumps(value, indent=2) + "\n")
        gate = report["gate"]
        require(gate["status"] == "incomplete" and "complete_survey" in gate["missing"], "unexpected gate")
        print(case, report["nodes"], report["edges"], report["movement_symmetry"], gate["warnings"])
        for goal, sides in report["objectives"].items():
            for side, v in sides.items():
                missing = case == "closure" and ((goal in "AB") != (side == "allied"))
                require((v["cost"] is None) == missing, "unexpected disruption")
                if not missing:
                    print(
                        goal,
                        side,
                        round(v["cost"]),
                        v["path"][0],
                        v["choice"],
                        round(v["bypass"]["multiple"], 3) if v["bypass"] else "-",
                        round(v["ascent"]),
                    )


if __name__ == "__main__":
    main()
